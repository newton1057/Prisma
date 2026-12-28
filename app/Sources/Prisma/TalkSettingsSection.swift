import AppKit
import SwiftUI

/// Ajustes → Hablarle a Prisma.
struct TalkSettingsSection: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var talk: TalkController
    @State private var canPaste = TalkDelivery.canPaste
    @State private var appleWarning = TalkRefiner.appleStatus.warning

    var body: some View {
        Section {
            if TalkController.isSupported {
                controls
            } else {
                note("Hablarle a Prisma necesita macOS 26 o posterior.", symbol: "exclamationmark.triangle.fill")
            }
        } header: {
            Text("Hablarle a Prisma")
        } footer: {
            Text("Presiona el atajo, habla con naturalidad y vuelve a presionarlo; o mantenlo presionado mientras hablas. Prisma quita muletillas, repeticiones y correcciones, y deja un mensaje claro. Nunca presiona Enter: tú lo revisas y lo envías.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Permissions change in System Settings while this window is open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            canPaste = TalkDelivery.canPaste
            appleWarning = TalkRefiner.appleStatus.warning
        }
    }

    @ViewBuilder
    private var controls: some View {
        Picker("Atajo para hablar", selection: $settings.talkShortcut) {
            ForEach(TalkShortcut.allCases) { shortcut in
                Text(shortcut.title).tag(shortcut)
            }
        }

        Picker("Idioma en que hablas", selection: $settings.talkLanguage) {
            ForEach(TalkLanguage.allCases) { language in
                Text(language.title).tag(language)
            }
        }

        VStack(alignment: .leading, spacing: 4) {
            Picker("Quién lo entiende", selection: $settings.talkEngine) {
                ForEach(TalkEngine.allCases) { engine in
                    Text(engine.title).tag(engine)
                }
            }
            Text(settings.talkEngine.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        if let appleWarning {
            note(appleWarning, symbol: "exclamationmark.triangle.fill")
        }

        Toggle("Pegar el mensaje donde esté el cursor", isOn: $settings.talkPastes)
        if settings.talkPastes && !canPaste {
            HStack(alignment: .top) {
                note("Falta el permiso de Accesibilidad. Mientras tanto el mensaje queda copiado y lo pegas con ⌘V.",
                     symbol: "exclamationmark.triangle.fill")
                Spacer()
                Button("Dar permiso") { TalkDelivery.requestAccess() }
            }
        }
        Toggle("Leer en voz alta lo que entendió", isOn: $settings.talkReadsBack)

        HStack {
            Button(talk.phase == .listening ? "Terminar" : "Probar") { talk.toggle() }
                .disabled(talk.phase == .understanding)
            Spacer()
        }

        if let last = talk.last {
            VStack(alignment: .leading, spacing: 6) {
                Text("Lo último que entendió")
                    .font(.caption.weight(.semibold))
                Text(last.message)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Escuchó: \(last.heard)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if last.source == .rules {
                    Text("Sin modelo: solo se quitaron muletillas y repeticiones.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Copiar") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(last.message, forType: .string)
                }
                .controlSize(.small)
            }
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(.orange)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
