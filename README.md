<img src="Support/AppIcon-1024.png" width="128" height="128" alt="Garland app icon: three glowing holiday bulbs on a night-sky tile">

# Garland

Holiday lights that hang under your Mac's menu bar. Menu-bar-only app (no Dock icon), macOS 15+.

<img width="475" height="89" alt="image" src="https://github.com/user-attachments/assets/64c17a44-9c5e-44f2-9ce5-578035c7faa8" />


## Build and install

```sh
make run        # build and launch from ./build
make install    # build, copy to /Applications, launch (needed for "Open at Login")
make uninstall
make icon       # regenerate Support/AppIcon.icns from scripts/icon/main.swift
```



Requires the Xcode command-line toolchain. The app is ad-hoc signed for this Mac only.

## Settings (the ✨ menu bar icon)

- **Lights On**
- **Colors:** Classic, Warm White, Cool White, Red & Green, Blue & White, Rainbow
- **Effect:** Twinkle, Chase, Slow Fade, Steady
- **Bulb Size:** Small, Medium, Large
- **Show Lights:** Above Windows, or On Desktop Only (behind app windows)
- **Pause on Battery Power**
- **Open at Login**

## How it stays light on your Mac

- **No per-frame work in the app.** Each bulb is a `CALayer` that shows a pre-drawn bitmap with the glow baked in. Animations are `CAKeyframeAnimation`s on `opacity` that Core Animation's render server runs on its own, so the Garland process sits at 0% CPU.
- **A 12 Hz shared clock.** Every effect is a discrete, stepped animation on one 12 Hz grid. Smooth, out-of-phase fades made WindowServer recomposite at full display rate, about 13% of a core on an M5 Pro with a 6K display. Stepped animations need a frame only on each tick:

  | Effect | WindowServer change vs. app off |
  |---|---|
  | Steady | none |
  | Chase | within noise |
  | Slow Fade | within noise |
  | Twinkle | about +4–5% of one core |

- **Small windows.** One thin click-through strip per menu bar, never a full-screen overlay.
- **No shadows, blurs, masks or filters.** Colors that are the same share one image.
- **Hidden when no one can see it.** Hidden while displays sleep, the screen is locked, or you've switched to another user. Not shown in full-screen Spaces.
- **Calms down when it should.** Holds the lights steady (no animation) in Low Power Mode, when the Mac reports serious thermal pressure, or with Reduce Motion on.
- **Event-driven.** No polling timers. It reacts to system notifications for display changes, power and lock state.
- **No permissions needed.** No Accessibility or Screen Recording access.

To check it yourself, open Activity Monitor and watch both **Garland** and **WindowServer**, with the app on and then off.

## Code layout

| File | Role |
|---|---|
| `Sources/Garland/LightStrip.swift` | Overlay panels, layer tree, animations |
| `Sources/Garland/BulbSprite.swift` | Draws and caches the bulb bitmaps |
| `Sources/Garland/PowerMonitor.swift` | Sleep, lock, Low Power Mode, thermal, battery, Reduce Motion |
| `Sources/Garland/AppDelegate.swift` | Menu bar menu and wiring |
| `Sources/Garland/Settings.swift` | Preferences and palettes |

## License

MIT. See [LICENSE](LICENSE).
