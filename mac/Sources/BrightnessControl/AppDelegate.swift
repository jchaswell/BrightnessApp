import AppKit
import BrightnessCore
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AppModel()
    private var window: NSWindow!
    private var statusItem: NSStatusItem!
    private let summaryItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let overrideBrightness = NSMenuItem(title: "Override Brightness Schedule",
                                                action: #selector(toggleOverride), keyEquivalent: "")
    private let overrideColor = NSMenuItem(title: "Override Color Schedule",
                                           action: #selector(toggleOverride), keyEquivalent: "")
    private var observers: Set<AnyCancellable> = []
    private var pendingRefresh: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do { try ScheduleFile.prepare() } catch { NSAlert(error: error).runModal() }
        setUpMainMenu()
        setUpWindow()
        setUpMenuBar()
        model.start()

        // Monitors ignore DDC for a moment after waking or being plugged in.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification))
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification))
            .sink { [weak self] _ in self?.refreshSoon() }
            .store(in: &observers)

        let event = NSAppleEventManager.shared().currentAppleEvent
        let openedAtLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !openedAtLogin { showWindow() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    private func refreshSoon() {
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.model.refresh() }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    // MARK: Window

    private func setUpWindow() {
        let content = NSHostingController(rootView: ControlView(model: model))
        // Lets the window grow when the Night Shift note appears.
        content.sizingOptions = .preferredContentSize
        window = NSWindow(contentViewController: content)
        window.title = "BrightnessControl"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .windowBackgroundColor
        window.isReleasedWhenClosed = false
        // Come to the Space in use instead of staying on the one it was opened in.
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
    }

    /// Shows the window in front, on the screen the mouse is on.
    @objc private func showWindow() {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }),
           !screen.visibleFrame.contains(window.frame) {
            let area = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: area.midX - window.frame.width / 2,
                                          y: area.midY - window.frame.height / 2))
        }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Menus

    private func setUpMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Hide BrightnessControl", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit BrightnessControl", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let mainMenu = NSMenu()
        for submenu in [appMenu, windowMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        NSApp.mainMenu = mainMenu
    }

    private func setUpMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        summaryItem.isEnabled = false
        menu.addItem(summaryItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Show", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(overrideBrightness)
        menu.addItem(overrideColor)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        statusItem.menu = menu

        model.brightness.$value.combineLatest(model.color.$value, model.$nightShift)
            .sink { [weak self] in self?.updateMenuBar(brightness: $0, kelvin: $1, nightShift: $2) }
            .store(in: &observers)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        overrideBrightness.state = model.brightness.isOverridden ? .on : .off
        overrideColor.state = model.color.isOverridden ? .on : .off
    }

    @objc private func toggleOverride(_ item: NSMenuItem) {
        (item === overrideColor ? model.color : model.brightness).isOverridden.toggle()
    }

    private func updateMenuBar(brightness: Int, kelvin: Int, nightShift: AppModel.NightShift) {
        let color = nightShift == .off ? ScheduleKind.color.format(kelvin) : "color left to Night Shift"
        let summary = "Brightness \(brightness)%, \(color)"
        summaryItem.title = summary
        statusItem.button?.image = Self.gauge(brightness)
        statusItem.button?.toolTip = "Brightness Control: \(summary)"
        statusItem.button?.setAccessibilityLabel("Brightness Control: \(summary)")
    }

    /// The Windows tray icon: a black box that fills with yellow from the bottom.
    private static func gauge(_ percent: Int) -> NSImage {
        NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 16, height: 16), xRadius: 3, yRadius: 3).fill()
            NSColor.yellow.setFill()
            NSRect(x: 3, y: 3, width: 12, height: 12 * CGFloat(percent) / 100).fill()
            return true
        }
    }
}
