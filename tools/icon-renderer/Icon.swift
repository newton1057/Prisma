// Renders the Prisma app icon from the same SwiftUI orb used on screen.
// The icon is composed here, not drawn by hand: a dark squircle tile with the
// liquid-glass orb centred on it, in a chosen theme and pose.
//
// Usage: render-icon.sh <out.png> [theme] [idle|thinking|voice] [scale]
import SwiftUI
import AppKit

struct IconBackground: View {
    let theme: HaloTheme
    let side: CGFloat

    private var pal: HaloTheme.Palette { theme.palette }

    var body: some View {
        let radius = side * 0.2237
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.055, green: 0.070, blue: 0.115), location: 0),
                            .init(color: Color(red: 0.028, green: 0.036, blue: 0.065), location: 0.55),
                            .init(color: Color(red: 0.016, green: 0.020, blue: 0.040), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // A wide, faint halo of the orb's own colour so the tile reads as
            // part of the same object rather than a sticker on a rectangle.
            RadialGradient(
                colors: [
                    Color(red: pal.idlePrimary.x, green: pal.idlePrimary.y, blue: pal.idlePrimary.z)
                        .opacity(0.22),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.56),
                startRadius: 4,
                endRadius: side * 0.58
            )
            .clipShape(shape)

            // Glass sheen along the top edge.
            LinearGradient(
                colors: [.white.opacity(0.10), .clear],
                startPoint: .top,
                endPoint: .center
            )
            .clipShape(shape)

            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.18), .white.opacity(0.03)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        }
        .frame(width: side, height: side)
        .shadow(color: .black.opacity(0.55), radius: side * 0.035, y: side * 0.022)
    }
}

struct IconArtwork: View {
    let theme: HaloTheme
    let state: String
    let orbScale: CGFloat

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let tileSide = side * 0.8046875  // 824 of 1024, the macOS icon grid
            ZStack {
                IconBackground(theme: theme, side: tileSide)

                // The orb view is 198 pt wide; at 512 pt canvas this scale makes
                // it fill about 69% of the canvas and 85% of the tile.
                OrbIcon(theme: theme, state: state)
                    .scaleEffect(orbScale)
                    .frame(width: side, height: side)
            }
            .frame(width: side, height: side)
        }
    }
}

/// Builds a settled OverlayModel pose and hands it to the real orb view.
struct OrbIcon: View {
    let theme: HaloTheme
    let state: String

    var body: some View {
        let model = makeModel()
        SiriLiquidGlassOrbView(frame: model.frame(at: model.clock()))
            .frame(width: 198, height: 198)
    }

    private func makeModel() -> OverlayModel {
        var now = 800_000_000.0
        let model = OverlayModel()
        model.clock = { now }
        model.haloTheme = theme
        model.idlePhase = 2.37
        model.visible = true
        model.restsWhenIdle = false
        model.hasIdleState = true
        model.isHovered = false
        model.showHoverInfo = false

        switch state {
        case "thinking":
            model.isThinking = true
        case "voice":
            model.isSpeaking = true
            model.audioLevel = 0.72
        default:
            break
        }

        // Let the pose transition finish and the light travel to a pleasing
        // part of its cycle before freezing the frame.
        now += 2.4
        return model
    }
}

@main
struct IconRenderer {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1 else {
            print("usage: Icon <out.png> [theme] [idle|thinking|voice] [scale]")
            return
        }
        let out = URL(fileURLWithPath: args[1])
        let theme = HaloTheme(rawValue: args.count > 2 ? args[2] : "prisma") ?? .prisma
        let state = args.count > 3 ? args[3] : "idle"
        let scale = CGFloat(Double(args.count > 4 ? args[4] : "1.78") ?? 1.78)

        let canvas: CGFloat = 512
        let content = IconArtwork(theme: theme, state: state, orbScale: scale)
            .frame(width: canvas, height: canvas)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = false
        guard let image = renderer.cgImage else {
            print("could not render icon")
            return
        }
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: out)
        print("wrote \(out.path) [\(theme.rawValue), \(state), \(scale)]")
    }
}
