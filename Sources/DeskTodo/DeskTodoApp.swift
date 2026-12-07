import AppKit
import Combine
import ServiceManagement

@main
struct DeskTodoMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var store: TodoStore!
    private var panelController: FloatingPanelController!
    private var statusItem: NSStatusItem!
    private var hotKey = GlobalHotKey()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStandardEditMenu()
        store = TodoStore()
        panelController = FloatingPanelController(store: store)
        setupStatusItem()
        setupHotKey()
        observeBadgeCount()

        panelController.show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController?.showAndFocus()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.unregister()
    }

    // MARK: - Standard Edit Menu (enables Cmd+C/V/X/A/Z in TextFields for accessory apps)

    private func setupStandardEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "退出 DeskTodo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(NSMenuItem(title: "撤销", action: Selector(("undo:")), keyEquivalent: "z"))
        let redoItem = NSMenuItem(title: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenuItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Menu Bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusItemBadge(remainingCount: store.remainingCount)

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    private func observeBadgeCount() {
        store.$items
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in
                let remaining = items.filter { !$0.isDone }.count
                self?.updateStatusItemBadge(remainingCount: remaining)
            }
            .store(in: &cancellables)
    }

    private func updateStatusItemBadge(remainingCount: Int) {
        guard let button = statusItem?.button else { return }
        let image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "DeskTodo")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageLeading

        button.title = remainingCount > 0 ? " \(remainingCount)" : ""
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggleTitle = panelController.isVisible ? "隐藏桌面待办 (⌥T)" : "显示桌面待办 (⌥T)"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(togglePanel), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let focusItem = NSMenuItem(title: "快速添加待办", action: #selector(focusInput), keyEquivalent: "n")
        focusItem.target = self
        menu.addItem(focusItem)

        menu.addItem(.separator())

        let floatingItem = NSMenuItem(title: "固定模式：悬浮置顶", action: #selector(setFloatingMode), keyEquivalent: "")
        floatingItem.target = self
        floatingItem.state = store.settings.pinMode == .floating ? .on : .off
        menu.addItem(floatingItem)

        let desktopItem = NSMenuItem(title: "固定模式：贴在桌面壁纸", action: #selector(setDesktopMode), keyEquivalent: "")
        desktopItem.target = self
        desktopItem.state = store.settings.pinMode == .desktop ? .on : .off
        menu.addItem(desktopItem)

        let collapseItem = NSMenuItem(
            title: store.settings.isCollapsed ? "展开面板" : "折叠成小条",
            action: #selector(toggleCollapse),
            keyEquivalent: ""
        )
        collapseItem.target = self
        menu.addItem(collapseItem)

        let resetPosItem = NSMenuItem(title: "复位到屏幕右上角", action: #selector(resetPosition), keyEquivalent: "")
        resetPosItem.target = self
        menu.addItem(resetPosItem)

        menu.addItem(.separator())

        let launchAtLoginItem = NSMenuItem(title: "开机自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginItem.target = self
        launchAtLoginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(launchAtLoginItem)

        let openDataItem = NSMenuItem(title: "打开本地数据目录 (JSON / Markdown)", action: #selector(openDataFolder), keyEquivalent: "")
        openDataItem.target = self
        menu.addItem(openDataItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 DeskTodo", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    @objc private func togglePanel() {
        if panelController.isVisible {
            panelController.hide()
        } else {
            panelController.showAndFocus()
        }
    }

    @objc private func focusInput() {
        panelController.showAndFocus()
    }

    @objc private func setFloatingMode() {
        store.settings.pinMode = .floating
        panelController.show()
    }

    @objc private func setDesktopMode() {
        store.settings.pinMode = .desktop
        panelController.show()
    }

    @objc private func toggleCollapse() {
        store.settings.isCollapsed.toggle()
        panelController.show()
    }

    @objc private func resetPosition() {
        panelController.resetToTopRight()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Launch at login toggle failed: \(error.localizedDescription)")
        }
    }

    @objc private func openDataFolder() {
        NSWorkspace.shared.open(store.storageDirectory)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - HotKey

    private func setupHotKey() {
        hotKey.registerOptionT { [weak self] in
            self?.panelController.toggleVisibilityAndFocus()
        }
    }
}
