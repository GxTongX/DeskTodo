import AppKit
import Combine
import SwiftUI

final class DeskTodoPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    let panel: DeskTodoPanel
    let focusInputSubject = PassthroughSubject<Void, Never>()

    private let store: TodoStore
    private var cancellables = Set<AnyCancellable>()
    private let frameDefaultsKey = "DeskTodo.WindowFrame.v1"
    private let expandedHeightKey = "DeskTodo.ExpandedHeight.v1"

    private let collapsedHeight: CGFloat = 50
    private let defaultWidth: CGFloat = 320
    private let defaultExpandedHeight: CGFloat = 420
    private var isAdjustingCollapse = false

    init(store: TodoStore) {
        self.store = store

        let initialRect = NSRect(x: 0, y: 0, width: 320, height: 420)
        self.panel = DeskTodoPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )

        super.init()

        panel.delegate = self
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.minSize = NSSize(width: 260, height: 180)
        panel.maxSize = NSSize(width: 560, height: 900)

        let rootView = TodoBoardView(
            store: store,
            focusInputPublisher: focusInputSubject.eraseToAnyPublisher(),
            onOpenStorageFolder: { [weak store] in
                guard let dir = store?.storageDirectory else { return }
                NSWorkspace.shared.open(dir)
            }
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView = hostingView

        restoreFrameOrPlaceTopRight()
        applySettings(store.settings, animated: false)
        observeSettings()
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func showAndFocus() {
        if store.settings.isCollapsed {
            store.settings.isCollapsed = false
        }
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        focusInputSubject.send(())
    }

    func show() {
        applyPinMode(store.settings.pinMode)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func toggleVisibilityAndFocus() {
        if panel.isVisible && panel.isKeyWindow && !store.settings.isCollapsed {
            hide()
        } else {
            showAndFocus()
        }
    }

    func resetToTopRight() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let height = store.settings.isCollapsed ? collapsedHeight : defaultExpandedHeight
        let origin = NSPoint(
            x: visible.maxX - defaultWidth - 20,
            y: visible.maxY - height - 20
        )
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: defaultWidth, height: height)), display: true, animate: true)
        if !store.settings.isCollapsed {
            UserDefaults.standard.set(Double(defaultExpandedHeight), forKey: expandedHeightKey)
        }
        saveFrame()
        show()
    }

    // MARK: - Settings Sync

    private func observeSettings() {
        store.$settings
            .removeDuplicates()
            .sink { [weak self] newSettings in
                self?.applySettings(newSettings, animated: true)
            }
            .store(in: &cancellables)
    }

    private func applySettings(_ settings: AppSettings, animated: Bool) {
        applyPinMode(settings.pinMode)
        panel.alphaValue = CGFloat(min(max(settings.opacity, 0.45), 1.0))
        applyCollapsedState(settings.isCollapsed, animated: animated)
    }

    private func applyPinMode(_ mode: PinMode) {
        switch mode {
        case .floating:
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        case .desktop:
            let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
            panel.level = NSWindow.Level(rawValue: desktopLevel)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        }
    }

    private func applyCollapsedState(_ collapsed: Bool, animated: Bool) {
        isAdjustingCollapse = true
        defer { isAdjustingCollapse = false }

        var frame = panel.frame
        let topEdge = frame.maxY

        if collapsed {
            if frame.height > collapsedHeight + 20 {
                UserDefaults.standard.set(Double(frame.height), forKey: expandedHeightKey)
            }
            panel.minSize = NSSize(width: 240, height: collapsedHeight)
            frame.size.height = collapsedHeight
            frame.origin.y = topEdge - collapsedHeight
        } else {
            let savedHeight = UserDefaults.standard.double(forKey: expandedHeightKey)
            let targetHeight = CGFloat(savedHeight >= 180 ? savedHeight : Double(defaultExpandedHeight))
            panel.minSize = NSSize(width: 260, height: 180)
            frame.size.height = targetHeight
            frame.origin.y = topEdge - targetHeight

            if let visible = (panel.screen ?? NSScreen.main)?.visibleFrame {
                if frame.minY < visible.minY + 12 {
                    frame.origin.y = visible.minY + 12
                }
            }
        }

        if abs(panel.frame.height - frame.height) > 1 || abs(panel.frame.origin.y - frame.origin.y) > 1 {
            panel.setFrame(frame, display: true, animate: animated)
        }
    }

    // MARK: - Frame Persistence

    private func restoreFrameOrPlaceTopRight() {
        if let saved = UserDefaults.standard.string(forKey: frameDefaultsKey) {
            let rect = NSRectFromString(saved)
            if rect.width >= 240, rect.height >= collapsedHeight,
               NSScreen.screens.contains(where: { $0.visibleFrame.intersects(rect) }) {
                panel.setFrame(rect, display: false)
                return
            }
        }

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let height = store.settings.isCollapsed ? collapsedHeight : defaultExpandedHeight
            let rect = NSRect(
                x: visible.maxX - defaultWidth - 20,
                y: visible.maxY - height - 20,
                width: defaultWidth,
                height: height
            )
            panel.setFrame(rect, display: false)
        }
    }

    private func saveFrame() {
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: frameDefaultsKey)
        if !store.settings.isCollapsed && panel.frame.height >= 180 {
            UserDefaults.standard.set(Double(panel.frame.height), forKey: expandedHeightKey)
        }
    }

    func windowDidMove(_ notification: Notification) {
        saveFrame()
    }

    func windowDidResize(_ notification: Notification) {
        if !isAdjustingCollapse {
            saveFrame()
        }
    }
}
