import AppKit
import AVFoundation
import Carbon
import Combine

/// "Hablarle a Prisma": listens, understands and hands over a clear message.
/// The dictation lives only in memory and is never written to the log.
@MainActor
final class TalkController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case listening
        case understanding
        case done(TalkDelivery.Outcome)
        case failed(String)
    }

    struct Record: Equatable {
        var heard: String
        var message: String
        var source: TalkRefiner.Source
    }

    @Published private(set) var phase: Phase = .idle
    /// What the panel shows: words as they are heard, then the message.
    @Published private(set) var text = ""
    @Published private(set) var last: Record?

    let orb = OverlayModel()

    /// True from the first word until the message is delivered. Prisma's own
    /// voice waits meanwhile, or the microphone would hear it.
    var isBusy: Bool { phase == .listening || phase == .understanding }
    var onBusyChange: ((Bool) -> Void)?
    var onListeningChange: ((Bool) -> Void)?
    var onReadBack: ((String) -> Void)?

    private let settings: SettingsStore
    private let claudeExecutable: () -> String?
    private let microphone = TalkMicrophone()
    /// Starting or stopping a Bluetooth microphone can block for a second.
    private let audioQueue = DispatchQueue(label: "Prisma.Talk", qos: .userInitiated)
    private lazy var panel = TalkPanel(controller: self, settings: settings)
    private var transcriber: AnyObject?
    private var starting: Task<Void, Error>?
    private var limit: Task<Void, Never>?
    private var dismissal: Task<Void, Never>?
    /// Changes whenever a dictation starts or is cancelled, so late results
    /// of an earlier one are dropped.
    private var generation = 0
    private var pressedAt: Date?
    /// Holding the shortcut longer than this makes it push-to-talk.
    private let holdThreshold: TimeInterval = 0.6

    init(settings: SettingsStore, claudeExecutable: @escaping () -> String?) {
        self.settings = settings
        self.claudeExecutable = claudeExecutable
        orb.hasIdleState = true
    }

    static var isSupported: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    // MARK: Control

    /// Tap to start and tap again to finish, or hold while talking.
    func shortcutPressed() {
        if phase == .listening {
            pressedAt = nil
            finish()
        } else if !isBusy {
            pressedAt = Date()
            start()
        }
    }

    func shortcutReleased() {
        guard let pressedAt else { return }
        self.pressedAt = nil
        if phase == .listening, Date().timeIntervalSince(pressedAt) >= holdThreshold { finish() }
    }

    func toggle() {
        if phase == .listening { finish() } else if !isBusy { start() }
    }

    func start() {
        guard !isBusy else { return }
        guard #available(macOS 26.0, *) else {
            fail("Hablarle a Prisma necesita macOS 26 o posterior.")
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            listen()
        case .notDetermined:
            pressedAt = nil
            Task {
                if await AVCaptureDevice.requestAccess(for: .audio) { self.listen() } else { self.failMicrophone() }
            }
        default:
            failMicrophone()
        }
    }

    func cancel() {
        guard isBusy else { return }
        stopCapture(cancelling: true)
        enter(.idle)
        panel.hide()
    }

    // MARK: Listening

    @available(macOS 26.0, *)
    private func listen() {
        guard !isBusy else { return }
        generation += 1
        let generation = self.generation
        dismissal?.cancel()
        text = ""
        enter(.listening)
        panel.show()

        let transcriber = TalkTranscriber(locale: settings.talkLanguage.locale)
        self.transcriber = transcriber
        transcriber.onPartial = { [weak self] heard in
            Task { @MainActor in
                guard let self, self.generation == generation, self.phase == .listening else { return }
                self.text = heard
            }
        }
        transcriber.onDownload = { [weak self] in
            Task { @MainActor in
                guard let self, self.generation == generation, self.phase == .listening, self.text.isEmpty else { return }
                self.text = "Descargando el idioma por primera vez. Puedes empezar a hablar."
            }
        }

        let microphone = self.microphone
        let queue = audioQueue
        starting = Task { [weak self] in
            do {
                try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                    queue.async {
                        do {
                            try microphone.start(
                                onBuffer: { transcriber.append($0) },
                                onLevel: { level in
                                    DispatchQueue.main.async { self?.hear(level, generation: generation) }
                                }
                            )
                            done.resume()
                        } catch {
                            done.resume(throwing: error)
                        }
                    }
                }
                try await transcriber.start()
            } catch {
                if let self, self.generation == generation, !(error is CancellationError) {
                    self.stopCapture(cancelling: true)
                    self.fail(error.localizedDescription)
                }
                throw error
            }
        }

        let spanish = settings.talkLanguage.isSpanish
        Task.detached(priority: .userInitiated) { TalkRefiner.warmUp(spanish: spanish) }
        limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(TalkText.maximumDuration))
            guard let self, !Task.isCancelled, self.generation == generation else { return }
            self.finish()
        }
    }

    private func hear(_ level: Double, generation: Int) {
        guard generation == self.generation, phase == .listening else { return }
        // Rise at once and fall gently, like the voice horizon does.
        orb.audioLevel = max(level, orb.audioLevel * 0.82)
    }

    private func finish() {
        guard #available(macOS 26.0, *), phase == .listening,
              let transcriber = transcriber as? TalkTranscriber else { return }
        let generation = self.generation
        let target = NSWorkspace.shared.frontmostApplication
        let spanish = settings.talkLanguage.isSpanish
        let refiner = TalkRefiner(
            claude: settings.talkEngine == .claude ? ClaudeRewriter(executable: claudeExecutable) : nil
        )
        limit?.cancel()
        enter(.understanding)

        Task {
            do {
                // The last syllable is still on its way when the key goes down.
                try? await Task.sleep(for: .milliseconds(250))
                try await starting?.value
                guard self.generation == generation else { return }
                stopMicrophone()
                let heard = try await transcriber.finish()
                guard self.generation == generation else { return }
                guard !TalkText.words(heard).isEmpty else {
                    fail("No escuché nada. Revisa el micrófono e inténtalo otra vez.")
                    return
                }
                text = heard
                let result = await refiner.refine(heard, spanish: spanish)
                guard self.generation == generation else { return }
                guard !result.text.isEmpty else {
                    fail("Solo escuché muletillas. Inténtalo otra vez.")
                    return
                }
                last = Record(heard: heard, message: result.text, source: result.source)
                text = result.text
                let outcome = await TalkDelivery.deliver(result.text, pasting: settings.talkPastes, into: target)
                guard self.generation == generation else { return }
                enter(.done(outcome))
                if settings.talkReadsBack { onReadBack?(result.text) }
                dismiss(after: min(7, 2.5 + Double(result.text.count) * 0.03))
            } catch {
                guard self.generation == generation else { return }
                stopCapture(cancelling: true)
                fail(error.localizedDescription)
            }
        }
    }

    private func stopMicrophone() {
        let microphone = self.microphone
        audioQueue.async { microphone.stop() }
    }

    private func stopCapture(cancelling: Bool) {
        generation += 1
        limit?.cancel()
        starting?.cancel()
        starting = nil
        stopMicrophone()
        if #available(macOS 26.0, *), cancelling, let transcriber = transcriber as? TalkTranscriber {
            Task { await transcriber.cancel() }
        }
        transcriber = nil
    }

    // MARK: Presentation

    private func enter(_ next: Phase) {
        let wasBusy = isBusy
        let wasListening = phase == .listening
        phase = next
        orb.haloTheme = settings.singleTheme
        orb.audioLevel = 0
        // The same beam as every other orb: it opens into the horizon that
        // follows the user's voice and folds into the ring to understand.
        orb.isThinking = next == .understanding
        orb.isSpeaking = next == .listening
        if wasListening != (next == .listening) { onListeningChange?(next == .listening) }
        if wasBusy != isBusy { onBusyChange?(isBusy) }
    }

    private func fail(_ message: String) {
        text = message
        enter(.failed(message))
        panel.show()
        dismiss(after: 5)
    }

    private func failMicrophone() {
        fail("Prisma no tiene permiso para usar el micrófono. Actívalo en Ajustes del Sistema → Privacidad y seguridad → Micrófono.")
    }

    private func dismiss(after delay: TimeInterval) {
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled, !self.isBusy else { return }
            self.panel.hide()
            self.enter(.idle)
        }
    }
}

/// Puts the message where the user was writing. It never presses Return: the
/// user reads it and decides to send it.
@MainActor
enum TalkDelivery {
    enum Outcome: Equatable {
        case pasted(into: String)
        case copied
    }

    /// macOS asks for Accessibility access before an app can press ⌘V.
    static var canPaste: Bool { CGPreflightPostEventAccess() }
    static func requestAccess() { CGRequestPostEventAccess() }

    static func deliver(_ message: String, pasting: Bool, into target: NSRunningApplication?) async -> Outcome {
        let board = NSPasteboard.general
        let previous = snapshot(of: board)
        board.clearContents()
        board.setString(message, forType: .string)
        guard pasting, canPaste, let target, target != NSRunningApplication.current else { return .copied }

        // ⌘V with the shortcut's own keys still down would be another command.
        let held: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        for _ in 0 ..< 30 where !CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: held) {
            try? await Task.sleep(for: .milliseconds(50))
        }
        // Only the app the user was talking to gets the text, and never a
        // password field.
        guard NSWorkspace.shared.frontmostApplication == target, !IsSecureEventInputEnabled(),
              CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: held),
              pressPaste() else { return .copied }

        // The user's clipboard comes back once the app has read the message.
        let change = board.changeCount
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if board.changeCount == change { restore(previous, to: board) }
        }
        return .pasted(into: target.localizedName ?? "la app")
    }

    private static func pressPaste() -> Bool {
        let source = CGEventSource(stateID: .privateState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    static func snapshot(of board: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (board.pasteboardItems ?? []).map { item in
            var contents: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types { contents[type] = item.data(forType: type) }
            return contents
        }
    }

    static func restore(_ contents: [[NSPasteboard.PasteboardType: Data]], to board: NSPasteboard) {
        board.clearContents()
        guard !contents.isEmpty else { return }
        board.writeObjects(contents.map { entry in
            let item = NSPasteboardItem()
            for (type, data) in entry { item.setData(data, forType: type) }
            return item
        })
    }
}
