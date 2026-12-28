import Foundation

final class Fake: AudioTools {
    var routes: [String:String]
    var driver: Bool
    init(_ routes: [String:String], driver: Bool = true) {
        self.routes = routes
        self.driver = driver
    }
    func booted() throws -> [Device] {
        routes.keys.sorted().map { Device(name: $0, udid: $0, state: "Booted") }
    }
    func output(_ id: String) throws -> String { routes[id]! }
    func available(_ id: String) throws -> Bool { driver }
    func set(_ id: String, _ value: String) throws { routes[id] = value }
}

struct TemporaryDevice: AudioTools {
    let id: String
    let xcode = XcodeTools()
    func booted() throws -> [Device] {
        let selection = try xcode.booted().filter { $0.udid == id && $0.name.hasPrefix("SimQuiet-Test-") }
        guard selection.count == 1 else { throw Problem("Missing test device") }
        return selection
    }
    func output(_ id: String) throws -> String { try xcode.output(id) }
    func available(_ id: String) throws -> Bool { try xcode.available(id) }
    func set(_ id: String, _ value: String) throws {
        precondition(id == self.id)
        try xcode.set(id, value)
    }
}

#if !PANEL_TEST
@main struct Checks {
    static func main() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("routes.json")
        if CommandLine.arguments.count == 2 {
            let tools = TemporaryDevice(id: CommandLine.arguments[1])
            let r = Router(tools: tools, file: file)
            for (action, expected) in [(Action.scan,system),(.automatic(true),blackHole),(.restore(tools.id),system),(.mute(tools.id),blackHole),(.quit,system)] {
                let state = await r.update(action)
                print(action, state.rows.first?.output ?? "-", state.error ?? state.rows.first?.error ?? "")
                guard state.rows.first?.output == expected else { throw Problem("Unexpected route") }
            }
            return
        }
        let data = Data(#"{"result":{"audioOutputDevice":{"systemDefault":{}}}}"#.utf8)
        let route = try XcodeTools.parse(data)
        precondition(route == system)
        let r = Router(tools: Fake(["a":system, "b":"USB", "c":blackHole]), file: file)
        var s = await r.update(.scan)
        precondition(!s.prefs.automatic && s.rows.map(\.output) == [system,"USB",blackHole])
        s = await r.update(.automatic(true))
        precondition(s.rows.map(\.output) == [blackHole,"USB",blackHole] && s.prefs.managed == ["a"])
        s = await r.update(.exclude("a",true))
        precondition(s.rows[0].output == system)
        s = await r.update(.scan)
        precondition(s.rows[0].output == system)
        s = await r.update(.exclude("a",false))
        precondition(s.rows[0].output == blackHole)
        let changed = Router(tools: Fake(["a":"Headphones"]), file: file)
        s = await changed.update(.scan)
        precondition(s.rows[0].output == "Headphones" && s.prefs.excluded.contains("a") && s.prefs.managed.isEmpty)
        let noDriver = Router(tools: Fake(["d":system], driver:false), file: file)
        s = await noDriver.update(.scan)
        precondition(s.rows[0].output == system && s.rows[0].error != nil)
        let manual = Router(tools: Fake(["a": system]), file: file)
        s = await manual.update(.mute("a"))
        precondition(s.rows[0].output == blackHole)
        let offline = Router(tools: Fake([:]), file: file)
        s = await offline.update(.restoreAll)
        precondition(!s.prefs.automatic && s.prefs.pending == ["a"])
        let back = Router(tools: Fake(["a":blackHole,"b":blackHole]), file:file)
        s = await back.update(.scan)
        precondition(s.rows.map(\.output) == [system,blackHole] && s.prefs.managed.isEmpty)
        let missing = await back.update(.mute("gone"))
        precondition(missing.error != nil)
        let fail = Router(tools: Fake(["a":system], driver: false), file:file)
        let failed = await fail.update(.mute("a"))
        precondition(failed.rows[0].error != nil && failed.rows[0].output == system && failed.prefs.managed.isEmpty)
        print("SimQuiet routing checks passed")
    }
}
#endif
