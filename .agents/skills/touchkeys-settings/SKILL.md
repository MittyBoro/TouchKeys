---
name: touchkeys-settings
description: Add or change TouchKeys AppKit settings, saved switches, login items, menu bar controls or Dock visibility.
---

# Change a preference

Look up the setting in `Agent.settingsPage(_:)` in [main.swift](../../../Sources/main.swift). The four toolbar sections and the reusable row layout are in [Settings.swift](../../../Sources/Settings.swift).

1. Determine the source of truth. Gesture and shortcut switches use UserDefaults. The login switch reads `SMAppService.mainApp.status`, including when the app becomes active again. A new menu bar preference is off on a fresh install because it is outside the list of default-on feature keys.
2. Keep the existing key when changing the label. The row uses it as both the switch identifier and the accessibility identifier. Provide matching English and Russian labels in the Localizable.strings tables and add detail when the gesture location, direction or shortcut needs explanation.
3. Apply the setting through its owner. Input changes update event subscriptions. Menu bar changes create or remove the retained status item immediately. Login changes register or unregister the main app and refresh the switch from the system.
4. Verify persistence by closing and reopening settings. When changing window lifecycle, check the Dock tile while the window is open and after it closes. When changing the menu item, test opening settings from it while TouchKeys is running in the background.

Preserve Finder or Spotlight reopening as an entry point when the menu bar icon is off. Update the [English](../../../README.md) and [Russian](../../../README.ru.md) descriptions for user-visible changes.
