import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let view: DemoView
    private let limit: TimeInterval?
    private var window: NSWindow?

    /// `limit` closes the app after that many seconds and says how it went.
    init(limit: TimeInterval?) throws {
        self.limit = limit
        view = DemoView(demo: try Demo(size: Demo.windowSize, seed: .random(in: 0 ... .max)))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Demo.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "BloodKit"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentMinSize = NSSize(width: 480, height: 360)
        window.contentView = view
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate()
        self.window = window
        pauseWhileHidden()

        if let limit {
            printError("window \(window.windowNumber)")
            Timer.scheduledTimer(withTimeInterval: limit, repeats: false) { _ in
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        pauseWhileHidden()
    }

    private func pauseWhileHidden() {
        view.isPaused = window?.occlusionState.contains(.visible) != true
    }

    func applicationWillTerminate(_ notification: Notification) {
        view.finish()
        if limit != nil { printError(view.summary) }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit BloodKit", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let item = NSMenuItem()
        item.submenu = menu
        let bar = NSMenu()
        bar.addItem(item)
        return bar
    }
}
