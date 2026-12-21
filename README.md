<p align="center">
  <img src="docs/assets/touchkeys.png" width="128" height="128" alt="TouchKeys app icon">
</p>

<h1 align="center">TouchKeys</h1>

**English** · [Русский](README.ru.md)

TouchKeys is a lightweight macOS utility for controlling windows, the Dock and Spotlight with trackpad gestures and Fn shortcuts. It runs in the background. Each group of actions has a switch in the app’s settings.

TouchKeys is developed with OpenAI Codex, an AI coding agent.

TouchKeys uses Russian when Russian is the primary macOS language. Otherwise it uses English. Reopen the app after changing the system language.

## Settings screenshots

| General | Trackpad |
| --- | --- |
| [<img src="docs/assets/screenshots/en/general.png" width="390" alt="General settings for login and the menu bar icon">](docs/assets/screenshots/en/general.png) | [<img src="docs/assets/screenshots/en/trackpad.png" width="390" alt="Trackpad settings for taps and swipes">](docs/assets/screenshots/en/trackpad.png) |

| Dock | Keyboard |
| --- | --- |
| [<img src="docs/assets/screenshots/en/dock.png" width="390" alt="Dock settings for clicks, swipes and Fn shortcuts">](docs/assets/screenshots/en/dock.png) | [<img src="docs/assets/screenshots/en/keyboard.png" width="390" alt="Keyboard settings for Spotlight and Activity Monitor">](docs/assets/screenshots/en/keyboard.png) |

## Getting started

1. On an Apple silicon Mac running macOS 27.2 or later, copy the signed `TouchKeys.app` to your Applications folder and open it. To build the app yourself, see the [development guide](CONTRIBUTING.md).
2. In **System Settings → Privacy & Security → Accessibility**, allow TouchKeys to control the Mac. If TouchKeys reports that it cannot access the trackpad, check **Input Monitoring** in the same section and reopen the app.
3. Reopen TouchKeys from Finder or Spotlight to change settings. Its Dock icon appears while settings are open. Under **General**, you can enable launch at login and an optional menu bar icon that opens settings or quits the app.

## Gestures

While either three-finger swipe is enabled, TouchKeys blocks three-finger scrolling. For two-finger swipes, position the pointer over the indicated part of the interface before starting the gesture.

| Where | Gesture | Result |
| --- | --- | --- |
| Under the pointer | Three-finger tap | Middle-click |
| Anywhere | Three fingers left / right | Previous / next track |
| Anywhere | Three fingers up / down | Raise / lower system volume based on swipe distance |
| Anywhere | Four-finger tap | Play / pause |
| Window title bar | Two fingers down / up | Hide the app / expand the window to the available screen area |
| Window title bar | Two fingers left / right | Switch to a neighboring running app in Dock order |
| Menu bar | Two fingers down / up | Minimize all windows / restore those windows and show hidden apps |
| Running app’s Dock icon | Two fingers up / down | Show and activate / hide the app |
| Active app’s Dock icon | Click | Hide the app. Click its icon again to bring it back. |

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Fn + grave accent (the ~ key) | Open Finder or hide it if already in front |
| Fn + 1 through Fn + 0 | Open apps by Dock position, skipping Finder. 0 selects the tenth app. A shortcut for the frontmost app hides it. |
| Fn + Tab | Open Spotlight’s Applications section |
| Fn + V | Open Spotlight’s clipboard history |
| Fn + Esc | Open Activity Monitor or hide it if already in front |

Press the same Spotlight shortcut again to close the panel. Press the other one to switch sections.

## Development

The app uses Swift and AppKit for settings and system actions, with a small C recognizer for trackpad input. Build and verification instructions are in [CONTRIBUTING.md](CONTRIBUTING.md). The [project instructions](AGENTS.md) map the source files and link the repository’s development skills.

## License

[MIT License](LICENSE)
