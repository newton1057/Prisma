# Icon renderer

Builds Prisma's macOS app icon from the real orb code. The icon is a dark
squircle with the liquid-glass orb centred on it, so it stays in sync with
`OverlayView.swift` instead of being a hand-drawn asset.

```bash
# Rebuild app/Prisma.icns and docs/prisma-icon.png
tools/icon-renderer/make-icns.sh

# Try another palette or pose
tools/icon-renderer/make-icns.sh sinergia thinking
tools/icon-renderer/render-icon.sh /tmp/icon.png prisma idle 1.9
```

`render-icon.sh` compiles the app's current `OverlayView.swift` with the
`HarnessBlur` stand-in (the native blur cannot be drawn offscreen), renders a
1024×1024 PNG and writes it to the given path. `make-icns.sh` produces every
size required by `iconutil` and refreshes the README preview. The generated
`app/Prisma.icns` is committed, copied into the bundle by `app/build.sh`, and
shown by Finder and the **Ajustes** header; `tests/test_icon.sh` checks that
wiring.

The default is the **Prisma Original** palette in the waiting pose: the amber
and sapphire aura reads as a prism splitting light, and the resting orb is how
Prisma spends most of its time. The single orb's **Sinergia** palette remains a
display-mode option, not the app's identity.
