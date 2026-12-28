import AppKit
import ServiceManagement

@MainActor
final class MenuCommand: NSMenuItem {
    private var handler: () -> Void
    init(_ title: String, _ symbol: String? = nil, key: String = "", run: @escaping () -> Void) {
        handler = run
        super.init(title: title, action: #selector(invoke), keyEquivalent: key)
        target = self
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { handler() }
}

@MainActor
final class MenuController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let router = Router(tools: XcodeTools(), file: URL.applicationSupportDirectory
        .appendingPathComponent("SimQuiet/routes.json"))
    private let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var view = Snapshot()
    private var working = false
    private var quitting = false
    private var timer: Timer?
    private var lastRefresh = Date.distantPast

    func applicationDidFinishLaunching(_ note: Notification) {
        menu.delegate = self
        menu.autoenablesItems = false
        bar.menu = menu
        bar.button?.setAccessibilityLabel("SimQuiet")
        drawMenu()
        request(.scan)
    }

    func menuWillOpen(_ menu: NSMenu) {
        drawMenu()
        if Date().timeIntervalSince(lastRefresh) > 3 { request(.scan) }
    }

    private func request(_ action: Action) {
        guard !quitting else { return }
        if case .scan = action, working { return }
        timer?.invalidate()
        working = true
        Task { [self] in
            let result = await router.update(action)
            guard !quitting else { return }
            view = result
            lastRefresh = Date()
            working = false
            drawMenu()
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: view.prefs.automatic || !view.prefs.pending.isEmpty ? 8 : 30, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.request(.scan) }
            }
        }
    }

    private func caption(_ text: String, in target: NSMenu? = nil) {
        let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        line.isEnabled = false
        (target ?? menu).addItem(line)
    }

    private func drawMenu() {
        let p = view.prefs
        let count = view.rows.filter { $0.output == blackHole }.count
        let warning = view.error != nil || view.rows.contains { $0.error != nil }
        let symbol = warning ? "exclamationmark.triangle" : (count > 0 ? "speaker.slash.fill" : "waveform")
        bar.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "SimQuiet")
        bar.button?.toolTip = "SimQuiet · BlackHole 2ch · \(count)/\(view.rows.count)"
        menu.removeAllItems()
        menu.addItem(NSMenuItem.sectionHeader(title: "SimQuiet"))
        let auto = MenuCommand(tr("Auto-route to BlackHole", "Автоматически в BlackHole")) { [weak self] in
            self?.request(.automatic(!p.automatic))
        }
        auto.state = p.automatic ? .on : .off
        auto.isEnabled = view.ready
        menu.addItem(auto)
        caption(tr("Only simulators using System", "Только для симуляторов с выходом System"))
        menu.addItem(.separator())
        if let error = view.error { caption(error) }
        else if !view.ready { caption(tr("Checking Xcode…", "Проверка Xcode…")) }
        else if view.rows.isEmpty { caption(tr("No iOS simulators running", "Нет запущенных симуляторов iOS")) }
        for row in view.rows { addDevice(row) }
        if !p.pending.isEmpty {
            caption(tr("Waiting to restore · ", "Ожидают возврата звука · ") + String(p.pending.count))
        }
        menu.addItem(.separator())
        let restore = MenuCommand(tr("Restore outputs and pause", "Вернуть звук и отключить автоматику"), "arrow.uturn.backward") { [weak self] in
            self?.request(.restoreAll)
        }
        restore.isEnabled = !p.managed.isEmpty || p.automatic
        menu.addItem(restore)
        menu.addItem(MenuCommand(tr("Refresh", "Обновить"), "arrow.clockwise", key: "r") { [weak self] in self?.request(.scan) })
        menu.addItem(.separator())
        let login = MenuCommand(tr("Open at login", "Открывать при входе")) { [weak self] in self?.toggleLogin() }
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(MenuCommand(tr("Quit SimQuiet", "Завершить SimQuiet"), key: "q") { NSApp.terminate(nil) })
    }

    private func addDevice(_ row: Row) {
        let d = row.device
        let id = d.udid
        let p = view.prefs
        let isQuiet = row.output == blackHole
        let excluded = p.excluded.contains(id)
        let route = isQuiet ? "BlackHole" : row.output == system ? "System" : row.output == nil ? "—" : tr("Other output", "Другой выход")
        let title = "\(d.name)  ·  \(route)"
        let device = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        device.image = NSImage(systemSymbolName: row.error != nil ? "exclamationmark.triangle" : isQuiet ? "speaker.slash" : "speaker.wave.2", accessibilityDescription: nil)
        let sub = NSMenu()
        sub.autoenablesItems = false
        device.submenu = sub
        menu.addItem(device)
        caption("iOS \(d.version)  ·  \(id.prefix(8))", in: sub)
        if let issue = row.error { caption(issue, in: sub) }
        if let out = row.output, out != blackHole && out != system { caption(String(out.prefix(55)), in: sub) }
        if p.managed.contains(id) {
            sub.addItem(MenuCommand(tr("Restore System", "Вернуть System"), "speaker.wave.2") { [weak self] in self?.request(.restore(id)) })
        } else if row.output == system {
            sub.addItem(MenuCommand(tr("Route to BlackHole", "Переключить на BlackHole"), "speaker.slash") { [weak self] in self?.request(.mute(id)) })
        } else if row.output != nil {
            caption(tr("Output set outside SimQuiet", "Выход выбран вне SimQuiet"), in: sub)
        }
        let skip = MenuCommand(tr("Exclude from automation", "Исключить из автоматики")) { [weak self] in
            self?.request(.exclude(id, !excluded))
        }
        skip.state = excluded ? .on : .off
        sub.addItem(skip)
    }

    private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() }
            else if service.status != .requiresApproval { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { NSAlert(error: error).runModal() }
        drawMenu()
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
