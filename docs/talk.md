# Talking to Prisma

**Hablarle a Prisma** turns natural speech into a clear, concise message. It is not plain dictation: filler words, repetitions, hesitations and the things the speaker took back are gone, and the request stays complete.

> *"Bueno, pues, este, borra la carpeta temporal, y luego haz commit, pero no hagas push todavía, eh, espérate a que yo te diga."*
>
> Borra la carpeta temporal y luego haz commit, pero no hagas push todavía; espera a que yo te diga.

It needs macOS 26 or later. On macOS 15 the rest of Prisma works as before.

## Using it

- Press `⌃⌥D`, talk, and press it again. Holding the shortcut for more than 0.6 s makes it push-to-talk: it finishes on release. `Esc` cancels while Prisma listens. The menu bar has the same action.
- A panel at the bottom of the orbs' screen shows the words as they are heard. Its orb is the same beam as the others: the horizon follows the user's voice and folds into the ring while Prisma understands.
- The message is pasted into the app that was in front when the user finished, and the previous clipboard comes back 1.2 s later. Prisma never presses Return. Without Accessibility access, in a password field, or if the front app changed, the message stays on the clipboard instead.
- Prisma's own voice stops and waits, and background audio is lowered as it is for speech. A dictation ends by itself after three minutes.

## How it works

| File | Role |
| --- | --- |
| `TalkController.swift` | States, shortcut semantics, permission, timing; `TalkDelivery` pastes or copies. |
| `TalkTranscriber.swift` | `SpeechAnalyzer`/`SpeechTranscriber` on device, plus microphone capture and level. Audio that arrives while the recognizer loads waits in order. |
| `TalkText.swift` | Pure text: model instructions, technical terms, review of the rewrite, and rules without a model. |
| `TalkRefiner.swift` | Apple's on-device model, Claude through the CLI, and the order of fallbacks. |
| `TalkPanel.swift`, `TalkSettingsSection.swift` | Floating panel and **Ajustes → Hablarle a Prisma**. |

1. **Terms.** The Spanish recognizer writes English jargon by ear ("haz con Meet", "Heat hop"). `withTechnicalTerms` fixes the spellings that make no sense otherwise and joins file names ("config punto json"). Contextual strings had no effect in `SpeechTranscriber`.
2. **Rewrite.** The model gets rules and examples. Dictations of one or two words skip it.
3. **Review.** `TalkText.review` rejects answers, translations and inventions, and detects lost prohibitions, passages and numbers, and options after a "no" ("el martes… no, el miércoles" must keep the Wednesday). A loss is repaired once by telling the model what is missing; a number the user never said rejects the rewrite at once. The review is a heuristic: it catches omissions, not every change of meaning, so the user should read the message before sending it.
4. **Fallback.** Claude (if chosen) → Apple Intelligence → the user's words without fillers. A message is never lost.

## Privacy

Audio never leaves the Mac. With Apple Intelligence the text does not either. With **Claude**, only the transcript is sent, through the user's Claude Code session: `claude -p` with Haiku, no tools, settings, hooks or saved session, from an empty folder, with the text on standard input so it does not appear in the process list. Dictations are kept only in memory (the last one, for Ajustes) and never logged. There is deliberately no local API route to start listening.

## Permissions and signing

- **Microphone** is requested the first time. **Accessibility** is needed only to paste; Ajustes offers **Dar permiso**.
- Prisma is signed ad hoc, so its identity is the hash of each build. After an update macOS is expected to ask for the microphone again, and Accessibility may look enabled but need to be removed and added again. A stable signing identity would fix it.

## Measurements (2026-12-28, Apple silicon, macOS 27.3)

With synthesized Mexican Spanish clips through the shipping code: 0.1–0.4 s to finish the transcript, 0.8–1.7 s to rewrite with Apple Intelligence (0.3–0.9 s for typed phrases once warm) and 1.7–2.0 s with Claude Haiku.

A bare "no" can correct or contrast ("usa el rojo no el azul"), so Prisma keeps both sides; say "no, perdón" or "no, mejor" to replace something.
