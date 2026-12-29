import Foundation

/// The part of a macOS crash report that is safe to share: the kind of crash and the functions it happened in.
/// macOS writes a report for every app that crashes. It also holds folder names, computer identifiers and pieces
/// of memory, so everything else in it is left alone.
struct CrashReport: Equatable, Sendable {
    struct Frame: Equatable, Sendable {
        let library: String
        /// The function's name, or its place in the library when the name was stripped from the app.
        let function: String
        let isOwnCode: Bool
    }

    /// What macOS calls the crash, for example `EXC_BREAKPOINT` and `SIGTRAP`.
    let kind: String
    let signal: String
    let appVersion: String
    let date: Date
    /// The function that crashed comes first, then the one that called it, and so on.
    let frames: [Frame]

    private static let longestStack = 60

    /// Nil when the file isn't a crash of the app with this bundle identifier.
    init?(_ report: Data, bundleID: String, date: Date) {
        // The file is two JSON values: one line about the app, then the report itself.
        guard let lineEnd = report.firstIndex(of: UInt8(ascii: "\n")),
              let header = Self.json(report[..<lineEnd]), let body = Self.json(report[report.index(after: lineEnd)...]),
              header["bundleID"] as? String == bundleID, header["bug_type"] as? String == "309",
              let exception = body["exception"] as? [String: Any],
              let threads = body["threads"] as? [[String: Any]],
              let crashed = body["faultingThread"] as? Int, threads.indices.contains(crashed) else { return nil }
        let libraries = (body["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
        let ownName = header["app_name"] as? String

        kind = exception["type"] as? String ?? "Crash"
        signal = exception["signal"] as? String ?? ""
        appVersion = header["app_version"] as? String ?? "?"
        self.date = date
        frames = (threads[crashed]["frames"] as? [[String: Any]] ?? []).prefix(Self.longestStack).map { frame in
            let index = frame["imageIndex"] as? Int ?? -1
            let library = libraries.indices.contains(index) ? libraries[index] : "?"
            let offset = frame["imageOffset"] as? Int ?? 0
            return Frame(library: library, function: frame["symbol"] as? String ?? "\(library) + \(offset)",
                         isOwnCode: library == ownName)
        }
    }

    private static func json(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(data))) as? [String: Any]
    }

    /// Reports written after `date`, oldest first.
    static func all(after date: Date, bundleID: String, in folder: URL) -> [CrashReport] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.compactMap { file in
            guard file.pathExtension == "ips",
                  let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  written > date, let data = try? Data(contentsOf: file) else { return nil }
            return CrashReport(data, bundleID: bundleID, date: written)
        }
        .sorted { $0.date < $1.date }
    }

    /// The crash as PostHog's error tracking reads it.
    var properties: [String: Any] {
        let stack: [[String: Any]] = frames.reversed().map { frame in
            ["platform": "custom", "lang": "swift", "function": frame.function, "module": frame.library,
             "resolved": true, "in_app": frame.isOwnCode]
        }
        let place = frames.first(where: \.isOwnCode) ?? frames.first
        let exception: [String: Any] = [
            "type": signal.isEmpty ? kind : "\(kind) (\(signal))",
            "value": place.map { "Crashed in \($0.function)" } ?? "Crashed",
            "mechanism": ["handled": false, "synthetic": false],
            "stacktrace": ["type": "raw", "frames": stack],
        ]
        return ["$exception_list": [exception], "$exception_level": "fatal", "app_version": appVersion]
    }
}
