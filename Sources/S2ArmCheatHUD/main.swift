import Cocoa
import SwiftUI

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

final class CheatHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: CheatHUDPanel!
    private let store = CheatStore()
    private let inputMonitor = InputMonitor()
    private var hasPlacedPanel = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupPanel()
        setupStatusBarMenu()
        setupInputMonitor()

        // Show panel once on launch so the user immediately sees it is ready
        showPanel()
    }

    func applicationWillTerminate(_ notification: Notification) {
        inputMonitor.stop()
        store.cleanupAllOneShots()
    }

    private func setupPanel() {
        let rect = NSRect(x: 0, y: 0, width: 450, height: 600)
        panel = CheatHUDPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true

        let rootView = HUDView(store: store) { [weak self] in
            self?.hidePanel()
        }
        panel.contentView = FirstMouseHostingView(rootView: rootView)
    }

    private func setupStatusBarMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusBarMenu()
    }

    private func updateStatusBarMenu() {
        let localization = store.localization
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: localization("app.name"))
            btn.title = " " + localization("menu.barTitle")
            btn.imagePosition = .imageLeading
        }

        let menu = NSMenu()
        let toggleItem = NSMenuItem(title: localization("menu.togglePanel"), action: #selector(togglePanelAction), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let reloadItem = NSMenuItem(title: localization("menu.reloadLibrary"), action: #selector(reloadGamesAction), keyEquivalent: "r")
        reloadItem.target = self
        menu.addItem(reloadItem)

        let pickFolderItem = NSMenuItem(title: localization("menu.changeLibrary"), action: #selector(pickLibraryAction), keyEquivalent: "")
        pickFolderItem.target = self
        menu.addItem(pickFolderItem)

        let languageItem = NSMenuItem(title: localization("menu.language"), action: nil, keyEquivalent: "")
        let languageMenu = NSMenu()
        let languages: [HUDLanguage?] = [nil] + HUDLanguage.allCases.map(Optional.some)
        for language in languages {
            let item = NSMenuItem(title: language?.menuTitle ?? localization("menu.systemLanguage"),
                                  action: #selector(changeLanguageAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = language?.rawValue
            item.state = store.languageOverride == language ? .on : .off
            languageMenu.addItem(item)
        }
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: localization("menu.quit"), action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func changeLanguageAction(_ item: NSMenuItem) {
        store.setLanguage((item.representedObject as? String).flatMap(HUDLanguage.init(rawValue:)))
        updateStatusBarMenu()
    }

    private func setupInputMonitor() {
        inputMonitor.isPanelVisible = { [weak self] in
            self?.panel.isVisible ?? false
        }
        inputMonitor.onTogglePanel = { [weak self] in
            self?.togglePanel()
        }
        inputMonitor.onMoveSelection = { [weak self] delta in
            self?.store.moveSelection(delta: delta)
        }
        inputMonitor.onAdjustHorizontal = { [weak self] forward in
            self?.store.adjustSelectedHorizontal(forward: forward)
        }
        inputMonitor.onCyclePreset = { [weak self] forward in
            self?.store.cycleSelectedPreset(forward: forward)
        }
        inputMonitor.onConfirm = { [weak self] in
            self?.store.activateSelected()
        }
        inputMonitor.onCancel = { [weak self] in
            self?.hidePanel()
        }
        inputMonitor.start()
    }

    @objc private func togglePanelAction() {
        togglePanel()
    }

    @objc private func reloadGamesAction() {
        store.reloadGames()
        showPanel()
    }

    @objc private func pickLibraryAction() {
        NSApp.activate(ignoringOtherApps: true)
        store.chooseLibraryFolder()
        showPanel()
    }

    @objc private func quitAction() {
        store.cleanupAllOneShots()
        NSApplication.shared.terminate(nil)
    }

    func togglePanel() {
        if panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    func showPanel() {
        store.followRunningGame()
        store.reloadCurrentGameCheats()
        if !hasPlacedPanel {
            let mouseLoc = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
            if let vf = screen?.visibleFrame {
                let origin = NSPoint(
                    x: vf.maxX - panel.frame.width - 24,
                    y: vf.maxY - panel.frame.height - 20
                )
                panel.setFrameOrigin(origin)
            }
            hasPlacedPanel = true
        }
        panel.orderFrontRegardless()
        store.isPanelVisible = true
    }

    func hidePanel() {
        panel.orderOut(nil)
        store.isPanelVisible = false
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
