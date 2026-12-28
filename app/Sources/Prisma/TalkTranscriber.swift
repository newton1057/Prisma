import AVFoundation
import Foundation
import Speech

/// Live, on-device transcription. Audio can be fed right away: buffers that
/// arrive while the recognizer is loading wait in order, so the first words
/// are not lost.
@available(macOS 26.0, *)
final class TalkTranscriber: @unchecked Sendable {
    enum Problem: LocalizedError {
        case languageUnavailable

        var errorDescription: String? {
            "El reconocimiento de voz de macOS no está disponible en ese idioma."
        }
    }

    private let locale: Locale
    private let lock = NSLock()
    private var waiting: [AVAudioPCMBuffer] = []
    private var format: AVAudioFormat?
    private var converter: AVAudioConverter?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var analyzer: SpeechAnalyzer?
    private var results: Task<String, Error>?

    /// Everything heard so far, including words that may still change.
    var onPartial: (@Sendable (String) -> Void)?
    /// The language model is being downloaded; only happens once per language.
    var onDownload: (@Sendable () -> Void)?

    init(locale: Locale) {
        self.locale = locale
    }

    func start() async throws {
        guard SpeechTranscriber.isAvailable,
              let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw Problem.languageUnavailable
        }
        let transcriber = SpeechTranscriber(
            locale: supported,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: []
        )
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            onDownload?()
            try await request.downloadAndInstall()
        }
        try Task.checkCancellation()

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let onPartial = self.onPartial
        results = Task {
            var final = ""
            for try await result in transcriber.results {
                let text = String(result.text.characters)
                if result.isFinal {
                    final += text
                    onPartial?(final)
                } else {
                    onPartial?(final + text)
                }
            }
            return final
        }
        self.analyzer = analyzer
        try await analyzer.start(inputSequence: stream)
        open(continuation, format: format)
    }

    private func open(_ continuation: AsyncStream<AnalyzerInput>.Continuation, format: AVAudioFormat?) {
        lock.lock()
        defer { lock.unlock() }
        input = continuation
        self.format = format
        for buffer in waiting { send(buffer) }
        waiting.removeAll()
    }

    /// Called from the audio thread. `buffer` must not be reused by the caller.
    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        if input == nil { waiting.append(buffer) } else { send(buffer) }
    }

    private func send(_ buffer: AVAudioPCMBuffer) {
        guard let input else { return }
        guard let format, buffer.format != format else {
            input.yield(AnalyzerInput(buffer: buffer))
            return
        }
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        guard let converter else { return }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
        var delivered = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            status.pointee = delivered ? .noDataNow : .haveData
            defer { delivered = true }
            return delivered ? nil : buffer
        }
        if error == nil, converted.frameLength > 0 { input.yield(AnalyzerInput(buffer: converted)) }
    }

    private func closeInput() {
        lock.lock()
        defer { lock.unlock() }
        input?.finish()
        input = nil
        waiting.removeAll()
    }

    /// Ends the audio and returns the complete transcript.
    func finish() async throws -> String {
        closeInput()
        try await analyzer?.finalizeAndFinishThroughEndOfInput()
        let text = try await results?.value ?? ""
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func cancel() async {
        closeInput()
        results?.cancel()
        await analyzer?.cancelAndFinishNow()
    }
}

/// Microphone capture with a level for the orb.
final class TalkMicrophone {
    private let engine = AVAudioEngine()
    private var running = false

    enum Problem: LocalizedError {
        case noInput

        var errorDescription: String? { "No encontré ningún micrófono conectado." }
    }

    func start(
        onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
        onLevel: @escaping @Sendable (Double) -> Void
    ) throws {
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Problem.noInput }
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            onLevel(Self.level(of: buffer))
            if let copy = Self.copy(buffer) { onBuffer(copy) }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            node.removeTap(onBus: 0)
            throw error
        }
        running = true
    }

    func stop() {
        guard running else { return }
        running = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// The tap may recycle its buffer once the block returns.
    private static func copy(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return nil }
        copy.frameLength = buffer.frameLength
        let source = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, target) {
            guard let input = from.mData, let output = to.mData else { continue }
            memcpy(output, input, Int(min(from.mDataByteSize, to.mDataByteSize)))
        }
        return copy
    }

    /// Loudness from 0 to 1: a quiet room stays near 0, normal speech near 0.7.
    static func level(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0 ..< Int(buffer.frameLength) { sum += samples[index * buffer.stride] * samples[index * buffer.stride] }
        let decibels = 20 * log10(Double(max(1e-6, (sum / Float(buffer.frameLength)).squareRoot())))
        return min(1, max(0, (decibels + 50) / 38))
    }
}
