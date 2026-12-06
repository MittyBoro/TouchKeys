# Working on TouchKeys

TouchKeys is a native macOS background utility for Apple silicon. Keep the idle path event-driven. Use the existing AppKit controls and input subscriptions when adding behavior.

## Where changes belong

| File | Responsibility |
| --- | --- |
| [Sources/Input.c](Sources/Input.c) and [Input.h](Sources/Input.h) | Trackpad subscription, contact lifetimes, gesture recognition and replay checks. The C callback returns an action and the pointer position captured for the stroke. |
| [Sources/Actions.swift](Sources/Actions.swift) | Accessibility hit testing, window and Dock actions, Spotlight selection, Fn shortcuts and mouse event handling. |
| [Sources/main.swift](Sources/main.swift) | Routes gestures, registers preferences, configures input, builds the settings pages and handles app lifecycle, login items, menu bar and the check entry point. |
| [Sources/Settings.swift](Sources/Settings.swift) | Native preference sections and switch rows with accessibility identifiers. |
| [Info.plist](Info.plist) and [build.sh](build.sh) | Bundle identity, versions, minimum OS, compilation, artwork packaging and signature verification. |

## Project skills

- [TouchKeys input](.agents/skills/touchkeys-input/SKILL.md) for touch recognition, Dock clicks, window actions or Fn shortcuts.
- [TouchKeys settings](.agents/skills/touchkeys-settings/SKILL.md) for preferences, menu bar, login items and settings-window lifecycle.
- [TouchKeys build](.agents/skills/touchkeys-build/SKILL.md) for packaging, signed updates and hardware verification.
- [TouchKeys commit](.agents/skills/touchkeys-commit/SKILL.md) for recording scoped changes with an English commit message.
- [TouchKeys push](.agents/skills/touchkeys-push/SKILL.md) for publishing commits to a GitHub branch and verifying the remote revision.
- [TouchKeys release](.agents/skills/touchkeys-release/SKILL.md) for publishing a signed macOS ZIP and its checksum as a versioned GitHub Release.

## Change boundaries

- Write all Git commit messages in English, including the subject and any body.
- Preserve saved preference keys when adjusting labels or moving controls. Keep the English and Russian settings text and the two README feature tables consistent with the implemented bindings.
- Keep the installed bundle identifier and signing identity stable across updates. Use the build script from the source tree. Make edits to sources and artwork inputs rather than patching compiled bundle contents.
- Match verification to the change. The in-app check covers input logic and hardware startup. Dock, Spotlight and settings behavior also depend on the live macOS session. Commands and prerequisites are in [CONTRIBUTING.md](CONTRIBUTING.md).
