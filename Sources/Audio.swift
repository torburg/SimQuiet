import Foundation

let system = "systemDefault"
let blackHole = "BlackHole2ch_UID"

func tr(_ en: String, _ ru: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("ru") == true ? ru : en
}

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Device: Codable, Sendable, Equatable {
    let name: String
    let udid: String
    let state: String
    var version = ""
    enum CodingKeys: CodingKey { case name, udid, state }
}

protocol AudioTools {
    func booted() throws -> [Device]
    func output(_ id: String) throws -> String
    func available(_ id: String) throws -> Bool
    func set(_ id: String, _ value: String) throws
}

struct XcodeTools: AudioTools {
    private func run(_ args: [String]) throws -> Data {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try task.run()
        let timeout = DispatchWorkItem { if task.isRunning { task.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 14, execute: timeout)
        defer { timeout.cancel() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            throw Problem(args.first == "simctl"
                ? tr("Check Xcode and Simulator.", "Проверьте Xcode и симулятор.")
                : tr("Audio unavailable. Check Xcode 27 or retry.", "Звук недоступен. Проверьте Xcode 27 или повторите попытку."))
        }
        return data
    }

    func booted() throws -> [Device] {
        struct List: Decodable { var devices: [String: [Device]] }
        let result = try JSONDecoder().decode(List.self, from: run(["simctl", "list", "devices", "booted", "-j"]))
        let prefix = "com.apple.CoreSimulator.SimRuntime.iOS-"
        var devices = [Device]()
        for (key, list) in result.devices where key.hasPrefix(prefix) {
            for var d in list where d.state == "Booted" && UUID(uuidString: d.udid) != nil {
                d.version = String(key.dropFirst(prefix.count)).replacingOccurrences(of: "-", with: ".")
                devices.append(d)
            }
        }
        return devices.sorted { ($0.name, $0.udid) < ($1.name, $1.udid) }
    }

    static func parse(_ data: Data) throws -> String {
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let result = root?["result"] as? [String: Any]
        let route = result?["audioOutputDevice"] as? [String: Any]
        if route?["systemDefault"] != nil { return system }
        if let target = route?["device"] as? [String: Any], let uid = target["_0"] as? String, !uid.isEmpty {
            return uid
        }
        throw Problem(tr("Unknown Xcode audio format.", "Неизвестный формат данных Xcode."))
    }

    func output(_ id: String) throws -> String {
        try Self.parse(run(["devicectl", "device", "info", "audio", "-d", id, "--timeout", "5", "-j", "-"]))
    }

    func available(_ id: String) throws -> Bool {
        let data = try run(["simctl", "io", id, "enumerate"])
        return String(decoding: data, as: UTF8.self).split(separator: "\n").contains {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix(blackHole + ":")
        }
    }

    func set(_ id: String, _ value: String) throws {
        _ = try run(["devicectl", "device", "settings", "audio", "-d", id, "--timeout", "6", "--output-device", value])
        guard try output(id) == value else {
            throw Problem(tr("Could not confirm output.", "Не удалось подтвердить выход."))
        }
    }
}
