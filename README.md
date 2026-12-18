# Coral

A tiny pixel pet that lives in the MacBook Pro Touch Bar's Control Strip.
Tap it to open (or bring forward) the Claude desktop app. Hold it for a heart.

> Coral is an independent hobby project. It is not affiliated with, endorsed by,
> or sponsored by Anthropic. "Claude" is a trademark of Anthropic, used here only
> to describe which app Coral opens.

## Features

- Lives in the Control Strip, so it stays visible next to each app's own Touch Bar controls
- **Tap**: opens Claude Desktop, or brings it to the front (works even when Coral is asleep)
- **Hold** for half a second: a heart, without opening Claude
- Idles, blinks, walks and falls asleep after two minutes of rest
- Menu bar icon to show the preview window, trigger reactions or quit
- Respects Reduce Motion
- Passes no text or files to Claude; it only launches the app

## Requirements

- Apple silicon MacBook Pro with a Touch Bar
- macOS 12 or later
- Xcode Command Line Tools (`xcode-select --install`) to build

## Build

```sh
git clone <this repo>
cd coral
./build.sh
open Coral.app
```

In **System Settings > Keyboard > Touch Bar Settings**, choose App Controls and turn on
**Show Control Strip**. If the strip is expanded, collapse it to see Coral.

To start Coral automatically, add `Coral.app` in **System Settings > General > Login Items**.

## Tests

```sh
swiftc Motion.swift Tests.swift -o Tests && ./Tests
```

## Layout

| File | What it does |
| --- | --- |
| `main.swift` | App, Touch Bar item, menu bar icon, preview window, opening Claude |
| `Motion.swift` | Animation timing and reactions |
| `Strip.h` | Bridge to the Control Strip |
| `Art/` | 48x48 pixel animation frames |
| `AppIcon.icns` | App icon |

## Caveats

Coral uses undocumented macOS Control Strip interfaces (`DFRFoundation`). It may stop
working after a macOS update, and it can't be distributed through the Mac App Store.
Builds are signed locally (ad hoc) and not notarized, so a downloaded build will be
blocked by Gatekeeper; build from source, or right-click the app and choose Open.

## License

MIT, see [LICENSE](LICENSE).
