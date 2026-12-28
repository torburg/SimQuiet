import AppKit
import ServiceManagement

@MainActor
final class MenuController: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let router = Router(tools: XcodeTools(), file: URL.applicationSupportDirectory
        .appendingPathComponent("SimQuiet/routes.json"))
    private let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = Panel()
    private let popover = NSPopover()
    private var view = Snapshot()
    private var working = false
    private var pending: Action?
    private var quitting = false
    private var timer: Timer?
    private var revision = 0
    private var stickyErrors: [String: String] = [:]

    func applicationDidFinishLaunching(_ note: Notification) {
        popover.behavior = .transient
        popover.contentViewController = panel
        popover.delegate = self
        panel.send = { [weak self] in self?.request($0) }
        panel.toggleLogin = { [weak self] in self?.toggleLogin() }
        panel.quit = { NSApp.terminate(nil) }
        bar.button?.target = self
        bar.button?.action = #selector(togglePanel)
        bar.button?.imagePosition = .imageLeading
        request(.scan)
    }

    @objc private func togglePanel() {
        guard let button = bar.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        request(.scan)
    }

    func popoverDidClose(_ notification: Notification) {
        if !working { schedule() }
    }

    private func schedule() {
        timer?.invalidate()
        guard !quitting else { return }
        let interval: TimeInterval = popover.isShown ? 5 : (view.prefs.automatic || !view.prefs.pending.isEmpty ? 8 : 30)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.request(.scan, background: true) }
        }
    }

    private func request(_ action: Action, background: Bool = false) {
        guard !quitting, pending == nil, !(action.scanning && working) else { return }
        timer?.invalidate()
        revision += 1
        let token = revision
        working = true
        if !action.scanning {
            pending = action
            if let id = action.target { stickyErrors[id] = nil }
        }
        if !background { drawPanel() }
        Task { [self] in
            // A user command supersedes an earlier refresh, never the reverse.
            guard token == revision, !quitting else { return }
            var result = await router.update(action)
            guard token == revision, !quitting else { return }
            if let id = action.target, let row = result.rows.first(where: { $0.device.udid == id }) {
                stickyErrors[id] = row.error
            }
            stickyErrors = stickyErrors.filter { key, _ in result.rows.contains { $0.device.udid == key && $0.output != blackHole } }
            result.rows = result.rows.map { row in
                Row(device: row.device, output: row.output, error: row.error ?? stickyErrors[row.device.udid])
            }
            let redraw = !background || view != result
            view = result
            pending = nil
            working = false
            if redraw { drawPanel() }
            schedule()
        }
    }

    private func drawPanel() {
        let count = view.quietCount
        let symbol = pending != nil ? "hourglass" : view.warning ? "exclamationmark.triangle" : (count > 0 ? "speaker.slash.fill" : "waveform")
        bar.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "SimQuiet")
        bar.button?.title = view.rows.isEmpty ? "" : " " + String(count) + "/" + String(view.rows.count)
        bar.button?.toolTip = "SimQuiet · " + view.summary
        bar.button?.setAccessibilityLabel("SimQuiet · " + view.summary)
        panel.render(view, pending: pending, login: SMAppService.mainApp.status == .enabled, refreshing: working && pending == nil)
        popover.contentSize = panel.preferredContentSize
    }

    private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() }
            else if service.status != .requiresApproval { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { NSAlert(error: error).runModal() }
        drawPanel()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !quitting else { return .terminateLater }
        quitting = true
        timer?.invalidate()
        Task { [self] in
            let state = await router.update(.quit)
            if !state.prefs.managed.isEmpty || state.error != nil {
                let alert = NSAlert()
                alert.messageText = tr("Some outputs may still use BlackHole", "Часть выходов может остаться на BlackHole")
                alert.informativeText = tr("Start the affected simulators and reopen SimQuiet, or select System in Device Hub.", "Запустите эти симуляторы и снова откройте SimQuiet или выберите System в Device Hub.")
                alert.addButton(withTitle: tr("Quit", "Выйти"))
                alert.addButton(withTitle: tr("Keep open", "Оставить открытым"))
                if alert.runModal() == .alertSecondButtonReturn {
                    quitting = false
                    pending = nil
                    sender.reply(toApplicationShouldTerminate: false)
                    request(.restoreAll)
                    return
                }
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

@main enum SimQuiet {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = MenuController()
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }
}
