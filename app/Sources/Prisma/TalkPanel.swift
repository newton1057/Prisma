import AppKit
import SwiftUI

/// Floating panel of a dictation: the orb that follows the user's voice and
/// the text as it is heard and understood. It never takes the keyboard focus,
/// so the cursor stays where the message will be pasted.
@MainActor
final class TalkPanel {
    static let size = CGSize(width: 640, height: 240)

    private let controller: TalkController
    private let settings: SettingsStore
    private var panel: OverlayPanel?
    private var visible = false

    init(controller: TalkController, settings: SettingsStore) {
        self.controller = controller
        self.settings = settings
    }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        guard let screen = settings.resolvedScreen() ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        // Session orbs at the bottom keep their place; the panel sits above.
        let margin: CGFloat = settings.position == .bottom ? 130 : 24
        panel.setFrameOrigin(NSPoint(x: area.midX - Self.size.width / 2, y: area.minY + margin))
        controller.orb.visible = true
        guard !visible else { return }
        visible = true
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        fade(panel, to: 1, duration: 0.18)
    }

    func hide() {
        guard visible, let panel else { return }
        visible = false
        fade(panel, to: 0, duration: 0.3) { [weak self] in
            guard let self, !self.visible else { return }
            self.controller.orb.visible = false
            panel.orderOut(nil)
        }
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, duration: TimeInterval, then finish: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { finish?() }
        }
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel(contentRect: NSRect(origin: .zero, size: Self.size))
        let hosting = NSHostingView(rootView: TalkPanelView(controller: controller, settings: settings))
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = hosting
        return panel
    }
}

private struct TalkPanelView: View {
    @ObservedObject var controller: TalkController
    @ObservedObject var settings: SettingsStore

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            TalkCard(
                phase: controller.phase,
                text: controller.text,
                shortcut: settings.talkShortcut.symbols,
                orb: controller.orb
            )
        }
        .padding(20)
        .frame(width: TalkPanel.size.width, height: TalkPanel.size.height)
    }
}

struct TalkCard: View {
    let phase: TalkController.Phase
    let text: String
    let shortcut: String?
    @ObservedObject var orb: OverlayModel

    private var title: String {
        switch phase {
        case .idle: return "Prisma"
        case .listening: return "Te escucho"
        case .understanding: return "Entendiendo…"
        case .done(.pasted(let app)): return "Listo, lo pegué en \(app)"
        case .done(.copied): return "Copiado. Pégalo con ⌘V"
        case .failed: return "No pude escucharte"
        }
    }

    private var hint: String? {
        guard phase == .listening else { return nil }
        return shortcut.map { "\($0) termina · Esc cancela" } ?? "Esc cancela"
    }

    private var shownText: String {
        text.isEmpty && phase == .listening ? "Dime qué necesitas…" : text
    }

    /// Words still being heard look provisional next to the final message.
    private var isProvisional: Bool {
        phase == .listening || phase == .understanding
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            TimelineView(.animation(minimumInterval: orb.isThinking || orb.isSpeaking || orb.isMorphing ? 1.0 / 90.0 : 1.0 / 36.0,
                                    paused: !orb.visible || orb.isResting)) { timeline in
                SiriLiquidGlassOrbView(frame: orb.frame(at: timeline.date.timeIntervalSinceReferenceDate))
                    .scaleEffect(0.42)
                    .frame(width: 88, height: 88)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer(minLength: 12)
                    if let hint {
                        Text(hint)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                Text(shownText)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(isProvisional ? 0.7 : 0.95))
                    .lineLimit(5)
                    // While talking, the newest words matter most.
                    .truncationMode(isProvisional ? .head : .tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 22)
        .padding(.vertical, 10)
        .background {
            ZStack {
                VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow, cornerRadius: 30, alpha: 1)
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(.black.opacity(0.45))
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.2), value: phase)
        .accessibilityElement(children: .combine)
    }
}
