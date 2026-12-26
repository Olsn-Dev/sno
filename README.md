<p align="center">
  <img src="docs/logo.png" alt="Snø logo: a small snow cloud with a knitted hat and a sword" width="260">
</p>

<p align="center">A native macOS dashboard that gathers student life in one window.</p>

![The Snø dashboard with demo data](docs/screenshot.jpg)

## Status

Early development. The app has its design and all its pages, and courses are saved on your Mac.
Everything else is **demo data**: nothing is read from or sent to any service yet. The UI is in Swedish.

## Themes

Pick one in Settings: **Nysnö** (light), **Polarnatt** (dark), **Stugan** (cream and red) or automatic, which
follows the macOS appearance.

## Planned

| Step | What it adds |
| --- | --- |
| Calendar | Your schedule from Apple Calendar |
| Canvas | Courses, assignments, announcements and grades |
| Study tutor "Clåde" | Chat with your course material, exam analysis, practice exams (AI backend to be decided) |
| Tasks | TickTick, synced both ways |
| Mail | Gmail and Microsoft 365 |

## Build

Requires macOS 26 or later on Apple Silicon, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

```bash
xcodebuild -project Sno.xcodeproj -scheme Sno -destination 'platform=macOS,arch=arm64' -derivedDataPath build test
```

```bash
open build/Build/Products/Debug/Sno.app
```

The build is ad-hoc signed. `Sno.xcodeproj` is generated from `project.yml` and is not checked in.

## Project layout

| Folder | Contents |
| --- | --- |
| `App/` | Entry point, state, models, demo data, shell |
| `Design/` | Theme, background, glass and reusable components |
| `Features/` | One folder per page |
| `Integrations/` | One folder per service (not started) |
| `Persistence/` | SwiftData storage |
| `StudyKit/` | The study tutor: PDF course material, chat with verified citations, model choice and usage meter |
| `Tests/` | Swift Testing |

## Clåde

Clåde runs through your own [Claude Code](https://code.claude.com) login (`claude auth login`) and counts
against your subscription's limits. The lightest tasks use Haiku; otherwise Sonnet, or Opus if you choose it. Snø handles no API key. This is for personal use: distributing an app
that runs on users' subscriptions is not allowed without Anthropic's approval.

A question sends only the relevant pages of that course, as text plus an image of the two best matching ones.
Claude answers from that material, and Snø checks in code that every quoted passage is on the page it names
before showing it as a source. Formulas are drawn by a small built-in renderer for the
common parts of LaTeX; anything it does not understand is shown as written.

Files are sorted into old exams, notes and other material. The exam analysis sends each old exam to Claude once,
keeps only tasks whose quoted text is on the page, takes points only from that text and does the counting in
code. It shows what old exams contained, not a prediction.

## Sandbox

The app is **not sandboxed**, because it runs your own Claude Code installation. It therefore has the same
access to your files as other ordinary apps. Claude itself is started with no tools.

## Secrets

Never commit API keys, access tokens or client secrets. Anything a user has to supply is entered in the
app and stored in the macOS Keychain.

## Design notes

- Only the window shell uses Liquid Glass. Cards and controls are translucent fills, because glass cannot
  sample other glass.
- Reduce Transparency and Reduce Motion are respected.
- The winter backgrounds are drawn in code. Colours are roles looked up in the current theme (`Design/Theme.swift`).
- `xcodebuild` does not write new strings back to the string catalog. Building in Xcode does.

## Contributing

Suggestions and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License

[PolyForm Noncommercial 1.0.0](LICENSE). You may use, change and share Snø for noncommercial purposes, as
defined in the license. Selling it or other commercial use requires a separate license from Olsn-Dev. The
license does not grant permission to use the Snø name or mascot as a trademark.
