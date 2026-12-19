# Prisma for Windows

This implementation adds a Windows system tray app using Prisma's local protocol. It includes notifications for Codex, Claude Code, OpenCode, Muse Code, and Antigravity; an animated orb; persistent settings; Edge Neural TTS; Piper; and a local Windows voice. It is separate from the macOS Swift app, and its appearance and some behavior differ. **Installation and operation still need to be validated on Windows**; automated tests run on macOS do not replace that validation.

## Requirements

- 64-bit Windows 10 or 11, an audio output device, and a graphical user session.
- 64-bit Python 3.11 or 3.12 with Tkinter, pip, and the `py` launcher. Check with `py -3 --version` and `py -3 -m tkinter`.
- Windows PowerShell and internet access to install packages and download the model. Edge requires internet for each synthesis; Piper and the system voice run locally.
- Codex, Claude Code, OpenCode, Muse Code, or Antigravity installed **natively on Windows**. Claude Code may require Git Bash depending on its installation. WSL and containers have separate paths, processes, and networking; this setup does not automatically connect hooks in those environments to Windows.
- If Piper or its dependencies fail to load, install the Microsoft Visual C++ Redistributable appropriate for your system.

## Install and update

Download the latest `Prisma-Windows-<version>.zip` from [Releases](https://github.com/newton1057/Prisma/releases/latest), extract it, and double-click **Instalar Prisma.cmd**. Windows SmartScreen may ask you to confirm because the script is not signed; choose **More info → Run anyway**. The installer does not need administrator rights. The same release also carries the macOS DMG.

To install from the repository instead, open PowerShell in the repository and run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\install.ps1
```

The installer creates a virtual environment, installs the packages in `requirements.txt`, and downloads the Piper `es_MX-claude-high` model and configuration. The app, environment, model, settings, and logs are stored in `%LOCALAPPDATA%\Prisma`. It creates a Start menu shortcut and opens the app. The PowerShell execution policy exception applies only to this process.

It also copies `plugin/` and the Windows runtime files to `%LOCALAPPDATA%\Prisma` (`plugin-dist`), so the app can configure agents later without the repository or the extracted ZIP. Hooks use `"%LOCALAPPDATA%\Prisma\venv\Scripts\python.exe" "%LOCALAPPDATA%\Prisma\hook.py"`.

The installer configures the agents it finds:

- **Codex:** adds the voice instructions to `%CODEX_HOME%` (or `%USERPROFILE%\.codex`) `AGENTS.md`, merges the `Stop`, `PreToolUse`, and `PermissionRequest` hooks into `hooks.json`, and tries to mark them trusted through Codex's app-server protocol. If that fails, Codex may ask you to approve them when it opens.
- **Claude Code:** adds the instructions to `%USERPROFILE%\.claude\CLAUDE.md` and merges the same hooks into `%USERPROFILE%\.claude\settings.json`, or the folder set by `CLAUDE_CONFIG_DIR`.
- **Muse Code:** adds the instructions to `%USERPROFILE%\.config\muse\AGENTS.md` and merges the same hooks into `settings.json` there (with the required `schema_version`), or the folder set by `XDG_CONFIG_HOME`. Muse Code runs user hooks without a separate trust step.
- **Antigravity:** adds the instructions to `%USERPROFILE%\.gemini\config\AGENTS.md` and writes a named `prisma` entry into `%USERPROFILE%\.gemini\config\hooks.json` that speaks the final reply (read from the session transcript), `ask_question` questions, and `ask_permission` requests. The shared file is used by the Antigravity app, CLI, and IDE.
- **OpenCode:** copies the plugin to `plugins\prisma.ts` and the skill to `skills\prisma\SKILL.md` under `%USERPROFILE%\.config\opencode`, or the folder set by `XDG_CONFIG_HOME`, then asks the CLI to reload.

Other settings are preserved, and a `.prisma-backup` copy is created before modifying each configuration file. If an existing file is not valid JSON, installation stops to avoid overwriting it. Agent commands and integration mechanisms can change between versions; if an agent is updated, reconnect it from Ajustes.

To update from 1.0.2 or earlier, close Prisma from its tray icon and run the new installer once; versions before 1.0.3 have no updater. From 1.0.3 on, use **Ajustes → Actualizaciones** or the tray menu. The installer replaces the runtime files and the staged plugin but keeps the rest of your configuration and the virtual environment. Use the Start menu shortcut to open Prisma manually; hooks also try to start it when a notification arrives. The installer does not enable startup with Windows.

## Automatic updates

Prisma checks for updates at launch and every six hours. It reads `windows-latest.json` from the public `prisma-updates` bucket and verifies its Ed25519 signature with the same key as the macOS app. Only a manifest whose `build` is greater than the one compiled into the app is offered, in **Ajustes → Actualizaciones** and in the tray menu. The download is accepted only if its size and SHA-256 match the signed manifest and the ZIP contains the announced version and build.

The update replaces the Python runtime and the staged plugin under `%LOCALAPPDATA%\Prisma`, then reopens Prisma. Settings, the virtual environment, the voice model, and logs are left untouched. If new requirements fail to install, the previous runtime is restored. Installation waits until Prisma finishes speaking; otherwise a retry button appears. A manual **Buscar actualizaciones** reports whether the app is up to date, and **Descargar de GitHub** remains available as a fallback.

Releases are published by the shared `tools/publicar.sh`: it requires the same version and build in `app/Info.plist` and `windows/common.py`, signs both ZIPs with the macOS `UpdateSigner`, creates one GitHub release with the DMG and the Windows ZIP, stores the packages under `versiones/<version>/` and `windows/versiones/<version>/`, and writes `latest.json` and `windows-latest.json` last. GitHub marks the newest release as Latest, so the badge follows whichever platform published last.

## Connect agents from Ajustes

Open the tray menu and choose **Ajustes**. The **Agentes** section lists Codex, Claude Code, OpenCode, Muse Code, and Antigravity with a status dot and the action for each:

These connections cover **local sessions on this PC**. Cloud sessions, WSL, containers, and agents running on another machine do not execute the hooks or plugin installed here.

- **Green — Conectado:** the hooks, instructions, and plugin are present. **Reconectar** refreshes them; **Desconectar** removes only Prisma's changes.
- **Orange — Falta…:** part of the integration is missing, for example hooks, instructions, the plugin, or Codex's hook trust. **Conectar** completes it.
- **Gray — No conectado:** nothing from Prisma is installed for that agent. **Conectar** adds it.
- **Light gray — No encontrado en este PC:** the agent's CLI is not on `PATH`. The row offers no button until it is installed.

Connections are detected leniently: hooks written by an older Prisma install still count, and an OpenCode plugin installed by hand is compared with the staged copy and marked **Plugin desactualizado** when it differs. The status refresh happens when Ajustes opens and after every action.

The connections run in a background worker, so the window remains responsive while Codex is being trusted. Warnings appear below the agent rows. Restart any open agent session so it loads new hooks; connecting again is enough if you install an agent after Prisma.

## Test and configure

Open Prisma's system tray menu and select **Probar voz** (Test voice). You can also send tests from the extracted folder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\test.ps1 -Text "Hello, this is Dalia." -Voice dalia
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\test.ps1 -Engine piper
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\test.ps1 -Engine windows
```

To hear the last spoken message again, choose **Repetir último mensaje** in the tray menu or **Ajustes**, or run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\repeat.ps1
```

The current interface uses Spanish labels. In **Ajustes**, change the engine, Edge voice, reading mode, speed, halo colour, orb position, visibility, and ducking, use the voice buttons to test, repeat or stop speech, and use **Actualizaciones** to check for a new signed version. The `windows` engine uses a voice installed on the system; its language depends on Windows settings and installed voices. Edge defaults to Ava and supports `andrew`, `emma`, `brian`, `dalia`, `jorge`, `salome`, `ximena`, `alvaro`, and `elena`. If Edge fails, Prisma tries Piper and then the Windows voice; if Piper fails, it tries the Windows voice. The Piper model is a Spanish-language voice.

## The orb

The orb is a Pillow port of the macOS `PrismaBeam` and `SiriLiquidGlassOrbView` layers: curved light beam, conic palette, bloom, spectrum and core, smoked glass, lower voice glass, rim, sheen, halo and ambient glow. It is drawn on a 220×220 transparent canvas with a 198 px orb and shown at 180×180. macOS uses a native backdrop blur behind the glass; on Windows the glass is simulated with gradients and a dark translucent body, so the interior reads similar but not identical.

- **Waiting:** a folded loop of light that drifts around the glass.
- **Thinking:** the loop tightens and ripples.
- **Speaking:** the light opens into an arc above a lit lower hemisphere with bright refractions along the bottom. The animation does not measure the microphone; the arc follows a synthetic meter.
- **Colour:** ten of the eleven macOS halo palettes. Choose one in **Ajustes → Color del halo**; `Prisma Original (Ámbar y Zafiro)` is the default and matches macOS. The **Sinergia** palette belongs to the macOS representative orb and is not part of the Windows selector.

The overlay is a layered Win32 window with per-pixel transparency, painted from its own thread at up to 30 fps. The glass edge and halo blend with whatever is behind them, clicks pass through, and the window stays out of the taskbar and Alt-Tab. A frame costs about 15 ms, so keep the app on a machine that can spare one core. Transitions use the macOS timing: 1.05 s to the voice pose and 1.4 s back, with the light crossfading between the two shapes so nothing jumps when speech starts or stops.

The orb appears on the primary display. Windows ducking lowers existing audio sessions from other apps on the default device and attempts to restore their levels afterward; if a user changes a level during the notification, Prisma respects that change. Sessions started after the notification begins are not included, and ducking does not move when the output device changes. A forced exit can prevent restoration; use the Windows volume mixer to adjust levels manually if needed.

Prisma 1.0.8 shares the macOS version number and release page. The three display modes, the draggable representative orb and the generated app icon are macOS-only for now; Windows keeps its single orb, tray controls and ten palettes. Bringing them over is tracked in the [roadmap](roadmap.md).

## Privacy and security

The server listens only on `127.0.0.1`, chooses a port from 8787 through 8798, and requires a token to speak or stop. The active port and token are stored in `%LOCALAPPDATA%\Prisma\runtime.json`, accessible to the local user. Edge sends notification text to its synthesis service; choose Piper or Windows for local synthesis. The installer downloads dependencies and the model from the internet. Piper and its dependencies have their own licenses; review them before redistributing the project.

Updates read the manifest and download the ZIP over HTTPS from the public `prisma-updates` bucket. The request identifies the app as `Prisma-Windows` and sends no personal data. The manifest signature is checked before a package is downloaded, and the package hash is checked before anything is replaced. An invalid signature, a size or hash mismatch, a path outside the package, or a different version or build stops the update.

## Troubleshooting

- **No tray icon:** find Prisma in the Start menu and check the hidden tray icons. See `%LOCALAPPDATA%\Prisma\prisma.log`.
- **The app speaks but the agent does not notify:** restart the agent, open **Ajustes → Agentes**, and press **Reconectar**. Check that hooks are enabled and trusted, and inspect `%LOCALAPPDATA%\Prisma\hook.log`.
- **Codex keeps asking to trust hooks:** the app-server trust step failed, usually because Codex is not on `PATH` for the app or its version changed. Open Codex and accept the hooks, or reconnect from Ajustes after checking the CLI.
- **Edge is silent:** check the connection or select Piper or Windows. Piper needs both the `.onnx` model and its `.onnx.json` file.
- **Another app's volume was not restored:** check the Windows volume mixer. You can disable ducking in settings.
- **No se pudo comprobar la actualización:** check the internet connection, proxy, or firewall; the app reads `https://storage.googleapis.com/prisma-updates/windows-latest.json`. Retry from **Ajustes → Actualizaciones**.
- **La versión publicada no tiene una firma válida:** do not install it. The manifest in the bucket was altered or replaced; report it and use the ZIP from GitHub Releases.
- **Espera a que Prisma termine de hablar:** the update is deferred while speech is active. Let it finish and press **Reintentar**.
- **The installer cannot find Python or Tkinter:** install Python with the components above and check that `py -3 -m tkinter` opens a window.
- **The agent runs in WSL:** use a native Windows agent or configure an integration for that environment; the installer does not do this automatically.

## Validation

Run the portable tests with `python -m unittest discover -s tests -v`. They cover text extraction, questions, hook configuration, the agent connection merge/removal and idempotency, OpenCode files, Muse Code and Antigravity hooks and transcripts, missing CLIs, the Codex trust protocol with a fake app server, orb rendering and transitions, layered-window packing, the signed update manifest and tamper rejection, safe ZIP extraction, runtime replacement with rollback, repeat-last payload replay and the local protocol including `/repeat`. To look at the renderer without the app, run `py -3 -m orb <folder>` from the `windows` folder; it writes one PNG per state. On a Windows machine, the remaining checks include a clean installation from the ZIP; all five agent integrations and their questions; token authentication and alternate ports; playback and cancellation for all three engines; the tray, the orb at every halo colour, its placement and click-through; mixer restoration after manual changes and exits; and an update from one published build to the next, including the reopen and the rollback path.
