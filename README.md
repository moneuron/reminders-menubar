# Reminders MenuBar

A minimal, English-only macOS 26+ menu bar app for Apple Reminders.

This is a local redesigned fork of [Reminders MenuBar](https://github.com/DamascenoRafael/reminders-menubar) by **Rafael Damasceno**, licensed under the [GNU General Public License v3.0](LICENSE).

## Features

- **Unified add & search input** — one slim `"New or search"` field to add new reminders or search existing ones (`Return` adds unless a match is selected; `↓`/`↑` navigates, `Space` completes, `Return` edits, `Esc` dismisses/closes; accent-, case-, and width-insensitive search across titles, notes, lists, tags, and links).
- **Dynamic content-hugging popover** — 300 pt wide, tightly fits content with zero blank vertical space, scrolls smoothly up to 480 pt, and shrinks back down as items are completed or filtered away.
- **Clear schedule grouping** — **Today** (including overdue reminders), **Upcoming** (every reminder dated after today), and **Anytime** (all undated reminders), plus optional **Group by list**. Group headings are hidden when only one group is visible, with no section counts or row dividers.
- **Minimal list styling** — list color appears only on each reminder's completion circle, centered on the first line of the title, with tooltip and VoiceOver labels.
- **Lossless completion Undo & inline editing** — brief inline Undo bar after completing a reminder restores exact prior completion state (including subtasks), while deletions keep a confirmation dialog. Click or press `Return` on a selected row to edit all reminder fields in place.
- **Single `...` menu** — multi-list and tag filters, `Group by list`, `Show completed`, `Reload`, `Settings…`, and `Quit`.
- **Natural-language input** — parse dates/times, lists (`@list`/`/list`), priorities (`!`, `!!`, `!!!`), flag (`!f`), urgent (`!u`), recurrence, and tags (`#tag`) with one quiet parsed summary line while typing.
- **Streamlined Settings** — one compact tabless Settings window with `Launch at login`, `Menu bar shows` (`Icon`, `Icon + count`, `Next reminder`), and `New reminders go to`, paired with the minimal monochrome template menu bar logo.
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
- Multi-tab settings, icon picker, appearance overrides, custom sort/copy/preview knobs, and legacy icon assets.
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
