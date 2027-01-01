<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.jpg">
    <img src="docs/hero-light.jpg" alt="Snø: student life in one window. A snow cloud with a beanie and a sword next to the app's dashboard.">
  </picture>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%2B-1A2340?style=flat-square" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Apple_Silicon-arm64-1A2340?style=flat-square" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-1A2340?style=flat-square" alt="Swift 6">
  <img src="https://img.shields.io/badge/license-PolyForm_NC-98C3EC?style=flat-square" alt="License: PolyForm Noncommercial">
</p>

**Snø** is a macOS app that brings your schedule, tasks, email and exam revision into one place, with a study tutor
that answers from your own course material. The app speaks English and Swedish and is in early development.

[Download](#download) · [Connect Claude or Gemini](#connect-claude-or-gemini) · [Build it yourself](#build-it-yourself) · [How your data is handled](docs/privacy.md)

![The dashboard with study load, focus timer, the week's schedule and today's tasks. Demo data.](docs/dashboard.png)

## What Snø does

| | |
| --- | --- |
| **Focus** | A focus timer with Pomodoro, 52/17, 90/20 or your own times, and focus time per course. |
| **Notifications** | An optional reminder the evening before deadlines and exams, and one for the levels of the day. |
| **Backup** | Save courses, files and tasks to one file and restore it later. |
| **Tasks** | Type "CAD due Thursday" and the date is read. Import courses and tasks from a screenshot, get suggestions from your schedule and sync with TickTick. |
| **Schedule** | Your schedule from Apple Calendar and the calendar link of your course platform, read only. Click an event to see more. |
| **Email** | The inboxes of Apple Mail, read only. Promotions are set aside, and Calm shows only what seems to need you. |
| **Courses** | Each course collects its tasks and files, and Snø leads you through setting it up. Chat about your course material with sources, send pictures of a task or your own attempt, guided learning where Snø asks and you work it out, figures and graphs that Snø draws, exam analysis and an exam readiness meter, step by step grading, mock exams and flashcards, also made from what you got wrong. |
| **Study path** | A level for each topic, in the order you choose: from the basics, easy to hard, straight to the exam or your own. Each level has a few short steps and a final test with one to five stars per answer. A plan up to exam day follows your pace. |
| **Study calendar** | The week in all courses, day by day: the levels planned, what is done or missed, hand-ins and exams. Or the whole plan of each course up to its exam. |
| **Streak and rank** | One cleared level a day keeps the streak, and one missed day a week is forgiven. The same days raise your rank. The profile shows it all, with study time and how each course is going. |
| **Snø** | Ask the mascot from any page (⌘J). Pick its look, voice and personality. |
| **Snø in the notch** | Off until you turn it on. A menu at the top of the screen: scan a task or add a course by marking part of the screen, ask about what you see, send a screenshot or a file to the course chat, a quick flashcard, drop a file into a course and see what Spotify or Music is playing. |

![The tasks page with overdue, today's and upcoming tasks. Demo data.](docs/tasks.png)

An email client of its own is an idea for later. See the [roadmap](ROADMAP.md).

## Download

1. Get `Sno-<version>.dmg` under [Releases](../../releases/latest), open it and drag **Sno** to Applications.
2. The app is not notarized by Apple, so macOS stops it the first time. Open **System Settings → Privacy &
   Security** and choose **Open Anyway**.

When there is a new version, an icon appears next to the name. **Update and restart** downloads it, checks that the
file matches the published one and replaces the app.

Requires macOS 26 or later on Apple Silicon.

## Connect Claude or Gemini

The study tutor and the questions you write to Snø need an AI. The rest of the app works without one. **One is
enough**: Claude through Claude Code, or Gemini through the Antigravity CLI. Both use your own account.

Open **Terminal** (press ⌘ Space and type *Terminal*), paste one command at a time and press Return.

### Claude

Needs a paid Claude subscription, such as Pro or Max. The free plan does not include Claude Code.

1. Install [Claude Code](https://code.claude.com/docs/en/setup):

   ```bash
   curl -fsSL https://claude.ai/install.sh | bash
   ```

2. Log in with your Claude account. A browser window opens.

   ```bash
   ~/.local/bin/claude auth login
   ```

### Gemini

Needs a Google account. How much you can ask depends on your plan.

1. Install the [Antigravity CLI](https://antigravity.google/docs/cli-getting-started):

   ```bash
   curl -fsSL https://antigravity.google/cli/install.sh | bash
   ```

2. Sign in with your Google account. A browser window opens.

   ```bash
   ~/.local/bin/agy login
   ```

### Then, in Snø

Open **Settings → Snø and studying**, pick **Claude Code** or **Antigravity (Gemini)** and press **Test the connection**.

## Language

The app follows the language of your Mac. You can choose English or Swedish under **Settings → Appearance**.

## Good to know

- What you ask the study tutor is sent to the AI you picked, Claude or Gemini. Events and email subjects are only
  sent if you have said yes.
- The app runs **without a sandbox**, because it starts your own installation of Claude Code or Antigravity. It has
  the same access to your files as other ordinary apps. Claude is started without tools. Antigravity cannot be
  started without them, so Snø denies every tool call and stops the program if one is attempted. The one exception is
  web search, for a separate request with only your question, rewritten when it builds on the chat, and the course name. It can be turned off.
- The study tutor can be wrong. Check what matters.
- The study tutor starts the unmodified Claude Code that you have logged in to yourself. Snø handles neither your
  login nor any key. Anthropic's terms limit how other people's apps may use a subscription, and it is not confirmed
  that they allow an app like this to be distributed. Snø is not affiliated with Anthropic.
  The same holds for Antigravity: Snø starts your own installation, it is not confirmed that Google's terms allow
  that from a distributed app, and Snø is not affiliated with Google.

More about what is stored and sent: [docs/privacy.md](docs/privacy.md).

## Build it yourself

Requires Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project Sno.xcodeproj -scheme Sno -destination 'platform=macOS,arch=arm64' -derivedDataPath build test
open build/Build/Products/Debug/Sno.app
```

An ordinary build is called **Snø-test** and has its own settings and data, so that it never touches the installed
app. Add `-configuration Release` to build the real one.

## Folders

| Folder | Contents |
| --- | --- |
| `App/` | Launch, state, models and the window shell |
| `Design/` | Theme, background and reusable components |
| `Features/` | One folder per page |
| `Integrations/` | Calendar, Mail and TickTick |
| `Persistence/` | Storage of courses and tasks |
| `StudyKit/` | The study tutor and the reading of text and screenshots |
| `Tests/` | Swift Testing |
| `site/` | The landing page |

## Contributing and license

Suggestions and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Report security problems
as described in [SECURITY.md](SECURITY.md).

[PolyForm Noncommercial 1.0.0](LICENSE). You may use, change and share Snø for noncommercial purposes, as the license
defines them. Selling it and other commercial use require a separate license from Olsn-Dev. The license does not
grant the right to use the name Snø or the mascot as a trademark.
