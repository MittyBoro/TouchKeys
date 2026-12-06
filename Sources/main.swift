import AppKit
import ServiceManagement

let keys = ["middleTap","windowSwipe","desktopSwipe","dockKeys","maximizeSwipe","switchSwipe","dockSwipe","spotlightApps","spotlightClipboard","activityMonitor","dockClick"]
let prefs = UserDefaults.standard
func gesture(_ action: Int32, _ x: Double, _ y: Double) {
    DispatchQueue.main.async {
        let p = CGPoint(x:x,y:y)
        if action == TouchMiddleClick {
            if prefs.bool(forKey:"middleTap") { middleClick(p) }
            return
        }
        if onMenuBar(p) {
            switch Int(action) {
            case TouchSwipeDown:
                if prefs.bool(forKey:"desktopSwipe") { setDesktopVisible(true) }
            case TouchSwipeUp:
                if prefs.bool(forKey:"desktopSwipe") { showHiddenApplications() }
            default: break
            }
            return
        }
        guard let hit = hitElement(at:p) else { return }
        if attr(hit,kAXSubroleAttribute) as? String == "AXApplicationDockItem" {
            if prefs.bool(forKey:"dockSwipe"), action == TouchSwipeUp || action == TouchSwipeDown {
                swipeDockItem(hit,show:action == TouchSwipeUp)
            }
            return
        }
        switch Int(action) {
        case TouchSwipeDown where prefs.bool(forKey:"windowSwipe"):
            guard let window = titleBarWindow(hit,at:p) else { return }
            var pid: pid_t = 0
            if AXUIElementGetPid(window,&pid) == .success, let app = NSRunningApplication(processIdentifier:pid) {
                hideApplication(app)
            }
        case TouchSwipeUp where prefs.bool(forKey:"maximizeSwipe"):
            if let window = titleBarWindow(hit,at:p) { maximize(window,at:p) }
        case TouchSwipeLeft, TouchSwipeRight:
            guard prefs.bool(forKey:"switchSwipe"), let window = titleBarWindow(hit,at:p) else { return }
            var pid: pid_t = 0
            if AXUIElementGetPid(window,&pid) == .success { switchNeighbor(from:pid,step:action == TouchSwipeLeft ? -1 : 1) }
        default: break
        }
    }
}

final class Agent: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: NSWindow?
    private var status: NSTextField?
    private var access: NSButton?
    private weak var loginSwitch: NSSwitch?
    private var menuItem: NSStatusItem?
    private let hotkeys = HotKeys()
    private var touchReady = false
    func applicationDidFinishLaunching(_ note: Notification) {
        prefs.register(defaults:Dictionary(uniqueKeysWithValues:keys.map { ($0,true) }))
        updateMenuIcon()
        configure()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        if !prefs.bool(forKey:"introduced") || !AXIsProcessTrusted() || !touchReady {
            settings()
            prefs.set(true,forKey:"introduced")
        }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        if panel != nil { configure(); refreshLoginItem() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { settings(); return true }
    @objc func wake() { inputStop(); configure() }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ note: Notification) { inputStop() }
    func configure() {
        let trusted = AXIsProcessTrusted()
        let tap = trusted && prefs.bool(forKey:"middleTap")
        let swipe = trusted && ["windowSwipe","desktopSwipe","maximizeSwipe","switchSwipe","dockSwipe"].contains { prefs.bool(forKey:$0) }
        inputEnable(tap,swipe)
        if tap || swipe { touchReady = inputStart(gesture) } else { inputStop(); touchReady = true }
        let keysReady = hotkeys.configure(dock:trusted && prefs.bool(forKey:"dockKeys"),
                                         apps:trusted && prefs.bool(forKey:"spotlightApps"),
                                         clipboard:trusted && prefs.bool(forKey:"spotlightClipboard"),
                                         monitor:trusted && prefs.bool(forKey:"activityMonitor"),
                                         click:trusted && prefs.bool(forKey:"dockClick"))
        var notes = [String]()
        if !trusted { notes.append("Для жестов и сочетаний клавиш разрешите TouchKeys управлять Mac.") }
        if !touchReady { notes.append("Нет доступа к трекпаду. Проверьте разрешение «Мониторинг ввода» и откройте приложение заново.") }
        if !keysReady { notes.append("Сочетания клавиш недоступны. Проверьте доступ TouchKeys в разделе «Универсальный доступ».") }
        status?.stringValue = notes.joined(separator:"\n")
        status?.isHidden = notes.isEmpty
        access?.isHidden = trusted
    }
    @objc func permission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
    @objc func toggle(_ sender: NSSwitch) {
        guard let key = sender.identifier?.rawValue else { return }
        prefs.set(sender.state == .on,forKey:key)
        if key == "menuBarIcon" { updateMenuIcon(); return }
        configure()
    }

    private func refreshLoginItem() {
        loginSwitch?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleLoginItem(_ sender: NSSwitch) {
        let service = SMAppService.mainApp
        defer { refreshLoginItem() }
        do {
            if sender.state == .on {
                if service.status == .notRegistered || service.status == .notFound { try service.register() }
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else if service.status == .enabled {
                try service.unregister()
            }
        } catch {
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems(); return }
            if let panel {
                let alert = NSAlert(error:error)
                alert.messageText = "Не удалось изменить автозапуск TouchKeys"
                alert.informativeText = error.localizedDescription
                alert.beginSheetModal(for:panel)
            }
        }
    }

    private func updateMenuIcon() {
        guard prefs.bool(forKey:"menuBarIcon") else {
            if let menuItem { NSStatusBar.system.removeStatusItem(menuItem) }
            menuItem = nil
            return
        }
        guard menuItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        if let url = Bundle.main.url(forResource:"Touches",withExtension:"svg"), let image = NSImage(contentsOf:url) {
            image.size = NSSize(width:22,height:22)
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.image = NSImage(systemSymbolName:"hand.tap",accessibilityDescription:"TouchKeys")
        }
        item.button?.setAccessibilityLabel("TouchKeys")
        item.button?.toolTip = "TouchKeys"
        let menu = NSMenu()
        menu.addItem(withTitle:"Настройки…",action:#selector(settings),keyEquivalent:",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:"Завершить TouchKeys",action:#selector(quit),keyEquivalent:"q").target = self
        item.menu = menu
        menuItem = item
    }

    private func settingsPage(_ section: SettingsSection) -> SettingsPage {
        let page = SettingsPage(section)
        func setting(_ key: String, _ title: String, _ detail: String? = nil) {
            page.addSwitch(title,detail:detail,key:key,enabled:prefs.bool(forKey:key),target:self,action:#selector(toggle(_:)))
        }
        switch section {
        case .general:
            page.group("Запуск и внешний вид")
            loginSwitch = page.addSwitch("Запускать при входе в систему",key:"launchAtLogin",
                                         enabled:SMAppService.mainApp.status == .enabled,target:self,action:#selector(toggleLoginItem(_:)))
            setting("menuBarIcon","Показывать значок в строке меню")
            let info = NSTextField(wrappingLabelWithString:"")
            info.preferredMaxLayoutWidth = 480
            page.addFooter(info); status = info
            let allow = NSButton(title:"Разрешить в системных настройках…",target:self,action:#selector(permission))
            page.addFooter(allow); access = allow
            page.addFooter(NSButton(title:"Завершить TouchKeys",target:self,action:#selector(quit)))
        case .trackpad:
            page.group("Касания")
            setting("middleTap","Средний клик","Коснитесь трекпада тремя пальцами.")
            page.group("Свайпы двумя пальцами по заголовку окна")
            setting("windowSwipe","Вниз — скрыть приложение")
            setting("maximizeSwipe","Вверх — развернуть окно")
            setting("switchSwipe","Влево или вправо — переключить приложение")
            page.group("Строка меню")
            setting("desktopSwipe","Показать рабочий стол","Два пальца вниз — показать рабочий стол, вверх — вернуть приложения.")
        case .dock:
            page.group("Значки приложений")
            setting("dockClick","Скрывать активное приложение по клику")
            setting("dockSwipe","Показывать и скрывать свайпом","Два пальца вверх — показать запущенное приложение, вниз — скрыть.")
            page.group("Клавиши Dock")
            setting("dockKeys","Открывать приложения по порядку","Fn + ~ — Finder, Fn + 1–0 — приложения Dock. Повтор скрывает активное приложение.")
        case .keyboard:
            page.group("Spotlight")
            setting("spotlightApps","Fn + Tab — приложения","Повторное нажатие закрывает Spotlight.")
            setting("spotlightClipboard","Fn + V — история буфера обмена","Повторное нажатие закрывает Spotlight.")
            page.group("Системные приложения")
            setting("activityMonitor","Fn + Esc — Мониторинг системы")
        }
        return page
    }

    @objc func settings() {
        if panel == nil {
            NSApp.setActivationPolicy(.regular)
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            tabs.transitionOptions = []
            for section in SettingsSection.allCases {
                let item = NSTabViewItem(viewController:settingsPage(section))
                item.label = section.rawValue
                item.image = NSImage(systemSymbolName:section.symbol,accessibilityDescription:nil)
                tabs.addTabViewItem(item)
            }
            let w = NSWindow(contentViewController:tabs)
            w.styleMask = [.titled,.closable]
            w.toolbarStyle = .preference
            w.toolbar?.displayMode = .iconAndLabel
            w.setContentSize(NSSize(width:540,height:438))
            w.title = "Настройки TouchKeys"
            w.isReleasedWhenClosed = false
            panel = w; w.delegate = self; w.center()
        }
        refreshLoginItem()
        configure()
        NSApp.activate(ignoringOtherApps:true)
        panel?.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification: Notification) {
        panel = nil; status = nil; access = nil
        NSApp.setActivationPolicy(.accessory)
    }
}

if CommandLine.arguments.contains("--check") {
    let gestures = inputTest()
    let digitCodes: [Int64] = [18,19,20,21,23,22,26,28,25,29]
    let shortcuts = digitCodes.enumerated().allSatisfy { i, code in
        HotKeys.shortcut(code,flags:.maskSecondaryFn) == .dock(.application(i)) &&
        HotKeys.shortcut(code,flags:[]) == nil && HotKeys.shortcut(code,flags:.maskAlternate) == nil &&
        HotKeys.shortcut(code,flags:[.maskSecondaryFn,.maskShift]) == nil
    }
    let finder = HotKeys.shortcut(50,flags:.maskSecondaryFn) == .dock(.finder) && HotKeys.shortcut(50,flags:[]) == nil && HotKeys.shortcut(10,flags:.maskSecondaryFn,iso:true) == .dock(.finder)
    let spotlight = HotKeys.shortcut(48,flags:.maskSecondaryFn) == .spotlight(.applications) &&
        HotKeys.shortcut(9,flags:.maskSecondaryFn) == .spotlight(.clipboard) &&
        HotKeys.shortcut(9,flags:.maskAlternate) == nil &&
        HotKeys.shortcut(48,flags:[]) == nil && HotKeys.shortcut(48,flags:.maskCommand) == nil &&
        HotKeys.shortcut(9,flags:.maskCommand) == nil && HotKeys.shortcut(9,flags:[.maskAlternate,.maskCommand]) == nil
    let monitor = HotKeys.shortcut(53,flags:.maskSecondaryFn) == .activityMonitor && HotKeys.shortcut(53,flags:[]) == nil
    print("activityMonitor=\(monitor)")
    print("spotlightShortcuts=\(spotlight)")
    print("finderShortcut=\(finder)")
    print("fnShortcuts=\(shortcuts)")
    let hardware = inputStart { _,_,_ in }
    inputStop()
    print("recognizer=\(gestures) trackpad=\(hardware)")
    exit(monitor && spotlight && finder && shortcuts && gestures && hardware ? 0 : 1)
}
let app = NSApplication.shared
let agent = Agent()
app.setActivationPolicy(.accessory)
app.delegate = agent
app.run()
