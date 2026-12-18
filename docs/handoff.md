# Handoff: orb animation and session orbs

Date: 2026-11-30 (Claude Desktop notes added 2026-12-18)
For: the next agent continuing work on Prisma (macOS)
Technical reference: [Orb animation and session orbs](orb-and-sessions.md)

## 1. State of the repository

- **v1.0.0 released.** Tag `v1.0.0` points at `5e9d152` on `origin/main`; the DMG is published in [Releases](https://github.com/newton1057/Prisma/releases/tag/v1.0.0) (SHA-256 `abae9fd3…`).
- **v1.0.1 released (macOS).** Tag `v1.0.1` points at `94bb53b`; the DMG is published in [Releases](https://github.com/newton1057/Prisma/releases/tag/v1.0.1) (SHA-256 `455eff272ee804a6795061cb7e95ba49091c0af250aa237a9443fcb488976a54`). The app connects Codex, Claude Code and OpenCode from **Ajustes → Agentes** without the repository.
- **v1.0.2 released (macOS, 2026-11-04).** Tag `v1.0.2` points at `6390b26` on `origin/main`; the DMG is in [Releases](https://github.com/newton1057/Prisma/releases/tag/v1.0.2) (SHA-256 `cbe7f74835cc2bc06cb213568b2dd71ae36e31fcfb33136ad2339db96915123d`). This is the first version with the bucket updater: it checks `prisma-updates` at launch and every six hours. The signing key is in the login keychain under **Prisma actualizaciones**, with a `600` backup at `~/Library/Application Support/Prisma/firma-actualizaciones.txt`; restore it with `UpdateSigner restaurar`. Bucket `prisma-updates` exists in `system-kn` with public read-only access and no listing. The first updater version must be installed by hand; 1.0.1 and earlier cannot update themselves.
- **Windows 1.0.1 released.** Tag `windows-v1.0.1` points at `fc9b9c1`; `Prisma-Windows-1.0.1.zip` is published in [Releases](https://github.com/newton1057/Prisma/releases/tag/windows-v1.0.1) (SHA-256 `3a3aa86a1e2f4fba2856a5cca00540adaab35e9d41158cc4a8967ce0ac7d3a0f`). It is intentionally **not** marked Latest so the macOS DMG stays Latest. The ZIP adds the Windows **Ajustes → Agentes** section and a portable plugin copy; it still needs end-to-end validation on a real Windows machine.
- **Windows 1.0.2 released (orb).** Tag `windows-v1.0.2`; `Prisma-Windows-1.0.2.zip` is in [Releases](https://github.com/newton1057/Prisma/releases/tag/windows-v1.0.2) (SHA-256 `a87c19fe61a458aee702e255a8d6f32c62134741df5361190d812a283d92e1a0`), also not marked Latest. This replaces the Tk circles and the grey square with the macOS-style orb on a layered window, adds the ten halo palettes and **Ajustes → Color del halo**.
- **Windows 1.0.3 released (updater).** Tag `windows-v1.0.3`; `Prisma-Windows-1.0.3.zip` is in [Releases](https://github.com/newton1057/Prisma/releases/tag/windows-v1.0.3) (SHA-256 `ded494d327d287d87e9aca33b84bc55d002a36ddd5e3b6f943bf057a3dbfd85a`). It is marked Latest because it is the most recently published release; GitHub keeps only one, so macOS `v1.0.2` lost that badge. This is the first Windows version with the signed bucket updater: it checks `windows-latest.json` at launch and every six hours, verifies the Ed25519 signature and the ZIP size/SHA-256, validates the version and build, and replaces the runtime after the app exits. Settings, the virtual environment and the voice model are preserved; a failed requirement install restores the previous runtime. **Ajustes → Actualizaciones** and the tray menu expose the check and the available version. 1.0.2 and earlier must install 1.0.3 by hand once. Published with `tools/publicar-windows.sh`.
- **v1.0.4 released (unified).** Tag `v1.0.4`; one GitHub release carries `Prisma-1.0.4.dmg` for macOS and `Prisma-Windows-1.0.4.zip` for Windows (DMG SHA-256 `6a0b4ebdda8cda31419d70625a4da7c5720f3b82f2ae26141330a2bf625f1d04`; Windows ZIP SHA-256 `eec50145eccf0a35423493245908521b52500ddc51a8e706e5e32c5a2488febe`), marked Latest. Both apps share version 1.0.4 and build 4, and the bucket serves `latest.json` and `windows-latest.json` at build 4 (macOS bucket ZIP `f152ec8e94fe51dbf97bb85ab65d1caee8bde23013d41c7c889b6f2a907cfde7`). macOS 1.0.2 and Windows 1.0.3 update through the bucket; Windows 1.0.2 and earlier install by hand once. Published with the new shared `tools/publicar.sh`.
- **v1.0.5 released (Muse Code + Antigravity).** Tag `v1.0.5`; one GitHub release carries `Prisma-1.0.5.dmg` (SHA-256 `12ca9b5c4cf3a6be3281ff7a1559ae34c5979e29f6ad86e987a2f1a162527aeb`) and `Prisma-Windows-1.0.5.zip` (SHA-256 `94705f3cc13e21b1978022ba87bd178eb9293f8ec48e8d33ddcdb0d6934b306b`), marked Latest. Both apps share 1.0.5 / build 5; the bucket serves `latest.json` and `windows-latest.json` at build 5 (macOS bucket ZIP `73e0034c82a51bf4ea693adeba6ae78d253cccc84da4baae08e4874c8d85e53e`). Verified: both signatures, sizes and hashes; the GitHub digest for the Windows ZIP equals the bucket hash; the macOS ZIP carries 1.0.5 / build 5 / `com.newton.prisma`, and the Windows ZIP carries `VERSION = '1.0.5'` / `BUILD = 5`, the updater files and the new agent integrations.
- **v1.0.6 released (audio route recovery, speech watchdogs, session orb & Codex hook fixes).** Both macOS (`app/Info.plist`) and Windows (`windows/common.py`) share 1.0.6 / build 6; published with `tools/publicar.sh` to GitHub Releases (`v1.0.6`) and the `prisma-updates` bucket (`latest.json` and `windows-latest.json`). The local performance observation runs on a development build with version 1.0.6 and the first performance follow-up.
- **v1.0.7 released (performance).** Tag `v1.0.7`; the macOS performance work below ships in version 1.0.7 and Windows shares the version number and release page. GitHub assets: `Prisma-1.0.7.dmg` (SHA-256 `dbb3c76f7a5179087bd2acf8ab96107ed7bcedd3e4b159f3a36a5aee75114986`, 677,736 bytes) and `Prisma-Windows-1.0.7.zip` (SHA-256 `3426228f371a0b6d0094844e72b098f43135956a2bf4b4dad8c0a2d635127a0d`, 67,295 bytes). See the [GitHub downloads](https://github.com/newton1057/Prisma/releases/tag/v1.0.7) and the [full performance report](performance-2026-11-17.md).
- **v1.0.8 released (display modes, draggable single orb, app icon).** Tag `v1.0.8` points at `7aa400b` on `origin/main`. One GitHub release carries `Prisma-1.0.8.dmg` (SHA-256 `f0e684568579de3274b9fa66096794dfa02d8c41d3744f6f5bf580e6b573f0c9`) and `Prisma-Windows-1.0.8.zip` (SHA-256 `0516862f2f767ed358a0e43e4ae78df8df8dce0231466dfe4d656d27b0f3d083`), marked Latest. Both apps share 1.0.8/build 8; the bucket serves `latest.json` and `windows-latest.json` at build 8 (macOS ZIP `cc0d1e90ebb26e5daf7fc56286d0d7991797f6f7ea7a83112dcf94127eeaafb8`, 2,224,666 bytes; Windows ZIP `0516862f2f767ed358a0e43e4ae78df8df8dce0231466dfe4d656d27b0f3d083`). Verified: manifests and signatures, package version/build, the app icon and 13 live orbs after installing the packaged build.
- **v1.0.9 released (Freebuff).** Tag `v1.0.9` points at `b2a0e17` on `origin/main`. One GitHub release carries `Prisma-1.0.9.dmg` (SHA-256 `8fa5e973322091d8f6dbe7b33f4bfb9ec5ef74f929db17b6375832bdc96174f1`, 2,326,597 bytes) and `Prisma-Windows-1.0.9.zip` (SHA-256 `f9f24e5cda7502c0c91c8c1181c401840a385acebebae6da0d55b4e96d9cf6b1`, 67,296 bytes), marked Latest. Both apps share 1.0.9/build 9; the bucket serves `latest.json` and `windows-latest.json` at build 9 (macOS ZIP `861887aa1d1a0ab14edfd03c337e3d47853e60f829762e20d3f35692414797ea`, 2,248,945 bytes). Verified: the downloaded assets hash to the local packages, both manifests fetched from the bucket verify against their ZIPs, the DMG mounts with 1.0.9 / 9 / `com.newton.prisma` and the icon, the update ZIP extracts with 1.0.9 / 9, and the installed app reports 15 orbs including Freebuff.
- **v1.0.11 released (Claude Desktop).** Tag `v1.0.11` points at `b42596b` on `origin/main`. One GitHub release carries `Prisma-1.0.11.dmg` (SHA-256 `94298af7afc6e2ead218faf347c9142661df8561fdcc884d8caaef0dd40b86b0`, 2,381,988 bytes) and `Prisma-Windows-1.0.11.zip` (SHA-256 `ff680a633aa1894216f944bab1267363c3d4915fb5b16aef68ce486448e9ca3f`, 67,817 bytes), marked Latest. Both apps share 1.0.11/build 11; the bucket serves `latest.json` and `windows-latest.json` at build 11 (macOS ZIP `3bf2b7f5c40aa9671cbe267b8f9919a15dc3daf00cad9a193c3ecc762d60de44`, 2,299,687 bytes). Verified: the downloaded GitHub assets hash to the local packages, both signed manifests fetched from the bucket verify against their ZIPs, the DMG mounts with 1.0.11 / 11 and the plugin scripts, the Windows ZIP extracts with `VERSION = '1.0.11'` / `BUILD = 11`, and `~/Applications/Prisma.app` installed from the update ZIP runs on 1.0.11 / 11.
- **v1.0.10 released (Freebuff fixes + global `<ForPrisma>` rules).** Tag `v1.0.10` points at `9a6b107` on `origin/main`. One GitHub release carries `Prisma-1.0.10.dmg` (SHA-256 `ff57aa4eeaf36fb3089cd33cb9e29c16dab134477cb08cd3178c040284189232`, 2,367,070 bytes) and `Prisma-Windows-1.0.10.zip` (SHA-256 `1859818b44bb714f0d10906a3cd3de5454cdfb68a99573f01da5072fcb111794`, 67,298 bytes), marked Latest. Both apps share 1.0.10/build 10; the bucket serves `latest.json` and `windows-latest.json` at build 10 (macOS ZIP `734f582100ca8ebf7b9046eeccfe72952943017f75d2a84efd370724e5136a9b`, 2,283,638 bytes). Verified: the downloaded GitHub assets hash to the local packages, both manifests fetched from the bucket verify their Ed25519 signatures against the downloaded bucket ZIPs, the DMG mounts with 1.0.10 / 10 / `com.newton.prisma` and `Prisma.icns`, the macOS update ZIP extracts with 1.0.10 / 10, and `~/Applications/Prisma.app` installed from the bucket ZIP runs on 1.0.10 / 10 with 14 panels, `displayMode = all` and `singleOrbCenter = {1637.5, 68}`.
- **GitHub Actions is blocked by a billing lock.** The Windows workflow fails before running any step ("The job was not started because your account is locked due to a billing issue"). Releases are still published manually with `tools/publicar.sh`; resolve the billing issue to get green checks again.
- **Claude Desktop integration written and verified (2026-12-18, shipped in 1.0.11).** The Code tab of the Claude desktop app now gets orbs, voice and click-to-focus through the existing Claude Code plugin; see the section below. `README.md`, `docs/orb-and-sessions.md` and `docs/roadmap.md` are updated.
- **Documentation audited (2026-11-30).** `README.md`, `docs/roadmap.md`, `docs/performance-2026-11-17.md` and its JSON data, `docs/windows.md`, `docs/orb-and-sessions.md`, the performance and icon tool READMEs, and this handoff reflect 1.0.10, the completed 24-hour observation, the display modes, the generated icon, the Freebuff fixes and the remaining Windows/CI work. The final documentation commit leaves the tree clean.
- **Freebuff integrated (2026-11-30, released in 1.0.9) and fixed in 1.0.10.** `AgentKind.freebuff`, `FreebuffSessions.swift` and the `freebuffTheme` palette; 1.0.10 fixes reading real `blocks` replies, incremental reading of large `log.jsonl` lines, orb/focus stability, and installing `<ForPrisma>` instructions in `~/.AGENTS.md` / `~/.claude.md`. See the sections below.
- **Tests pass:** Swift (motion, display modes and drag clamping, themes, activity scale, window detection for Claude Code, Claude Desktop, OpenCode, Muse Code and Antigravity, desktop session records, Codex monitor and `thread-writer-locks` `flock` check, agent connections including Muse Code, Antigravity and Freebuff, Freebuff chat parsing, update manifest signature and SHA-256), icon (`iconutil`, ten sizes, bundle wiring), Python (hooks including >120 KB Codex transcripts under `pipefail` and desktop source detection; Windows app, speech watchdogs/mixer reset, orb renderer, layer packing, agent connections and signed updates, 69 tests), Node (OpenCode flow). Commands are in [section 8.1](orb-and-sessions.md#81-automated-tests) of the reference.

## 2. What was done

### Claude Desktop Code sessions (2026-12-18, released in 1.0.11)

- **Why.** The user asked whether Prisma could cover the Claude apps installed on the Mac, not only the CLIs. Feasibility came first: only the **Code** tab runs a local Claude Code process. **Cowork** runs inside the app's virtual machine, whose `127.0.0.1` is not the Mac's, so its hooks can never reach Prisma; the plain **chat** has no hooks (an MCP server is its only extension point, and the model would have to call it).
- **How.** The Claude Code plugin and the `~/.claude/CLAUDE.md` instructions already apply to the Code tab, because the app launches its own `claude` with `--setting-sources=user,project,local`; the work was to tag those sessions as a distinct source. `ClaudeDesktopWindows.swift` recognises the app's binary by path (`~/Library/Application Support/Claude/claude-code…`, both the versioned folder and `claude-code-fixed`) and keeps only processes that name their session (`--session-id=<uuid>` or `--resume=<uuid>`), so the app's probes and warm-up runs (no session id, `disableAllHooks`) never create ghost orbs. `on_turn.sh` / `on_stop.sh` report `claude-desktop` when `CLAUDE_CODE_ENTRYPOINT=claude-desktop` or `CLAUDE_CODE_DESKTOP_APP_VERSION` is set, falling back to the binary path; `AppDelegate` also treats a `claude-code` event whose pid is one of those processes as desktop, which covers hooks installed before this change.
- **UI.** Source label **Claude Desktop**, its own halo palette (`claudeDesktopTheme`, Amatista by default) in **Ajustes → Colores del halo**, title from the app's own records (`ClaudeDesktopSessions.swift` reads `claude-code-sessions/<account>/<org>/local_*.json`, which tie the app's `local_…` id to the Claude Code session id), and clicking the orb activates the app and opens `claude://code/continue?session=<local id>`.
- **Verified live (2026-12-18, desktop app 19.9903.1).** `claude://code/new?q=…&folder=…` opened a Code session; its transcript held `hook_success` records for Prisma's `SessionStart` and `Stop` despite the probe's `disableAllHooks`; the hook reported `claude-desktop` and `hook.log` recorded the spoken notice. The orb appeared with the session title, the **Claude Desktop** label and the amethyst halo; the settings row shows the palette; clicking the orb brought `com.anthropic.claudefordesktop` to the front and reopened the session; the orb left when the app quit.
- **Tests.** `tests/test_agent_windows.swift` covers the binary paths, the session flags and the probe exclusion; `tests/test_claude_desktop_sessions.swift` the records; `tests/test_session_metadata.swift` the title fallback; `tests/test_agent_process_snapshot.swift` the extra path; `tests/test_claude_hooks.py` and `tests/test_thinking_hooks.py` the source detection (with a fake `ps`); `check.sh` runs them all and the full suite passes.
- **Pending.** The app decides which binary each session runs and can change its flags, so detection relies on the session id and the path. Desktop sessions use the cached plugin copy, so a new hook script reaches them only after **Ajustes → Agentes → Reconectar** on Claude Code (until then the process path still identifies them). Windows has no Claude Desktop integration.

### Freebuff fixes and `<ForPrisma>` rules (2026-11-30, released in 1.0.10)

- **Why.** Testing against a real Freebuff 0.2.38 session showed missing `<ForPrisma>` summaries and erratic orb/speech behaviour.
- **Root causes found.**
  1. Freebuff stores real `ai` responses in `blocks` (leaving `content` empty); older system notices (`sys-…`) were the only entries with `content`, so Prisma ignored real replies and read stale system strings or nothing.
  2. Single `log.jsonl` lines reach 35–82 KB (`Start agent` / `End agent` payloads), breaking the 16 KB `tail` read and dropping `pid` / `working` mid-turn.
  3. Idle `[chat-runtime] Freebuff session over` lines and `[send-message]` error/abort lines misclassified turn state, and `Main prompt finished` is logged slightly before `chat-messages.json` finishes flushing.
  4. `AppDelegate.updateFreebuffChats` called `ensureSession` and updated `orbActivity` every 2 s even while idle (stealing focus in **Un solo orbe** and refreshing metadata continuously), and spoke historical turns when Prisma launched or when reopening a chat.
  5. Freebuff 0.2.38 actually reads user-wide instructions from `~/.agents.md` or `~/.claude.md` (first existing file, case-insensitive), neither of which was installed.
- **Fixes shipped in 1.0.10.**
  - `FreebuffSessions.swift`: incremental `LogReader` (4 MB initial window, line remainder buffer), `isTurnFailure` + working-only `Freebuff session over` handling, `Reply.pending`/`.silent`/`.text` waiting for `isComplete != false` and `turnStartedAt - 5 s`, skipping `sys-`/`divider-` and `reasoning` blocks, splitting runs across tool/ask-user blocks, ignoring fenced/inline code examples in `forPrismaBlock`, and `leadParagraph` + `cleanForVoice` fallback.
  - `AppDelegate.swift`: skips Freebuff directory scanning when `freebuff.disabled` exists; checks `FreebuffSessions.processIsAlive(pid)` before applying; ensures session and updates `orbActivity` only on creation/chat-switch/thinking transitions; resolves folder via `OpenCodeWindows.workingDirectory(of:)`; guards against speaking stale history with `freebuffFirstSeen`; retries `.pending` replies every 0.5 s (`speakFreebuffReply`, up to 16 attempts / 8 s).
  - `AgentConnections.swift`, `SettingsView.swift`, `install.sh`: `AgentPaths.freebuffAgents` resolves existing `~/.agents.md` or `~/.claude.md` (or defaults to `~/.AGENTS.md`), `install(.freebuff)` stages resources and appends `<ForPrisma>` (returning a warning to restart open Freebuff windows), `remove(.freebuff)` removes only the Prisma block, `status` reports `.incomplete` (*Falta: instrucciones*) until installed, `SettingsView` footnotes reflect the rules install, and `install.sh` installs the block when Freebuff is present.
- **Verified.** Expanded `tests/test_freebuff_sessions.swift` and `tests/test_agent_connections.swift` (`testFreebuff`); full `bash tools/performance/check.sh` passed before tagging `v1.0.10`. Ran a live `FREEBUFF_CONFIG_DIR` fixture proving silent startup on old turns, stable thinking orb across >36 KB log lines, `isComplete: false` → `true` retry speaking `<ForPrisma>` via `edge_tts`, and clean orb removal on CLI exit; connected Freebuff locally (`~/.AGENTS.md` created, status `Conectado (historial local)`); installed the packaged 1.0.10 / 10 build to `~/Applications/Prisma.app` (14 panels, `displayMode = all`, `singleOrbCenter` intact).
- **Pending.** Freebuff in-turn `ask_user` / permission prompts (P1).

### Freebuff integration (2026-11-30, 1.0.9 baseline)

- **Why.** The user asked for Freebuff, the free build of Codebuff they run in the terminal, to appear in **Ajustes → Agentes** and give orbs and voice like the other five agents.
- **Research.** Freebuff has no user-installable lifecycle hooks; its docs and the published third-party integrations all poll its files. It keeps one folder per conversation at `<config>/projects/<project>/chats/<id>/`, where `<config>` is `FREEBUFF_CONFIG_DIR` when absolute or `~/.config/manicode`: `log.jsonl` (turn markers plus the CLI's own `pid` on every line), `chat-messages.json` (the transcript) and `run-state.json`. A turn runs from `[send-message]` / `Start agent …` to `Main prompt finished`, `[response interrupted]` or `[chat-runtime] Freebuff session over`.
- **macOS.** `FreebuffSessions.swift` resolves the config root, keeps chats touched in the last 12 hours whose pid is alive, parses only the 16 KB tail of each `log.jsonl` (markers compared by position, so a subagent step after the finish does not revive a finished turn) and extracts the last `ai`/`assistant`/`agent` message. The 2 s monitor queue reads them and `AppDelegate.updateFreebuffChats` gives each pid `freebuff:<pid>` with the project folder as its title; the orb thinks between markers, and each new finish marker queues the spoken text through the same `handleSpeak` the HTTP API uses. Because Freebuff is never asked for a `<ForPrisma>` block, the spoken text is the block when present and otherwise the first two sentences capped at 320 characters; reading a whole answer aloud would take minutes. The orb leaves with the CLI process. **Desconectar** writes `<support>/freebuff.disabled` and the monitor closes its orbs; **Conectar** removes it. No Freebuff file is written.
- **Ajustes.** `AgentKind.freebuff` (no install: connecting only clears the disabled switch), window-owned session with hover name and click-to-focus, and the `freebuffTheme` palette (default Océano). The local-server note and the Agentes footer explain that Freebuff needs no plugin.
- **Verified.** `tests/test_freebuff_sessions.swift` covers the config root, marker order, live versus old chat folders, transcript reading, `<ForPrisma>` preference and the sentence cap; `check.sh` compiles and runs it and the whole suite passes. Live: with the new build installed, Prisma showed 15 orbs with Freebuff connected, 14 after writing the disabled switch and 15 again after removing it (the extra orb is this very Freebuff session). A fixture chat under a temporary `FREEBUFF_CONFIG_DIR` (recipe in [section 8.3](orb-and-sessions.md#83-in-the-real-app)) then proved the turn lifecycle: the first new finish marker spoke, repeating it stayed silent, and a new turn spoke again, each measured by the ducking dip in the system volume and its restoration.
- **Pending.** Questions and permission prompts are not announced: Freebuff writes no hook and its log does not record them. Windows has no Freebuff integration. The chat layout is an internal file format and can change between Freebuff releases.

### App icon (2026-11-30)

- Added `app/Prisma.icns`, generated from the real `SiriLiquidGlassOrbView` by `tools/icon-renderer/` instead of a hand-drawn asset. The master is a 1024×1024 PNG with the resting orb on a dark squircle on Apple's 824/1024 grid; `make-icns.sh` builds every `iconutil` size and refreshes `docs/prisma-icon.png`.
- The icon uses the **Prisma Original** palette while waiting: the amber-and-sapphire aura reads as a prism splitting light. The single orb's Sinergia palette remains a display-mode option.
- `app/Info.plist` declares `CFBundleIconFile` and `app/build.sh` copies the icon into `Contents/Resources`, so Finder, Spotlight and the app switcher show it.
- **Ajustes** now opens with the bundle icon, the app name, the tagline and the version. The README header uses the icon instead of the ◈ glyph.
- `tests/test_icon.sh` verifies the icns, its ten sizes, the plist/build wiring and the README preview; `check.sh` runs it and compiles the renderer to a 1024×1024 PNG.
- Verified: `NSWorkspace.icon(forFile:)` resolves the bundle icon and `Bundle.image(forResource: "Prisma")` returns it; the Settings header renders at 52 pt. The app remains in **Orbes visibles**; the 1.0.8 release is recorded above.

### Session display modes (2026-11-30)

- Added `OrbDisplayMode` (`all`, `hidden`, `single`) and `DisplayModeShortcut` in `OrbDisplayMode.swift`, persisted by `SettingsStore` (`displayMode`, `displayModeShortcut`).
- Global **⌃⌥V** cycles the modes; the menu bar item shows the current mode and **Ajustes → Visualización** selects it directly.
- **Orbes ocultos** suppresses every orb, including thinking and speech, while voice keeps working. `OverlayController.allowsVisibility` gates `show()`.
- **Un solo orbe** shows the speaking session, otherwise the most recently active thinking session, otherwise the most recently active session, centred at the configured position. Clicking it switches to **Orbes visibles**.
- The single orb can be dragged anywhere on any connected screen. `OverlayPanel` separates a click from a drag with a 4 pt threshold, `OrbPlacement.clampedCenter` keeps it inside the nearest screen, and `SettingsStore.singleOrbCenter` persists the screen-space centre. **Ajustes → Visualización → Restablecer posición** clears it.
- Added the **Sinergia** palette (`HaloTheme.sinergia`, lime and turquoise) as the single orb's default, selectable independently from the per-agent palettes with `SettingsStore.singleTheme` in **Ajustes → Colores del halo**. `OverlayController.isRepresentative` swaps the orb to that palette.
- `SessionOrbRepresentative.pick` is pure and covered by `tests/test_display_mode.swift`; the motion test now compiles `OrbDisplayMode.swift` and checks the eleven themes.
- Verified live with 13 sessions: **Orbes visibles** shows 13 panels, **Orbes ocultos** shows 0, and **Un solo orbe** shows 1. Clicking the single orb switched to **Orbes visibles** and deployed all 13; **⌃⌥V** cycled all → hidden → single → all. Dragged the single orb from the right edge to the centre, confirmed the stored centre survived a relaunch and that switching modes returned it to the same spot; **Restablecer posición** moved it back to the configured right edge.
- Built and installed locally; released as 1.0.8 (build 8). See the release entry above.

### Codex session `01a19592-8739-7d53-89e1-7398f62ddfd2` (resume with `codex resume 01a19592-8739-7d53-89e1-7398f62ddfd2`)

- Thinking mode: the orb appears when a prompt is sent and turns into the voice orb for the reply. Codex first, then Claude Code and OpenCode.
- Shell and orbs:
  - Circular container, made smaller, halos centred.
  - Droplet-like entrance and exit.
  - Dark interior while thinking.
- One persistent orb per Codex session, in a row, with replies spoken in order. Open `codex resume <id>` clients are detected by process.
- Waiting state, after many iterations (constellation, light flower, droplet, aurora, a blue ribbon from a reference image, then folds inspired by a Dribbble shot). The colours follow the voice palette.

### Claude Code session `4825ad45-2a1c-4ee0-ac81-1abdb7ea98f7`

1. **One beam across states.**
   - Problem: transitions interpolated points between unrelated shapes, so the ring flipped and knotted when opening, and colours and backgrounds cross-faded.
   - Fix: a single centre line whose bend goes from the horizon arc to a closed loop. Colours are attached to the beam, the loop ends fade before parting, and the background changes in step with the bend. Pose changes use a quintic Hermite blend that keeps momentum through interruptions.
2. **True 60 fps.** `minimumInterval: 1/60` was skipping about every other frame (31–38 fps measured). It now uses 1/90 for motion and 1/36 for waiting. The audio level no longer triggers redraws.
3. **Performance.**
   - The glass blur is no longer resized every frame.
   - Unused layers leave the view tree.
   - Gradients animate opacity instead of colours.
   - Two canvases were merged.
   - Result: CPU with 7 orbs went from about 44 % to 25–29 %.
4. **Sliding row.** Neighbours slide when an orb arrives or leaves (`CADisplayLink`, 60 Hz measured). The row stays on one screen (`rowScreen`).
5. **Session orbs for Claude Code and OpenCode.**
   - Each window has an orb.
   - Claude Code: hooks report the window process; `/clear` and `/resume` keep the orb in place; Escape is noticed in the transcript.
   - OpenCode: windows are found by process scan and matched by folder, because its plugin runs in a shared service.
### OpenCode session (2026-11-01)

1. **Compact inactive vs. active session orbs and translucent glass.**
   - Waiting orbs rest in a compact state (scale `0.34`, ~67 pt diameter, 78 pt slot, 50 % opacity) with a softened backdrop blur and translucent smoked-glass interior so the menu bar and windows behind them remain readable.
   - When a specific orb is thinking, speaking, or hovered by the pointer (`NSEvent` global/local monitors + hit-testing on the orb circle), only that orb smoothly expands to its active size (scale `0.50`, ~99 pt diameter, 110 pt slot, 95 % opacity) while its neighbours slide 16 pt aside.
2. **Ten halo colour themes per agent.**
   - Added `HaloTheme` (`prisma`, `aurora`, `oceano`, `nebula`, `solar`, `amatista`, `esmeralda`, `artico`, `atardecer`, `platino`), recolouring the bloom, spectral bands, core filament, closed-loop stops, waiting ambient glow and outer aura across all three states.
   - Added independent selectors and interactive colour swatches in **Ajustes → Color del halo por agente** (`codexTheme`, `claudeTheme`, `openCodeTheme`).
3. **Click an orb to focus its terminal.**
   - `CodexSessionsMonitor.resumedSessionPIDs` records the process ID for `codex resume` sessions alongside Claude Code and OpenCode window processes.
   - While hovered, only that orb's panel enables mouse hit-testing (`setInteractive(true)`). Clicking the orb resolves its controlling TTY (`proc_pidinfo` + `devname`) and activates the exact window and tab in `Terminal.app` or `iTerm2` (`NSAppleEventsUsageDescription` in `app/Info.plist`).
4. **Fused hover info chip (`OrbInfoBadgeView`).**
   - While hovered (and when `settings.showHoverInfo` is enabled in **Ajustes → Animación → Mostrar información de la sesión al pasar el cursor**), a liquid-glass chip unfolds directly fused to the orb without separating (`hoverBadge` `SmoothBlend`, 14 pt inner breathing margin from the orb rim).
   - Displays the session title on top (`~/.codex/session_index.jsonl` `thread_name`, Claude Code transcript summary/title, or OpenCode project folder) and the agent indicator + name below, left-aligned in a Consolas-style monospaced font.
5. **Vertical side columns, multi-display selection and global hotkeys.**
   - Added `.left` (`Izquierda al centro (Columna)`) and `.right` (`Derecha al centro (Columna)`) vertical column layouts alongside `.top`, `.bottom`, `.center` and `.corner`.
   - Added Carbon global hotkeys (`RegisterEventHotKey`, no Accessibility permission required): `⌃⌥P` (`PositionShortcut`) to cycle orb positions smoothly, and `⌃⌥M` (`ScreenShortcut`) to send the orbs to the next connected display, plus explicit display selection in **Ajustes → Animación → Pantalla** (`targetDisplay`).

### 1.0.1 session (2026-11-04, evening): phantom OpenCode orbs

1. **Diagnosis.** The app was healthy; three unclickable OpenCode orbs were orphan sessions from one-shot `opencode run` model tests (19:16, from a Claude Code scratchpad; two failed with a provider quota error, one succeeded). The runs die with SIGTERM ~15 ms after the turn, so no completion event reached the plugin and the orbs stayed thinking forever; the 20 s orphan reap skips thinking orbs (`canHandOver`). The three were ended live with `POST /session/end` using the real session ids from `session_v2` in `~/.local/share/opencode/opencode.db`.
2. **Fixes.**
   - `AppDelegate.updateOpenCodeWindows`: an OpenCode orphan with no window process also leaves after 15 minutes of silence regardless of state (speech still delays the close; a returning client gets a fresh orb).
   - `plugin/opencode/prisma.ts`: subscribes to `session.error` (present in OpenCode 2.2.5, previously uncovered) and treats it like a failure → `Interrupt`.
3. **Deployed.** App rebuilt and reinstalled (running build has the fix); plugin copied to `~/.config/opencode/plugins/` and `opencode reload` run. `tests/test_opencode_flow.mjs` passes. Verified live: 2 orbs for 2 real windows (an OpenCode TUI and a Claude Code TUI). The Claude marketplace still points at the repository and `plugin-dist` does not exist; harmless, pressing **Reconectar** in Ajustes would restage it.

### 1.0.1 session (2026-11-04)

1. **Connect agents from Ajustes.**
   - New `AgentConnections.swift`: `AgentConnector` (observable) and `AgentInstaller` (status, install, remove) for Codex, Claude Code and OpenCode.
   - `SettingsView.swift` gained the **Agentes** section: status dot, detail, **Conectar** / **Reconectar** / **Desconectar**, a `jq` warning, and connection warnings.
   - `app/build.sh` now copies `plugin/`, `.agents/` and `.claude-plugin/` into `Contents/Resources/plugin-dist`, so the DMG does not need the repository.
   - The app stages those files in `~/Library/Application Support/Prisma/plugin-dist`, copies `on_stop.sh` and `on_turn.sh` to the support folder, and points both marketplaces at that copy.
   - Codex: merges seven hook events into `~/.codex/hooks.json`, keeps other hooks, adds the instruction block to `~/.codex/AGENTS.md`, installs the plugin, and trusts the hook hashes through `codex app-server`. Claude Code: registers the marketplace, installs and enables the plugin, and adds the block to `~/.claude/CLAUDE.md`. OpenCode: copies the plugin and skill, then reloads.
   - Detection is lenient: a Prisma marketplace installed from the repository also counts as connected.
2. **Tests.** `tests/test_agent_connections.swift` covers the hook merge and idempotency, disconnect, instruction blocks, OpenCode files, status detection and missing CLIs. An isolated-HOME end-to-end run installed and removed all three agents with the real CLIs.
3. **Scope note: local sessions only.** Ajustes and the README, Windows guide and LEEME now state that the integrations cover local sessions on the machine where they are installed; cloud or remote sessions do not run these hooks or this plugin. The desktop apps were not exercised, so Codex Desktop, Claude Code Desktop and OpenCode Desktop remain unvalidated; local desktop sessions read the same configuration, but no Desktop session has been verified with Prisma.

### Windows 1.0.1 session (2026-11-04)

1. **Agent connections in Ajustes.**
   - New `windows/agents.py`: status, connect and disconnect for Codex, Claude Code and OpenCode, plus `ensure_support()` to copy the runtime and stage `plugin/` under `%LOCALAPPDATA%\Prisma\plugin-dist`.
   - Codex: merges `Stop`, `PreToolUse` and `PermissionRequest` hooks, keeps unrelated hooks, backs up the file, appends the instruction block and trusts the hashes through two batched `codex app-server` sessions. Failure only produces a warning; Codex can still ask for approval.
   - Claude Code: merges the same hooks into `settings.json`, appends the block to `CLAUDE.md` and removes only Prisma's changes on disconnect.
   - OpenCode: copies `plugins\prisma.ts` and `skills\prisma\SKILL.md`, compares the installed plugin with the staged copy and runs `opencode reload` when the CLI is available.
   - The installer now calls `agents.connect()` for the agents it detects instead of duplicating hook logic. `windows/common.py` exposes `VERSION = '1.0.1'`, used by `/health` and the settings footer.
2. **Windows UI.** `windows/app.py` gained an **Agentes** section with status dots, details, **Conectar** / **Reconectar** / **Desconectar**, warnings, a background worker and an `agent-done` event. The dialog stays responsive while Codex is trusted.
3. **Packaging.** `windows/LEEME.txt`, `windows/install.cmd` and `tools/package-windows.sh` produce `dist/Prisma-Windows-1.0.1.zip` with the `Prisma` folder, `Instalar Prisma.cmd`, `windows/` and `plugin/`. `dist/` is ignored by git.
4. **Tests.** `tests/test_windows.py` now covers Codex merge/idempotency/backup/removal, instruction blocks, Claude and OpenCode round trips, missing CLI, staged runtime, the two-session trust protocol with a fake app server, and the UI worker. A simulated install from the generated ZIP with isolated `CODEX_HOME` and `CLAUDE_CONFIG_DIR` and the real Codex and Claude CLIs ended with both connected before cleanup. The real Codex trust path was also checked against Codex 0.166.0 with a temporary `CODEX_HOME`.
5. **Pending validation.** None of this has run on real Windows yet. Check the installer and `Instalar Prisma.cmd`, the tray and Ajustes layout, the three agent connections, Codex trust, and voice playback before calling Windows 1.0.1 stable.

### Windows orb session (2026-11-05)

1. **Why.** A Windows user's screenshot showed the old Tk orb: five flat concentric circles inside a grey square. The square was `-transparentcolor` failing on antialiased edges and the circles were the placeholder animation.
2. **New renderer.** `windows/orb.py` ports `PrismaBeam` and `SiriLiquidGlassOrbView` to Pillow: curved beam geometry, conic palette, bloom/spectrum/core light, smoked glass, lower voice glass, rim, sheen, aura and idle glow. 220×220 canvas, 198 px orb, shown at 180×180. Ten macOS halo palettes with `prisma` as the default; **Ajustes → Color del halo**.
3. **Transparency.** `windows/overlay.py` replaces the Tk canvas with a Win32 layered popup that paints premultiplied BGRA through `UpdateLayeredWindow`, so edges and the halo blend with the desktop and clicks pass through. No key colour, no grey square, no taskbar entry.
4. **Motion.** `OrbAnimator` follows macOS `stateChanged`: 1.05 s to the voice pose, 1.4 s back, smoothstep. Aura and idle glow scale their alpha continuously, and the moving light crossfades between the loop and voice paths around voice 0.06 instead of swapping in one frame; regression tests check that the handoffs at 0.001, 0.06 and 1.0 do not jump.
5. **Cost.** About 13 ms per idle frame and 15 ms per voice frame at 30 fps, measured on this Mac; the crossfade frames cost about 29 ms.
6. **Pending validation.** All of it needs a real Windows machine: layered-window composition, DPI scaling, placement, click-through, the tray menu and the actual look next to the macOS orb.

### Updater session (2026-11-04)

1. **Bucket updater adapted from IconicOS Studio.** New `UpdateCore` (manifest, Ed25519 signature, SHA-256), `UpdateSigner` (keychain key, sign and verify), `Updater.swift` (ephemeral URLSession, manifest check, download, signature/size/hash/bundle check, installer script) and tests. `Package.swift` gains the three targets; `app/Info.plist` gains `PrismaUpdatesEnabled`.
2. **App integration.** The updater checks at launch and every six hours, shows a banner in **Ajustes**, and adds **Buscar actualizaciones…** / **Actualizar a la versión X…** to the menu bar. It stays disabled in the development copy next to `Package.swift`; `PRISMA_ACTUALIZACIONES_URL` and `PRISMA_APP_SUPPORT` exist for local tests.
3. **Publishing.** `app/empaquetar.sh` produces the macOS `dist/Prisma-<version>.zip` and `.dmg`; the shared `tools/publicar.sh` builds and verifies both platforms, signs `latest.json` and `windows-latest.json`, creates one GitHub release with the DMG and the Windows ZIP, and uploads both ZIPs and manifests to `prisma-updates`. `app/verificar_paquete.py` blocks credentials in the public package.
4. **Verified and published.** 1.0.1 → 1.0.2 update and reopen; tampered manifest rejected; wrong `CFBundleIdentifier` rejected; read-only location rejected; corrupted ZIP rejected (`el archivo descargado no coincide con la versión publicada`, installed version stayed 1.0.2); package signature and `codesign --verify --deep --strict` pass. The bucket is created, the 1.0.2 DMG and manifest are published, and the real 1.0.2 app in `~/Applications` reports `al día`. All local test apps, servers and temporary folders were removed afterwards. Pending: the full step-9 checklist on another Mac and with a non-admin account, and a real 1.0.2 → next-version update (the first updater version could only be installed by hand).

### Windows updater session (2026-11-05)

1. **Why.** The macOS app had the bucket updater; the Windows app had no update path at all. Windows now checks a separate `windows-latest.json` so macOS and Windows builds can advance independently, using the same Ed25519 key and the same signed text layout as `UpdateManifest`.
2. **Verification.** `windows/updater.py` implements RFC 8032 verification in pure Python, so no compiled crypto dependency is needed. It also checks the manifest field types and paths, the ZIP size and SHA-256, and the `VERSION`/`BUILD` inside the staged `common.py`; extraction rejects traversal, absolute paths, symlinks, encrypted entries and oversized archives.
3. **Install.** The app downloads into `%TEMP%`, prepares and verifies the package, then launches `windows/update_helper.py` with pythonw and exits. The helper waits up to 60 s for the app PID, replaces the `*.py` runtime, `requirements.txt` only when it changed, and `plugin-dist/plugin`; it leaves settings, the venv, voices and logs alone. A failed requirements install restores the previous runtime. It then retries opening `app.py` and logs every step to `prisma.log`.
4. **UI.** Automatic checks run at launch and every six hours. **Ajustes → Actualizaciones** shows the current build, the available notes, progress and a retry button; the tray menu changes to **Actualizar a la versión X…**. Installation is deferred with `Espera a que Prisma termine de hablar.` while speech is active. `/health` now includes `build`.
5. **Publishing.** The Windows ZIP is part of the shared release now: `tools/publicar.sh` requires matching versions and builds, a clean pushed branch and a build greater than both published manifests, runs `tools/package-windows.sh`, signs with the macOS `UpdateSigner`, uploads `windows/versiones/<version>/Prisma-Windows-<version>.zip` and writes `windows-latest.json` last. The old per-platform publishers were removed.
6. **Tests.** 48 Python tests pass, including the real signature over a fixture signed by `UpdateSigner`, tampering of every signed field, wrong types and paths, download size/progress, zip-slip and absolute paths, version/build mismatch, runtime replacement and rollback, and the existing orb and agent suites.
7. **First updater version.** 1.0.2 and earlier cannot update themselves: install 1.0.3 by hand once, and later builds update in place. The real Windows install/replace/reopen path still needs a Windows machine.
8. **Published and verified.** The bucket serves `windows-latest.json` with build 3 and a valid signature (checked both with the app's verifier and `UpdateSigner verificar`); the public ZIP size and SHA-256 match the manifest; and it contains `updater.py`, `update_helper.py` and `VERSION = '1.0.3'` / `BUILD = 3`. The Windows release was later marked Latest at the user's request, so the badge follows the most recently published release instead of staying with macOS; macOS `latest.json` remains at build 2. Remaining: the real replace/reopen test on Windows, with 1.0.3 installed by hand and a later build published.

### Unified release session (2026-11-05)

1. **Why.** The user asked for one release per version carrying both platforms, so the download page, the version number and the publishing flow stop being per-platform.
2. **Versioning.** macOS `CFBundleShortVersionString` / `CFBundleVersion` in `app/Info.plist` and Windows `VERSION` / `BUILD` in `windows/common.py` are now 1.0.4 / 4 on both sides. macOS skips 1.0.3 on purpose; the updaters compare builds (2 and 3 to 4), so every installed app receives it.
3. **Shared publisher.** `tools/publicar.sh` builds `app/empaquetar.sh` and `tools/package-windows.sh`, runs `app/verificar_paquete.py`, signs `latest.json` and `windows-latest.json`, creates one GitHub release with the DMG and the Windows ZIP marked Latest, uploads both packages and then both manifests, and verifies the published copies. It refuses to run when the versions or builds differ, the branch is dirty or unpushed, or the build is not greater than both published manifests. `app/publicar.sh` and `tools/publicar-windows.sh` were removed.
4. **Verified.** Independent checks: the app's pure-Python verifier accepts both manifests, sizes and SHA-256 match (`f152ec8e…` for the macOS ZIP, `eec50145…` for the Windows ZIP), the GitHub asset digest for the Windows ZIP equals the bucket hash, the macOS ZIP carries 1.0.4 / build 4 and `com.newton.prisma`, the Windows ZIP carries `VERSION = '1.0.4'` / `BUILD = 4` plus the updater files, and `v1.0.4` is the repository's Latest with both assets.
5. **Pending.** The real Windows install/replace/reopen path still needs a Windows machine; the macOS 1.0.2 installed here can exercise the 1.0.2 → 1.0.4 update on its next check.

### Muse Code and Antigravity session (2026-11-05)

1. **Why.** The user asked to integrate Muse Code CLI (Meta) and Antigravity CLI (Google) like the existing agents: orbs, thinking state, spoken replies, questions, and connect/disconnect from Ajustes on both platforms.
2. **Research.** Muse Code 1.4 and Antigravity CLI 1.3 are installed on this Mac. Their hook mechanisms were verified live: Muse Code user hooks live in the `hooks` block of `$XDG_CONFIG_HOME/muse/settings.json` (or `~/.config/muse/settings.json`), accept `statusMessage`, and reject a synchronous `Interrupt` hook (`async: true` required); its payload is Claude-compatible (`hook_event_name`, `session_id`, `cwd`, `transcript_path`, `last_assistant_message`), and user rules load from `$XDG_CONFIG_HOME/muse/AGENTS.md`. Antigravity hooks live in the global `~/.gemini/config/hooks.json` (named entries; `PreToolUse` groups have matchers; other events take bare handler lists) and payloads are camelCase (`conversationId`, `transcriptPath`, `workspacePaths`) with no message field; the reply is the last `MODEL`/`PLANNER_RESPONSE` line of `brain/<id>/.system_generated/logs/transcript_full.jsonl`. An Antigravity `PreToolUse` that answers `{}` denies the tool, so the hook answers `{"decision":"allow"}`.
3. **macOS.** `AgentKind` gained `muse` and `antigravity`; `AgentPaths` resolves the Muse config directory and the Antigravity customization directory; the installer merges only its entries (first-change `.prisma-backup`, `schema_version` preserved, files removed when nothing else was in them) and appends the `<ForPrisma>` block to both rules files. `MuseWindows` and `AntigravityWindows` detect open windows (excluding one-shot and non-chat subcommands) and provide window orbs like Claude Code; `AppDelegate` treats both sources as window-owned sessions, gained hover names, and per-agent halo themes (`museTheme`, `antigravityTheme`, defaults nebula and esmeralda). `on_turn.sh` and `on_stop.sh` read both key spellings, pass the source explicitly, walk to the agent process for the `pid`, and send the Antigravity workspace as the orb folder.
4. **Windows.** `agents.py` gained Muse Code (`%USERPROFILE%\.config\muse\settings.json` with `schema_version`) and Antigravity (`%USERPROFILE%\.gemini\config\hooks.json` named entry) status, connect and disconnect; `hook.py` accepts `source` / `event` arguments, normalizes Antigravity payloads and skips speech on an errored Antigravity stop; `common.transcript_text` reads Antigravity transcripts; `install.py` and the Ajustes fallback list include both agents. `install.sh` connects both on macOS.
5. **Verified.** Swift tests: agent connections (Muse merge/idempotency/removal/backups, Antigravity named-entry preservation, always-`allow` gate) and window detection for both; Python: 63 tests including a new `test_muse_antigravity_hooks.py` that exercises session lifecycle, Stop speech, stale-reply rejection, questions, the `allow` decision and the errored-stop silence, plus Windows merge/removal/transcript tests. Live on this Mac: `install.sh` connected both agents, a real `muse exec` echo run and a real `agy -p` run fired the hooks through the installed app (the Antigravity model even replied with its `<ForPrisma>` block), and short simulated sessions produced the thinking state and speech.
6. **Pending.** A real Muse Code model run could not be exercised here (the account returns a billing error), so its interactive TUI, question tool and interrupt path are only covered through captured payloads and the echo provider. Antigravity's `ask_question` was exercised in headless mode, where the question is auto-skipped, so its interactive answer flow still needs a live session. The Windows side and the focus-click behavior for the new orbs have not been tested either. Committed as `8a0b975` (docs `07502c9`, version bump `69d5232`); released as `v1.0.5`.

### v1.0.6 session (2026-11-10): audio route hang, queued-speech orb pileup and Codex `SIGPIPE` fix

1. **Diagnosis.** A Bluetooth/output route change on 2026-11-09 16:21 stopped `AVAudioEngine` mid-chunk so `AVAudioPlayerNode.scheduleFile(..., completionCallbackType: .dataPlayedBack)` never fired. That froze one orb in the voice pose (`isSpeaking = true` forever) and backed up 57 subsequent `/speak` requests in `speechQueue`. Because `AppDelegate` only cleared `isThinking` upon dequeuing speech, blocked `finishClosingSessionIfReady` while speech was queued, and blocked `canHandOver` while speech was active/queued, closed and switched windows left 15 orbs on screen (8 stuck active). Separately, `head -n 5 "$path" | grep -q '"type":"session_meta"'` under `set -uo pipefail` exited 141 (`SIGPIPE`) on large (>64 KB) Codex transcripts, misclassifying Codex turns as `claude-code` and binding them to the `codex app-server` daemon PID.
2. **Fixes (macOS & Windows).**
   - `SpeechController.swift`: observes `AVAudioEngineConfigurationChange` (rebuilding the graph on the new route once or advancing), adds a per-chunk playback watchdog (`duration + 3.5 s`), 25 s `edge-tts`/`piper` synthesis timeouts, error-path temp-file cleanup, and `didCancel` + watchdog on `AVSpeechSynthesizer`.
   - `AppDelegate.swift` & `CodexSessionsMonitor.swift`: clears `isThinking` as soon as `/speak` arrives, hands over same-window orbs even while finishing previous speech (`canHandOverWindow`), collapses duplicate idle orbs sharing a window PID, purges stale queued speech (`> 45 s`) on closing sessions, and reaps closed Codex sessions once `~/.codex/thread-writer-locks/<id>.lock` is unlocked.
   - `plugin/scripts/on_turn.sh` & `on_stop.sh`: eliminates `SIGPIPE` under `pipefail` and detects `~/.codex/sessions/*` and `~/.codex/plugins/*` directly.
   - `windows/app.py`: adds synthesis/SAPI subprocess timeouts, `pygame.mixer` reinitialization on lost output devices, and a playback watchdog.
3. **Verified and released (`v1.0.6`).** All Swift, Python (66) and Node tests pass; live check confirmed voice playback, temp cleanup and 5 waiting orbs matching open terminals.

### Performance session (2026-11-16): Prisma at 210–250 % CPU

1. **Measured on the installed 1.0.6** (PID 33228, three days up, 13 session orbs: seven `codex resume`, three Claude Code, three OpenCode windows; one of them thinking). `sample` and `heap` showed three costs:
   - **Main thread ~100 %:** 13 waiting orbs redrawing forever at 30–36 fps (SwiftUI graph, `PrismaBeam`, RenderBox rendering on the main thread).
   - **RenderBox `SurfacePool` queue ~100 % of a core:** `RB::SurfacePool::collect` re-arming `dispatch_after` timers. `heap` counted 278,509 live `dispatch_source_t` at 23:54:14 and 308,090 at 23:56:58 (+181/s): the queue had fallen behind for good, and only a restart clears it. Footprint 456–490 MB, 1.3 M malloc nodes.
   - **Process monitor ~25 % of a core:** six parsers each splitting all ~730 `ps` lines and calling `URL(fileURLWithPath:)` (an `lstat`) per line: ~190 ms per 2 s tick, plus ~70 ms of `ps` itself (setuid, fork/exec).
   - The audio engine was not a cost: no IO thread while silent, the meter tap is removed on teardown. Memory is a consequence of the backlog, not a separate leak.
2. **Initial fixes (installed for testing on 2026-11-17).**
   - `OverlayView.swift`: resting idle orbs ([section 3.4](orb-and-sessions.md#34-resting)). The light runs on its own clock (`OrbMotion.clock`, scaled by `pace`); a waiting orb drifts 8 s, slows to a stop over 2.6 s and pauses its `TimelineView` (`isResting`); hover, thinking or speech wake it over 0.8 s. `OverlayController` calls `presentationChanged()` from `show()`/`hide()`.
   - `SettingsStore`/`SettingsView`: **Animación → Dejar quietos los orbes en espera** (`restIdleOrbs`, on by default).
   - `CodexSessionsMonitor.agentProcessList()` replaces `processList()`: `proc_listallpids` + `KERN_PROCARGS2` in-process, keeping only agent executables (byte-level check of `argv[0]` before decoding), in the same `pid args…` format. ~14 ms CPU per tick instead of ~330 ms wall; same detections (7/3/3).
   - Harness scenario `rest`; tests `testRest` (speed continuity, rest timing, wake, `restsWhenIdle = false`) and `testAgentProcessListMatchesPS` (live comparison with `ps`, retried).
3. **Verified.** All Swift, Python (66), Node and `swift test` suites pass; `swift build -c release` and `app/build.sh` succeed. Frame by frame (`render.sh … rest`): the change per frame falls smoothly from ~0.5 to 0 during the settle and rises smoothly on wake; waking into thinking peaks at 3.07 (max jolt 0.33) against 3.19 (0.32) for the old moving waiting → thinking.
4. **Installed and measured (2026-11-17).** The bundle was replaced the way `install.sh` does it (stop, copy, `open`); the previous binary is byte-identical to the one in `dist/Prisma-1.0.6.zip`, which serves for rollback. With 13 waiting orbs on screen, before → after:
   - Prisma CPU 217–240 % → 0.6–1.0 %; in a 10 s `sample` the main thread was idle 98.7 % of the time. What remains is the 2 s monitor tick, the 80 ms hover timer and AppKit redrawing the status item's menu-bar copies.
   - Live `dispatch_source_t` 294,693 and growing → 246, then 234 nine minutes later.
   - Footprint 453 MB → 86–87 MB.
   - WindowServer 54–56 % → 16–18 % (later 36–41 % while unrelated processes were busy).
   - One test orb thinking (silent `POST /thinking` with `source: codex`, ended with `/session/end`): 8–13 % CPU. After `/interrupt` it waited at ~10 % and came to rest about 10 s later, as designed (8 s + 2.6 s).
   - Speech played after the install, and the audio IO thread stopped when it ended.
   - In real use (another Claude Code session finishing a turn every 1–2 min), Prisma peaked at 18–27 % CPU and 153 MB while its orb thought and spoke, then went back to 0.1–2.7 % and 89 MB; `dispatch_source_t` stayed at 244 after 26 minutes.
5. **Long-running check.** Use `tools/performance/record.py` to compare memory and live dispatch-source counts over a day. For a silent active-orb check, `POST /thinking` on a test session with `source: codex`, measure, `POST /interrupt`, then `POST /session/end`. The final 1.0.7 rest interval is about 5.6 s.

### Codex performance follow-up (2026-11-17)

- Implemented the five requested follow-ups: loop-colour/static-sample reuse and removal of an identity mask, queued/cached session metadata and transcript reads, event-driven hover with a temporary motion timer, display/system/session/lock suspension, and grouped native argv detection with fewer unchanged-session updates.
- The reference for this comparison is Claude's first optimized development build (`95863950…`). The original high-CPU 1.0.6 incident has a separate baseline in the preceding section.
- Final comparison: two alternating pairs, 11 session orbs, at least 13 s warm-up and 15 s sampling per state. CPU: one thinking orb 10.98% → 9.21%; three 14.03% → 13.92%; six 19.57% → 19.60%; returned idle 0.51% → 0.28%. RAM: 123.0 → 111.5 MB; 131.6 → 111.1 MB; 144.4 → 114.8 MB; 64.4 → 56.1 MB, respectively. CPU with several active orbs has no demonstrated material gain. The final active timelines stayed near 60 Hz; a reference run varied from 57 to 60 Hz under host load.
- Bundle logical bytes: 1,989,394 → 2,096,338 (+106,944 bytes, about 5.4%); external voices and Python runtime are excluded. No benchmark counters or test entry points ship in the app.
- Tests passed: all existing suites, new native-snapshot/metadata/transcript/suspension tests, native test-copy hover/handover/close/nested-suspension checks. The final offline comparison has 157 identical frames across cycle, interruption, rest and wake; contact sheets inspected. Release builds pass.
- [Detailed results and caveats](performance-2026-11-17.md), [aggregate per-run medians](performance-2026-11-17.json), and [reproduction tools](../tools/performance/README.md). Source snapshots, original app ZIP, raw samples and contact sheets are in `tmp/performance-2026-11-17/`.
- Installed and healthy: PID 62821, binary `86084b2f1c92…`. The real-app silent thinking/interrupt/end smoke check passed.
- **24-hour observation completed (2026-11-17 → 2026-11-18).** 1,441 samples over 24.000 h with no gap longer than 120 s. CPU median 0.00006% of one core (p95 0.44%, max 0.84%). Footprint median 103.2 MB (p95 161.9 MB, max 222.6 MB). Dispatch sources settled from 416 to 213 at 6 h, then read 222 and 221 after the app was replaced. The run spans two builds: the newer build was installed at 04:28 UTC, 9.1 h in. The first process's footprint rose from about 91 MB to 158 MB around hours 8–9; the second stayed near 103 MB through hour 21 and ended at 123 MB. The log shows no CPU runaway or timer pile-up, but it is **not** a single-build 24-hour leak test. Job and raw log are in `tmp/performance-2026-11-17/observation-job.json` and `soak-24h.jsonl`; the report records the caveat. Screen lock uses loginwindow's undocumented distributed notification names in addition to the public workspace sleep/session events; do not simulate distributed lock events globally during tests.
- The final macOS build uses smaller native windows with the original drawing coordinates and preserves glide origins at monitor edges. It isolates the static rim, side reflections, aura and shadow from the animated beam. The 3-second drift and 2.6-second brake reduced CPU time by 39% over the first 15 seconds after activity. A shared-window prototype increased WindowServer load and stayed outside the release. A lower-cadence prototype traded motion smoothness for about 9% lower CPU with six thinking orbs and also stayed outside the release.

## 3. Resume work

```bash
cd ~/Desktop/Prisma
./app/build.sh                     # build only (app/Prisma.app)
./install.sh                       # full install: app, scripts, and the agents it finds (Codex, Claude Code, OpenCode, Muse Code, Antigravity, Freebuff)
tools/orb-renderer/render.sh /tmp/orb 30 cycle && \
  python3 tools/orb-renderer/sheet.py /tmp/orb /tmp/orb.png 30 1.0,3.6,6.6   # look at transitions
```

To reinstall only the app after a Swift change:

```bash
./app/build.sh
pkill -x Prisma   # by process name; see Gotchas
rm -rf ~/Applications/Prisma.app
cp -R app/Prisma.app ~/Applications/
open ~/Applications/Prisma.app
```

Session orbs reappear within 2 s: Codex `resume` clients and every Claude Code, OpenCode, Muse Code, Antigravity and Freebuff window are detected, the last one from the chat folder it writes. After changing `plugin/`, rebuild the app and press **Reconectar** in **Ajustes → Agentes** (or run `./install.sh`); Claude Code runs its hooks from the plugin cache.

To publish one release for macOS and Windows (same version and build in `app/Info.plist` and `windows/common.py`):

```bash
./tools/publicar.sh "What changed in this version"
```

To rebuild only the Windows release ZIP:

```bash
./tools/package-windows.sh   # dist/Prisma-Windows-<version>.zip
```

## 4. Gotchas

- **OpenCode's plugin runs in a daemon** (`opencode serve --service`). `process.pid` there is not a window, and there are no client connect or disconnect events. Window detection lives in Prisma (`OpenCodeWindows.swift`).
- **Never use `minimumInterval: 1/60`** in `TimelineView`; see [section 3.3](orb-and-sessions.md#33-frame-rate) of the reference.
- **Waiting orbs rest** and pause their timeline ([section 3.4](orb-and-sessions.md#34-resting)). A new animation on a waiting orb must wake it (make `isActive` true), extend `morphingUntil` via `markMorphing`, or call `presentationChanged()`; otherwise it never draws. Time-based motion must read `frame.time` (the light's clock), not the wall clock, or it jumps when the orb wakes.
- **Never scale `NSVisualEffectView` per frame** or reassign its properties in `updateNSView`; it re-renders its material.
- **Claude Code** loads plugin hooks from `~/.claude/plugins/cache/prisma-local/prisma/<version>`. Running sessions keep the hook commands they started with but run the updated scripts at that path.
- **Codex hooks must be trusted;** the app (`Ajustes → Agentes`) and `install.sh` do it through the Codex app server.
- **Muse Code user hooks live in `~/.config/muse/settings.json`** and the file must keep `"schema_version": 1`; a synchronous `Interrupt` hook is rejected (declare `"async": true`), and user rules load from `~/.config/muse/AGENTS.md`. Its Stop hook already carries `last_assistant_message`, so no transcript parsing is needed.
- **Antigravity hooks run with the working directory set to `~/.gemini/config`**, so commands need absolute paths, and a `PreToolUse` hook that answers `{}` denies the tool: Prisma's gate answers `{"decision":"allow"}` to keep Antigravity's own policy in charge. Replies are read from the newest `MODEL`/`PLANNER_RESPONSE` line of `brain/<id>/.system_generated/logs/transcript_full.jsonl`; a `content` that is not a string means the turn called a tool and nothing should be spoken.
- **Codex restarts its app server after `hooks/list`.** A request written after reading that answer gets `Broken pipe`; send the messages of each short session in one batch. `CODEX_HOME` must exist or app-server exits, and trust keys match the resolved path (`/private/var` vs `/var`), so resolve symlinks before comparing.
- **`windows/agents.py` reads `CODEX_HOME`, `CLAUDE_CONFIG_DIR` and `XDG_CONFIG_HOME` when imported.** Tests patch the module attributes; a real Codex trust test must also set `CODEX_HOME` in the environment because `codex app-server` inherits it.
- **The Windows installer requires Python 3.11 or 3.12** with Tkinter and the `py` launcher; `install.ps1` does not use Python 3.13.
- **`SIGPIPE` is ignored** in `main.swift` and in `CodexHookTrust.apply`; a helper that closes its input must not kill Prisma.
- **The app's marketplaces point at `~/Library/Application Support/Prisma/plugin-dist`.** Editing `plugin/` in the repository does nothing until the app rebuilds and reconnects (or `install.sh` runs again).
- **`install.sh` stops Prisma** with `pkill`. The `SIGTERM` handler restores ducked audio. From an agent's shell tool, use `pkill -x Prisma`: with `pkill -f '…Prisma.app…'` the pattern also matches the shell whose command line contains it, and kills it.
- **Freebuff has no hooks, but reads user-wide `~/.AGENTS.md` / `~/.CLAUDE.md`.** Prisma reads `<config>/projects/<project>/chats/<id>/` (`FREEBUFF_CONFIG_DIR` or `~/.config/manicode`): `LogReader` reads `log.jsonl` incrementally because single lines reach 35–82 KB (`Start agent` / `End agent`), and `chat-messages.json` stores answers in `blocks` (ignoring `reasoning`, `sys-`/`divider-` and `[response interrupted]`). Do not treat that layout as stable: it is Freebuff's own file format. If `<ForPrisma>` is missing, only the first prose sentences are spoken on purpose; do not "fix" that by passing the whole message. **Conectar** clears `<support>/freebuff.disabled` and appends the voice block to `~/.AGENTS.md` (or an existing `~/.agents.md` / `~/.claude.md`, without shadowing it); open Freebuff windows must restart to load it.
- **Claude Code's auto mode blocks reinstalling.** It refuses to stop Prisma and replace `~/Applications/Prisma.app`; ask the user to switch modes or run the commands.
- **Read the port from `runtime.json`;** it can change.
- **Tests are audible.** Testing through the API speaks aloud and adds orbs. Use `engine: "apple"`, short texts, a test session id, and `POST /session/end` afterwards.
- **SourceKit reports false errors** for single files of this multi-file module. Check with `swift build` or `swiftc` instead.
- **Screen recordings and window polling** cannot measure 60 fps. Count frames in the app with temporary logging.

## 5. Working with this user

- Writes in Spanish and expects replies in Spanish. Every reply, and every question, ends with a `<ForPrisma>…</ForPrisma>` block of one to three spoken sentences without paths, code or Markdown (global instruction in `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`).
- Iterates visually on the orb and notices any cut, jump or cross-fade ("se ve el corte"). Wants every change of state to look like the same light, and likes the liquid and bubble metaphor.
- Often asks to see the flow again: demonstrate it live through the local API, then end the test session.
- Asks for verification ("verifícalo"). Show frame sheets, measurements or recordings, not only claims.
- Installing during the work was approved. Commits, pushes and anything outward-facing need explicit approval.

## 6. Suggested next improvements

Ordered by priority. Each one should be verified the way this work was: tests, frame sheets for animation, live checks in the app.

1. **Unit tests for the session registry.** Extract the bookkeeping in `AppDelegate` (session orbs, owners, `handOver`, deferred ends, OpenCode folders and orphans, speech routing) into a type without AppKit and test it. Today it is verified only live.
2. **Lower the cost of active orbs.** The beam dominated the diagnostic runs with six thinking orbs. The released animation keeps its existing cadence. Compare targeted renderer changes with Prisma and WindowServer CPU, physical footprint and timeline counts. Review live `dispatch_source_t` counts alongside a process sample under comparable activity.
3. **Reduced motion.** Respect `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`: slower spin, no sweep, shorter morphs.
4. **Codex orbs that follow the terminal.** Check whether Codex hooks run under the terminal's `codex` process. If they do, report its PID like Claude Code so a closed terminal removes its orb.
5. **OpenCode details.**
   - Verify the real `session.created` payload; only the mocked test covers it.
   - If prompts expose a client id, use it to tell apart windows in the same folder.
6. **Claude Code one-shot runs.** Decide with the user whether `claude -p` runs should show an orb at all; the hook PID's process arguments can tell them apart.
7. **Windows parity.** The Windows app has none of these features, including the 1.0.8 display modes and the generated app icon, and no Freebuff integration; its orb was not checked for the idle-redraw cost.
8. **Freebuff questions.** Announce `ask_user` prompts, which are only visible as a terminal popup today, and confirm the log markers on a newer Freebuff release before relying on them.
9. **Repeat the long-running observation on one build.** The 24-hour log spans two builds and the first process's footprint climbed before the mid-run install. Run `tools/performance/record.py` for a full day on the current build with comparable real sessions, then compare hourly footprint and dispatch-source counts before claiming flat memory.
