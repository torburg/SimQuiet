import Foundation

struct Preferences: Codable, Sendable, Equatable {
    var automatic = false
    var excluded = Set<String>()
    // Only take ownership of System → BlackHole transitions made here.
    var managed = Set<String>()
    var pending = Set<String>()
}

struct Row: Sendable, Equatable {
    let device: Device
    let output: String?
    let error: String?
}
struct Snapshot: Sendable, Equatable {
    var prefs = Preferences()
    var rows = [Row]()
    var error: String?
    var ready = false
}
enum Action: Sendable {
    case scan, automatic(Bool), exclude(String, Bool), mute(String), restore(String), restoreAll, quit
}

actor Router {
    private let tools: any AudioTools
    private let file: URL
    private var prefs: Preferences?
    init(tools: sending any AudioTools, file: URL) {
        self.tools = tools
        self.file = file
    }

    private func save(_ p: Preferences) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(p).write(to: file, options: .atomic)
        prefs = p
    }

    func update(_ action: Action) -> Snapshot {
        var result = Snapshot()
        do {
            if prefs == nil {
                prefs = FileManager.default.fileExists(atPath: file.path)
                    ? try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: file)) : Preferences()
            }
            guard var p = prefs else { return result }
            var muteID: String?
            var restoring = false
            switch action {
            case .automatic(true): p.automatic = true
            case .automatic(false), .restoreAll, .quit:
                if case .quit = action {} else { p.automatic = false }
                p.pending.formUnion(p.managed)
                restoring = true
            case let .exclude(id, yes):
                if yes {
                    p.excluded.insert(id)
                    if p.managed.contains(id) { p.pending.insert(id) }
                } else { p.excluded.remove(id) }
            case let .restore(id):
                if p.automatic { p.excluded.insert(id) }
                if p.managed.contains(id) { p.pending.insert(id) }
            case let .mute(id):
                muteID = id
                p.excluded.remove(id)
            case .scan: break
            }
            if case .scan = action {} else { try save(p) }
            result.ready = true
            if case .quit = action, p.managed.isEmpty {
                result.prefs = p
                return result
            }
            let devices = try tools.booted()
            if let target = action.target, !devices.contains(where: { $0.udid == target }) {
                result.error = tr("The selected simulator is no longer running.", "Выбранный симулятор больше не запущен.")
            }
            for device in devices {
                let id = device.udid
                var route: String?
                var issue: String?
                do {
                    route = try tools.output(id)
                    if p.managed.contains(id) {
                        if route != blackHole {
                            // Respect a manual change in Device Hub, even in automatic mode.
                            if p.automatic && !p.pending.contains(id) { p.excluded.insert(id) }
                            p.managed.remove(id)
                            p.pending.remove(id)
                            try save(p)
                        } else if p.pending.contains(id) {
                            do {
                                try tools.set(id, system)
                                route = system
                            } catch {
                                route = try? tools.output(id)
                                if route != system { throw error }
                            }
                            p.managed.remove(id)
                            p.pending.remove(id)
                            try save(p)
                        }
                    } else if !restoring && route == system &&
                        (muteID == id || (p.automatic && !p.excluded.contains(id))) {
                        guard try tools.available(id) else {
                            throw Problem(tr("BlackHole 2ch not found", "BlackHole 2ch не найден"))
                        }
                        // Recheck after enumeration and journal the change before switching.
                        route = try tools.output(id)
                        if route == system {
                            p.managed.insert(id)
                            try save(p)
                            do {
                                try tools.set(id, blackHole)
                                route = blackHole
                            } catch {
                                route = try? tools.output(id)
                                if let route, route != blackHole { p.managed.remove(id); try save(p) }
                                if route != blackHole { throw error }
                            }
                        }
                    }
                } catch {
                    issue = error.localizedDescription
                }
                if issue == nil && muteID == id && route != blackHole {
                    issue = tr("Output changed. Check Device Hub and retry.", "Выход изменился. Проверьте Device Hub и повторите попытку.")
                }
                result.rows.append(Row(device: device, output: route, error: issue))
            }
        } catch {
            result.error = error.localizedDescription
        }
        result.prefs = prefs ?? Preferences()
        return result
    }
}

extension Action {
    var target: String? {
        switch self {
        case .mute(let id), .restore(let id), .exclude(let id, _): return id
        default: return nil
        }
    }

    var scanning: Bool { if case .scan = self { return true }; return false }
}
