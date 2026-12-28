import AppKit

@MainActor
private func locate(_ id: String, in view: NSView) -> NSView? {
    if view.identifier?.rawValue == id { return view }
    for subview in view.subviews {
        if let found = locate(id, in: subview) { return found }
    }
    return nil
}

@main @MainActor struct PanelCheck {
    static func main() async throws {
        _ = NSApplication.shared
        let panel = Panel()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("test.json")
        let router: Router
        let id: String
        if CommandLine.arguments.count == 2 {
            id = CommandLine.arguments[1]
            router = Router(tools: TemporaryDevice(id: id), file: file)
        } else {
            id = "iPhone 16 Pro"
            router = Router(tools: Fake([id:system,"iPhone 17 Pro":system]), file: file)
        }
        var state = await router.update(.scan)
        var action: Action?
        panel.send = { action = $0 }
        panel.render(state, pending: nil, login: false)
        for segment in [1, 0] {
            let control = locate("route-" + id, in: panel.view) as! NSSegmentedControl
            precondition(control.isEnabled && control.selectedSegment != segment)
            control.selectedSegment = segment
            action = nil
            precondition(control.sendAction(control.action, to: control.target))
            guard let command = action, command.target == id else { throw Problem("No target") }
            panel.render(state, pending: command, login: false)
            precondition((locate("route-" + id, in: panel.view) as? NSSegmentedControl)?.isEnabled == false)
            state = await router.update(command)
            panel.render(state, pending: nil, login: false)
            let confirmed = locate("route-" + id, in: panel.view) as! NSSegmentedControl
            let label = locate("status-" + id, in: panel.view) as! NSTextField
            print(label.stringValue, state.summary)
            precondition(confirmed.selectedSegment == segment && state.quietCount == segment)
            precondition(label.stringValue == (segment == 1 ? "BlackHole 2ch" : "System"))
            if CommandLine.arguments.count == 2 {
                let actual = try XcodeTools().output(id)
                precondition(actual == (segment == 1 ? blackHole : system))
            }
        }
        print("Panel actions and confirmed labels passed")
    }
}
