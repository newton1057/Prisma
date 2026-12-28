#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
BUILD="$(mktemp -d /tmp/prisma-checks.XXXXXX)"
trap 'rm -rf "$BUILD"' EXIT
MONITOR=(app/Sources/Prisma/CodexSessionsMonitor.swift)
WINDOWS=(app/Sources/Prisma/OpenCodeWindows.swift app/Sources/Prisma/ClaudeCodeWindows.swift
         app/Sources/Prisma/ClaudeDesktopWindows.swift
         app/Sources/Prisma/MuseWindows.swift app/Sources/Prisma/AntigravityWindows.swift)
swiftc -O -swift-version 5 -parse-as-library app/Sources/Prisma/OverlayView.swift \
    app/Sources/Prisma/OrbDisplayMode.swift \
    app/Sources/Prisma/SettingsStore.swift tests/test_overlay_motion.swift -o "$BUILD/motion"
"$BUILD/motion"
swiftc -parse-as-library app/Sources/Prisma/OrbDisplayMode.swift \
    tests/test_display_mode.swift -o "$BUILD/display-mode"
"$BUILD/display-mode"
bash tests/test_icon.sh
sed 's/VisualEffectBlur(/HarnessBlur(/' app/Sources/Prisma/OverlayView.swift > "$BUILD/OverlayView.swift"
swiftc -O -swift-version 5 -parse-as-library "$BUILD/OverlayView.swift" tools/orb-renderer/StandIn.swift \
    tests/test_orb_viewport.swift -o "$BUILD/viewport"
"$BUILD/viewport"
swiftc -O -swift-version 5 -parse-as-library "$BUILD/OverlayView.swift" tools/orb-renderer/StandIn.swift \
    tools/icon-renderer/Icon.swift -o "$BUILD/icon-render"
"$BUILD/icon-render" "$BUILD/icon.png" prisma idle 1.78 >/dev/null
icon_width="$(sips -g pixelWidth "$BUILD/icon.png" | awk '/pixelWidth/ {print $2}')"
icon_bytes="$(stat -f%z "$BUILD/icon.png")"
[[ "$icon_width" == "1024" && "$icon_bytes" -gt 100000 ]]
echo "Icon renderer passed"
swiftc -parse-as-library "${MONITOR[@]}" "${WINDOWS[@]}" tests/test_agent_windows.swift -o "$BUILD/windows"
"$BUILD/windows"
swiftc "${MONITOR[@]}" tests/test_codex_sessions_monitor.swift -o "$BUILD/codex"
"$BUILD/codex"
swiftc -parse-as-library "${MONITOR[@]}" "${WINDOWS[@]}" app/Sources/Prisma/AgentProcessSnapshot.swift \
    tests/test_agent_process_snapshot.swift -o "$BUILD/snapshot"
"$BUILD/snapshot"
swiftc -parse-as-library app/Sources/Prisma/SessionMetadataResolver.swift \
    app/Sources/Prisma/ClaudeDesktopSessions.swift \
    app/Sources/Prisma/ThinkingTranscriptReader.swift tests/test_session_metadata.swift -o "$BUILD/metadata"
"$BUILD/metadata"
swiftc -parse-as-library app/Sources/Prisma/ClaudeDesktopSessions.swift \
    tests/test_claude_desktop_sessions.swift -o "$BUILD/desktop-sessions"
"$BUILD/desktop-sessions"
swiftc -parse-as-library app/Sources/Prisma/UpdateRecovery.swift \
    tests/test_update_recovery.swift -o "$BUILD/update-recovery"
"$BUILD/update-recovery"
swiftc -parse-as-library app/Sources/Prisma/Config.swift \
    app/Sources/Prisma/VoiceSetup.swift tests/test_voice_setup.swift -o "$BUILD/voice-setup"
"$BUILD/voice-setup"
swiftc -swift-version 5 -parse-as-library app/Sources/Prisma/TalkText.swift \
    app/Sources/Prisma/TalkRefiner.swift tests/test_talk.swift -o "$BUILD/talk"
"$BUILD/talk"
swiftc -parse-as-library app/Sources/Prisma/FreebuffSessions.swift \
    tests/test_freebuff_sessions.swift -o "$BUILD/freebuff"
"$BUILD/freebuff"
swiftc -parse-as-library app/Sources/Prisma/AgentConnections.swift app/Sources/Prisma/Config.swift \
    app/Sources/Prisma/FreebuffSessions.swift tests/test_agent_connections.swift -o "$BUILD/connections"
"$BUILD/connections"
python3 -m unittest discover -s tests
node tests/test_opencode_flow.mjs
swift test --package-path app
