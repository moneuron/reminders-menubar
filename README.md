# Reminders MenuBar

A minimal, English-only macOS 26+ menu bar app for Apple Reminders.

This is a local redesigned fork of [Reminders MenuBar](https://github.com/DamascenoRafael/reminders-menubar) by **Rafael Damasceno**, licensed under the [GNU General Public License v3.0](LICENSE).

## Features

- **Unified add & search input** — one field to add new reminders or search existing ones (`Return` adds unless a match is selected; accent-, case-, and width-insensitive search across titles, notes, lists, tags, and links).
- **Clear schedule grouping** — **Today** (including overdue reminders), **Upcoming** (every reminder dated after today), and **Anytime** (all undated reminders), plus optional **Group by list**.
- **Minimal list styling** — list color appears only on each reminder's circle, with tooltip and VoiceOver labels; no dividers or empty groups.
- **Inline editing & full reminder support** — view and edit details directly in place, including lists, due dates/times, priority, flag, urgent, tags, recurrence, subtasks, notes, external links, completion, copy, and delete.
- **Single `...` menu** — multi-list and tag filters alongside view/app controls.
- **Natural-language input** — parse dates/times, lists, priorities (`!`, `!!`, `!!!`), flag (`!f`), urgent (`!u`), and tags (`#tag`) while typing.
- **Menu bar customization** — counter and upcoming reminder preview, plus a new minimal monochrome template logo while preserving all 13 existing saved icon choices.
- **Launch at Login** — handled directly via `SMAppService.mainApp`.
- **Zero external dependencies** — pure Swift 6 / SwiftPM build targeting macOS 26+.

## What Was Removed

Compared to upstream, this fork removes:

- Support for macOS versions older than macOS 26 (`#available` fallbacks, legacy EventKit APIs, `AppCommands`).
- Non-English localizations (`Localizable.xcstrings`, `InfoPlist.xcstrings`, localization helpers, language picker).
- Sparkle / App Store update checking (`UpdateService`, `appcast.xml`, update UI/entitlements, unused network client entitlement).
- Legacy login-item launcher target (`reminders-menubar-launcher/`, `SMLoginItemSetEnabled` migration).
- `KeyboardShortcuts` dependency and global open shortcut.
- Popover resizing (`MainPopoverSizing`, resize handle, custom cursor, size preference).
- 12/24-hour time format and first-weekday overrides (follows macOS system settings instead).
- Xcode project files, outdated docs/images, and upstream funding/lint configs.

## Building & Testing

Requires macOS 26+ and Xcode Command Line Tools (`MacOSX26.5.sdk`). No Xcode app or developer account is needed.

```sh
./scripts/build-app.sh          # build and ad-hoc sign dist/Reminders MenuBar.app (release)
./scripts/build-app.sh --debug  # debug build
./scripts/test.sh               # run the Swift Testing suite
```

See [docs/development.md](docs/development.md) for package structure, signing/entitlement details, and CLT build notes.

## Credits & License

Originally created by **Rafael Damasceno** ([DamascenoRafael/reminders-menubar](https://github.com/DamascenoRafael/reminders-menubar)).

This project is licensed under the terms of the GNU General Public License v3.0. See [LICENSE](LICENSE) for details.
