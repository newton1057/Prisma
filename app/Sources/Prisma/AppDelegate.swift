import AppKit
import SwiftUI
import Combine
import Darwin
import Carbon

final class AppState: ObservableObject {
    @Published var serverRunning = false
    @Published var serverStatus = "Iniciando…"
    @Published var piperReady = false
    @Published var isSpeaking = false
    @Published var canRepeat = false

    var testVoice: () -> Void = {}
    var stopSpeaking: () -> Void = {}
    var repeatLast: () -> Void = {}
    var openSettings: () -> Void = {}
    var quit: () -> Void = {}
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private let settings = SettingsStore()
    private let appState = AppState()

    private var config: AppConfig!
    private var overlay: OverlayController!
    private var speech: SpeechController!
    private var updater: Updater!
    private var voiceSetup: VoiceSetupController!
    private var talk: TalkController!
    private var updaterMenuItem: NSMenuItem?
    private var repeatMenuItem: NSMenuItem?
    private var talkMenuItem: NSMenuItem?
    private var updaterCancellable: AnyCancellable?
    private var voiceReadyCancellable: AnyCancellable?
    private var server: HTTPServer?
    private var thinkingSession: String?
    private var thinkingTimeout: DispatchWorkItem?
    private var terminateSignalSource: DispatchSourceSignal?
    private struct QueuedSpeech {
        var request: SpeakRequest
        let enqueuedAt: Date
        var allowDuplicate: Bool = false
    }

    private var sessionOverlays: [String: OverlayController] = [:]
    private var sessionOrder: [String] = []
    private var speechQueue: [QueuedSpeech] = []
    private var activeSpeechSession: String?
    /// The most recent request that actually started speaking; used by Repeat.
    private var lastSpokenRequest: SpeakRequest?
    private var isSpeaking = false
    private var closingSessions: Set<String> = []
    private var resumedSessions: Set<String> = []
    private var sessionMonitor: DispatchSourceTimer?
    private var sessionMonitorGeneration = 0
    /// Agents whose sessions get their own persistent orb in the row.
    private let sessionSources: Set<String> = [
        "codex", "claude-code", "claude-desktop", "opencode", "muse", "antigravity", "freebuff"
    ]
    /// Freebuff has no hooks: its chat folder is read on a background queue.
    private let freebuffQueue = DispatchQueue(label: "Prisma.Freebuff", qos: .utility)
    /// Finish marker of the last turn already spoken for each Freebuff chat.
    private var freebuffSpoken: [String: String] = [:]
    /// Project folder of each Freebuff window, used to name its orb.
    private var freebuffProjects: [String: String] = [:]
    /// Chat driving each Freebuff orb, so a conversation switch is noticed.
    private var freebuffChats: [String: String] = [:]
    /// When each Freebuff chat was first seen: turns that ended earlier are
    /// history and are not spoken again after a relaunch.
    private var freebuffFirstSeen: [String: Date] = [:]
    /// Agent process behind each Claude Code and OpenCode orb, so the orb
    /// follows its window to a new conversation and leaves when it closes.
    private var sessionProcesses: [String: Int32] = [:]
    private var codexProcesses: [String: Int32] = [:]
    private var lastClickTime: TimeInterval = 0
    /// Ends wait a moment in case the same window continues (/clear, /resume).
    private var pendingEnds: [String: DispatchWorkItem] = [:]
    /// Claude Code transcripts watched while thinking: it has no interrupt hook.
    private var thinkingTranscripts: [String: TranscriptWatch] = [:]
    private var transcriptGeneration: UInt64 = 0
    private var transcriptReadInFlight = false
    private let transcriptQueue = DispatchQueue(label: "Prisma.Transcripts", qos: .utility)
    /// Open OpenCode windows (process → folder) and the orbs that belong to OpenCode.
    private var openCodeWindows: [Int32: String] = [:]
    private var openCodeOrbs: Set<String> = []
    private var orbFolders: [String: String] = [:]
    private var orbActivity: [String: Date] = [:]
    private let metadataQueue = DispatchQueue(label: "Prisma.SessionMetadata", qos: .utility)
    private let metadataResolver = SessionMetadataResolver(folderLookup: OpenCodeWindows.workingDirectory(of:))
    private var pendingMetadata: [String: SessionMetadataResolver.Request] = [:]
    private var metadataGeneration: [String: UInt64] = [:]
    private var nextMetadataGeneration: UInt64 = 0
    private var metadataScheduled = false
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var hoverTimer: DispatchSourceTimer?
    private var hoveredOrbID: String?
    private var draggingOrbID: String?
    private var hoverRegion: NSRect?
    private var hoverUpdateScheduled = false
    private var hoverTrackingUntil: TimeInterval = 0
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lockObservers: [NSObjectProtocol] = []
    private var displayAsleep = false
    private var sessionInactive = false
    private var systemAsleep = false
    private var screenLocked = false
    private var renderingSuspended: Bool { displayAsleep || sessionInactive || systemAsleep || screenLocked }
    private var hotKeyRef: EventHotKeyRef?
    private var screenHotKeyRef: EventHotKeyRef?
    private var displayModeHotKeyRef: EventHotKeyRef?
    private var repeatHotKeyRef: EventHotKeyRef?
    private var talkHotKeyRef: EventHotKeyRef?
    private var talkCancelHotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var shortcutCancellable: AnyCancellable?
    private var screenShortcutCancellable: AnyCancellable?
    private var displayModeShortcutCancellable: AnyCancellable?
    private var repeatShortcutCancellable: AnyCancellable?
    private var talkShortcutCancellable: AnyCancellable?
    private var displayModeCancellable: AnyCancellable?
    private var singleOrbCenterCancellable: AnyCancellable?
    private var displayCancellable: AnyCancellable?
    private var placementCancellable: AnyCancellable?
    private var displayModeMenuItem: NSMenuItem?
    private static weak var shared: AppDelegate?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // An inactive-session notification can arrive before didFinishLaunching.
        observeRenderingAvailability()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        config = AppConfig.loadOrCreate()

        if let python = config.piperPython,
           FileManager.default.isExecutableFile(atPath: python) {
            settings.piperPythonPath = python
        }
        if let model = config.piperModel,
           FileManager.default.fileExists(atPath: model) {
            settings.piperModelPath = model
        }

        voiceSetup = VoiceSetupController(
            configuredPythons: { [weak self] in
                guard let self else { return [] }
                return [self.settings.piperPythonPath, self.config.piperPython ?? ""]
            }
        )
        voiceSetup.onReady = { [weak self] python, model in
            guard let self else { return }
            self.config.piperPython = python
            self.config.piperModel = model
            self.config.save()
            self.settings.piperPythonPath = python
            self.settings.piperModelPath = model
            self.refreshVoiceReady()
        }

        overlay = OverlayController(settings: settings)
        speech = SpeechController(config: config, settings: settings, overlay: overlay)
        speech.onFinish = { [weak self] in
            let finished = self?.activeSpeechSession
            self?.isSpeaking = false
            AppActivity.running = false
            self?.appState.isSpeaking = false
            self?.activeSpeechSession = nil
            self?.updateSessionPresentation()
            if let finished { self?.finishClosingSessionIfReady(finished) }
            self?.playNextSpeech()
        }

        appState.testVoice = { [weak self] in
            guard let self else { return }
            self.speechQueue.append(
                QueuedSpeech(
                    request: SpeakRequest(text: "Hola. Soy Prisma. Esta es la voz que usaré para avisarte cuando terminen tus agentes."),
                    enqueuedAt: Date()
                )
            )
            self.playNextSpeech()
        }
        appState.stopSpeaking = { [weak self] in self?.stopAll() }
        appState.repeatLast = { [weak self] in self?.repeatLast() }
        appState.openSettings = { [weak self] in self?.showSettings() }
        appState.quit = { NSApp.terminate(nil) }

        setupTalk()

        updater = Updater()
        updaterCancellable = updater.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self else { return }
                self.updateUpdaterMenuItem(state)
                // A blocked update is only actionable from Ajustes: bring it
                // forward even when the install started in the menu bar.
                if case .failed = state, self.updater.recovery != .none {
                    self.showSettings()
                }
            }

        refreshVoiceReady()
        voiceReadyCancellable = Publishers.Merge(settings.$piperPythonPath, settings.$piperModelPath)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshVoiceReady() }

        Self.shared = self
        setupStatusItem()
        startServer()
        Task { [weak self] in await self?.updater.watch() }
        if CommandLine.arguments.contains("--actualizar") {
            Task { [weak self] in
                guard let self else { return }
                await self.updater.check(manually: true)
                if case .available(let manifest) = self.updater.state {
                    self.updater.install(manifest)
                }
            }
        }
        startSessionMonitor()
        startHoverMonitor()
        applyRenderingAvailability()
        installHotKeyHandler()
        registerPositionHotKey(settings.positionShortcut)
        registerScreenHotKey(settings.screenShortcut)
        registerDisplayModeHotKey(settings.displayModeShortcut)
        registerRepeatHotKey(settings.repeatShortcut)
        registerTalkHotKey(settings.talkShortcut)
        applyDisplayMode()
        shortcutCancellable = settings.$positionShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] shortcut in
                self?.registerPositionHotKey(shortcut)
            }
        screenShortcutCancellable = settings.$screenShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] shortcut in
                self?.registerScreenHotKey(shortcut)
            }
        displayModeShortcutCancellable = settings.$displayModeShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] shortcut in
                self?.registerDisplayModeHotKey(shortcut)
            }
        repeatShortcutCancellable = settings.$repeatShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] shortcut in
                self?.registerRepeatHotKey(shortcut)
            }
        talkShortcutCancellable = settings.$talkShortcut
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] shortcut in
                self?.registerTalkHotKey(shortcut)
            }
        displayModeCancellable = settings.$displayMode
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyDisplayMode()
            }
        singleOrbCenterCancellable = settings.$singleOrbCenter
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] center in
                self?.applySingleOrbCenter(center)
            }
        displayCancellable = settings.$targetDisplay
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.overlay.rowScreen = self.settings.resolvedScreen()
                self.overlay.reposition()
                self.arrangeSessions()
            }
        placementCancellable = settings.$position
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.overlay.reposition(animated: true)
                self?.arrangeSessions()
            }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.overlay.rowScreen = self.settings.resolvedScreen()
                self.overlay.reposition()
                self.arrangeSessions()
            }
        }
        installTerminationHandler()
        installRepeatScript()
        cleanupOldTempFiles()

        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.showSettings()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sessionMonitor?.cancel()
        hoverTimer?.cancel()
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        workspaceObservers.removeAll()
        for observer in lockObservers { DistributedNotificationCenter.default().removeObserver(observer) }
        lockObservers.removeAll()
        if let existing = hotKeyRef { UnregisterEventHotKey(existing) }
        if let existingScreen = screenHotKeyRef { UnregisterEventHotKey(existingScreen) }
        if let existingMode = displayModeHotKeyRef { UnregisterEventHotKey(existingMode) }
        if let existingRepeat = repeatHotKeyRef { UnregisterEventHotKey(existingRepeat) }
        if let existingTalk = talkHotKeyRef { UnregisterEventHotKey(existingTalk) }
        if let existingCancel = talkCancelHotKeyRef { UnregisterEventHotKey(existingCancel) }
        if let handler = hotKeyHandler { RemoveEventHandler(handler) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        speech?.shutdown()
        server?.stop()
        try? FileManager.default.removeItem(at: AppPaths.runtime)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    private func startServer() {
        let server = HTTPServer(
            port: config.port,
            token: config.token,
            onSpeak: { [weak self] request in self?.handleSpeak(request) },
            onStop: { [weak self] in
                self?.talk.cancel()
                self?.stopAll()
            },
            onRepeat: { [weak self] in
                self?.repeatLast()
            },
            onThinking: { [weak self] event in
                guard let self, self.settings.showThinking else { return }
                if let id = event.session_id, !id.isEmpty,
                   self.sessionSources.contains(event.source ?? "") || self.sessionOverlays[id] != nil {
                    let target = self.sessionOrb(id, source: event.source, pid: event.pid, folder: event.directory)
                    self.orbActivity[id] = Date()
                    target.model.isThinking = true
                    target.show()
                    if self.settings.displayMode == .single { self.updateSessionPresentation() }
                    self.watchTranscript(event.transcript_path, of: id)
                    return
                }
                self.thinkingTimeout?.cancel()
                self.thinkingSession = event.session_id
                self.overlay.model.isThinking = true
                self.overlay.show()
                let timeout = DispatchWorkItem { [weak self] in
                    self?.thinkingSession = nil
                    self?.overlay.model.isThinking = false
                    self?.overlay.hide(after: 0)
                }
                self.thinkingTimeout = timeout
                DispatchQueue.main.asyncAfter(deadline: .now() + 3600, execute: timeout)
            },
            onInterrupt: { [weak self] event in
                guard let self else { return }
                if let id = event.session_id, let target = self.sessionOverlays[id] {
                    self.orbActivity[id] = Date()
                    target.model.isThinking = false
                    self.stopWatchingTranscript(of: id)
                    return
                }
                guard self.overlay.model.isThinking, self.thinkingSession == event.session_id else { return }
                self.thinkingTimeout?.cancel()
                self.thinkingSession = nil
                self.overlay.model.isThinking = false
                self.overlay.hide(after: 0)
            },
            onSessionStart: { [weak self] event in
                guard let self, let id = event.session_id else { return }
                _ = self.sessionOrb(id, source: event.source, pid: event.pid, folder: event.directory)
            },
            onSessionEnd: { [weak self] id in
                guard let self, !self.resumedSessions.contains(id) else { return }
                self.endSession(id)
            }
        )

        server.onStateChange = { [weak self] running, message in
            DispatchQueue.main.async {
                guard let self else { return }
                self.appState.serverRunning = running
                self.appState.serverStatus = message
                if running {
                    if let actual = self.server?.boundPort, actual > 0 {
                        self.config.port = actual
                    }
                    self.config.writeRuntime()
                }
            }
        }

        self.server = server
        server.start()
    }

    /// Queues a reply for voice and returns its orb to waiting. Shared by the
    /// local API and by Freebuff, whose replies are read from its chat log.
    private func handleSpeak(_ request: SpeakRequest) {
        if let id = request.session_id, !id.isEmpty, sessionSources.contains(request.source ?? "") {
            let target = sessionOrb(id, source: request.source, pid: request.pid, folder: request.cwd)
            target.model.isThinking = false
            orbActivity[id] = Date()
        } else if let id = request.session_id, let target = sessionOverlays[id] {
            target.model.isThinking = false
            orbActivity[id] = Date()
        }
        stopWatchingTranscript(of: request.session_id)
        speechQueue.append(QueuedSpeech(request: request, enqueuedAt: Date()))
        playNextSpeech()
    }

    private func startSessionMonitor() {
        guard sessionMonitor == nil, !renderingSuspended else { return }
        sessionMonitorGeneration &+= 1
        let generation = sessionMonitorGeneration
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "Prisma.CodexSessions"))
        timer.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(150))
        timer.setEventHandler { [weak self] in
            let snapshot = CodexSessionsMonitor.agentProcesses().map(AgentProcessSnapshot.init)
            // Freebuff has no hooks: its own chat folders say what each window is doing.
            let freebuffDisabled = FileManager.default.fileExists(
                atPath: AppPaths.appSupport.appendingPathComponent(FreebuffSessions.disabledFile).path
            )
            let freebuffChats = freebuffDisabled ? [] : FreebuffSessions.chats(root: FreebuffSessions.configRoot())
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard !self.renderingSuspended, self.sessionMonitorGeneration == generation else { return }
                if let snapshot { self.updateResumedSessions(snapshot.codex.sessions, pids: snapshot.codex.pids) }
                self.checkSessionProcesses()
                self.reapClosedCodexSessions()
                if let snapshot {
                    self.updateClaudeWindows(snapshot.claude)
                    self.updateClaudeDesktopWindows(snapshot.claudeDesktop)
                    self.updateOpenCodeWindows(snapshot.openCode)
                    self.updateMuseWindows(snapshot.muse)
                    self.updateAntigravityWindows(snapshot.antigravity)
                }
                self.updateFreebuffChats(freebuffChats)
                self.checkThinkingTranscripts()
                self.reapStaleClosingSpeech()
                if let id = self.hoveredOrbID, let target = self.sessionOverlays[id] {
                    self.updateOrbMetadata(id, target: target)
                }
            }
        }
        sessionMonitor = timer
        timer.resume()
    }

    private func updateResumedSessions(_ sessions: [String], pids: [String: Int32] = [:]) {
        let current = Set(sessions)
        let closed = resumedSessions.subtracting(current)
        resumedSessions = current
        for (id, pid) in pids { codexProcesses[id] = pid }
        for id in sessions where sessionOverlays[id] == nil || closingSessions.contains(id) {
            _ = ensureSession(id, source: "codex", pid: pids[id].map(Int.init))
        }
        for id in closed {
            codexProcesses[id] = nil
            endSession(id)
        }
    }

    /// The orb of an agent session, created or taken over as needed.
    private func sessionOrb(_ id: String, source: String?, pid: Int?, folder: String?) -> OverlayController {
        source == "opencode" ? openCodeOrb(id, folder: folder) : ensureSession(id, source: source, pid: pid)
    }

    /// OpenCode sessions take over the orb of the window that shows them; a
    /// window opened in the same folder is that window.
    private func openCodeOrb(_ id: String, folder: String?) -> OverlayController {
        defer {
            openCodeOrbs.insert(id)
            orbActivity[id] = Date()
            if let folder { orbFolders[id] = folder }
            if let target = sessionOverlays[id] {
                updateOrbMetadata(id, target: target)
            }
        }
        if sessionOverlays[id] != nil { return ensureSession(id, source: "opencode") }
        let candidates = openCodeOrbs.filter { key in
            guard key != id, canHandOverWindow(key) else { return false }
            guard let folder else { return true }
            let place = sessionProcesses[key].flatMap { openCodeWindows[$0] } ?? orbFolders[key]
            return OpenCodeWindows.window(in: place, shows: folder)
        }
        // A window's waiting orb first, then completely idle orbs, then one finishing speech.
        let previous = candidates.min { a, b in
            let aWaiting = a.hasPrefix("opencode:"), bWaiting = b.hasPrefix("opencode:")
            if aWaiting != bWaiting { return aWaiting }
            let aIdle = canHandOver(a), bIdle = canHandOver(b)
            if aIdle != bIdle { return aIdle }
            return (orbActivity[a] ?? .distantPast) < (orbActivity[b] ?? .distantPast)
        }
        if let previous, let target = handOver(previous, to: id) {
            target.agentSource = "opencode"
            closingSessions.remove(id)
            if settings.displayMode != .all { updateSessionPresentation() }
            return target
        }
        return ensureSession(id, source: "opencode")
    }

    /// Every open Claude Code window waits with its own orb, even before its
    /// first hook; the hooks report the same process and take the orb over.
    private func updateClaudeWindows(_ windows: [Int32: String?]) {
        let owners = Set(sessionProcesses.values)
        for (pid, resumed) in windows.sorted(by: { $0.key < $1.key }) where !owners.contains(pid) {
            _ = ensureSession(resumed ?? "claude:\(pid)", source: "claude-code", pid: Int(pid))
        }
    }

    /// Every Code session open in the Claude desktop app waits with its own
    /// orb; its hooks report the same process and the same session id. The
    /// app's probes carry no session and never reach this list.
    private func updateClaudeDesktopWindows(_ windows: [Int32: String]) {
        let owners = Set(sessionProcesses.values)
        for (pid, id) in windows.sorted(by: { $0.key < $1.key }) where !owners.contains(pid) {
            _ = ensureSession(id, source: "claude-desktop", pid: Int(pid))
        }
    }

    /// Open Muse Code and Antigravity windows wait with their own orb, like
    /// Claude Code; their hooks report the same process and take it over.
    private func updateMuseWindows(_ windows: [Int32: String?]) {
        let owners = Set(sessionProcesses.values)
        for (pid, resumed) in windows.sorted(by: { $0.key < $1.key }) where !owners.contains(pid) {
            _ = ensureSession(resumed ?? "muse:\(pid)", source: "muse", pid: Int(pid))
        }
    }

    private func updateAntigravityWindows(_ windows: [Int32: String?]) {
        let owners = Set(sessionProcesses.values)
        for (pid, resumed) in windows.sorted(by: { $0.key < $1.key }) where !owners.contains(pid) {
            _ = ensureSession(resumed ?? "agy:\(pid)", source: "antigravity", pid: Int(pid))
        }
    }

    /// One orb per Freebuff CLI window, named after its project. Freebuff writes
    /// no hooks, so its chat log drives the thinking orb and its transcript the
    /// spoken reply; closing the CLI closes the orb with it.
    private func updateFreebuffChats(_ chats: [FreebuffSessions.Chat]) {
        let disabled = AppPaths.appSupport.appendingPathComponent(FreebuffSessions.disabledFile).path
        guard !FileManager.default.fileExists(atPath: disabled) else {
            // Disconnected from Settings: take its orbs down and stop reading.
            for id in Array(sessionOverlays.keys) where sessionOverlays[id]?.agentSource == "freebuff" {
                sessionOverlays[id]?.model.isThinking = false
                endSession(id, immediately: true)
            }
            return
        }

        // A CLI can keep one pid across /new and /history: the newest chat owns
        // the orb, so a new conversation does not add a second one.
        var newest: [Int32: FreebuffSessions.Chat] = [:]
        for chat in chats.sorted(by: { $0.modified > $1.modified }) where newest[chat.pid] == nil {
            newest[chat.pid] = chat
        }

        let now = Date()
        for (pid, chat) in newest {
            guard FreebuffSessions.processIsAlive(pid) else { continue }
            let id = "freebuff:\(pid)"
            // Only a new or closing orb goes through ensureSession: calling it on
            // every scan re-resolved the title and kept the orb looking active.
            let target: OverlayController
            if let existing = sessionOverlays[id], !closingSessions.contains(id) {
                target = existing
            } else {
                target = ensureSession(id, source: "freebuff", pid: Int(pid))
                orbActivity[id] = now
            }
            if freebuffProjects[id] == nil {
                // The window's working directory names the orb, as for the
                // other agents; Freebuff's per-project folder is the fallback.
                let folder = OpenCodeWindows.workingDirectory(of: pid)
                    ?? chat.directory.deletingLastPathComponent().deletingLastPathComponent().path
                freebuffProjects[id] = folder
                orbFolders[id] = folder
                updateOrbMetadata(id, target: target)
            }
            if freebuffChats[id] != chat.id {
                freebuffChats[id] = chat.id
                orbActivity[id] = now
                updateOrbMetadata(id, target: target)
            }
            let firstSight = freebuffFirstSeen[chat.id] == nil
            if firstSight {
                if freebuffFirstSeen.count > 256 {
                    let active = Set(chats.map(\.id))
                    freebuffFirstSeen = freebuffFirstSeen.filter { active.contains($0.key) }
                }
                freebuffFirstSeen[chat.id] = now
            }

            if chat.working != target.model.isThinking {
                target.model.isThinking = chat.working
                orbActivity[id] = now
                if settings.displayMode == .single { updateSessionPresentation() }
            }

            guard !chat.working, let finish = chat.finish,
                  freebuffSpoken[chat.id] != finish.marker else { continue }
            if freebuffSpoken.count > 256 {
                let active = Set(chats.map(\.id))
                freebuffSpoken = freebuffSpoken.filter { active.contains($0.key) }
            }
            freebuffSpoken[chat.id] = finish.marker
            // An Escape or a closed session is not announced, and a turn that
            // ended before Prisma first saw the chat (at launch, or a chat
            // reopened from /history) was not just finished.
            let seen = freebuffFirstSeen[chat.id] ?? now
            let fresh = finish.date.map { $0 >= seen.addingTimeInterval(-10) } ?? !firstSight
            guard finish.completed, fresh else { continue }
            speakFreebuffReply(
                id: id, chatID: chat.id, pid: pid, folder: freebuffProjects[id],
                directory: chat.directory, turnStartedAt: chat.turnStartedAt, marker: finish.marker
            )
        }

        // A conversation folder deleted from under a live window leaves its orb
        // waiting for a reply that will never come.
        for (id, chat) in freebuffChats where !chats.contains(where: { $0.id == chat }) {
            guard sessionOverlays[id]?.model.isThinking == true,
                  Date().timeIntervalSince(orbActivity[id] ?? .distantPast) > 60 else { continue }
            sessionOverlays[id]?.model.isThinking = false
        }
    }

    /// Reads a finished Freebuff turn's reply and queues it for voice. The CLI
    /// saves the transcript around the moment it logs the finish, so a reply
    /// that is not there yet is retried for a few seconds.
    private func speakFreebuffReply(
        id: String, chatID: String, pid: Int32, folder: String?,
        directory: URL, turnStartedAt: Date?, marker: String, attempt: Int = 0
    ) {
        freebuffQueue.asyncAfter(deadline: .now() + (attempt == 0 ? 0 : 0.5)) { [weak self] in
            let reply = FreebuffSessions.reply(in: directory, turnStartedAt: turnStartedAt)
            DispatchQueue.main.async {
                guard let self, self.sessionOverlays[id] != nil,
                      self.freebuffSpoken[chatID] == marker else { return }
                switch reply {
                case .text(let text):
                    self.handleSpeak(SpeakRequest(
                        text: text,
                        cwd: folder,
                        session_id: id,
                        source: "freebuff",
                        pid: Int(pid)
                    ))
                case .pending where attempt < 16:
                    self.speakFreebuffReply(
                        id: id, chatID: chatID, pid: pid, folder: folder, directory: directory,
                        turnStartedAt: turnStartedAt, marker: marker, attempt: attempt + 1
                    )
                case .pending, .silent:
                    break
                }
            }
        }
    }

    /// Every open OpenCode window waits with its own orb; sessions whose
    /// window was not noticed yet join it instead of adding another orb.
    private func updateOpenCodeWindows(_ windows: [Int32: String]) {
        openCodeWindows = windows
        let owners = Set(sessionProcesses.values)
        for (pid, folder) in windows.sorted(by: { $0.key < $1.key }) where !owners.contains(pid) {
            if let orphan = openCodeOrbs.sorted().first(where: {
                sessionProcesses[$0] == nil && OpenCodeWindows.window(in: folder, shows: orbFolders[$0])
            }) {
                sessionProcesses[orphan] = pid
                continue
            }
            let key = "opencode:\(pid)"
            _ = ensureSession(key, source: "opencode", pid: Int(pid))
            openCodeOrbs.insert(key)
            orbFolders[key] = folder
            orbActivity[key] = Date()
        }
        // A reply that finished after its window closed leaves once it is idle.
        for id in openCodeOrbs where sessionProcesses[id] == nil && canHandOver(id)
            && Date().timeIntervalSince(orbActivity[id] ?? .distantPast) > 20 {
            endSession(id, immediately: true)
        }
        // A one-shot `opencode run` can exit before its end event reaches the
        // plugin, leaving an orphan stuck thinking. Without a window process
        // and after a long silence it leaves whatever its state is; a speech
        // still playing or queued delays the close (finishClosingSessionIfReady),
        // and a live client that returns later gets a fresh orb from its next
        // event.
        for id in openCodeOrbs where sessionProcesses[id] == nil
            && Date().timeIntervalSince(orbActivity[id] ?? .distantPast) > 15 * 60 {
            sessionOverlays[id]?.model.isThinking = false
            endSession(id, immediately: true)
        }
    }

    @discardableResult
    private func ensureSession(_ id: String, source: String? = nil, pid: Int? = nil) -> OverlayController {
        closingSessions.remove(id)
        pendingEnds.removeValue(forKey: id)?.cancel()
        var resolvedSource = source ?? (openCodeOrbs.contains(id) || id.hasPrefix("opencode:")
            ? "opencode"
            : (id.hasPrefix("freebuff:") ? "freebuff"
               : (id.hasPrefix("claude:") ? "claude-code"
                  : (id.hasPrefix("muse:") ? "muse"
                     : (id.hasPrefix("agy:") ? "antigravity" : "codex")))))
        // A Claude Code process of the desktop app is a session of the app,
        // whichever hook version reported it.
        if resolvedSource == "claude-code", let pid, pid > 1,
           ClaudeDesktopWindows.isDesktop(pid: Int32(clamping: pid)) {
            resolvedSource = "claude-desktop"
        }
        if resolvedSource == "codex", let pid, pid > 1 {
            codexProcesses[id] = Int32(clamping: pid)
        }
        let owner = ownerProcess(pid, source: resolvedSource)
        if let existing = sessionOverlays[id] {
            if let source, !source.isEmpty { existing.agentSource = resolvedSource }
            if let owner { sessionProcesses[id] = owner }
            if orbActivity[id] == nil { orbActivity[id] = Date() }
            updateOrbMetadata(id, target: existing)
            return existing
        }
        // The same agent window moved on to another conversation (/clear,
        // /resume, another OpenCode session): its orb follows it in place.
        if let owner,
           let previous = (sessionProcesses.first(where: { $0.value == owner && canHandOver($0.key) })?.key
               ?? sessionProcesses.first(where: { $0.value == owner && canHandOverWindow($0.key) })?.key),
           let target = handOver(previous, to: id) {
            target.agentSource = resolvedSource
            orbActivity[id] = Date()
            updateOrbMetadata(id, target: target)
            if settings.displayMode != .all { updateSessionPresentation() }
            return target
        }
        let target = OverlayController(settings: settings)
        target.agentSource = resolvedSource
        target.keepsVisible = true
        target.setRenderingSuspended(renderingSuspended)
        let phaseSeed = id.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        target.model.idlePhase = Double(phaseSeed % 628) / 100
        target.model.hasIdleState = true
        target.model.onActiveChange = { [weak self] in
            self?.updateSessionPresentation()
        }
        target.onSelect = { [weak self, weak target] in
            guard let self, let target else { return }
            // In single mode the orb represents every session: clicking it
            // expands the row instead of focusing one terminal.
            if self.settings.displayMode == .single {
                self.settings.displayMode = .all
                return
            }
            if let key = self.sessionOverlays.first(where: { $0.value === target })?.key {
                self.focusSession(key)
            }
        }
        target.onDragStateChange = { [weak self, weak target] dragging in
            guard let self, let target else { return }
            if dragging {
                self.draggingOrbID = self.sessionOverlays.first(where: { $0.value === target })?.key
                self.hoverTimer?.cancel()
                self.hoverTimer = nil
            } else {
                self.draggingOrbID = nil
                self.refreshHoverRegion()
                self.requestHoverUpdate()
            }
        }
        sessionOverlays[id] = target
        sessionOrder.append(id)
        if let owner { sessionProcesses[id] = owner }
        orbActivity[id] = Date()
        updateOrbMetadata(id, target: target)
        if settings.displayMode == .all {
            target.allowsVisibility = true
            target.show()
            arrangeSessions()
        } else {
            updateSessionPresentation(forceShow: true)
        }
        return target
    }

    /// Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity and
    /// Freebuff report their window's process; Codex keeps its own session
    /// lifecycle.
    private func ownerProcess(_ pid: Int?, source: String?) -> Int32? {
        guard let pid, pid > 1,
              source == "claude-code" || source == "claude-desktop" || source == "opencode"
                || source == "muse" || source == "antigravity"
                || source == "freebuff" else { return nil }
        return Int32(clamping: pid)
    }

    /// True when an orb has neither an active turn nor pending/playing speech.
    private func canHandOver(_ id: String) -> Bool {
        if pendingEnds[id] != nil { return true }
        guard let target = sessionOverlays[id], !closingSessions.contains(id) else { return false }
        return !target.model.isThinking && activeSpeechSession != id
            && !speechQueue.contains(where: { $0.request.session_id == id })
    }

    /// True when the same window moves to a new conversation: active or queued
    /// speech from the finished turn migrates with `handOver` instead of leaking
    /// a second orb attached to the same window process.
    private func canHandOverWindow(_ id: String) -> Bool {
        if pendingEnds[id] != nil { return true }
        guard let target = sessionOverlays[id], !closingSessions.contains(id) else { return false }
        return !target.model.isThinking
    }

    private func handOver(_ previous: String, to id: String) -> OverlayController? {
        guard let target = sessionOverlays.removeValue(forKey: previous) else { return nil }
        discardOrbMetadata(previous)
        if hoveredOrbID == previous { hoveredOrbID = id }
        pendingEnds.removeValue(forKey: previous)?.cancel()
        closingSessions.remove(previous)
        sessionOverlays[id] = target
        if let index = sessionOrder.firstIndex(of: previous) { sessionOrder[index] = id }
        sessionProcesses[id] = sessionProcesses.removeValue(forKey: previous)
        thinkingTranscripts[previous] = nil
        if openCodeOrbs.remove(previous) != nil { openCodeOrbs.insert(id) }
        orbFolders[id] = orbFolders.removeValue(forKey: previous)
        orbActivity[id] = orbActivity.removeValue(forKey: previous)
        if activeSpeechSession == previous { activeSpeechSession = id }
        for index in speechQueue.indices where speechQueue[index].request.session_id == previous {
            speechQueue[index].request.session_id = id
        }
        return target
    }

    private static func processIsAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    /// Orbs of Claude Code and OpenCode windows leave when the window closes,
    /// even if the agent could not send its session-end hook. Duplicate idle
    /// orbs bound to the same window process also collapse into the newest one.
    private func checkSessionProcesses() {
        var latestByOwner: [Int32: String] = [:]
        for id in sessionOrder {
            if let owner = sessionProcesses[id] {
                latestByOwner[owner] = id
            }
        }
        for (id, owner) in sessionProcesses {
            if !Self.processIsAlive(owner) {
                sessionOverlays[id]?.model.isThinking = false
                stopWatchingTranscript(of: id)
                endSession(id, immediately: true)
            } else if latestByOwner[owner] != id && canHandOver(id) {
                endSession(id, immediately: true)
            }
        }
    }

    /// When a Codex terminal closes abruptly without sending `SessionEnd`, Codex
    /// releases its writer lock under `~/.codex/thread-writer-locks/<id>.lock`.
    private func reapClosedCodexSessions() {
        let now = Date()
        for id in Array(sessionOverlays.keys) {
            guard let target = sessionOverlays[id],
                  target.agentSource == "codex",
                  !resumedSessions.contains(id),
                  canHandOver(id),
                  now.timeIntervalSince(orbActivity[id] ?? .distantPast) > 30 else { continue }
            if CodexSessionsMonitor.isSessionLocked(id) == false {
                codexProcesses[id] = nil
                endSession(id, immediately: true)
            }
        }
    }

    /// Ensures closed sessions never stay frozen on screen waiting on stale
    /// queued speech, and trims runaway backlogs when many turns piled up.
    private func reapStaleClosingSpeech() {
        guard !speechQueue.isEmpty else { return }
        let now = Date()
        var touchedClosing = false
        speechQueue.removeAll { item in
            let age = now.timeIntervalSince(item.enqueuedAt)
            if let id = item.request.session_id, closingSessions.contains(id), age > 45 {
                touchedClosing = true
                return true
            }
            return false
        }
        if speechQueue.count > 12 {
            speechQueue.removeAll { now.timeIntervalSince($0.enqueuedAt) > 90 }
        }
        if touchedClosing {
            for id in Array(closingSessions) {
                finishClosingSessionIfReady(id)
            }
        }
    }

    private func watchTranscript(_ path: String?, of id: String) {
        guard let path, !path.isEmpty else { return }
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.uint64Value ?? 0
        transcriptGeneration &+= 1
        thinkingTranscripts[id] = TranscriptWatch(path: path, offset: size, generation: transcriptGeneration)
    }

    private func stopWatchingTranscript(of id: String?) {
        guard let id else { return }
        thinkingTranscripts[id] = nil
    }

    /// Claude Code has no hook for Escape, but it writes the interruption to
    /// its transcript; the orb then returns to waiting.
    private func checkThinkingTranscripts() {
        guard !transcriptReadInFlight, !thinkingTranscripts.isEmpty else { return }
        for id in Array(thinkingTranscripts.keys) where sessionOverlays[id]?.model.isThinking != true {
            thinkingTranscripts[id] = nil
        }
        let watches = thinkingTranscripts
        guard !watches.isEmpty else { return }
        transcriptReadInFlight = true
        transcriptQueue.async { [weak self] in
            let results = watches.compactMapValues(ThinkingTranscriptReader.read)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.transcriptReadInFlight = false
                for (id, result) in results {
                    guard self.thinkingTranscripts[id] == watches[id],
                          let target = self.sessionOverlays[id], target.model.isThinking else { continue }
                    self.thinkingTranscripts[id]?.offset = result.offset
                    if result.interrupted {
                        target.model.isThinking = false
                        self.thinkingTranscripts[id] = nil
                    }
                }
            }
        }
    }

    /// Places every session orb in the row; visible orbs slide to their new
    /// place, after `delay` when they close the gap left by a leaving orb.
    /// In single mode only the representative orb is placed, centred.
    private func arrangeSessions(delay: TimeInterval = 0) {
        // The row moves as a whole on the chosen display (or active/pointer display).
        let screen = settings.resolvedScreen() ?? NSScreen.main ?? NSScreen.screens.first
        let widths = sessionOrder.map { id -> CGFloat in
            guard let orb = sessionOverlays[id] else { return OverlayController.inactiveSpacing }
            return orb.model.isActive ? OverlayController.activeSpacing : OverlayController.inactiveSpacing
        }
        let representative = settings.displayMode == .single ? representativeSessionID() : nil
        for (index, id) in sessionOrder.enumerated() {
            guard let target = sessionOverlays[id] else { continue }
            if let representative, id == representative {
                target.rowIndex = 0
                target.rowCount = 1
                target.rowSlotWidths = [target.model.isActive
                    ? OverlayController.activeSpacing
                    : OverlayController.inactiveSpacing]
            } else {
                target.rowIndex = index
                target.rowCount = sessionOrder.count
                target.rowSlotWidths = widths
            }
            target.rowScreen = screen
            // A hidden orb retracts where it is instead of sliding to a slot
            // it is about to leave.
            guard target.allowsVisibility else { continue }
            target.reposition(animated: true, delay: delay)
        }
        refreshHoverRegion()
        requestHoverUpdate()
        trackHoverDuringMotion(for: delay + 1.3)
    }

    /// The session shown by the single orb: the one speaking, otherwise the
    /// most recently active thinking session, otherwise the most recent one.
    private func representativeSessionID() -> String? {
        let ids = sessionOrder.filter { sessionOverlays[$0] != nil }
        let thinking = Set(ids.filter { sessionOverlays[$0]?.model.isThinking == true })
        let speaking = activeSpeechSession.flatMap { sessionOverlays[$0] != nil ? $0 : nil }
        return SessionOrbRepresentative.pick(
            order: ids,
            activity: orbActivity,
            thinking: thinking,
            speaking: speaking
        )
    }

    /// Applies the current display mode after a mode change or at launch.
    private func applyDisplayMode() {
        updateSessionPresentation(forceShow: true)
        updateDisplayModeMenuItem()
    }

    /// Shows only the orbs the current display mode allows. `forceShow` also
    /// brings back orbs that were hidden when the mode changed.
    private func updateSessionPresentation(forceShow: Bool = false) {
        let mode = settings.displayMode
        let representative = mode == .single ? representativeSessionID() : nil
        for (id, target) in sessionOverlays {
            target.isRepresentative = (mode == .single && id == representative)
            let allowed: Bool
            switch mode {
            case .all: allowed = true
            case .hidden: allowed = false
            case .single: allowed = (id == representative)
            }
            if target.allowsVisibility != allowed {
                target.allowsVisibility = allowed
                if allowed {
                    target.show()
                } else {
                    target.hide(after: 0, force: true)
                }
            } else if allowed && forceShow {
                target.show()
            }
        }
        let mainAllowed = mode == .all || (mode == .single && representative == nil)
        let mainWasAllowed = overlay.allowsVisibility
        overlay.isRepresentative = mode == .single
        overlay.allowsVisibility = mainAllowed
        if !mainAllowed && mainWasAllowed {
            overlay.hide(after: 0, force: true)
        }
        if mode == .single && representative == nil {
            overlay.reposition(animated: true)
        }
        arrangeSessions()
    }

    /// Applies a dragged position to every single-orb candidate and moves the
    /// visible one immediately.
    private func applySingleOrbCenter(_ center: NSPoint?) {
        for target in sessionOverlays.values { target.customCenter = center }
        overlay.customCenter = center
        guard settings.displayMode == .single else { return }
        updateSessionPresentation()
    }

    private func updateDisplayModeMenuItem() {
        displayModeMenuItem?.title = "Modo de visualización: \(settings.displayMode.title)"
    }

    private func observeRenderingAvailability() {
        let center = NSWorkspace.shared.notificationCenter
        let events: [(Notification.Name, (AppDelegate) -> Void)] = [
            (NSWorkspace.screensDidSleepNotification, { $0.displayAsleep = true }),
            (NSWorkspace.screensDidWakeNotification, { $0.displayAsleep = false }),
            (NSWorkspace.sessionDidResignActiveNotification, { $0.sessionInactive = true }),
            (NSWorkspace.sessionDidBecomeActiveNotification, { $0.sessionInactive = false }),
            (NSWorkspace.willSleepNotification, { $0.systemAsleep = true }),
            (NSWorkspace.didWakeNotification, { $0.systemAsleep = false })
        ]
        for (name, change) in events {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    change(self)
                    self.applyRenderingAvailability()
                }
            })
        }
        // loginwindow's lock notifications are undocumented; keep their state
        // independent of the public workspace sleep/session notifications.
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            lockObservers.append(DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.screenLockChanged(locked) }
            })
        }
    }

    private func screenLockChanged(_ locked: Bool) {
        screenLocked = locked
        applyRenderingAvailability()
    }

    private func applyRenderingAvailability() {
        guard overlay != nil else { return }
        let suspended = renderingSuspended
        overlay.setRenderingSuspended(suspended)
        for target in sessionOverlays.values { target.setRenderingSuspended(suspended) }
        if suspended {
            hoverTimer?.cancel()
            hoverTimer = nil
            if let id = hoveredOrbID, let target = sessionOverlays[id] {
                target.model.isHovered = false
                target.setInteractive(false)
            }
            hoveredOrbID = nil
            sessionMonitor?.cancel()
            sessionMonitor = nil
            sessionMonitorGeneration &+= 1
        } else {
            startSessionMonitor()
            refreshHoverRegion()
            requestHoverUpdate()
        }
    }

    private func startHoverMonitor() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .leftMouseDown]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            DispatchQueue.main.async {
                guard let self else { return }
                self.requestHoverUpdate()
                if event.type == .leftMouseDown { self.handleScreenClick() }
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.requestHoverUpdate()
            return event
        }
    }

    /// Coalesce pointer bursts; no recurring work remains for a still row.
    private func requestHoverUpdate() {
        guard !hoverUpdateScheduled, !renderingSuspended else { return }
        hoverUpdateScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 90) { [weak self] in
            guard let self else { return }
            self.hoverUpdateScheduled = false
            self.updateHoveredOrb()
        }
    }

    private func refreshHoverRegion() {
        hoverRegion = sessionOverlays.values.compactMap(\.hoverTrackingBounds)
            .reduce(nil as NSRect?) { bounds, next in bounds.map { $0.union(next) } ?? next }
    }

    private func trackHoverDuringMotion(for duration: TimeInterval) {
        hoverTrackingUntil = max(hoverTrackingUntil, ProcessInfo.processInfo.systemUptime + duration)
        guard !renderingSuspended, hoverRegion?.contains(NSEvent.mouseLocation) == true, hoverTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.08, repeating: 0.08, leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.refreshHoverRegion()
            self.updateHoveredOrb()
            if ProcessInfo.processInfo.systemUptime >= self.hoverTrackingUntil
                || self.hoverRegion?.contains(NSEvent.mouseLocation) != true {
                self.hoverTimer?.cancel()
                self.hoverTimer = nil
            }
        }
        hoverTimer = timer
        timer.resume()
    }

    /// Only the previous and new hovered orbs need a state or hit-test update.
    private func updateHoveredOrb() {
        // A drag owns the pointer until mouse-up; moving the panel must not
        // turn its own hit-testing off halfway through.
        guard draggingOrbID == nil else { return }
        let mouse = NSEvent.mouseLocation
        var closestID: String?
        var closestDistance = CGFloat.greatestFiniteMagnitude
        if hoverRegion?.contains(mouse) == true {
            for (id, target) in sessionOverlays {
                guard let distance = target.hoverDistance(to: mouse), distance < closestDistance else { continue }
                closestDistance = distance
                closestID = id
            }
            if ProcessInfo.processInfo.systemUptime < hoverTrackingUntil {
                trackHoverDuringMotion(for: 0)
            }
        }
        guard hoveredOrbID != closestID else { return }
        let previous = hoveredOrbID
        hoveredOrbID = closestID
        if let previous, let target = sessionOverlays[previous] {
            target.model.isHovered = false
            target.setInteractive(false)
        }
        if let closestID, let target = sessionOverlays[closestID] {
            updateOrbMetadata(closestID, target: target)
            target.model.isHovered = true
            target.setInteractive(true)
        }
    }

    private func updateOrbMetadata(_ id: String, target: OverlayController) {
        let source = target.agentSource ?? "codex"
        let agentName: String
        switch source {
        case "codex": agentName = "Codex"
        case "claude-code": agentName = "Claude Code"
        case "claude-desktop": agentName = "Claude Desktop"
        case "opencode": agentName = "OpenCode"
        case "muse": agentName = "Muse Code"
        case "antigravity": agentName = "Antigravity"
        case "freebuff": agentName = "Freebuff"
        default: agentName = "Prisma"
        }
        if target.model.agentTitle != agentName {
            target.model.agentTitle = agentName
        }

        let request = SessionMetadataResolver.Request(
            id: id, source: source, pid: sessionProcesses[id] ?? codexProcesses[id],
            folder: sessionProcesses[id].flatMap { openCodeWindows[$0] } ?? orbFolders[id]
        )
        pendingMetadata[id] = request
        nextMetadataGeneration &+= 1
        metadataGeneration[id] = nextMetadataGeneration
        guard !metadataScheduled else { return }
        metadataScheduled = true
        DispatchQueue.main.async { [weak self] in self?.flushOrbMetadata() }
    }

    private func flushOrbMetadata() {
        metadataScheduled = false
        let requests = pendingMetadata
        pendingMetadata.removeAll(keepingCapacity: true)
        let generations = metadataGeneration
        let resolver = metadataResolver
        metadataQueue.async { [weak self] in
            let titles = requests.mapValues { resolver.resolve($0) }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for (id, title) in titles {
                    guard self.metadataGeneration[id] == generations[id],
                          let target = self.sessionOverlays[id],
                          target.model.sessionTitle != title else { continue }
                    target.model.sessionTitle = title
                }
            }
        }
    }

    private func discardOrbMetadata(_ id: String) {
        pendingMetadata[id] = nil
        metadataGeneration[id] = nil
        let resolver = metadataResolver
        metadataQueue.async { resolver.remove(id) }
    }

    private func handleScreenClick() {
        // In single mode the representative orb expands the row on click;
        // focusing its terminal here would steal the click and fight dragging.
        guard settings.displayMode != .single else { return }
        let mouse = NSEvent.mouseLocation
        var closestID: String?
        var closestDistance = CGFloat.greatestFiniteMagnitude
        for (id, target) in sessionOverlays {
            guard let distance = target.hoverDistance(to: mouse), distance < closestDistance else { continue }
            closestDistance = distance
            closestID = id
        }
        if let closestID {
            focusSession(closestID)
        }
    }

    /// Brings the terminal window and tab of session `id` to the front when its
    /// orb is clicked.
    private func focusSession(_ id: String) {
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastClickTime > 0.15 else { return }
        lastClickTime = now

        if sessionOverlays[id]?.agentSource == "claude-desktop" {
            focusClaudeDesktop(id)
            return
        }

        guard let pid = sessionProcesses[id] ?? codexProcesses[id] else {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal").first?
                .activate(options: [.activateAllWindows])
            return
        }
        let tty = Self.ttyPath(of: pid)
        let app = Self.terminalApp(for: pid)
        app?.activate(options: [.activateAllWindows])

        guard let tty else { return }
        let bundle = app?.bundleIdentifier ?? "com.apple.Terminal"
        DispatchQueue.global(qos: .userInitiated).async {
            let script: String
            if bundle == "com.googlecode.iterm2" {
                script = """
                on run argv
                    set targetTTY to item 1 of argv
                    tell application "iTerm2"
                        repeat with w in windows
                            repeat with t in tabs of w
                                repeat with s in sessions of t
                                    if tty of s is targetTTY then
                                        select t
                                        select s
                                        set index of w to 1
                                        activate
                                        return
                                    end if
                                end repeat
                            end repeat
                        end repeat
                        activate
                    end tell
                end run
                """
            } else if bundle == "com.apple.Terminal" {
                script = """
                on run argv
                    set targetTTY to item 1 of argv
                    tell application "Terminal"
                        repeat with w in windows
                            repeat with t in tabs of w
                                if tty of t is targetTTY then
                                    set selected tab of w to t
                                    if miniaturized of w is true then set miniaturized of w to false
                                    set index of w to 1
                                    activate
                                    return
                                end if
                            end repeat
                        end repeat
                        activate
                    end tell
                end run
                """
            } else {
                return
            }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            task.arguments = ["-e", script, tty]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            try? task.run()
        }
    }

    /// Brings the Claude desktop app forward and reopens the session the orb
    /// belongs to. The app names its sessions `local_…` and its deep link
    /// continues one by that id; without a record, the app is only activated.
    private func focusClaudeDesktop(_ id: String) {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.anthropic.claudefordesktop").first?
            .activate(options: [.activateAllWindows])
        DispatchQueue.global(qos: .userInitiated).async {
            let root = ClaudeDesktopSessions.root(home: FileManager.default.homeDirectoryForCurrentUser)
            guard let local = ClaudeDesktopSessions.session(forCLI: id, root: root)?.id else { return }
            var components = URLComponents()
            components.scheme = "claude"
            components.host = "code"
            components.path = "/continue"
            components.queryItems = [URLQueryItem(name: "session", value: local)]
            if let url = components.url { NSWorkspace.shared.open(url) }
        }
    }

    private static func ttyPath(of pid: Int32) -> String? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
              info.e_tdev != 0, info.e_tdev != UInt32.max,
              let name = devname(Int32(bitPattern: info.e_tdev), mode_t(S_IFCHR)) else { return nil }
        return "/dev/" + String(cString: name)
    }

    private static func terminalApp(for pid: Int32) -> NSRunningApplication? {
        var current = pid
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        for _ in 0..<12 where current > 1 {
            if let app = NSRunningApplication(processIdentifier: current),
               app.activationPolicy == .regular {
                return app
            }
            var info = proc_bsdinfo()
            guard proc_pidinfo(current, PROC_PIDTBSDINFO, 0, &info, size) == size else { break }
            let parent = Int32(bitPattern: info.pbi_ppid)
            if parent == current { break }
            current = parent
        }
        return NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal").first
    }

    private func endSession(_ id: String, immediately: Bool = false) {
        guard sessionOverlays[id] != nil else { return }
        if !immediately, let owner = sessionProcesses[id], Self.processIsAlive(owner) {
            // The window may go on in a new conversation and claim this orb.
            guard pendingEnds[id] == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingEnds[id] = nil
                self.closeSession(id)
            }
            pendingEnds[id] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
            return
        }
        pendingEnds.removeValue(forKey: id)?.cancel()
        closeSession(id)
    }

    private func closeSession(_ id: String) {
        guard sessionOverlays[id] != nil else { return }
        closingSessions.insert(id)
        finishClosingSessionIfReady(id)
    }

    private func finishClosingSessionIfReady(_ id: String) {
        guard closingSessions.contains(id), activeSpeechSession != id,
              !speechQueue.contains(where: { $0.request.session_id == id }) else { return }
        closingSessions.remove(id)
        guard let target = sessionOverlays.removeValue(forKey: id) else { return }
        discardOrbMetadata(id)
        if hoveredOrbID == id { hoveredOrbID = nil; target.model.isHovered = false; target.setInteractive(false) }
        if draggingOrbID == id { draggingOrbID = nil }
        sessionOrder.removeAll { $0 == id }
        sessionProcesses[id] = nil
        codexProcesses[id] = nil
        thinkingTranscripts[id] = nil
        openCodeOrbs.remove(id)
        orbFolders[id] = nil
        freebuffProjects[id] = nil
        freebuffChats[id] = nil
        orbActivity[id] = nil
        target.keepsVisible = false
        target.hide(after: 0, force: true)
        // Keep the controller alive until its liquid exit animation completes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { _ = target }
        // The neighbours start closing the gap once the bubble has begun to shrink.
        if settings.displayMode == .single {
            updateSessionPresentation()
        } else {
            arrangeSessions(delay: 0.18)
        }
        playNextSpeech()
    }

    private func playNextSpeech() {
        // Replies wait while the user talks, or the microphone would hear them.
        guard !isSpeaking, !talk.isBusy, !speechQueue.isEmpty else { return }
        let queued = speechQueue.removeFirst()
        let request = queued.request
        let target = request.session_id.flatMap { sessionOverlays[$0] } ?? overlay!
        if target === overlay {
            thinkingTimeout?.cancel()
            thinkingSession = nil
        }
        speech.selectOverlay(target)
        activeSpeechSession = request.session_id
        // In single mode the speaking session becomes the representative orb.
        updateSessionPresentation()
        isSpeaking = true
        AppActivity.running = true
        appState.isSpeaking = true
        let started = speech.speak(text: request.text, mode: settings.mode, cwd: request.cwd,
                                   sessionID: request.session_id, engineOverride: request.engine,
                                   voiceOverride: request.voice,
                                   allowDuplicate: queued.allowDuplicate)
        target.model.isThinking = false
        if started {
            lastSpokenRequest = request
            updateRepeatAvailability()
        } else {
            isSpeaking = false
            AppActivity.running = false
            appState.isSpeaking = false
            activeSpeechSession = nil
            if let id = request.session_id { finishClosingSessionIfReady(id) }
            playNextSpeech()
        }
    }

    /// Stops current speech and replays the last request that started
    /// speaking, on its session orb while the session is still open.
    private func repeatLast() {
        guard !talk.isBusy, let original = lastSpokenRequest else { return }
        stopAll()
        var request = original
        if let id = request.session_id, sessionOverlays[id] == nil {
            request.session_id = nil
            request.source = nil
            request.pid = nil
        }
        speechQueue.append(QueuedSpeech(request: request, enqueuedAt: Date(), allowDuplicate: true))
        playNextSpeech()
    }

    // MARK: Hablarle a Prisma

    private func setupTalk() {
        talk = TalkController(settings: settings) { AgentPaths.live().claudeBinary() }
        talk.onBusyChange = { [weak self] busy in
            guard let self else { return }
            AppActivity.running = busy
            if busy {
                self.interruptSpeech()
                self.speech.duckForListening()
            } else {
                self.speech.endListening()
                self.playNextSpeech()
            }
        }
        talk.onListeningChange = { [weak self] listening in
            guard let self else { return }
            self.setTalkCancelHotKey(listening)
            self.talkMenuItem?.title = listening ? "Terminar de hablar" : "Hablarle a Prisma"
        }
        talk.onReadBack = { [weak self] message in
            guard let self else { return }
            // Ahead of waiting replies: it confirms what was just said.
            self.speechQueue.insert(QueuedSpeech(request: SpeakRequest(text: message), enqueuedAt: Date()), at: 0)
            self.playNextSpeech()
        }
    }

    /// Silences the message being spoken without touching the waiting ones or
    /// the agents that are still thinking.
    private func interruptSpeech() {
        guard isSpeaking else { return }
        let interrupted = activeSpeechSession
        isSpeaking = false
        appState.isSpeaking = false
        activeSpeechSession = nil
        speech.stop()
        updateSessionPresentation()
        if let interrupted { finishClosingSessionIfReady(interrupted) }
    }

    private func updateRepeatAvailability() {
        let available = lastSpokenRequest != nil
        if appState.canRepeat != available {
            appState.canRepeat = available
        }
        repeatMenuItem?.isEnabled = available
    }

    /// `pkill` / SIGTERM does not trigger `applicationWillTerminate`, so we
    /// handle it explicitly to make sure a ducked system volume is restored.
    private func installTerminationHandler() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            self.speech?.shutdown()
            NSApp.terminate(nil)
        }
        source.resume()
        terminateSignalSource = source
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            let image = NSImage(
                systemSymbolName: "waveform.circle.fill",
                accessibilityDescription: "Prisma"
            )
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Prisma"
        }

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(NSMenuItem(title: "Probar voz", action: #selector(testVoiceAction), keyEquivalent: "t"))
        let repeatItem = NSMenuItem(title: "Repetir último mensaje", action: #selector(repeatLastAction), keyEquivalent: "r")
        repeatItem.isEnabled = false
        repeatMenuItem = repeatItem
        menu.addItem(repeatItem)
        let talkItem = NSMenuItem(title: "Hablarle a Prisma", action: #selector(talkAction), keyEquivalent: "d")
        talkItem.isEnabled = TalkController.isSupported
        talkMenuItem = talkItem
        menu.addItem(talkItem)
        let updates = NSMenuItem(title: "Buscar actualizaciones…", action: #selector(checkForUpdatesAction), keyEquivalent: "")
        updaterMenuItem = updates
        menu.addItem(updates)
        menu.addItem(NSMenuItem(title: "Detener", action: #selector(stopAction), keyEquivalent: "."))
        let displayMode = NSMenuItem(title: "Modo de visualización", action: #selector(cycleDisplayModeAction), keyEquivalent: "v")
        displayModeMenuItem = displayMode
        menu.addItem(displayMode)
        menu.addItem(NSMenuItem(title: "Cambiar posición de los orbes", action: #selector(cyclePositionAction), keyEquivalent: "p"))
        menu.addItem(NSMenuItem(title: "Cambiar de pantalla", action: #selector(cycleScreenAction), keyEquivalent: "m"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Ajustes…", action: #selector(settingsAction), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Salir de Prisma", action: #selector(quitAction), keyEquivalent: "q"))

        for item in menu.items {
            item.target = self
        }
        statusItem.menu = menu
    }

    private func installHotKeyHandler() {
        // Releases matter only for talking: holding its shortcut is push-to-talk.
        let eventTypes = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let callback: EventHandlerUPP = { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            let id = status == noErr ? hotKeyID.id : 1
            let released = GetEventKind(event) == UInt32(kEventHotKeyReleased)
            DispatchQueue.main.async {
                if released {
                    if id == 5 { AppDelegate.shared?.talk.shortcutReleased() }
                } else if id == 5 {
                    AppDelegate.shared?.talk.shortcutPressed()
                } else if id == 6 {
                    AppDelegate.shared?.talk.cancel()
                } else if id == 2 {
                    AppDelegate.shared?.settings.cycleScreen()
                } else if id == 3 {
                    AppDelegate.shared?.settings.cycleDisplayMode()
                } else if id == 4 {
                    AppDelegate.shared?.repeatLast()
                } else {
                    AppDelegate.shared?.settings.cyclePosition()
                }
            }
            return noErr
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            eventTypes.count,
            eventTypes,
            nil,
            &hotKeyHandler
        )
    }

    private func registerPositionHotKey(_ shortcut: PositionShortcut) {
        if let existing = hotKeyRef {
            UnregisterEventHotKey(existing)
            hotKeyRef = nil
        }
        guard let (keyCode, modifiers) = shortcut.carbonKey else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052534D), id: 1) // 'PRSM'
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func registerScreenHotKey(_ shortcut: ScreenShortcut) {
        if let existing = screenHotKeyRef {
            UnregisterEventHotKey(existing)
            screenHotKeyRef = nil
        }
        guard let (keyCode, modifiers) = shortcut.carbonKey else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052534D), id: 2) // 'PRSM'
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &screenHotKeyRef
        )
    }

    private func registerDisplayModeHotKey(_ shortcut: DisplayModeShortcut) {
        if let existing = displayModeHotKeyRef {
            UnregisterEventHotKey(existing)
            displayModeHotKeyRef = nil
        }
        guard let (keyCode, modifiers) = shortcut.carbonKey else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052534D), id: 3) // 'PRSM'
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &displayModeHotKeyRef
        )
    }

    private func registerRepeatHotKey(_ shortcut: RepeatShortcut) {
        if let existing = repeatHotKeyRef {
            UnregisterEventHotKey(existing)
            repeatHotKeyRef = nil
        }
        guard let (keyCode, modifiers) = shortcut.carbonKey else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052534D), id: 4) // 'PRSM'
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &repeatHotKeyRef
        )
    }

    private func registerTalkHotKey(_ shortcut: TalkShortcut) {
        if let existing = talkHotKeyRef {
            UnregisterEventHotKey(existing)
            talkHotKeyRef = nil
        }
        guard TalkController.isSupported, let (keyCode, modifiers) = shortcut.carbonKey else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052534D), id: 5) // 'PRSM'
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &talkHotKeyRef
        )
    }

    /// Esc belongs to Prisma only while it is listening.
    private func setTalkCancelHotKey(_ enabled: Bool) {
        if let existing = talkCancelHotKeyRef {
            UnregisterEventHotKey(existing)
            talkCancelHotKeyRef = nil
        }
        guard enabled else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052534D), id: 6) // 'PRSM'
        RegisterEventHotKey(
            UInt32(kVK_Escape),
            0,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &talkCancelHotKeyRef
        )
    }

    @objc private func talkAction() {
        talk.toggle()
    }

    @objc private func cycleDisplayModeAction() {
        settings.cycleDisplayMode()
    }

    @objc private func cyclePositionAction() {
        settings.cyclePosition()
    }

    @objc private func cycleScreenAction() {
        settings.cycleScreen()
    }

    @objc private func testVoiceAction() {
        appState.testVoice()
    }

    @objc private func repeatLastAction() {
        repeatLast()
    }

    @objc private func checkForUpdatesAction() {
        Task { [weak self] in await self?.updater.check(manually: true) }
    }

    @objc private func installUpdateAction() {
        guard case .available(let manifest) = updater.state else { return }
        updater.install(manifest)
    }

    /// The menu reflects the updater without opening Ajustes.
    private func updateUpdaterMenuItem(_ state: Updater.State) {
        guard let item = updaterMenuItem else { return }
        switch state {
        case .available(let manifest):
            item.title = "Actualizar a la versión \(manifest.version)…"
            item.action = #selector(installUpdateAction)
            item.isEnabled = true
        case .downloading, .installing:
            item.title = "Actualizando Prisma…"
            item.action = nil
            item.isEnabled = false
        case .failed where updater.recovery != .none:
            item.title = "Resolver actualización…"
            item.action = #selector(settingsAction)
            item.isEnabled = true
        default:
            item.title = "Buscar actualizaciones…"
            item.action = #selector(checkForUpdatesAction)
            item.isEnabled = true
        }
    }

    private func stopAll() {
        speechQueue.removeAll()
        isSpeaking = false
        AppActivity.running = talk.isBusy
        appState.isSpeaking = false
        activeSpeechSession = nil
        thinkingTimeout?.cancel()
        thinkingSession = nil
        overlay.model.isThinking = false
        for target in sessionOverlays.values { target.model.isThinking = false }
        thinkingTranscripts.removeAll()
        speech.stop()
        for id in Array(closingSessions) { finishClosingSessionIfReady(id) }
        updateSessionPresentation()
    }

    @objc private func stopAction() {
        talk.cancel()
        stopAll()
    }

    @objc private func settingsAction() {
        showSettings()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    private func refreshVoiceReady() {
        let python = settings.piperPythonPath.isEmpty
            ? (config.piperPython ?? "")
            : settings.piperPythonPath
        let model = settings.piperModelPath.isEmpty
            ? (config.piperModel ?? "")
            : settings.piperModelPath
        appState.piperReady = !python.isEmpty && !model.isEmpty
            && FileManager.default.isExecutableFile(atPath: python)
            && FileManager.default.fileExists(atPath: model)
    }

    private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 580, height: 880),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Prisma"
            window.isReleasedWhenClosed = false
            window.center()
            window.contentView = NSHostingView(
                rootView: SettingsView(
                    settings: settings,
                    appState: appState,
                    updater: updater,
                    voiceSetup: voiceSetup,
                    talk: talk
                )
            )
            settingsWindow = window
        }

        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Keeps the repeat command available in Application Support even when
    /// no agent has been connected yet.
    private func installRepeatScript() {
        let fm = FileManager.default
        let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("plugin-dist/plugin/scripts/repeat.sh")
        let repo = AppPaths.defaultProjectRoot.appendingPathComponent("plugin/scripts/repeat.sh")
        let source: URL
        if let bundled, fm.fileExists(atPath: bundled.path) {
            source = bundled
        } else if fm.fileExists(atPath: repo.path) {
            source = repo
        } else {
            return
        }
        let destination = AppPaths.appSupport.appendingPathComponent("repeat.sh")
        try? fm.removeItem(at: destination)
        try? fm.copyItem(at: source, to: destination)
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
    }

    private func cleanupOldTempFiles() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: AppPaths.temp,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return }

        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        for file in files {
            guard let values = try? file.resourceValues(forKeys: [.contentModificationDateKey]),
                  let date = values.contentModificationDate,
                  date < cutoff else { continue }
            try? fm.removeItem(at: file)
        }
    }
}
