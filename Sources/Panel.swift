import AppKit

extension Snapshot {
    var quietCount: Int { rows.filter { $0.output == blackHole }.count }
    var warning: Bool { error != nil || rows.contains { $0.error != nil } }
    var summary: String {
        if rows.isEmpty { return tr("iOS simulators", "Симуляторы iOS") }
        return tr("\(quietCount) of \(rows.count) on BlackHole", "В BlackHole — \(quietCount) из \(rows.count)")
    }
}

private final class TopDown: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class Panel: NSViewController {
    private let width: CGFloat = 392
    private let scroll = NSScrollView()
    private var commands: [ObjectIdentifier: () -> Void] = [:]
    var send: (Action) -> Void = { _ in }
    var toggleLogin: () -> Void = {}
    var quit: () -> Void = {}
    private var busy = false

    override func loadView() {
        view = TopDown(frame: NSRect(x: 0, y: 0, width: width, height: 250))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
    }

    @objc private func activate(_ sender: NSControl) {
        let run = commands[ObjectIdentifier(sender)]
        run?()
    }

    private func bind(_ control: NSControl, key: String, run: @escaping () -> Void) {
        control.identifier = NSUserInterfaceItemIdentifier(key)
        commands[ObjectIdentifier(control)] = run
        control.target = self
        control.action = #selector(activate(_:))
        control.isEnabled = !busy
    }

    @discardableResult
    private func text(_ parent: NSView, _ title: String, _ box: NSRect, size: CGFloat = 13,
                      weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.frame = box
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = title
        parent.addSubview(label)
        return label
    }

    private func rule(_ parent: NSView, _ y: CGFloat) {
        let line = NSBox(frame: NSRect(x: 16, y: y, width: width - 32, height: 1))
        line.boxType = .separator
        parent.addSubview(line)
    }

    private func icon(_ parent: NSView, _ name: String, _ rect: NSRect, _ color: NSColor) {
        let image = NSImageView(frame: rect)
        image.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        image.contentTintColor = color
        parent.addSubview(image)
    }

    private func spinner(_ parent: NSView, x: CGFloat, y: CGFloat) {
        let spin = NSProgressIndicator(frame: NSRect(x: x, y: y, width: 16, height: 16))
        spin.style = .spinning
        spin.controlSize = .small
        parent.addSubview(spin)
        spin.startAnimation(nil)
    }

    func render(_ state: Snapshot, pending: Action?, login: Bool, refreshing: Bool = false) {
        busy = pending != nil
        let oldOffset = scroll.contentView.bounds.origin.y
        commands.removeAll()
        view.subviews.forEach { $0.removeFromSuperview() }
        text(view, "SimQuiet", .init(x: 16, y: 12, width: 260, height: 23), size: 17, weight: .bold)
        text(view, state.summary, .init(x: 16, y: 35, width: 300, height: 18), size: 12, color: .secondaryLabelColor)
        let refresh = NSButton(image: NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: tr("Refresh", "Обновить"))!, target: nil, action: nil)
        refresh.bezelStyle = .accessoryBarAction
        refresh.frame = NSRect(x: width - 51, y: 14, width: 36, height: 32)
        refresh.toolTip = tr("Refresh", "Обновить")
        bind(refresh, key: "refresh") { [weak self] in self?.send(.scan) }
        refresh.isEnabled = !busy && !refreshing
        view.addSubview(refresh)
        if refreshing || busy { spinner(view, x: width - 76, y: 23) }
        rule(view, 61)
        let list = TopDown()
        var y: CGFloat = 0
        if let error = state.error {
            y += message(list, error, y, isError: true)
        } else if !state.ready {
            y += message(list, tr("Checking Xcode…", "Проверка Xcode…"), y)
        } else if state.rows.isEmpty {
            y += message(list, tr("No iOS simulators running. Start one in Xcode.", "Запустите симулятор iOS в Xcode."), y)
        }
        for (index, row) in state.rows.enumerated() {
            if index > 0 { rule(list, y) }
            y += device(row, in: list, at: y, state: state, pending: pending)
        }
        let waiting = state.prefs.pending.count
        if waiting > 0 {
            y += message(list, tr("Waiting to restore · \(waiting)", "Ожидают возврата звука · \(waiting)"), y)
        }
        let limit = min(340, max(130, (NSScreen.main?.visibleFrame.height ?? 800) - 295))
        list.frame = .init(x: 0, y: 0, width: width, height: y)
        scroll.frame = .init(x: 0, y: 62, width: width, height: min(y, limit))
        scroll.documentView = list
        view.addSubview(scroll)
        list.scroll(.init(x: 0, y: max(0, min(oldOffset, y - limit))))
        y = scroll.frame.maxY
        rule(view, y)
        text(view, tr("Auto-route to BlackHole", "Автоматически в BlackHole"), .init(x: 16, y: y + 12, width: 308, height: 19), weight: .medium)
        text(view, tr("Only devices using System", "Только для устройств с выходом System"),
             .init(x: 16, y: y + 32, width: 316, height: 18), size: 11, color: .secondaryLabelColor)
        let toggle = NSSwitch()
        toggle.sizeToFit()
        toggle.setFrameOrigin(.init(x: width - 18 - toggle.frame.width, y: y + 29 - toggle.frame.height/2))
        toggle.setAccessibilityLabel(tr("Auto-route to BlackHole", "Автоматически в BlackHole"))
        toggle.state = state.prefs.automatic ? .on : .off
        bind(toggle, key: "automatic") { [weak self] in self?.send(.automatic(!state.prefs.automatic)) }
        toggle.isEnabled = state.ready && !busy
        view.addSubview(toggle)
        y += 59
        let restore = NSButton(title: tr("Restore outputs and pause", "Вернуть звук и отключить автоматику"), target: nil, action: nil)
        restore.frame = .init(x: 10, y: y, width: width - 20, height: 32)
        bind(restore, key: "restoreAll") { [weak self] in self?.send(.restoreAll) }
        restore.isEnabled = !busy && (state.prefs.automatic || !state.prefs.managed.isEmpty)
        view.addSubview(restore)
        y += 41
        rule(view, y)
        let startup = NSButton(checkboxWithTitle: tr("Open at login", "Открывать при входе"), target: nil, action: nil)
        startup.state = login ? .on : .off
        startup.frame = .init(x: 15, y: y + 12, width: 224, height: 20)
        bind(startup, key: "login") { [weak self] in self?.toggleLogin() }
        view.addSubview(startup)
        let quitButton = NSButton(title: tr("Quit", "Выйти"), target: nil, action: nil)
        quitButton.keyEquivalent = "q"
        quitButton.keyEquivalentModifierMask = .command
        quitButton.frame = .init(x: width - 90, y: y + 7, width: 80, height: 30)
        bind(quitButton, key: "quit") { [weak self] in self?.quit() }
        view.addSubview(quitButton)
        let size = NSSize(width: width, height: y + 45)
        view.setFrameSize(size)
        preferredContentSize = size
    }

    private func message(_ parent: NSView, _ title: String, _ y: CGFloat, isError: Bool = false) -> CGFloat {
        let note = NSTextField(wrappingLabelWithString: title)
        note.font = .systemFont(ofSize: 12)
        note.textColor = isError ? .systemRed : .secondaryLabelColor
        note.preferredMaxLayoutWidth = width - 38
        let height = max(18, note.intrinsicContentSize.height)
        note.frame = .init(x: 16, y: y + 12, width: width - 38, height: height)
        parent.addSubview(note)
        return height + 24
    }

    private func device(_ row: Row, in parent: NSView, at top: CGFloat, state: Snapshot, pending: Action?) -> CGFloat {
        let d = row.device
        let id = d.udid
        let quiet = row.output == blackHole
        let managed = state.prefs.managed.contains(id)
        let excluded = state.prefs.excluded.contains(id)
        let changing = pending?.target == id
        let duplicate = state.rows.contains { $0.device.name == d.name && $0.device.version == d.version && $0.device.udid != id }
        let suffix = duplicate ? " · \(id.prefix(6))" : ""
        let name = text(parent, d.name, .init(x: 16, y: top + 12, width: 225, height: 20), size: 14, weight: .semibold)
        name.toolTip = "\(d.name) · \(id)"
        let version = text(parent, "iOS \(d.version)" + suffix, .init(x: 244, y: top + 13, width: width - 261, height: 18), size: 11, color: .secondaryLabelColor)
        version.alignment = .right
        let accent = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0.32, green: 0.89, blue: 0.82, alpha: 1)
                : NSColor(srgbRed: 0, green: 0.41, blue: 0.42, alpha: 1)
        }
        let color: NSColor = quiet ? accent : .secondaryLabelColor
        let route = row.output == nil ? tr("Unknown", "Нет данных") : quiet ? "BlackHole 2ch" : row.output == system ? "System" : tr("Other output", "Другой выход")
        if changing { spinner(parent, x: 19, y: top + 43) }
        else { icon(parent, row.output == nil ? "questionmark.circle" : quiet ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    .init(x: 15, y: top + 39, width: 25, height: 24), color) }
        let status = text(parent, changing ? tr("Switching…", "Переключение…") : route,
                          .init(x: 46, y: top + 42, width: 158, height: 20), size: 13, weight: .medium, color: quiet ? accent : .labelColor)
        status.identifier = .init("status-" + id)
        status.toolTip = row.output
        if (quiet && managed) || row.output == system {
            let segments = NSSegmentedControl(labels: ["System", "BlackHole"], trackingMode: .selectOne, target: nil, action: nil)
            segments.segmentStyle = .rounded
            segments.selectedSegment = quiet ? 1 : 0
            segments.frame = .init(x: width - 187, y: top + 37, width: 172, height: 28)
            segments.setAccessibilityLabel(d.name)
            bind(segments, key: "route-" + id) { [weak self, weak segments] in
                guard let segments else { return }
                let wantsBlackHole = segments.selectedSegment == 1
                guard wantsBlackHole != quiet else { return }
                segments.selectedSegment = quiet ? 1 : 0
                self?.send(wantsBlackHole ? .mute(id) : .restore(id))
            }
            parent.addSubview(segments)
        } else if row.output != nil {
            let external = text(parent, tr("Set outside SimQuiet", "Выбран вне SimQuiet"),
                                .init(x: 207, y: top + 43, width: 168, height: 18), size: 11, color: .secondaryLabelColor)
            external.alignment = .right
        }
        var height: CGFloat = 76
        if state.prefs.automatic || excluded {
            let skip = NSButton(checkboxWithTitle: tr("Exclude from automation", "Исключить из автоматики"), target: nil, action: nil)
            skip.frame = .init(x: 15, y: top + 70, width: 335, height: 20)
            skip.controlSize = .small
            skip.state = excluded ? .on : .off
            bind(skip, key: "exclude-" + id) { [weak self] in self?.send(.exclude(id, !excluded)) }
            parent.addSubview(skip)
            height += 24
        }
        if let error = row.error { height += message(parent, error, top + height - 10, isError: true) - 10 }
        return height
    }
}
