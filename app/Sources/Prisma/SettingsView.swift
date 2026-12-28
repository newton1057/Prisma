import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var appState: AppState
    @ObservedObject var updater: Updater
    @ObservedObject var voiceSetup: VoiceSetupController
    @ObservedObject var talk: TalkController
    @StateObject private var agents = AgentConnector()

    private static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private static var buildVersion: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    /// The bundle icon, with a sane fallback when running from `swift run`.
    private static var appIcon: NSImage {
        if let icon = Bundle.main.image(forResource: "Prisma") { return icon }
        return NSApp.applicationIconImage ?? NSImage()
    }

    private var voiceStatusTitle: String {
        switch voiceSetup.state {
        case .running(let stage):
            return stage.title
        case .failed:
            return "No se pudo preparar la voz"
        case .idle:
            return appState.piperReady ? "Voces neurales listas" : "Voces neurales sin instalar"
        }
    }

    private var voiceStatusColor: Color {
        if case .running = voiceSetup.state { return .orange }
        if case .failed = voiceSetup.state { return .red }
        return appState.piperReady ? .green : .orange
    }

    /// Explains the silent local fallback when a neural engine is selected but
    /// its environment is missing.
    private var voiceWarning: String? {
        guard settings.voice != .apple, !appState.piperReady else { return nil }
        switch settings.voice {
        case .edge:
            return "Edge Neural necesita el entorno de voz. Mientras falte, Prisma hablará con una voz local de respaldo."
        case .piper:
            return "Piper necesita el entorno de voz y el modelo local. Mientras falten, Prisma hablará con la voz del sistema."
        case .apple:
            return nil
        }
    }

    @ViewBuilder
    private var voiceSetupControls: some View {
        switch voiceSetup.state {
        case .running:
            Text("Puede tardar unos minutos según la conexión. Puedes seguir usando Prisma mientras termina.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Reintentar preparación") {
                    voiceSetup.prepare()
                }
            }
        case .idle:
            if appState.piperReady {
                Button("Revisar voces") {
                    voiceSetup.prepare()
                }
                .controlSize(.small)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Edge Neural y Piper usan un entorno propio y la voz local (unos 60 MB). Si hace falta, Prisma descarga un Python 3.13 portátil (unos 23 MB). Se instala en Application Support sin tocar el sistema.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Preparar voces") {
                        voiceSetup.prepare()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(nsImage: Self.appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 52, height: 52)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Prisma")
                            .font(.title2.weight(.semibold))
                        Text("Orbes que hablan por tus agentes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("v\(Self.shortVersion) (\(Self.buildVersion))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            if updater.state != .idle {
                Section {
                    UpdateBanner(updater: updater, busy: appState.isSpeaking)
                }
            }

            Section {
                ForEach(agents.connections) { connection in
                    AgentConnectionRow(
                        connection: connection,
                        isWorking: agents.working == connection.kind,
                        onConnect: { agents.connect(connection.kind) },
                        onDisconnect: { agents.disconnect(connection.kind) }
                    )
                }

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .foregroundStyle(.secondary)
                    Text("Solo sesiones locales en este Mac: las sesiones en la nube o en otro equipo no ejecutan estos hooks.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "macwindow")
                        .foregroundStyle(.secondary)
                    Text("Claude Desktop usa el plugin de Claude Code: con Claude Code conectado, las sesiones de su pestaña Code tienen orbe y voz. Ni Cowork ni el chat normal ejecutan hooks.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !agents.jqAvailable {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Falta jq, que los hooks usan para leer los eventos. Instálalo con: brew install jq")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(agents.lastWarnings, id: \.self) { warning in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.orange)
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                Text("Agentes")
            } footer: {
                Text("Conecta Prisma con cada agente desde la app. Instala los hooks, el plugin y las instrucciones de voz en tu carpeta de usuario, sin depender del repositorio. Freebuff no usa hooks: Prisma lee su historial local e instala solo las instrucciones de voz. Reinicia las sesiones abiertas para que tomen los cambios.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Voz") {
                Picker("Motor", selection: $settings.voice) {
                    ForEach(VoiceEngine.allCases) { engine in
                        Text(engine.title).tag(engine)
                    }
                }

                if settings.voice == .edge {
                    Picker("Voz Neural", selection: $settings.edgeVoice) {
                        ForEach(EdgeVoiceOption.allCases) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                }

                Picker("Lectura", selection: $settings.mode) {
                    ForEach(ReadMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Velocidad")
                        Spacer()
                        Text(String(format: "%.2fx", settings.speed))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $settings.speed, in: 0.8...1.2, step: 0.05)
                }

                Picker("Atajo para repetir", selection: $settings.repeatShortcut) {
                    ForEach(RepeatShortcut.allCases) { shortcut in
                        Text(shortcut.title).tag(shortcut)
                    }
                }

                HStack(spacing: 10) {
                    Button("Probar voz") {
                        appState.testVoice()
                    }
                    Button("Repetir último mensaje") {
                        appState.repeatLast()
                    }
                    .disabled(!appState.canRepeat)
                    .help("Repite el último mensaje que habló Prisma")
                    Button("Detener") {
                        appState.stopSpeaking()
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        if voiceSetup.state.isRunning {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Circle()
                                .fill(voiceStatusColor)
                                .frame(width: 7, height: 7)
                        }
                        Text(voiceStatusTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let warning = voiceWarning {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                voiceSetupControls
            }

            TalkSettingsSection(settings: settings, talk: talk)

            Section("Audio de fondo") {
                Toggle("Bajar música y videos mientras Prisma habla", isOn: $settings.duckAudio)

                if settings.duckAudio {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Volumen mientras hablo")
                            Spacer()
                            Text("\(Int(settings.duckLevel * 100))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.duckLevel, in: 0.15...0.7, step: 0.05)
                    }

                    Text("Prisma baja el volumen del Mac y sube el nivel de su propia voz para quedar en primer plano. Al terminar, el volumen vuelve solo a su nivel anterior.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Visualización") {
                Picker("Modo", selection: $settings.displayMode) {
                    ForEach(OrbDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                Picker("Atajo para cambiar modo", selection: $settings.displayModeShortcut) {
                    ForEach(DisplayModeShortcut.allCases) { shortcut in
                        Text(shortcut.title).tag(shortcut)
                    }
                }

                Text(settings.displayMode.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if settings.singleOrbCenter != nil {
                    HStack {
                        Text("El orbe único tiene una posición personalizada.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Restablecer posición") {
                            settings.singleOrbCenter = nil
                        }
                    }
                }
            }

            Section("Animación") {
                Picker("Pantalla", selection: $settings.targetDisplay) {
                    ForEach(settings.displayOptions()) { option in
                        Text(option.title).tag(option.id)
                    }
                }

                Picker("Atajo para cambiar pantalla", selection: $settings.screenShortcut) {
                    ForEach(ScreenShortcut.allCases) { shortcut in
                        Text(shortcut.title).tag(shortcut)
                    }
                }

                Picker("Posición", selection: $settings.position) {
                    ForEach(OverlayPosition.allCases) { position in
                        Text(position.title).tag(position)
                    }
                }

                Picker("Atajo para cambiar posición", selection: $settings.positionShortcut) {
                    ForEach(PositionShortcut.allCases) { shortcut in
                        Text(shortcut.title).tag(shortcut)
                    }
                }

                Toggle("Mostrar el orbe mientras el agente piensa", isOn: $settings.showThinking)
                Toggle("Mostrar información de la sesión al pasar el cursor", isOn: $settings.showHoverInfo)
                Toggle("Mantener el orbe un momento al terminar", isOn: $settings.stayVisible)
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Dejar quietos los orbes en espera", isOn: $settings.restIdleOrbs)
                    Text("Ahorra CPU y batería: la luz se detiene poco a poco y despierta al pasar el cursor, pensar o hablar.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Colores del halo") {
                HaloThemeRow(title: "Orbe único", selection: $settings.singleTheme)
                Text("El orbe único del modo «Un solo orbe» usa esta paleta. Los orbes de cada agente usan las siguientes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HaloThemeRow(title: "Codex", selection: $settings.codexTheme)
                HaloThemeRow(title: "Claude Code", selection: $settings.claudeTheme)
                HaloThemeRow(title: "Claude Desktop", selection: $settings.claudeDesktopTheme)
                HaloThemeRow(title: "OpenCode", selection: $settings.openCodeTheme)
                HaloThemeRow(title: "Muse Code", selection: $settings.museTheme)
                HaloThemeRow(title: "Antigravity", selection: $settings.antigravityTheme)
                HaloThemeRow(title: "Freebuff", selection: $settings.freebuffTheme)
            }

            Section("Servidor local") {
                HStack(spacing: 7) {
                    Circle()
                        .fill(appState.serverRunning ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                    Text(appState.serverStatus)
                        .font(.callout)
                    Spacer()
                }

                Text("Los plugins de Codex, Claude Code, OpenCode, Muse Code y Antigravity llaman a esta app en 127.0.0.1. Claude Desktop usa el de Claude Code. Freebuff no necesita plugin: Prisma lee su historial local e instala sus instrucciones globales. Solo se aceptan peticiones con el token local.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Rutas de voz") {
                TextField("Python del entorno", text: $settings.piperPythonPath)
                    .textFieldStyle(.roundedBorder)
                TextField("Modelo .onnx", text: $settings.piperModelPath)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Abrir datos") {
                        NSWorkspace.shared.open(AppPaths.appSupport)
                    }
                    Button("Abrir proyecto") {
                        NSWorkspace.shared.open(AppPaths.defaultProjectRoot)
                    }
                    Spacer()
                }
            }

            Section {
                HStack {
                    Text("Prisma \(Self.shortVersion) (\(Self.buildVersion))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Buscar actualizaciones…") {
                        Task { await updater.check(manually: true) }
                    }
                    Button("Salir de Prisma") {
                        appState.quit()
                    }
                    .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 580, height: 880)
        .onAppear { agents.refresh() }
    }
}

private struct AgentConnectionRow: View {
    let connection: AgentConnection
    let isWorking: Bool
    let onConnect: () -> Void
    let onDisconnect: () -> Void

    private var statusColor: Color {
        switch connection.state {
        case .connected: return .green
        case .incomplete: return .orange
        case .agentMissing: return .gray
        case .failed: return .red
        case .working: return .blue
        case .disconnected: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(connection.kind.title)
                Text(connection.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            if isWorking {
                ProgressView()
                    .controlSize(.small)
            } else if connection.state.isConnected {
                Button("Reconectar", action: onConnect)
                Button("Desconectar", action: onDisconnect)
            } else if case .agentMissing = connection.state {
                Text(connection.kind == .claudeCode
                     ? "Instala Claude Code o Claude Desktop"
                     : "Instala su CLI para conectarlo")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button("Conectar", action: onConnect)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct HaloThemeRow: View {
    let title: String
    @Binding var selection: HaloTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Picker(title, selection: $selection) {
                ForEach(HaloTheme.allCases) { theme in
                    Text(theme.title).tag(theme)
                }
            }

            HStack(spacing: 9) {
                ForEach(HaloTheme.allCases) { theme in
                    let pal = theme.palette
                    let selected = selection == theme
                    Button {
                        selection = theme
                    } label: {
                        Circle()
                            .fill(
                                AngularGradient(
                                    colors: [
                                        Color(red: pal.lowerBright.x, green: pal.lowerBright.y, blue: pal.lowerBright.z),
                                        Color(red: pal.lowerMid.x, green: pal.lowerMid.y, blue: pal.lowerMid.z),
                                        Color(red: pal.upperMid.x, green: pal.upperMid.y, blue: pal.upperMid.z),
                                        Color(red: pal.upperBright.x, green: pal.upperBright.y, blue: pal.upperBright.z),
                                        Color(red: pal.lowerBright.x, green: pal.lowerBright.y, blue: pal.lowerBright.z)
                                    ],
                                    center: .center
                                )
                            )
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle()
                                    .stroke(selected ? Color.primary : Color.white.opacity(0.28), lineWidth: selected ? 2.2 : 1.0)
                            )
                            .scaleEffect(selected ? 1.14 : 1.0)
                    }
                    .buttonStyle(.plain)
                    .help(theme.title)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
