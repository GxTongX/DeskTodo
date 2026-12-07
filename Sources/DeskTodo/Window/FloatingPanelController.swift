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
    private let defaults: UserDefaults
    private var cancellables = Set<AnyCancellable>()
    private let frameDefaultsKey = "DeskTodo.WindowFrame.v1"
    private let expandedHeightKey = "DeskTodo.ExpandedHeight.v1"

    private let collapsedHeight: CGFloat = 46
    private let defaultWidth: CGFloat = 320
    private let defaultExpandedHeight: CGFloat = 420
    private let minExpandedHeight: CGFloat = 180
    private let minWidth: CGFloat = 260
    private let maxWidth: CGFloat = 560
    private let maxExpandedHeight: CGFloat = 900
    private var isAdjustingCollapse = false
    /// Temporarily elevates a desktop-layer panel to `.floating` while summoned via shortcut so it's visible over apps.
    private var isTemporarilyElevated = false

    init(store: TodoStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults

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
        panel.minSize = NSSize(width: minWidth, height: minExpandedHeight)
        panel.maxSize = NSSize(width: maxWidth, height: maxExpandedHeight)

        let rootView = TodoBoardView(
            store: store,
            focusInputPublisher: focusInputSubject.eraseToAnyPublisher(),
            onOpenStorageFolder: { [weak store] in
                guard let dir = store?.storageDirectory else { return }
                NSWorkspace.shared.open(dir)
            },
            onDismissTemporaryElevation: { [weak self] in
                self?.dismissTemporaryElevationIfNeeded()
            }
        )

        // Wrap in an active NSVisualEffectView so frosted glass stays crisp even when unfocused / pinned on desktop.
        let visualEffect = NSVisualEffectView(frame: initialRect)
        visualEffect.material = .popover
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 16
        visualEffect.layer?.masksToBounds = true
        visualEffect.autoresizingMask = [.width, .height]

        let hostingView = NSHostingView(rootView: rootView)
        // Crucial: prevent NSHostingView AutoLayout sizing from fighting programmatic resize / collapse.
        hostingView.sizingOptions = []
        hostingView.frame = visualEffect.bounds
        hostingView.autoresizingMask = [.width, .height]
        visualEffect.addSubview(hostingView)

        panel.contentView = visualEffect

        restoreFrameOrPlaceTopRight()
        applySettings(store.settings)
        observeSettings()
        observeSystemEvents()
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func showAndFocus() {
        let wasCollapsed = store.settings.isCollapsed
        if wasCollapsed {
            store.settings.isCollapsed = false
            applyCollapsedState(false)
        }
        if store.settings.pinMode == .desktop {
            isTemporarilyElevated = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        }
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + (wasCollapsed ? 0.08 : 0.03)) { [weak self] in
            self?.focusInputSubject.send(())
        }
    }

    func show() {
        isTemporarilyElevated = false
        applyPinMode(store.settings.pinMode)
        panel.orderFrontRegardless()
    }

    func hide() {
        isTemporarilyElevated = false
        panel.orderOut(nil)
    }

    func toggleVisibilityAndFocus() {
        if store.settings.pinMode == .desktop {
            if isTemporarilyElevated && panel.isVisible && panel.isKeyWindow {
                // Return cleanly back to desktop wallpaper layer instead of hiding from desktop.
                dismissTemporaryElevationIfNeeded()
            } else {
                showAndFocus()
            }
        } else {
            if panel.isVisible && panel.isKeyWindow && !store.settings.isCollapsed {
                hide()
            } else {
                showAndFocus()
            }
        }
    }

    func dismissTemporaryElevationIfNeeded() {
        guard isTemporarilyElevated else { return }
        isTemporarilyElevated = false
        applyPinMode(store.settings.pinMode)
        panel.resignKey()
        NSApp.deactivate()
    }

    func resetToTopRight() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let height = store.settings.isCollapsed ? collapsedHeight : defaultExpandedHeight
        let origin = NSPoint(
            x: visible.maxX - defaultWidth - 20,
            y: visible.maxY - height - 20
        )
        isAdjustingCollapse = true
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: defaultWidth, height: height)), display: true, animate: false)
        isAdjustingCollapse = false
        if !store.settings.isCollapsed {
            defaults.set(Double(defaultExpandedHeight), forKey: expandedHeightKey)
        }
        saveFrame()
        show()
    }

    // MARK: - Settings Sync

    private func observeSettings() {
        store.$settings
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newSettings in
                self?.applySettings(newSettings)
            }
            .store(in: &cancellables)
    }

    private func observeSystemEvents() {
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .sink { [weak self] _ in
                guard let self else { return }
                self.ensureOnScreen()
                if !self.isTemporarilyElevated {
                    self.applyPinMode(self.store.settings.pinMode)
                }
                self.panel.contentView?.needsDisplay = true
                self.panel.invalidateShadow()
            }
            .store(in: &cancellables)
    }

    private func ensureOnScreen() {
        let frame = panel.frame
        let onAnyScreen = NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
        if !onAnyScreen {
            resetToTopRight()
        }
    }

    private func applySettings(_ settings: AppSettings) {
        if settings.pinMode == .floating {
            isTemporarilyElevated = false
        }
        if !isTemporarilyElevated {
            applyPinMode(settings.pinMode)
        }
        panel.alphaValue = CGFloat(min(max(settings.opacity, 0.45), 1.0))
        applyCollapsedState(settings.isCollapsed)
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

    private func applyCollapsedState(_ collapsed: Bool) {
        isAdjustingCollapse = true
        defer { isAdjustingCollapse = false }

        var frame = panel.frame
        let topEdge = frame.maxY

        if collapsed {
            if frame.height >= minExpandedHeight {
                defaults.set(Double(frame.height), forKey: expandedHeightKey)
            }
            panel.minSize = NSSize(width: 240, height: collapsedHeight)
            panel.maxSize = NSSize(width: maxWidth, height: collapsedHeight)
            frame.size.height = collapsedHeight
            frame.origin.y = topEdge - collapsedHeight
        } else {
            let savedHeight = defaults.double(forKey: expandedHeightKey)
            let targetHeight = CGFloat(savedHeight >= Double(minExpandedHeight) ? savedHeight : Double(defaultExpandedHeight))
            panel.minSize = NSSize(width: minWidth, height: minExpandedHeight)
            panel.maxSize = NSSize(width: maxWidth, height: maxExpandedHeight)
            frame.size.height = targetHeight
            frame.origin.y = topEdge - targetHeight

            if let visible = (panel.screen ?? NSScreen.main)?.visibleFrame {
                if frame.minY < visible.minY + 12 {
                    frame.origin.y = visible.minY + 12
                }
                if frame.maxY > visible.maxY - 8 {
                    frame.origin.y = visible.maxY - frame.size.height - 8
                }
            }
        }

        if abs(panel.frame.height - frame.height) > 0.5 || abs(panel.frame.origin.y - frame.origin.y) > 0.5 {
            panel.setFrame(frame, display: true, animate: false)
        }
        panel.invalidateShadow()
        saveFrame()
    }

    // MARK: - Frame Persistence

    private func restoreFrameOrPlaceTopRight() {
        if let saved = defaults.string(forKey: frameDefaultsKey) {
            var rect = NSRectFromString(saved)
            if rect.width >= 240, rect.height >= collapsedHeight,
               NSScreen.screens.contains(where: { $0.visibleFrame.intersects(rect) }) {
                if store.settings.isCollapsed {
                    let topEdge = rect.maxY
                    if rect.height >= minExpandedHeight {
                        defaults.set(Double(rect.height), forKey: expandedHeightKey)
                    }
                    rect.size.height = collapsedHeight
                    rect.origin.y = topEdge - collapsedHeight
                }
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
        defaults.set(NSStringFromRect(panel.frame), forKey: frameDefaultsKey)
        if !store.settings.isCollapsed && panel.frame.height >= minExpandedHeight {
            defaults.set(Double(panel.frame.height), forKey: expandedHeightKey)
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

    func windowDidResignKey(_ notification: Notification) {
        if isTemporarilyElevated {
            isTemporarilyElevated = false
            applyPinMode(store.settings.pinMode)
        }
    }
}
