import AppKit
import Carbon
import Foundation

@main
struct TestDisplayMode {
    static func main() {
        var failures = 0

        func check(_ condition: Bool, _ message: String) {
            if !condition {
                failures += 1
                print("FAIL: \(message)")
            }
        }

        // The shortcut cycles in the order the settings describe.
        check(OrbDisplayMode.all.next == .hidden, "all should cycle to hidden")
        check(OrbDisplayMode.hidden.next == .single, "hidden should cycle to single")
        check(OrbDisplayMode.single.next == .all, "single should cycle back to all")
        check(Set(OrbDisplayMode.allCases.map(\.next)) == Set(OrbDisplayMode.allCases),
              "every mode must be reachable by cycling")
        for mode in OrbDisplayMode.allCases {
            check(!mode.title.isEmpty && !mode.detail.isEmpty, "\(mode.rawValue) needs a title and detail")
        }

        // Enabled shortcuts are distinct so the three global hotkeys can coexist.
        let keys = DisplayModeShortcut.allCases.compactMap { shortcut -> String? in
            guard let key = shortcut.carbonKey else { return nil }
            return "\(key.keyCode)-\(key.modifiers)"
        }
        check(keys.count == Set(keys).count, "display mode shortcuts must be unique")
        check(DisplayModeShortcut.allCases.contains(.ctrlOptionV), "⌃⌥V is the default shortcut")
        check(DisplayModeShortcut.disabled.carbonKey == nil, "the disabled shortcut has no key")

        // Representative selection: speaking wins, then thinking, then the
        // most recently active session.
        let now = Date()
        let activity: [String: Date] = [
            "a": now.addingTimeInterval(-30),
            "b": now.addingTimeInterval(-10),
            "c": now.addingTimeInterval(-20)
        ]
        check(SessionOrbRepresentative.pick(
            order: [], activity: [:], thinking: [], speaking: nil) == nil,
              "no sessions means no representative")
        check(SessionOrbRepresentative.pick(
            order: ["a", "b", "c"], activity: activity, thinking: [], speaking: nil) == "b",
              "the most recently active session represents the rest")
        check(SessionOrbRepresentative.pick(
            order: ["a", "b", "c"], activity: activity, thinking: ["a", "c"], speaking: nil) == "c",
              "among thinking sessions, the most recent one wins")
        check(SessionOrbRepresentative.pick(
            order: ["a", "b", "c"], activity: activity, thinking: ["a"], speaking: "c") == "c",
              "a speaking session wins over a thinking one")
        check(SessionOrbRepresentative.pick(
            order: ["a", "b"], activity: activity, thinking: [], speaking: "missing") == "b",
              "a speaking id outside the row is ignored")
        check(SessionOrbRepresentative.pick(
            order: ["a", "b"], activity: activity, thinking: ["missing"], speaking: nil) == "b",
              "thinking ids outside the row fall back to the row")

        // Dragging keeps the single orb inside the nearest screen.
        let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let right = CGRect(x: 1100, y: 0, width: 1000, height: 800)
        let radius: CGFloat = 50
        check(OrbPlacement.clampedCenter(
            CGPoint(x: 500, y: 400), radius: radius, screens: [main]) == CGPoint(x: 500, y: 400),
              "a centre inside the screen is kept")
        check(OrbPlacement.clampedCenter(
            CGPoint(x: -100, y: -100), radius: radius, screens: [main]) == CGPoint(x: 56, y: 56),
              "a centre past the bottom-left corner is clamped inside")
        check(OrbPlacement.clampedCenter(
            CGPoint(x: 1200, y: 900), radius: radius, screens: [main]) == CGPoint(x: 944, y: 744),
              "a centre past the top-right corner is clamped inside")
        check(OrbPlacement.clampedCenter(
            CGPoint(x: 1060, y: 400), radius: radius, screens: [main, right]) == CGPoint(x: 1156, y: 400),
              "a centre between displays moves to the nearest one")
        check(OrbPlacement.clampedCenter(
            CGPoint(x: 30, y: 30), radius: radius, screens: [CGRect(x: 0, y: 0, width: 60, height: 60)])
                == CGPoint(x: 30, y: 30),
              "a screen smaller than the orb keeps its centre")

        if failures == 0 {
            print("Display modes and representative selection passed")
        } else {
            print("\(failures) display mode checks failed")
            exit(1)
        }
    }
}
