import AppKit
import Carbon
import IOKit.hidsystem

func togglePlayback() {
    pressMediaKey(Int(NX_KEYTYPE_PLAY))
}

func changeTrack(next: Bool) {
    pressMediaKey(Int(next ? NX_KEYTYPE_NEXT : NX_KEYTYPE_PREVIOUS))
}

func changeVolume(up: Bool) {
    pressMediaKey(Int(up ? NX_KEYTYPE_SOUND_UP : NX_KEYTYPE_SOUND_DOWN))
}

private func pressMediaKey(_ key: Int) {
    // Auxiliary control events encode the key in the high word and its phase in the low word.
    for phase in [NSEvent.EventType.keyDown, .keyUp] {
        let flags = phase.rawValue << 8
        let event = NSEvent.otherEvent(with:.systemDefined, location:.zero,
            modifierFlags:.init(rawValue:flags), timestamp:ProcessInfo.processInfo.systemUptime,
            windowNumber:0, context:nil, subtype:8, data1:(key << 16) | Int(flags), data2:-1)
        event?.cgEvent?.post(tap:.cghidEventTap)
    }
}

func attr(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}
func element(_ item: AXUIElement, _ key: String) -> AXUIElement? {
    guard let value = attr(item,key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}
func point(_ item: AXUIElement, _ key: String) -> CGPoint? {
    guard let value = attr(item,key), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
    var p = CGPoint.zero
    return AXValueGetValue(value as! AXValue,.cgPoint,&p) ? p : nil
}
func hitElement(at p: CGPoint) -> AXUIElement? {
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &hit) == .success else { return nil }
    return hit
}
func titleBarWindow(_ hit: AXUIElement, at p: CGPoint) -> AXUIElement? {
    guard let window = element(hit,kAXWindowAttribute) ?? (attr(hit,kAXRoleAttribute) as? String == kAXWindowRole ? hit : nil),
          let origin = point(window,kAXPositionAttribute),
          let button = element(window,kAXMinimizeButtonAttribute),
          let buttonPosition = point(button,kAXPositionAttribute) else { return nil }
    // Derive the title bar from the actual window-control row, including unified toolbars.
    let height = max(22, min(52, 2 * (buttonPosition.y - origin.y + 7)))
    guard p.y >= origin.y, p.y < origin.y + height else { return nil }
    return window
}

func maximize(_ window: AXUIElement, at p: CGPoint) {
    guard attr(window,"AXFullScreen") as? Bool != true,
          let main = NSScreen.screens.first,
          let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x:p.x,y:main.frame.maxY-p.y)) }) else { return }
    let frame = screen.visibleFrame
    var origin = CGPoint(x:frame.minX,y:main.frame.maxY-frame.maxY)
    var size = frame.size
    guard let position = AXValueCreate(.cgPoint,&origin), let dimensions = AXValueCreate(.cgSize,&size) else { return }
    AXUIElementSetAttributeValue(window,kAXPositionAttribute as CFString,position)
    AXUIElementSetAttributeValue(window,kAXSizeAttribute as CFString,dimensions)
    AXUIElementSetAttributeValue(window,kAXPositionAttribute as CFString,position)
}

func onMenuBar(_ p: CGPoint) -> Bool {
    guard let primary = NSScreen.screens.first else { return false }
    let cocoa = NSPoint(x:p.x,y:primary.frame.maxY-p.y)
    return NSScreen.screens.contains { screen in
        let band = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top)
        return screen.frame.insetBy(dx:0,dy:-0.01).contains(cocoa) && cocoa.y >= screen.frame.maxY-band
    }
}
func middleClick(_ p: CGPoint) {
    for kind: CGEventType in [.otherMouseDown,.otherMouseUp] {
        let event = CGEvent(mouseEventSource:nil,mouseType:kind,mouseCursorPosition:p,mouseButton:.center)
        event?.setIntegerValueField(.mouseEventClickState,value:1)
        event?.post(tap:.cghidEventTap)
    }
}
func hideApplication(_ app: NSRunningApplication) {
    if !app.hide() {
        let target = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(target,kAXHiddenAttribute as CFString,kCFBooleanTrue)
    }
}
enum MenuBarSwipe {
    // Serialize opposite swipes without blocking input while other apps respond.
    private static let queue = DispatchQueue(label:"local.touchkeys.mac.windows")
    private static var minimized: [AXUIElement] = []

    static func minimize() {
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isHidden
        }
        // Our settings window has no minimize button.
        if apps.contains(.current) { NSApp.hide(nil) }
        queue.async {
            for app in apps where app != .current && !app.isTerminated {
                let target = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(target,0.25)
                guard let windows = attr(target,kAXWindowsAttribute) as? [AXUIElement] else { continue }
                for window in windows {
                    AXUIElementSetMessagingTimeout(window,0.5)
                    guard attr(window,kAXMinimizedAttribute) as? Bool == false,
                          attr(window,"AXFullScreen") as? Bool != true,
                          AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanTrue) == .success else { continue }
                    // Keep the first batch across repeated swipes.
                    if !minimized.contains(where:{ CFEqual($0,window) }) {
                        minimized.append(window)
                    }
                }
            }
        }
    }

    static func restore() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.isHidden {
            app.unhide()
        }
        queue.async {
            for window in minimized.reversed() where attr(window,kAXMinimizedAttribute) as? Bool == true {
                AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
            }
            minimized.removeAll()
        }
    }
}
func toggleApplication(at url: URL) {
    let workspace = NSWorkspace.shared
    if let front = workspace.frontmostApplication, let frontURL = front.bundleURL,
       frontURL.resolvingSymlinksInPath().standardizedFileURL == url.resolvingSymlinksInPath().standardizedFileURL {
        hideApplication(front)
        return
    }
    workspace.openApplication(at:url,configuration:.init())
}
enum DockShortcut: Equatable {
    case finder
    case application(Int)
}
func openDockItem(_ shortcut: DockShortcut) {
    let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.finder")
    if shortcut == .finder, let finderURL {
        toggleApplication(at:finderURL)
        return
    }
    guard case let .application(index) = shortcut else { return }
    let finderName = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first?.localizedName ?? "Finder"
    let items = dockApplications()
    let apps = items.filter { item in
        if let url = attr(item,kAXURLAttribute) as? URL, let finderURL,
           url.standardizedFileURL == finderURL.standardizedFileURL { return false }
        return attr(item,kAXTitleAttribute) as? String != finderName
    }
    if apps.indices.contains(index) {
        let item = apps[index]
        if let url = attr(item,kAXURLAttribute) as? URL, url.isFileURL {
            toggleApplication(at:url)
        } else if let front = NSWorkspace.shared.frontmostApplication,
                  let name = front.localizedName, name == attr(item,kAXTitleAttribute) as? String,
                  NSWorkspace.shared.runningApplications.filter({ $0.localizedName == name }).count == 1 {
            hideApplication(front)
        } else {
            AXUIElementPerformAction(item,kAXPressAction as CFString)
        }
    }
}
func dockApplications() -> [AXUIElement] {
    guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first,
          let groups = attr(AXUIElementCreateApplication(dock.processIdentifier),kAXChildrenAttribute) as? [AXUIElement] else { return [] }
    return groups.flatMap { attr($0,kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        .filter { attr($0,kAXSubroleAttribute) as? String == "AXApplicationDockItem" }
}

func runningDockApplication(_ item: AXUIElement, among apps: [NSRunningApplication]) -> NSRunningApplication? {
    if let url = attr(item,kAXURLAttribute) as? URL {
        let path = url.resolvingSymlinksInPath().standardizedFileURL
        return apps.first { $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL == path }
    }
    guard attr(item,"AXIsApplicationRunning") as? Bool == true,
          let name = attr(item,kAXTitleAttribute) as? String else { return nil }
    let matches = apps.filter { $0.localizedName == name }
    return matches.count == 1 ? matches.first : nil
}

func swipeDockItem(_ item: AXUIElement, show: Bool) {
    guard let app = runningDockApplication(item,among:NSWorkspace.shared.runningApplications),
          !app.isTerminated else { return }
    if show {
        if app.isHidden { app.unhide() }
        app.activate(options:[])
    } else if !app.isHidden {
        hideApplication(app)
    }
}

func switchNeighbor(from pid: pid_t, step: Int) {
    let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
    let ordered = dockApplications().compactMap { runningDockApplication($0,among:running) }
    guard let start = ordered.firstIndex(where:{ $0.processIdentifier == pid }), ordered.count > 1 else { return }
    for distance in 1..<ordered.count {
        let app = ordered[(start + step * distance + ordered.count) % ordered.count]
        let target = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(target,0.25)
        guard let windows = attr(target,kAXWindowsAttribute) as? [AXUIElement], !windows.isEmpty else { continue }
        let window = element(target,kAXFocusedWindowAttribute) ?? windows[0]
        if app.isHidden { app.unhide() }
        if attr(window,kAXMinimizedAttribute) as? Bool == true {
            AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
        }
        app.activate(options:[])
        AXUIElementPerformAction(window,kAXRaiseAction as CFString)
        return
    }
}
enum SpotlightSection {
    case applications, clipboard
    var keyCode: CGKeyCode {
        CGKeyCode(self == .applications ? kVK_ANSI_1 : kVK_ANSI_4)
    }
}

final class SpotlightShortcuts {
    private static let strings = Bundle(path:"/System/Library/PrivateFrameworks/SpotlightServices.framework")
    private static let sectionLabels: [SpotlightSection:Set<String>] = [
        .applications: labels(["Applications","Apps"]),
        .clipboard: labels(["Clipboard","Pasteboard"])
    ]
    private static func labels(_ keys: [String]) -> Set<String> {
        let languages = Locale.preferredLanguages.map { Locale.Language(identifier:$0) }
        return Set(keys + keys.compactMap {
            strings?.localizedString(forKey:$0,value:nil,table:nil,localizations:languages)
        })
    }

    private var opening = false
    private var requested: SpotlightSection?

    // In macOS 27 the Spotlight search field can be hosted by Siri.
    private func focusedSearch() -> (pid: pid_t, placeholder: String)? {
        guard let field = element(AXUIElementCreateSystemWide(),kAXFocusedUIElementAttribute),
              attr(field,kAXIdentifierAttribute) as? String == "SpotlightSearchField" else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(field,&pid) == .success,
              let id = NSRunningApplication(processIdentifier:pid)?.bundleIdentifier,
              id == "com.apple.campo" || id == "com.apple.Spotlight" else { return nil }
        return (pid,attr(field,kAXPlaceholderValueAttribute) as? String ?? "")
    }

    private func select(_ section: SpotlightSection, in pid: pid_t) {
        for down in [true,false] {
            let event = CGEvent(keyboardEventSource:nil,virtualKey:section.keyCode,keyDown:down)
            event?.flags = .maskCommand
            event?.postToPid(pid)
        }
    }

    func toggle(_ section: SpotlightSection) {
        if opening {
            requested = requested == section ? nil : section
            return
        }
        if let search = focusedSearch() {
            if Self.sectionLabels[section]?.contains(search.placeholder) == true {
                toggleSearchPanel()
            } else {
                select(section,in:search.pid)
            }
            return
        }
        opening = true
        requested = section
        if section == .applications,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.apps.launcher") {
            NSWorkspace.shared.openApplication(at:url,configuration:.init()) { _,error in
                DispatchQueue.main.async {
                    if error != nil { self.opening = false; return }
                    self.waitForSearch(until:.now() + 2)
                }
            }
        } else {
            // Open the search panel itself so clipboard history never launches the Apps browser.
            toggleSearchPanel()
            waitForSearch(until:.now() + 2)
        }
    }

    private func toggleSearchPanel() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.apple.spotlight.toggle"),object:nil,userInfo:nil,deliverImmediately:true)
    }

    private func waitForSearch(until deadline: DispatchTime) {
        if let search = focusedSearch() {
            opening = false
            if let section = requested {
                if Self.sectionLabels[section]?.contains(search.placeholder) != true { select(section,in:search.pid) }
            } else { toggleSearchPanel() }
        } else if DispatchTime.now() < deadline {
            DispatchQueue.main.asyncAfter(deadline:.now() + .milliseconds(8)) { self.waitForSearch(until:deadline) }
        } else { opening = false }
    }
}

enum KeyboardShortcut: Equatable {
    case dock(DockShortcut), spotlight(SpotlightSection), activityMonitor
}

final class HotKeys {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var held = Set<Int64>()
    private let spotlight = SpotlightShortcuts()
    private var dockEnabled = false
    private var appsEnabled = false
    private var clipboardEnabled = false
    private var monitorEnabled = false
    private var clickEnabled = false
    private var mouseDown: (front:pid_t?, point:CGPoint, time:UInt64)?
    private var eventMask: CGEventMask = 0
    static let digits: [Int64:Int] = [18:0,19:1,20:2,21:3,23:4,22:5,26:6,28:7,25:8,29:9]
    static func shortcut(_ code: Int64, flags: CGEventFlags, iso: Bool = false) -> KeyboardShortcut? {
        let modifiers: CGEventFlags = [.maskSecondaryFn,.maskAlternate,.maskCommand,.maskShift,.maskControl]
        let keys = flags.intersection(modifiers)
        guard keys == .maskSecondaryFn else { return nil }
        if code == kVK_Escape { return .activityMonitor }
        if code == kVK_ANSI_V { return .spotlight(.clipboard) }
        if code == kVK_Tab { return .spotlight(.applications) }
        if code == kVK_ANSI_Grave || (iso && code == kVK_ISO_Section) { return .dock(.finder) }
        return digits[code].map { .dock(.application($0)) }
    }
    // Let Dock process the native click, including activation, dragging and contextual menus.
    private func observeClick(_ type: CGEventType, _ event: CGEvent) {
        let p = event.location
        let modifiers: CGEventFlags = [.maskAlternate,.maskCommand,.maskShift,.maskControl,.maskSecondaryFn]
        if type == .leftMouseDown {
            mouseDown = nil
            guard event.flags.intersection(modifiers).isEmpty else { return }
            let front = NSWorkspace.shared.frontmostApplication
            mouseDown = (front?.isHidden == false ? front?.processIdentifier : nil,p,event.timestamp)
            return
        }
        guard let down = mouseDown else { return }
        let moved = hypot(p.x - down.point.x,p.y - down.point.y) > 5
        if type == .leftMouseDragged {
            if moved { mouseDown = nil }
            return
        }
        mouseDown = nil
        guard !moved, event.timestamp >= down.time, event.timestamp - down.time < 500_000_000,
              event.flags.intersection(modifiers).isEmpty else { return }
        DispatchQueue.main.async {
            guard self.clickEnabled, let item = hitElement(at:p),
                  attr(item,kAXSubroleAttribute) as? String == "AXApplicationDockItem",
                  let app = runningDockApplication(item,among:NSWorkspace.shared.runningApplications) else { return }
            let clickedActiveApp = app.processIdentifier == down.front
            guard clickedActiveApp || app.isHidden else { return }
            DispatchQueue.main.asyncAfter(deadline:.now() + .milliseconds(70)) {
                guard self.clickEnabled, !app.isTerminated else { return }
                if clickedActiveApp {
                    if !app.isHidden { hideApplication(app) }
                } else if app.isHidden {
                    app.unhide()
                    app.activate(options:[])
                }
            }
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            mouseDown = nil
            held.removeAll()
            if let port { CGEvent.tapEnable(tap:port,enable:true) }
            return pass
        }
        if type == .scrollWheel {
            guard event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 else { return pass }
            let momentum = event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0
            return inputSuppressScroll(momentum) ? nil : pass
        }
        if type == .leftMouseDown || type == .leftMouseDragged || type == .leftMouseUp {
            observeClick(type,event)
            return pass
        }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyUp { return held.remove(code) == nil ? pass : nil }
        if held.contains(code) { return nil }
        let keyboardType = Int16(truncatingIfNeeded:event.getIntegerValueField(.keyboardEventKeyboardType))
        guard let shortcut = Self.shortcut(code,flags:event.flags,iso:KBGetLayoutType(keyboardType) == kKeyboardISO),
              event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return pass }
        switch shortcut {
        case .activityMonitor:
            guard monitorEnabled else { return pass }
            DispatchQueue.main.async {
                let workspace = NSWorkspace.shared
                if let url = workspace.urlForApplication(withBundleIdentifier:"com.apple.ActivityMonitor") {
                    toggleApplication(at:url)
                }
            }
        case .dock(let target):
            guard dockEnabled else { return pass }
            DispatchQueue.main.async { openDockItem(target) }
        case .spotlight(let section):
            guard section == .applications ? appsEnabled : clipboardEnabled else { return pass }
            DispatchQueue.main.async { self.spotlight.toggle(section) }
        }
        held.insert(code)
        return nil
    }
    func configure(dock: Bool, apps: Bool, clipboard: Bool, monitor: Bool, click: Bool, filterScroll: Bool) -> Bool {
        dockEnabled = dock
        appsEnabled = apps
        clipboardEnabled = clipboard
        monitorEnabled = monitor
        clickEnabled = click
        var mask: CGEventMask = 0
        if dock || apps || clipboard || monitor {
            mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        }
        if click {
            mask |= (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue) | (1 << CGEventType.leftMouseDragged.rawValue)
        }
        if filterScroll { mask |= 1 << CGEventType.scrollWheel.rawValue }
        if mask == eventMask, port != nil { return true }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil; port = nil; mouseDown = nil; held.removeAll()
        eventMask = mask
        if mask == 0 { return true }
        guard let tap = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,eventsOfInterest:mask,callback:{ _,type,event,context in
            guard let context else { return Unmanaged.passUnretained(event) }
            return Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue().handle(type,event)
        },userInfo:Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let runSource = CFMachPortCreateRunLoopSource(nil,tap,0)
        CFRunLoopAddSource(CFRunLoopGetMain(),runSource,.commonModes)
        port = tap; source = runSource
        CGEvent.tapEnable(tap:tap,enable:true)
        return true
    }
}
