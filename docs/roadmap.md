# Roadmap and product notes

Last updated: 2026-12-28

## Current state

Prisma 1.0.18 is the current macOS and Windows release. The macOS app provides a floating Liquid Glass orb, Edge Ava Multilingual with Piper and Apple Paulina fallbacks, spoken summaries and interactive question notifications for Codex, Claude Code, OpenCode, Muse Code and Antigravity, plus Freebuff (read from the chat folders it writes, since it has no hooks, with completion notices and `<ForPrisma>` instructions in `~/.AGENTS.md` / `~/.claude.md`, and no in-turn question announcements yet), system audio ducking with voice compensation and restoration, and settings for voice, speed, position, visibility, display, halo colours and background audio. Since 1.0.11 the Code tab of the Claude desktop app has its own orbs through the Claude Code plugin, with the label **Claude Desktop**, its own halo palette, the session title from the app's records and click-to-open in the app; Cowork and the plain chat are not covered. Since 1.0.12 blocked updates can be fixed from **Ajustes** by moving the app to Aplicaciones or repairing permissions with administrator authorization. Since 1.0.13 **Ajustes → Agentes** detects Claude Desktop's bundled Claude Code engine, so desktop-only Macs connect and show the real state without the standalone CLI. Since 1.0.14 **Ajustes → Voz** warns when a neural engine will fall back to a local voice and offers **Preparar voces** (or **Revisar voces**) to create the Python environment, install `edge-tts`/`piper-tts` and download the Piper model from the app. Since 1.0.15 the installer prefers a Python with working Piper wheels, retries another installed Python when pip hits a dependency conflict, and downloads a private SHA-256-verified Python 3.13 when none works. Since 1.0.16 **Repetir último mensaje** is available in **Ajustes → Voz**, the menu bar/tray, `POST /repeat` and `repeat.sh` / `repeat.ps1`, replaying the last message that started speaking. Since 1.0.17 macOS also has a configurable global shortcut (`⌃⌥R` by default) for it. Since 1.0.18, on macOS 26 or later, the user can talk to Prisma (`⌃⌥D`) and get a clear, concise message pasted at the cursor; see [Talking to Prisma](talk.md). See [Background audio](audio-ducking.md) for the macOS implementation.

Every agent session has its own orb in a row: it waits between turns, thinks while the agent works, and turns into the voice horizon to speak. The three states are one beam of light that bends between shapes at 60 fps, and the row slides when orbs arrive or leave. Since 1.0.8 the user can keep every orb visible, hide them all while voice keeps working, or show one representative orb that can be dragged anywhere and remembers its position. The representative orb has its own **Sinergia** palette; the original ten themes remain configurable per agent. The app icon is generated from the same orb view and appears in Finder, Spotlight and **Ajustes**. Since 1.0.1 the app also connects each agent from **Ajustes → Agentes**, installing its hooks and plugin without the repository, so a DMG install can configure the agents on a clean Mac. See [Orb animation and session orbs](orb-and-sessions.md); the state of that work and the next steps are in the [handoff notes](handoff.md).

Windows shares version 1.0.18/build 18 and the same release page. It has tray controls, a pulsing orb, voice backends, the same five agent integrations (no Freebuff or Claude Desktop), per-session ducking and the signed updater, but it does **not** yet have the three display modes, the draggable representative orb or the generated app icon. **It still needs end-to-end validation on Windows**; see the [Windows validation checklist](windows.md#validation).

## Suggested next steps

### Talking to Prisma — high priority

- Validate it with real voices and microphones, and extend the technical-term corrections with what the recognizer actually writes.
- Give releases a stable signature: with the current ad-hoc signature macOS treats each build as a new app and asks again for Microphone and Accessibility. See [Talking to Prisma](talk.md#permissions-and-signing).
- Let the user add their own names and terms.
- Windows has no equivalent yet.

### Per-app ducking on macOS — medium priority

macOS currently lowers global output volume, including notifications and alarms. Evaluate CoreAudio process taps (macOS 14.4+) to attenuate content such as music and video. Validate capture permission and `Info.plist` text, CPU and latency with multiple apps, behavior with AirPlay, Bluetooth, and aggregate devices, and fallback to global ducking if taps fail.

### Automated macOS audio tests — medium priority

Extract `SystemAudioDucker.restoreTarget` into a pure function and cover an in-progress down-ramp, manual volume changes, repeated `duck()` without an intervening `restore()`, zero volume or devices without volume control, and `restoreImmediately()` with and without `pendingRestoreTarget`. Add a reference-tone integration test measuring RMS before and after compensation.

### Long-term performance observation — medium priority

The 24-hour observation completed, but it spans two builds: the app was replaced about 9.1 hours in. The first process's footprint climbed from about 91 MB to 158 MB before the replacement, while the second stayed near 103 MB for most of its 14.9 hours and ended at 123 MB. Repeat the run on one build, with the same level of real session activity, before concluding that memory is flat over a day. See the [performance report](performance-2026-11-17.md#long-running-verification).

### Windows parity — medium priority

- Bring the three display modes, the `⌃⌥V` shortcut, the repeat-message global shortcut and the draggable representative orb to the Windows tray app.
- Generate a Windows icon from the same orb renderer so both platforms share the logo.
- Add Freebuff, which on macOS is read from the chat folders under its config directory, once that layout is confirmed on Windows.
- Complete the outstanding Windows validation: clean ZIP install, all five agent connections and questions, playback and cancellation for all three engines, tray and orb behaviour at every palette, ducking restoration, and a signed update from one published build to the next.

### Audio robustness — low priority

- Observe output device changes and transfer ducking.
- Retry restoration when `AudioObjectSetPropertyData` fails.
- Expose ramp durations if Bluetooth dropouts are observed.

### Product experience — low priority

- Reduced-motion accessibility mode (slower spin, no sweep, shorter morphs).
- Orb meter sensitivity for quiet voices.
- A short history of spoken messages.
- A global shortcut to mute speech.

### Closed: display selection on macOS

Implemented on 2026-11-01 and verified with two displays. `targetDisplay` can target any connected screen, the active display or the pointer display; `⌃⌥M` cycles screens; `rowScreen` keeps each row on one screen. Version 1.0.8's single orb adds per-orb dragging with `singleOrbCenter`. No further work is planned unless a multi-display regression appears.

## Technical debt and risks

- The macOS audio ramp and restoration logic has no automated tests; verification is manual. Portable Windows protocol and hook tests are available.
- Speech logic is duplicated across Edge, Piper, and Apple; speed and normalization changes must be tested across all three.
- `install.sh` uses `pkill` and relies on the `SIGTERM` handler to restore volume. Preserve that signal or call `shutdown()` another way when changing the installer.
- The 10-minute watchdog only protects while the process is alive; `SIGKILL` can leave audio attenuated.
- The Piper voice model (~60 MB) is not included in the repository; `setup_voice.sh` downloads it.
- The server tries the next port when 8787 is occupied. Scripts must read `runtime.json` rather than hard-code a port.
- The session registry in `AppDelegate` (owners, hand-over, deferred ends, OpenCode folders) is verified live only; extract it and add unit tests before extending it.
- OpenCode windows are found by process scan because its plugin runs in a shared service; changes to OpenCode's command line or architecture can break the detection.
- Claude Code interruptions are detected through a transcript marker that is not a documented interface.
- The Codex hook-trust step uses the experimental `codex app-server` protocol (`hooks/list`, `config/batchWrite`); a Codex update can change it. Both apps fall back to a warning asking the user to approve the hooks.
- Agent connections merge JSON and TOML by targeted edits rather than rewriting whole files; keep the unrelated-hook tests when touching `AgentConnections.swift` or `windows/agents.py`.
- Windows agent status relies on `PATH`; an agent installed outside the user or system `PATH` is reported as missing until its CLI is available to the tray app.
- `app/Prisma.icns` is checked in. Rerun `tools/icon-renderer/make-icns.sh` when the resting orb pose or palette changes, and inspect the refreshed `docs/prisma-icon.png`.
- The 24-hour soak spans two builds and does not prove flat memory on one build; keep the observation repeatable with `tools/performance/record.py`.

## Resume work on macOS

```bash
cd ~/Desktop/Prisma
git pull
./install.sh
~/Desktop/Prisma/test.sh "Hello. Prisma is ready."
```

Check `/health` on the port in `runtime.json`, toggle and adjust **Ajustes → Audio de fondo**, and play music while sending a long test message.

## Decision log

| Date | Decision | Reason |
|---|---|---|
| 2026-10-30 | Global CoreAudio ducking instead of private APIs | Public, stable route; compensate voice with a limiter |
| 2026-10-30 | `AVAudioEngine` + PeakLimiter instead of `AVAudioPlayer` | Positive gain without distortion |
| 2026-10-30 | 0.32-second pre-roll | Background audio drops before the first word |
| 2026-10-30 | Respect manual volume changes during restoration | Avoid overriding the user |
| 2026-10-30 | Ten-minute watchdog refreshed per chunk | Protect against abnormal exits without cutting off long messages |
| 2026-10-30 | Minimum 65% ducking level for Apple voice | `AVSpeechSynthesizer` cannot be gain-compensated |
| 2026-11-01 | One beam whose bend morphs between horizon, ring and fold | Point-by-point interpolation between shapes knotted and cross-faded |
| 2026-11-01 | Quintic Hermite pose blends with momentum limit | Interrupted transitions stay smooth and weights stay valid |
| 2026-11-01 | `minimumInterval` 1/90 s and 1/36 s | Exactly 1/60 s skipped about every other frame |
| 2026-11-01 | Only the light breathes, not the glass | Resizing `NSVisualEffectView` per frame was the largest per-frame cost |
| 2026-11-01 | No liquid stretch while orbs slide | Redrawing every moving orb at 60 fps dropped the slide to ~33 fps |
| 2026-11-01 | Detect OpenCode windows by process and folder | Its plugin runs in a shared service and cannot tell windows apart |
| 2026-11-01 | Claude Code orbs owned by the window process | Keeps the orb through `/clear` and `/resume` and removes it when the window closes |
| 2026-11-01 | Compact inactive orbs (0.34 scale, 50% opacity) vs active/hovered orbs (0.50 scale, 95% opacity) | Keeps many session orbs unobtrusive and lets the user see behind them while highlighting active or hovered orbs |
| 2026-11-01 | Per-agent halo themes (10 palettes) and click-to-focus terminal via TTY | Lets the user tell Codex, Claude Code, and OpenCode orbs apart at a glance and jump straight to any session's terminal tab |
| 2026-11-01 | Fused hover info chip, vertical side columns, display selection, and global hotkeys (`⌃⌥P`, `⌃⌥M`) | Shows session title + agent on hover fused to the orb, supports left/right vertical columns, and switches positions or monitors from any app |
| 2026-11-04 | Connect agents from the app in Swift instead of calling `install.sh` | A DMG install has no repository, and writing hooks natively removes the `jq` dependency for configuration |
| 2026-11-04 | Ship `plugin/`, `.agents/` and `.claude-plugin/` inside the app under `Contents/Resources/plugin-dist` | The app has a stable source for both marketplaces and can re-stage it after every update |
| 2026-11-04 | Mark Codex hooks trusted with two batched `app-server` sessions | Codex restarts the server after `hooks/list`, so a later write on the same session fails |
| 2026-11-04 | Accept any Prisma marketplace root for Claude Code | Installs made earlier from the repository must keep counting as connected |
| 2026-11-04 | Windows keeps direct hooks and a direct OpenCode plugin instead of plugin marketplaces | The Windows app is a separate Python implementation; marketplaces would add a second install path with no benefit there |
| 2026-11-04 | Windows stages `plugin/` and its runtime under `%LOCALAPPDATA%\Prisma\plugin-dist` | Ajustes and the hooks must work after the ZIP folder is moved or deleted |
| 2026-11-04 | Windows release is a ZIP and a separate `windows-v1.0.1` tag marked not-latest | A Windows EXE cannot be built from macOS, and the macOS DMG remains the Latest release |
| 2026-11-04 | Document agent connections as local-session only | Cloud and remote sessions do not execute local hooks; the desktop apps were not validated |
| 2026-11-04 | Update from a dedicated public bucket with a signed manifest, keeping the DMG on GitHub | The bucket can be checked without authentication; the signature prevents a tampered package from being installed |
| 2026-11-04 | One signing key per app, stored in the login keychain | Sharing IconicOS Studio's key would let a leak affect both apps |
| 2026-11-04 | Disable the updater in the development copy next to `Package.swift` | A local build must not replace itself or depend on a release bucket |
| 2026-11-04 | The first updater version is installed by hand | Earlier versions do not contain the updater |
| 2026-11-05 | Windows update checks use `windows-latest.json`, separate from macOS `latest.json` | The two apps have independent build numbers and packages, and neither should announce the other |
| 2026-11-05 | Windows verifies the Ed25519 signature in pure Python | It avoids a compiled crypto dependency and keeps the check available even if a package install fails |
| 2026-11-05 | Windows applies updates with a helper that waits for the app to exit | Windows cannot replace modules a running process has open; settings, the venv and the voice model stay in place |
| 2026-11-05 | The Latest badge follows the most recently published release, Windows or macOS | The user wants the newest release visible on the repository sidebar; GitHub allows only one Latest and each publisher now claims it for its own release |
| 2026-11-05 | One release per version with the same version and build for macOS and Windows | The user wants a single download page and one version number; the per-platform publishers were replaced by `tools/publicar.sh`, while each app keeps its own bucket manifest |
| 2026-11-05 | Muse Code connects through user hooks in `~/.config/muse/settings.json` and user rules in `~/.config/muse/AGENTS.md` | User hooks need no workspace trust, match how Codex is connected, and keep the settings file's required `schema_version`; `Interrupt` must be declared `async` or Muse Code skips it |
| 2026-11-05 | Antigravity connects through the `prisma` entry in the shared `~/.gemini/config/hooks.json` and global rules in `~/.gemini/config/AGENTS.md` | One customizable directory covers the app, CLI and IDE; the named entry preserves other hooks, and `PreToolUse` must answer `{"decision":"allow"}` or the tool is denied |
| 2026-11-05 | Antigravity replies are read from the session transcript; Muse Code's Stop already carries the final message | Antigravity's Stop payload has no message field, while its `PLANNER_RESPONSE` transcript entries give the last reply reliably |
| 2026-11-17 | Static orb layers, 3-second drift and 2.6-second brake; idle orbs stop redrawing | Waiting orbs kept the main thread and RenderBox busy; the light now settles in about 5.6 seconds |
| 2026-11-30 | Three display modes (`all`, `hidden`, `single`) cycled by `⌃⌥V` | The user wanted to choose between all session orbs, no orbs with voice intact, and one representative orb |
| 2026-11-30 | The single orb is draggable with a 4 pt click/drag threshold, clamped to the nearest screen and persisted in `singleOrbCenter` | Avoid accidental mode changes when clicking, keep the orb reachable on any monitor, and restore the chosen position |
| 2026-11-30 | The representative orb uses the Sinergia palette by default, independent from per-agent themes | It should read as one combined signal rather than as a particular agent |
| 2026-11-30 | Generate the app icon from the real `SiriLiquidGlassOrbView` on the 824/1024 macOS grid | The logo cannot drift from the orb's design, and the same code can regenerate it for a new pose or palette |
| 2026-11-30 | macOS and Windows share 1.0.8/build 8 although the display modes and icon are macOS-only | The release flow requires one version and build, and Windows still receives the version alignment and updater manifest |
| 2026-12-18 | Updater failure in a translocated/app-unwritable location offers **Mover a Aplicaciones** or admin-authorized **Corregir permisos** instead of only a DMG link | Users can fix the installation from the app itself, and blocked updates open Ajustes even when launched from the menu bar |
| 2026-12-18 | Claude Code availability and plugin commands fall back to Claude Desktop's bundled engine when `claude` is not on PATH | Desktop-only Macs show their real connection state and can connect from Ajustes despite already producing Claude Desktop orbs |
| 2026-12-18 | Repeat last message uses a stored last-started request and `POST /repeat`, exposed as a button, menu/tray item, command script and configurable macOS global shortcut (`⌃⌥R`) | Replays the exact message and voice/session without re-running agents or duplicating hooks; the shortcut works from any app |
| 2026-12-28 | Dictations are rewritten by Apple's on-device model by default, with Claude as an explicit choice | Private, free and about a second; sending what the user says to a service has to be their decision |
| 2026-12-28 | Every rewrite is reviewed, repaired once and otherwise replaced by the user's own words without fillers | The small model once dropped "no hagas push todavía"; agents act on this text, so a lost prohibition is worse than a leftover filler |
| 2026-12-28 | The message is pasted but never sent, and there is no local API route to start listening | The user stays in control of what an agent receives, and no local process can turn the microphone on |
