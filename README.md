<div align="center">

<img src="docs/prisma-icon.png" width="112" alt="Prisma logo">

# Prisma

### Your agent finished. Prisma tells you about it.

Voice notifications and an animated orb for your coding agents on macOS and Windows.

**Codex · Claude Code · Claude Desktop · OpenCode · Muse Code · Antigravity · Freebuff**

[Installation](#installation) · [How it works](#how-it-works) · [Settings](#settings) · [Troubleshooting](#troubleshooting)

</div>

---

You don't have to watch the terminal while an agent works. Prisma lets you get on with something else and hear when your agent finishes, what it did, or what it needs from you.

An animated floating orb appears with each notification. Prisma can also lower background audio while it speaks and restore it afterward. On macOS, the orb reacts to audio; on Windows, it uses a pulsing animation.

## Features

- **Completion and question notifications.** Hear updates and requests for information or confirmation from Codex, Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity, and Freebuff.
- **Summaries made for listening.** Agents are instructed to add a short voice block to their responses; Prisma extracts and cleans it before speaking.
- **A choice of voices.** Use Edge Neural TTS, local Piper, or a system voice. The default is Ava Multilingual; if Edge fails, Prisma tries Piper and then the system voice. **Ajustes → Voz → Preparar voces** installs the Python environment and Piper model from the app when they are missing.
- **Repeat the last message.** Press **Repetir último mensaje** in **Ajustes → Voz**, use the global shortcut **⌃⌥R** (configurable in **Ajustes → Voz → Atajo para repetir**), choose **Repetir último mensaje** in the menu bar or tray menu, run `./repeat.sh` from the repository (or `~/Library/Application Support/Prisma/repeat.sh`), or use `POST /repeat` / `windows\repeat.ps1`.
- **Talk to Prisma (macOS 26 or later).** Press **⌃⌥D**, speak naturally and press it again, or hold it while you speak. Prisma drops filler words, repetitions and the things you took back, and pastes a clear, concise message where your cursor is. It never presses Return. Everything runs on your Mac by default. See [Talking to Prisma](docs/talk.md).
- **Configurable orb.** Choose its position, whether it remains visible briefly after speaking, and independent halo color themes (11 palettes) for Codex, Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity, Freebuff, and the single representative orb.
- **Interactive session orbs (macOS).** Waiting orbs stay compact and semi-transparent (50% opacity) so you can see behind them, expand individually to 95% opacity when thinking, speaking, or hovered, unfold a liquid-glass info capsule with the agent name and session title on hover, and focus their exact terminal window and tab when clicked.
- **Three display modes (macOS).** Show one orb per session, hide every orb while keeping voice notifications, or show a single dynamic orb that represents all sessions—with its own **Sinergia** lime-and-turquoise palette, configurable in Ajustes—that you can drag anywhere on screen and click to expand the full row. Cycle them with **⌃⌥V**.
- **A logo made from the orb.** The app icon is rendered from the same orb code, so Finder, Spotlight and **Ajustes** show the same design.
- **Adjustable background audio.** Temporarily lower background audio while Prisma speaks, or disable ducking altogether.

## Requirements

### macOS

- **macOS 15 or later.** Prisma builds as a native Swift app. The published DMG is for Apple Silicon.
- **Apple developer tools** with Swift, plus Git, `curl`, and `jq`; Python 3.9 or later with `venv` for a source install. The installed app can download a private Python 3.13 for the neural voices when no compatible Python is available. The system voice works without Python.
- At least one supported agent: Codex, Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity, or Freebuff.
- Internet access to install dependencies, download the Piper model, and use Edge Neural TTS. Piper and the Apple voice can work offline once prepared.

### Windows

- Windows 10 or 11, 64-bit Python 3.11 or 3.12 with Tkinter and the `py` launcher, PowerShell, and Git.
- At least one supported agent installed natively on Windows.
- Internet access to install dependencies, download Piper, and use Edge Neural TTS.

## Installation

### macOS

Download the latest **Prisma.dmg** from [Releases](https://github.com/newton1057/Prisma/releases), drag **Prisma** to **Applications**, and open it. The published DMG is for Apple Silicon. The app is signed locally but not notarized, so the first launch may ask for confirmation: right-click → Open, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Prisma.app
```

Without extra dependencies Prisma speaks with the system voice. To use the neural voices (Edge and Piper) from the installed app, open **Prisma → Ajustes… → Voz** and press **Preparar voces**. Prisma uses a compatible Python 3.9 or later already on the Mac (for example the Python bundled with the Xcode Command Line Tools, Homebrew, or python.org). If the newest Python is too new for Piper's `onnxruntime` wheels, Prisma tries another installed Python and, when none works, downloads a private SHA-256-verified Python 3.13 (about 23 MB). It creates a virtual environment in `~/Library/Application Support/Prisma/venv`, installs `piper-tts` and `edge-tts`, and downloads the Piper voice model (about 60 MB) with progress and error details in **Ajustes**. While a neural engine is selected without that environment, **Voz** warns that Prisma will speak with a local fallback voice; **Revisar voces** checks or repairs an existing installation. The model is not included in the repository.

To prepare the voice and build from source from the command line, clone the repository and run `setup_voice.sh` once, then `install.sh`:

```bash
git clone https://github.com/newton1057/Prisma.git ~/Desktop/Prisma
cd ~/Desktop/Prisma
./setup_voice.sh
./install.sh
```

`setup_voice.sh` creates a Python environment, installs `piper-tts` and `edge-tts`, and downloads the Piper voice model (about 60 MB). The neural voices are what need Python 3.9 or later; the system voice works without it. The model is not included in the repository.

`install.sh` builds everything from source and copies it to `~/Applications/Prisma.app`, preparing voice and configuration files in `~/Library/Application Support/Prisma/`. It also configures the agents it finds directly; the app can do the same from its settings, as described below.

#### Connecting your agents

Open **Prisma → Ajustes… → Agentes** and press **Conectar** next to Codex, Claude Code, OpenCode, Muse Code, Antigravity, or Freebuff. Freebuff needs no hooks or plugin: connecting clears its disabled switch, reads the chat history Freebuff writes under `~/.config/manicode`, and adds the voice instruction block to `~/.AGENTS.md` (or your existing `~/.claude.md`) without modifying the CLI. The app installs the hooks, instructions and plugin in your user folder (`~/.codex`, `~/.claude`, `~/.config/opencode`, `~/.config/muse`, `~/.gemini/config`, and `~/.AGENTS.md` / `~/.claude.md`), so it does not need the repository or the DMG's contents afterward. Only Codex, OpenCode, Muse Code, Antigravity and Freebuff need their CLI installed; when it is missing, the row says so instead of offering the button. Claude Code can connect through its standalone CLI or through the Claude desktop app: the Code tab bundles the same engine and reads the same `~/.claude` plugin, so Ajustes detects that engine when `claude` is not on PATH, reports the real connection state and installs the plugin through it. The Claude desktop app needs no row of its own: its Code sessions use the Claude Code plugin and instructions, so they work as soon as Claude Code is connected. **Desconectar** removes only Prisma's changes and leaves the rest of your agent configuration untouched.

Notifications cover **local sessions**. Sessions that run in the cloud or on another machine do not execute the hooks or plugin installed on your Mac, so Prisma cannot announce them.

The hooks read their events with `jq`; if it is missing, Ajustes shows a warning and you can install it with `brew install jq`. Restart any open agent session to load the new hooks. If you install an agent after Prisma, come back to this section instead of rerunning the installer.

To check the installation, select **Probar voz** (Test voice) from Prisma's menu bar icon, or run:

```bash
./test.sh "Hello. Prisma is working on your Mac."
```

To hear the last message again without sending a new one, use **Repetir último mensaje** in **Ajustes → Voz** or the menu bar, or run:

```bash
./repeat.sh
```

Then start or restart an agent and ask it to complete a short task. To check question notifications, ask it to use an interactive question tool.

### Automatic updates (macOS)

Prisma checks `https://storage.googleapis.com/prisma-updates/latest.json` on launch and every six hours. The manifest is signed with a key that stays in the publisher's keychain; before replacing the app, Prisma verifies the signature, the file size, the SHA-256, the bundle identifier and the code signature. If the app runs translocated (for example from the DMG or Downloads) or from a folder where it cannot be replaced, the update fails and **Ajustes** shows **Mover a Aplicaciones**: it copies the app to `/Applications` or `~/Applications`, reopens it there and resumes the update. If the app is already in an Applications folder that the user cannot write to, **Corregir permisos** requests administrator authorization, repairs ownership and permissions, and retries. **Ajustes** opens automatically on these failures, even when the update started from the menu bar, and the GitHub DMG remains the manual fallback. The menu bar shows **Buscar actualizaciones…**, **Actualizar a la versión X…** when one is available, or **Resolver actualización…** when a blocked update needs attention.

The first version with the updater, 1.0.2, must be installed by hand: earlier versions do not know how to update themselves. Updates are only enabled for the packaged app in `Applications` or `~/Applications`, not for the development copy next to `Package.swift`.

macOS and Windows share one version and one release. To publish, set the same version and build in `CFBundleShortVersionString` / `CFBundleVersion` in `app/Info.plist` and in `VERSION` / `BUILD` in `windows/common.py`, commit and push, then run:

```bash
./tools/publicar.sh "What changed in this version"
```

This creates one GitHub release with the macOS DMG and the Windows ZIP, marks it Latest, and uploads both signed ZIPs and their update manifests to the bucket. The signing key lives in the login keychain under **Prisma actualizaciones**. A backup copy is kept at `~/Library/Application Support/Prisma/firma-actualizaciones.txt` with permissions `600`, outside the repository and the app bundle. Restore it on another Mac with `app/.build/release/UpdateSigner restaurar <file>`; without that key no new version can be signed.

### Windows

Download the latest `Prisma-Windows-<version>.zip` from [Releases](https://github.com/newton1057/Prisma/releases/latest), extract it, and double-click **Instalar Prisma.cmd**. Windows SmartScreen may ask you to confirm; choose **More info → Run anyway**. The installer needs no administrator rights.

Prisma checks a signed manifest at launch and every six hours and updates itself from **Ajustes → Actualizaciones**. Versions 1.0.2 and earlier must install 1.0.3 by hand once; from that version on, updates arrive on their own. The release flow is the shared one described above, which also publishes the Windows ZIP to the bucket and writes `windows-latest.json` last.

Alternatively, clone the repository and run the installer in PowerShell:

```powershell
git clone https://github.com/newton1057/Prisma.git
cd Prisma
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\install.ps1
```

The installer prepares the environment and voices in `%LOCALAPPDATA%\Prisma`, creates a Start menu shortcut, configures the agents it finds, and opens Prisma. Open the tray menu → **Ajustes → Agentes** to connect, reconnect, or disconnect Codex, Claude Code, OpenCode, Muse Code, and Antigravity later; it installs everything in your user folder and does not need the repository afterward. Restart open agent sessions to load new hooks. Codex may still ask you to approve its hooks if automatic trust fails. The orb appears on the primary display and the app is controlled from the system tray. As on macOS, notifications cover **local sessions** only; cloud sessions and sessions on other machines do not run these hooks.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\test.ps1 -Text "Hello. Prisma is working on Windows."
```

See the [Windows guide](docs/windows.md) for requirements, agent connections, settings, troubleshooting, and outstanding validation. **The Windows implementation still needs to be tested on a Windows machine.**

## How it works

```text
Codex / Claude Code / Claude Desktop / OpenCode / Muse Code / Antigravity / Freebuff
          │
          │  final response or question
          ▼
 Prisma integration
          │
          │  text prepared for speech
          ▼
 Prisma on macOS or Windows ──► voice + animated orb
```

The integrations ask the agent to include a block like this at the end of its responses:

```xml
<ForPrisma>
I finished the changes and checked that they work.
</ForPrisma>
```

Prisma reads the last valid block and ignores tags mentioned in code examples. If the agent omits it, Prisma falls back to the available text and removes links and Markdown, so the notification may be longer. For interactive questions, it can also build an announcement from the question and its options.

The Codex, Muse Code, and Antigravity hooks, the Claude Code plugin hooks, and the OpenCode plugin send notifications to an app server listening on `127.0.0.1`. The Claude desktop app runs that same Claude Code plugin for its Code tab, so its sessions reach the app the same way. Freebuff has no hooks: Prisma reads the `log.jsonl` and `chat-messages.json` files each Freebuff window writes under `~/.config/manicode/projects`, tracks turn state incrementally, waits for the final message to finish saving, and speaks its `<ForPrisma>` block (or the opening prose sentences if none is present). Speak and stop requests require a local token. The app uses the first available port in its range and records the active port in `runtime.json`.

## Settings

On macOS, Prisma can show the voice orb as soon as Codex, Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity, or Freebuff receives a message. While thinking, its prism light bends into a softly rotating iridescent ring within the glass; when the reply arrives, the ring opens and unrolls into the voice horizon, which reacts to the voice. Enable or disable it under **Animación → Mostrar el orbe mientras el agente piensa**. The setting is enabled by default; restart the agent after installing to load its integration. An interruption returns the session's orb to its waiting appearance. Claude Code has no hook for interruptions, so Prisma notices the interruption Claude Code writes to the session transcript; it reads only the lines added during that turn.

Codex, Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity, and Freebuff sessions have separate persistent orbs, arranged side by side and wrapped into additional rows if needed. Between turns, each orb rests in a compact, semi-transparent state (50% opacity) so the menu bar and windows behind it remain visible. When a specific session is thinking or speaking—or when you move the pointer over its orb—only that orb expands to its active size and 95% opacity while its neighbors slide slightly aside. Clicking any session orb brings its terminal window and tab (`Terminal.app` or `iTerm2`) directly to the front, or opens the session in the Claude desktop app. Replies from multiple sessions are spoken in order. A waiting orb's light drifts for a few seconds, then slows to a stop and the orb stops redrawing, so a row of waiting sessions costs almost no CPU; it wakes up when you hover over it or its session thinks or speaks. Turn this off under **Animación → Dejar quietos los orbes en espera** to keep every orb moving.

On macOS, the default wait and brake take about 5.6 seconds in total. Prisma also pauses orb rendering and session polling while the screen is locked or asleep. See the [performance report](docs/performance-2026-11-17.md) for measured CPU, memory, and animation results.

**Ajustes → Visualización** chooses how the session orbs appear. **Orbes visibles** keeps one orb per session, **Orbes ocultos** hides every orb while voice notifications keep working, and **Un solo orbe** shows one dynamic orb for all sessions—the speaking one, otherwise the most recently active—which you can drag anywhere on any connected screen and click to switch back to the full row. Its position is remembered; **Restablecer posición** returns it to the configured position. The global shortcut **⌃⌥V** cycles the three modes; the menu bar and Ajustes offer the same action.

- **Codex:** Prisma detects open `codex resume <session-id>` terminal clients, including ones already running when Prisma starts, and removes their orbs after those clients close and their queued speech finishes. Other Codex sessions use its session and prompt hooks; depending on the client, an empty session may not emit its start hook until the first prompt, and disconnecting a terminal can leave the underlying session running rather than emit a session-end hook.
- **Claude Code:** every open Claude Code window has an orb, including windows opened before Prisma started. Its hooks report the window's process, so the orb stays in place when the window moves to another conversation (`/clear`, `/resume`) and leaves when the window closes, even if Claude Code could not send its session-end hook.
- **Claude Desktop:** the Code sessions of the Claude desktop app get their own orbs, labelled *Claude Desktop* and with their own halo palette. The app runs its own Claude Code binary with the Prisma plugin and the voice instructions from `~/.claude/CLAUDE.md`, so connecting Claude Code is all it needs. Prisma names each orb with the session's title from the app, clicking the orb reopens that session in the app, and the orb leaves when the session's process ends or the app quits. Cowork runs inside its own virtual machine and the plain chat has no hooks, so neither reaches Prisma.
- **Muse Code:** every open `muse` window has an orb, including windows opened before Prisma started. Its user hooks report the window's process and the turn events; the Stop hook carries the final message, and `request_user_input` questions are announced with their options.
- **Antigravity:** every open `agy` window has an orb. Its global hooks in `~/.gemini/config/hooks.json` report the conversation and workspace, and the reply is read from the session transcript (`PLANNER_RESPONSE` entries). The `ask_question` and `ask_permission` tools are announced, and the hook answers `allow` so the agent's own permission flow still decides.
- **OpenCode:** OpenCode runs its agent in a shared background service, so Prisma gives each open OpenCode window (`opencode` or `opencode run`) an orb by watching those processes. A session takes over the orb of the window opened in its folder; with several windows in the same folder, Prisma cannot tell which window shows which session. Sessions from clients Prisma does not see, such as a remote client, get an orb that leaves 20 seconds after their reply.
- **Freebuff:** Freebuff has no hook system, so Prisma watches the chat folders it writes (one per conversation, each naming the CLI's own process). Every open Freebuff window gets an orb named after its working directory; the orb thinks while a turn runs and leaves when the CLI closes. When a turn finishes normally, Prisma waits until the final message is complete in `chat-messages.json`, ignores internal reasoning blocks, and speaks its `<ForPrisma>` block (or the opening prose sentences if omitted), while skipping interrupted or failed turns. **Conectar** appends the voice instructions to `~/.AGENTS.md` (or an existing `~/.agents.md` / `~/.claude.md` without shadowing it), so open Freebuff windows should be restarted to load them. Freebuff keeps one orb per window across `/new` and `/history`. **Desconectar** removes only Prisma's instruction block and stops reading Freebuff's files.

The current app interface uses Spanish labels. On macOS, open **Prisma → Ajustes…** (Settings) from the menu bar; on Windows, open **Ajustes** from the system tray. Options include:

| Setting | Options |
| --- | --- |
| **Engine and voice** | Edge Neural TTS, local Piper, or the system voice. Edge offers multilingual and regional voices. **Preparar voces** installs the Python environment, `edge-tts`, `piper-tts` and the local Piper model in Application Support when missing; **Revisar voces** checks or repairs them. **Repetir último mensaje** replays the last spoken notice; **Detener** stops speech. The global shortcut to repeat is configurable (`⌃⌥R` by default). |
| **Hablarle a Prisma** | Global shortcut (`⌃⌥D` by default), dictation language, what rewrites the message (Apple Intelligence on this Mac or Claude through your Claude Code session), whether it is pasted at the cursor or only copied, and whether Prisma reads it back. Shows the last message next to what was heard. macOS 26 or later. |
| **Reading mode** | Full message, short summary, or notice only. These modes apply to the text received by the app. |
| **Speed** | 0.8× to 1.2×. |
| **Background audio** | Enable or disable ducking and adjust its strength. |
| **Animation** | Target display (any connected monitor, active display, or pointer display), global shortcut to switch displays (`⌃⌥M` by default), orb position (top/bottom row, left/right vertical column, center, or corner), global shortcut to cycle positions (`⌃⌥P` by default), thinking mode, how long it stays visible afterward, and whether waiting orbs come to rest. |
| **Visualización** | All session orbs, hidden orbs, or a single representative orb that can be dragged anywhere and whose position is remembered; global shortcut to cycle the modes (`⌃⌥V` by default) and a button to reset the custom position. |
| **Halo colors** | Independent halo palette (11 themes) for Codex, Claude Code, Claude Desktop, OpenCode, Muse Code, Antigravity, and Freebuff across waiting, thinking, and voice states, plus a dedicated palette for the single representative orb. |
| **Agentes** | Connect or disconnect Codex, Claude Code, OpenCode, Muse Code, Antigravity, and Freebuff. Shows whether each integration is connected, incomplete, or unavailable because its CLI is not installed. Claude Code also connects through Claude Desktop's bundled engine, and Claude Desktop sessions use the same integration. It covers local sessions only. |

On macOS, ducking is enabled by default and affects the **output device's global volume**, including calls and notifications. By default, it lowers the volume to 35% of its previous level and restores it afterward. Devices whose volume cannot be controlled by macOS are skipped. See [Background audio](docs/audio-ducking.md) for details and limitations. Windows uses per-session ducking; see the [Windows guide](docs/windows.md).

### Try other voices on macOS

```bash
./test.sh "Hello, this is Dalia." --voice dalia
./test.sh "Hello, I am using Piper." --engine piper
./test.sh "Hello, I am using the Apple voice." --engine apple
```

Available Edge voices include `ava`, `andrew`, `emma`, `brian`, `dalia`, `jorge`, `salome`, `ximena`, `alvaro`, and `elena`. You can also select them in settings. The Piper model is a Spanish-language voice.

## Privacy and connectivity

Communication between the plugins and app stays on your computer. **Edge Neural TTS uses an online service:** the prepared notification text is sent to that service to generate audio. For local synthesis, select **Piper Local** or the system voice in settings. **Preparar voces** (or `setup_voice.sh`) downloads Python packages, a private Python 3.13 when needed, and a voice model from the internet.

## Troubleshooting

For Windows, see the [Windows guide](docs/windows.md). The following tips apply to macOS.

**I can't see or hear Prisma.** Open `~/Applications/Prisma.app` and select **Probar voz** (Test voice) from its menu. Check the output volume and confirm that the local server is active in settings.

**The voice test works, but the agent doesn't notify me.** Open **Ajustes → Agentes** and check that the agent says **Conectado**; reconnect it if not, then restart the agent. The hook log is at `~/Library/Application Support/Prisma/hook.log`.

**Edge doesn't speak or I'm offline.** Edge needs Internet access and the prepared voice environment. Open **Ajustes → Voz** and press **Preparar voces** (or **Revisar voces** if it is already installed); if a neural engine is selected without the environment, Prisma warns there and falls back to the system voice. For a source install you can also run `./setup_voice.sh` followed by `./install.sh` and check again. Piper and the Apple voice work offline once prepared.

**The orb appears on another screen.** Open **Ajustes → Animación → Pantalla** and choose a connected display, the active display or the pointer display, or press **⌃⌥M** to send the row to the next monitor. In **Un solo orbe**, drag it to the screen you want; Prisma remembers the position.

**The volume stayed low.** Prisma attempts to restore it after speaking and on normal exit. If the process is forcibly stopped or crashes, adjust the volume in macOS. You can disable ducking in settings.

## Project structure

```text
app/                 Native macOS app: interface, voice, and local server
windows/             Windows app, installer, and voice test scripts
plugin/              Agent integrations, hooks, and skill
docs/                Research, technical decisions, and roadmap
tests/               Swift, Python, and Node tests for the app, hooks, and plugins
tools/orb-renderer/  Offline frame-by-frame renderer for the orb animation
tools/icon-renderer/ Renders the app icon from the same orb code
samples/             Voice samples
setup_voice.sh       Prepares voice dependencies and model
install.sh           Builds and installs Prisma and its integrations
test.sh              Sends a test notification to the app
repeat.sh            Repeats the last spoken message
```

## Documentation

- [Orb animation and session orbs](docs/orb-and-sessions.md): how the macOS orb is drawn and animated, the row of session orbs, how each agent reaches its orb, and how to verify changes.
- [Handoff notes](docs/handoff.md): state of the latest work and suggested next steps for contributors and coding agents.
- [Windows guide](docs/windows.md): installation, configuration, compatibility, and validation.
- [Background audio](docs/audio-ducking.md): macOS ducking behavior, tests, and limitations.
- [Roadmap](docs/roadmap.md): planned improvements and product decisions.
- [Research](docs/investigacion.md): agent integration mechanisms and macOS architecture.
- [Voice comparison](docs/voces.md): local voice tests and samples. Some notes reflect earlier decisions; the current default is Edge Ava Multilingual.

---

<div align="center">
  Made so you can keep working while your agents work with you.
</div>
