---
name: touchkeys-input
description: Implement or debug TouchKeys trackpad gestures, Dock clicks, window actions and Fn shortcuts on macOS.
---

# Change an input action

Start at the input source. Trackpad frames enter [Input.c](../../../Sources/Input.c) and reach the Swift gesture router in [main.swift](../../../Sources/main.swift). Keyboard and Dock mouse events enter `HotKeys.handle` in [Actions.swift](../../../Sources/Actions.swift).

- **Trackpad** — Keep the driver callback short. Use the pointer position captured at the start of the stroke to resolve its target. The recognizer latches a fired action through brief contact dropouts so one swipe over stacked windows affects one app. Extend `inputTest()` with the contact sequence that exercises a changed recognizer.
- **Window and Dock actions** — Preserve the distinction between hiding an app, resizing its window and showing the desktop. For Dock swipes, resolve the item under the pointer to a running app. For ordinary Dock clicks, use the app that was frontmost on mouse-down and let Dock receive the native event. Check modified clicks, drags and a click on a background app when changing this path.
- **Keyboard** — Match physical keycodes and exact modifiers in `HotKeys.shortcut`. Pass unbound and disabled combinations through. Preserve held-key tracking so repeats and key-up match the intercepted key-down. Add positive and negative mappings to the `--check` branch in main.swift.
- **Spotlight** — Exercise the shortcut with Spotlight closed, with the same section open, and with the other section open. The clipboard shortcut should start from the search panel. Inspect the section label or focus for verification without reading clipboard contents.

For a new switchable action, wire the setting into `Agent.configure()` or the gesture dispatcher as appropriate. Verify both the enabled and disabled path using the [development guide](../../../CONTRIBUTING.md).
