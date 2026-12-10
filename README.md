<img src="Support/AppIcon-1024.png" width="128" height="128" alt="Garland app icon: three glowing holiday bulbs on a night-sky tile">

# Garland

Holiday lights that hang under your Mac's menu bar. Menu-bar-only app (no Dock icon), macOS 15+.

<img width="475" height="89" alt="image" src="https://github.com/user-attachments/assets/64c17a44-9c5e-44f2-9ce5-578035c7faa8" />


## Download

1. Download **Garland-1.0.zip** from the [latest release](https://github.com/corprew/garland/releases/latest) and unzip it.
2. Drag **Garland.app** into your **Applications** folder.
3. Open it. Garland isn't signed with an Apple Developer ID yet, so macOS will block it the first time. To allow it:
   1. Click **Done** in the "Garland Not Opened" dialog.
   2. Open **System Settings › Privacy & Security** and scroll down to **Security**.
   3. Next to "Garland was blocked…", click **Open Anyway** and confirm with your password or Touch ID.
   4. Click **Open** in the dialog that appears. macOS remembers this, so you only do it once.

   Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Garland.app`

Look for the ✨ icon in your menu bar. Runs on Apple silicon and Intel Macs with macOS 15 or later.

## Build from source

```sh
make run        # build and launch from ./build
make install    # build, copy to /Applications, launch (needed for "Open at Login")
make uninstall
make icon       # regenerate Support/AppIcon.icns from scripts/icon/main.swift
make release    # universal build, zipped into build/Garland-<version>.zip
```

Requires the Xcode command-line toolchain. Local builds are ad-hoc signed.

## Settings (the ✨ menu bar icon)

- **Lights On**
- **Colors:** Classic, Warm White, Cool White, Red & Green, Blue & White, Rainbow
- **Effect:** Twinkle, Chase, Slow Fade, Steady
- **Bulb Size:** Small, Medium, Large
- **Snow** on or off, and **Snowfall:** Light, Moderate, Heavy
- **Show Lights & Snow:** Above Windows, or On Desktop Only (behind app windows)
- **Pause on Battery Power**
- **Open at Login**

## How it stays light on your Mac

- **No per-frame work in the app.** Each bulb is a `CALayer` that shows a pre-drawn bitmap with the glow baked in. Animations are `CAKeyframeAnimation`s on `opacity` that Core Animation's render server runs on its own, so the Garland process sits at 0% CPU.
- **A shared clock.** Every effect is a discrete, stepped animation on one clock: 12 Hz for the lights and 24 Hz for snow, aligned so their ticks fall on the same frames. Smooth, out-of-phase fades made WindowServer recomposite at full display rate, about 13% of a core on an M5 Pro with a 6K display. Stepped animations need a frame only on each tick:

  | Effect | WindowServer change vs. app off |
  |---|---|
  | Steady | none |
  | Chase | within noise |
  | Slow Fade | within noise |
  | Twinkle | about +4–5% of one core |
  | Snow, any amount (24 Hz) | about +5% of one core |

  Snow uses one small layer per flake, each stepping down the screen at 24 Hz with a gentle sway. I tried the built-in particle emitter (`CAEmitterLayer`) first. It has no frame-rate control, and redrawing a full-screen window at display rate cost about 15–20% of a core.

- **Small windows.** The lights use one thin click-through strip per menu bar. Only snow, when you turn it on, uses a full-screen click-through window.
- **No shadows, blurs, masks or filters.** Colors that are the same share one image.
- **Hidden when no one can see it.** Hidden while displays sleep, the screen is locked, or you've switched to another user. Not shown in full-screen Spaces.
- **Calms down when it should.** Holds the lights steady and pauses the snow in Low Power Mode, when the Mac reports serious thermal pressure, or with Reduce Motion on.
- **Event-driven.** No polling timers. It reacts to system notifications for display changes, power and lock state.
- **No permissions needed.** No Accessibility or Screen Recording access.

To check it yourself, open Activity Monitor and watch both **Garland** and **WindowServer**, with the app on and then off.

## Code layout

| File | Role |
|---|---|
| `Sources/Garland/LightStrip.swift` | Overlay panels, layer tree, animations |
| `Sources/Garland/BulbSprite.swift` | Draws and caches the bulb bitmaps |
| `Sources/Garland/Snow.swift` | Snow windows and falling flakes |
| `Sources/Garland/PowerMonitor.swift` | Sleep, lock, Low Power Mode, thermal, battery, Reduce Motion |
| `Sources/Garland/AppDelegate.swift` | Menu bar menu and wiring |
| `Sources/Garland/Settings.swift` | Preferences and palettes |

## License

MIT. See [LICENSE](LICENSE).
