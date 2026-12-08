import AppKit
import Carbon.HIToolbox
import PasteBoxCore
import SwiftUI

private let supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("PasteBox")
private let historyURL = supportDir.appendingPathComponent("history.plist")
private let snippetsURL = supportDir.appendingPathComponent("snippets.json")

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var history = History(limit: 30)
    private var model: AppModel!
    private var statusItem: NSStatusItem!
    private let monitor = ClipboardMonitor()
    private let saveQueue = DispatchQueue(label: "PasteBox.save")
    /// App that was frontmost before a popup activated PasteBox; it gets focus back to receive the paste.
    private var previousApp: NSRunningApplication?
    private var preferencesWindow: NSWindow?
    private var terminationSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["historyLimit": 30, "autoPaste": true, "excludedBundleIDs": [String]()])
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)

        let limit = UserDefaults.standard.integer(forKey: "historyLimit")
        history = History.load(from: historyURL) ?? History(limit: limit)
        history.setLimit(limit)

        model = AppModel(snippets: loadSnippets())
        model.onSnippetsChange = { library in self.persist { try library.save(to: snippetsURL) } }
        model.onLimitChange = { newLimit in
            self.history.setLimit(newLimit)
            self.saveHistory()
        }
        model.onClearHistory = { self.clearHistory() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "PasteBox")
        statusItem.button?.image?.isTemplate = true
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        installEditMenu()

        monitor.onCapture = { item in
            self.history.add(item)
            self.saveHistory()
        }
        monitor.start()

        // shortcut: fixed shortcuts, add a recorder in Preferences when users ask
        HotKeys.register(keyCode: kVK_ANSI_V, modifiers: cmdKey | shiftKey) { self.showClipsPopup() }
        HotKeys.register(keyCode: kVK_ANSI_B, modifiers: cmdKey | shiftKey) { self.showSnippetsPopup() }
        HotKeys.register(keyCode: kVK_ANSI_V, modifiers: cmdKey | optionKey) { self.pastePrevious() }

        if model.autoPaste { Paster.ensureAccessibility(prompt: true) }

        // The updater stops the app with SIGTERM; quit through AppKit so pending saves are flushed.
        signal(SIGTERM, SIG_IGN)
        terminationSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminationSource?.setEventHandler { NSApp.terminate(nil) }
        terminationSource?.resume()
    }

    func applicationWillTerminate(_ notification: Notification) {
        saveQueue.sync {}  // flush pending saves before the process exits
    }

    // MARK: Status item menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        MenuBuilder.addClips(history.items, to: menu, action: #selector(pickClip(_:)), target: self)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Snippets", action: nil, keyEquivalent: "").submenu =
            MenuBuilder.snippetsMenu(model.snippets, action: #selector(pickSnippet(_:)), target: self)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Clear History", action: #selector(clearHistory), keyEquivalent: "").target = self
        if let script = updateScript {
            let item = menu.addItem(withTitle: "Update PasteBox…", action: #selector(updatePasteBox(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = script
        }
        menu.addItem(withTitle: "Preferences…", action: #selector(openPreferences), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit PasteBox", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    // MARK: Popups

    private func showClipsPopup() {
        let menu = NSMenu()
        MenuBuilder.addClips(history.items, to: menu, action: #selector(pickClip(_:)), target: self)
        popUp(menu)
    }

    private func showSnippetsPopup() {
        popUp(MenuBuilder.snippetsMenu(model.snippets, action: #selector(pickSnippet(_:)), target: self))
    }

    private func popUp(_ menu: NSMenu) {
        previousApp = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        if !menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) {
            previousApp?.activate(options: [])
            previousApp = nil
        }
    }

    // MARK: Actions

    @objc private func pickClip(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let clip = history.items.first(where: { $0.id == id }) else { return }
        paste(clip)
    }

    @objc private func pickSnippet(_ sender: NSMenuItem) {
        guard let clip = sender.representedObject as? ClipItem else { return }
        monitor.ignoreChangeCount = Paster.write(clip, to: .general)
        deliver()
    }

    /// Pastes the clip before the current clipboard (the second history item).
    private func pastePrevious() {
        guard history.items.count > 1 else { return }
        paste(history.items[1])
    }

    private func paste(_ clip: ClipItem) {
        monitor.ignoreChangeCount = Paster.write(clip, to: .general)
        history.add(clip)  // moves it to the top
        saveHistory()
        deliver()
    }

    /// Returns focus to the app the popup came from and pastes; without Accessibility trust the clip is only copied.
    private func deliver() {
        previousApp?.activate(options: [])
        previousApp = nil
        guard model.autoPaste, Paster.ensureAccessibility(prompt: false) else { return }
        // Give the target app time to become frontmost before the synthetic ⌘V.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { Paster.pasteCommandV() }
    }

    @objc private func clearHistory() {
        history.clear()
        saveHistory()
    }

    /// The clone's update script, when this build came from scripts/make-app.sh and the clone is still there.
    private var updateScript: URL? {
        guard let source = Bundle.main.object(forInfoDictionaryKey: "PasteBoxSourcePath") as? String else { return nil }
        let script = URL(fileURLWithPath: source).appendingPathComponent("Update PasteBox.command")
        return FileManager.default.fileExists(atPath: script.path) ? script : nil
    }

    /// Runs the update script in Terminal, which shows the build's progress and any error.
    @objc private func updatePasteBox(_ sender: NSMenuItem) {
        guard let script = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(script)
    }

    @objc private func openPreferences() {
        if preferencesWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: PreferencesView(model: model)))
            window.title = "PasteBox Preferences"
            window.isReleasedWhenClosed = false
            window.center()
            preferencesWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        preferencesWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Storage

    private func loadSnippets() -> SnippetLibrary {
        if let library = SnippetLibrary.load(from: snippetsURL) { return library }
        // Move an unreadable file aside instead of overwriting the user's snippets on the next save.
        try? FileManager.default.moveItem(at: snippetsURL, to: supportDir.appendingPathComponent("snippets-unreadable.json"))
        return SnippetLibrary(folders: [SnippetFolder(name: "General", snippets: [
            Snippet(title: "Example", text: "Edit snippets in PasteBox Preferences > Snippets."),
        ])])
    }

    private func saveHistory() {
        let snapshot = history
        persist { try snapshot.save(to: historyURL) }
    }

    /// Runs a save on the serial background queue so large histories never block the UI.
    private func persist(_ save: @escaping () throws -> Void) {
        saveQueue.async {
            do { try save() } catch { NSLog("PasteBox: saving failed: \(error)") }
        }
    }

    /// Accessory apps have no main menu, so without these items ⌘X/⌘C/⌘V/⌘A/⌘Z do nothing in Preferences text fields.
    private func installEditMenu() {
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"),
                                     ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        let mainMenu = NSMenu()
        mainMenu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = mainMenu
    }
}
