# Coral guide

[Back to the one-command install](README.md)

Coral is a pixel pet for the MacBook Pro Touch Bar. It keeps your app shortcuts and Control Strip in place. Tap to open Claude Desktop or hold for half a second for a heart. After two quiet minutes, Coral falls asleep.

| <img src="Art/walk1_r.png" width="48" alt="Walking"> | <img src="Art/alert1_r.png" width="48" alt="Alert"> | <img src="Art/done1_r.png" width="48" alt="Done"> | <img src="Art/happy_r.png" width="48" alt="Heart"> | <img src="Art/sleep1_r.png" width="48" alt="Sleeping"> |
|:---:|:---:|:---:|:---:|:---:|
| Walking | Needs you | Done | Long press | Sleeping |

## Quick install

The [installer](get.sh) downloads the [universal Mac app](download/Coral-1.2.2.zip), checks its SHA-256 digest and code signature, and opens it from `~/Applications`. It uses only tools included with macOS, runs without administrator access, and leaves Claude settings unchanged. If you run it again, it reopens your existing installation.

The prebuilt app targets macOS 12 or later on Apple silicon and macOS 13 or later on Intel. It is ad hoc signed and has not been notarized by Apple. If macOS blocks the download, use the source build below. To update an older copy, quit Coral and move the old app out of `~/Applications` before running the quick install again.

## Build from source

Use a MacBook Pro with a Touch Bar and macOS 12 or later. Coral builds for your Mac with Apple's Command Line Tools. The app uses only the system frameworks. No MTMR, Homebrew, Python, extra Claude CLI, server or API key is required.

1. If you don't already have Apple's build tools, run `xcode-select --install` and wait for installation to finish.
2. Quit any running copy of Coral using the pet icon in the menu bar.
3. Run the following in Terminal.

```sh
git clone https://github.com/Misk507/coral.git
cd coral
./install.sh
```

The installer builds and tests the app, then opens it from `~/Applications`. To run on sign-in, add that copy to **System Settings → General → Login Items**. For a manual build, run `./build.sh` and open `Coral.app`.

If the pet is missing, go to **System Settings → Keyboard → Touch Bar Settings**. Choose **App Controls**, enable **Show Control Strip** and collapse the expanded strip. Quit any app that replaces the Touch Bar. Choose **Refresh Control Strip** in Coral's menu.

## Connect Claude locally

**Tap** to open or focus Claude Desktop, even if the pet is sleeping. **Hold for half a second** to show a heart. You can use the animations without Claude installed.

**Upgrading from 1.2?** Quit Coral, install the new build and recheck **Claude Code alerts** to add question handling. A hook begins with the next matching event. Questions that were already open do not get replayed automatically.

For automatic alerts, open the white pet in the Mac menu bar → **Coral on the Touch Bar** → **Claude Code alerts**. Start a fresh local session in Claude Desktop's **Code** tab or Claude Code in a terminal. Approve the hook change in Claude if it asks.

- A green check appears for five seconds when Claude Code finishes responding.
- An exclamation mark appears as soon as Claude calls `AskUserQuestion` or requests a plan review. It stays visible even with Claude in front. Answer, cancel, tap Coral or choose **Clear Alert** to dismiss it.
- Permission and elicitation notifications also show an exclamation mark. Switching to Claude clears these ordinary alerts.
- Use **Test Question**, **Test Alert** and **Test Done** from the menu to preview the signals. The preview sends local events without starting an AI request.

[Claude Code Desktop](https://code.claude.com/docs/en/desktop#shared-configuration) shares user settings with the CLI for local sessions. Regular Claude Chat conversations do not provide these hooks. The integration runs locally. Claude itself still uses its normal service.

### What changes on your Mac

The switch is off by default. Enabling it adds five [command hooks](https://code.claude.com/docs/en/hooks) to `~/.claude/settings.json` for local Code projects. Coral keeps the first existing settings file as `settings.json.before-coral` in the same folder. Unchecking the switch removes Coral's commands and retains unrelated settings.

| Claude Code event | Message sent to Coral |
| --- | --- |
| `PreToolUse` for `AskUserQuestion` or `ExitPlanMode` | `coral://question` |
| `PostToolUse` and `PostToolUseFailure` for the same tools | `coral://answered` |
| `Stop` | `coral://done` |
| `Notification` for permission or elicitation prompts | `coral://notify` |

The hooks use Apple's `/usr/bin/open` and discard standard input. They never send prompts, replies, file paths or API keys to Coral. Coral makes no network calls. The local URL scheme can also be triggered by other apps, so treat alerts as visual cues. They cannot grant Claude permissions.

## Optional scripting

The included `coral` command works from this folder without installation.

```sh
./coral notify "Ready for review"
./coral done "Build finished"
./coral notify --here "Return to this terminal"
./coral notify --open com.apple.Mail "Check Mail"
./coral clear
./coral hop
./coral heart
```

A custom alert can set a bundle ID for the next tap. By default, taps open Claude Desktop. To stop using Coral, uncheck **Claude Code alerts**, remove Coral from Login Items, quit it, and move the app to the Trash.

## Development

Run `./test.sh` for animation and settings tests. Tests use temporary configuration files. Run `./build.sh` to build the app without installing it.

| Source | Purpose |
| --- | --- |
| [Motion.swift](Motion.swift) | Walking, reactions, sleep and interrupted transitions |
| [ClaudeHooks.swift](ClaudeHooks.swift) | Local hook configuration and removal |
| [main.swift](main.swift) | Touch Bar, menu, preview and URL handling |
| [Strip.h](Strip.h) | System Control Strip bridge |
| [Art](Art) | 48 × 48 pixel sprites |

Coral uses undocumented macOS Control Strip interfaces that can change in system updates. Builds are locally signed and unnotarized. The graphics above use the actual animation frames. The GIF is an enlarged preview.

[MIT license](LICENSE). Independent project, unaffiliated with Anthropic or Apple.
