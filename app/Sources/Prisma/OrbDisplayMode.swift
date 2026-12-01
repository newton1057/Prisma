import Foundation
import CoreGraphics
import Carbon

/// How the session orbs are presented on screen.
enum OrbDisplayMode: String, CaseIterable, Identifiable {
    /// One orb per session (the original behaviour).
    case all
    /// No orb at all; voice notifications keep working.
    case hidden
    /// A single orb represents every session; clicking it shows them all.
    case single

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Orbes visibles"
        case .hidden: return "Orbes ocultos"
        case .single: return "Un solo orbe"
        }
    }

    var detail: String {
        switch self {
        case .all:
            return "Cada sesión muestra su propio orbe."
        case .hidden:
            return "No se muestra ningún orbe. Los avisos de voz siguen activos."
        case .single:
            return "Un orbe representa todas las sesiones. Arrástralo para colocarlo donde quieras; haz clic en él para mostrar todos."
        }
    }

    var next: OrbDisplayMode {
        switch self {
        case .all: return .hidden
        case .hidden: return .single
        case .single: return .all
        }
    }
}

enum DisplayModeShortcut: String, CaseIterable, Identifiable {
    case ctrlOptionV
    case ctrlShiftV
    case optionCommandV
    case ctrlOptionH
    case disabled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ctrlOptionV: return "⌃⌥V (Control + Opción + V)"
        case .ctrlShiftV: return "⌃⇧V (Control + Shift + V)"
        case .optionCommandV: return "⌥⌘V (Opción + Comando + V)"
        case .ctrlOptionH: return "⌃⌥H (Control + Opción + H)"
        case .disabled: return "Desactivado"
        }
    }

    var carbonKey: (keyCode: UInt32, modifiers: UInt32)? {
        switch self {
        case .ctrlOptionV:
            return (UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey))
        case .ctrlShiftV:
            return (UInt32(kVK_ANSI_V), UInt32(controlKey | shiftKey))
        case .optionCommandV:
            return (UInt32(kVK_ANSI_V), UInt32(optionKey | cmdKey))
        case .ctrlOptionH:
            return (UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey))
        case .disabled:
            return nil
        }
    }
}

/// Picks the session that the single orb represents: the one speaking, then
/// the most recently active thinking session, then the most recently active
/// session overall.
enum SessionOrbRepresentative {
    static func pick(
        order: [String],
        activity: [String: Date],
        thinking: Set<String>,
        speaking: String?
    ) -> String? {
        if let speaking, order.contains(speaking) { return speaking }
        guard !order.isEmpty else { return nil }
        let thinkingPool = order.filter { thinking.contains($0) }
        let pool = thinkingPool.isEmpty ? order : thinkingPool
        guard var best = pool.first else { return nil }
        for id in pool.dropFirst() {
            if (activity[id] ?? .distantPast) >= (activity[best] ?? .distantPast) {
                best = id
            }
        }
        return best
    }
}

/// Geometry for the freely placed single orb.
enum OrbPlacement {
    /// Keeps the orb's centre inside one of the screens, choosing the nearest
    /// screen when the point lies outside all of them. `radius` is the largest
    /// radius the orb reaches, so it stays fully visible while it expands.
    static func clampedCenter(
        _ center: CGPoint,
        radius: CGFloat,
        margin: CGFloat = 6,
        screens: [CGRect]
    ) -> CGPoint {
        guard let frame = screens.min(by: {
            squaredDistance(from: center, to: $0) < squaredDistance(from: center, to: $1)
        }) else { return center }

        let minX = frame.minX + radius + margin
        let maxX = frame.maxX - radius - margin
        let minY = frame.minY + radius + margin
        let maxY = frame.maxY - radius - margin
        return CGPoint(
            x: minX <= maxX ? min(max(center.x, minX), maxX) : frame.midX,
            y: minY <= maxY ? min(max(center.y, minY), maxY) : frame.midY
        )
    }

    private static func squaredDistance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(max(rect.minX - point.x, 0), point.x - rect.maxX)
        let dy = max(max(rect.minY - point.y, 0), point.y - rect.maxY)
        return dx * dx + dy * dy
    }
}
