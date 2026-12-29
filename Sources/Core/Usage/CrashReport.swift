import Foundation

/// The part of a macOS crash report that is safe to share: the kind of crash and the functions it happened in.
/// macOS writes a report for every app that crashes. It also holds folder names, computer identifiers and pieces
/// of memory, so everything else in it is left alone. Libraries that come from neither Apple nor this app stay unnamed,
/// because their names could say something about the person.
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
    /// When it crashed. The file's own date can be later, for example when it was copied.
    let date: Date
    /// The function that crashed comes first, then the one that called it, and so on.
    let frames: [Frame]

    private static let longestStack = 60
    private static let unnamed = "other library"

    /// Nil when the file isn't a real crash of the app with this bundle identifier, or doesn't say when it happened.
    init?(_ report: Data, bundleID: String) {
        // The file is two JSON values: one line about the app, then the report itself.
        guard let lineEnd = report.firstIndex(of: UInt8(ascii: "\n")),
              // The first line says whose crash it is. Other apps' reports aren't read any further.
              let header = Self.json(report[..<lineEnd]),
              header["bundleID"] as? String == bundleID, header["bug_type"] as? String == "309",
              let body = Self.json(report[report.index(after: lineEnd)...]),
              body["isNonFatal"] as? Bool != true, body["isSimulated"] as? Bool != true,
              let date = (body["captureTime"] as? String).flatMap(Self.time),
              let exception = body["exception"] as? [String: Any],
              let threads = body["threads"] as? [[String: Any]],
              let crashed = body["faultingThread"] as? Int, threads.indices.contains(crashed) else { return nil }
        let ownName = header["app_name"] as? String ?? ""
        let libraries = (body["usedImages"] as? [[String: Any]] ?? []).map { Self.name(of: $0, ownName: ownName) }

        kind = exception["type"] as? String ?? "Crash"
        signal = exception["signal"] as? String ?? ""
        appVersion = header["app_version"] as? String ?? "?"
        self.date = date
        frames = (threads[crashed]["frames"] as? [[String: Any]] ?? []).prefix(Self.longestStack).map { frame in
            let index = frame["imageIndex"] as? Int ?? -1
            let library = libraries.indices.contains(index) ? libraries[index] : Self.unnamed
            guard library != Self.unnamed else { return Frame(library: library, function: library, isOwnCode: false) }
            let offset = frame["imageOffset"] as? Int ?? 0
            return Frame(library: library, function: frame["symbol"] as? String ?? "\(library) + \(offset)",
                         isOwnCode: library == ownName)
        }
    }

    /// The library's name if it's part of macOS or of this app.
    private static func name(of image: [String: Any], ownName: String) -> String {
        guard let name = image["name"] as? String, let path = image["path"] as? String else { return unnamed }
        let isKnown = name == ownName || path.contains("/\(ownName).app/Contents/")
            || path.hasPrefix("/System/") || path.hasPrefix("/usr/lib/")
        return isKnown ? name : unnamed
    }

    /// Reads a time as crash reports write it, like `2026-12-29 09:41:00.1234 +0100`.
    private static func time(_ text: String) -> Date? {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSS Z"
        return format.date(from: text)
    }

    private static func json(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(data))) as? [String: Any]
    }

    /// Crashes that happened since `date`, from files written after `lastFile`, oldest file first. The two are kept
    /// apart because macOS can write down an earlier crash later.
    static func all(since date: Date, writtenAfter lastFile: Date, bundleID: String,
                    in folder: URL) -> [(report: CrashReport, written: Date)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.compactMap { file in
            guard file.pathExtension == "ips",
                  let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  written > lastFile, let data = try? Data(contentsOf: file, options: .mappedIfSafe),
                  let report = CrashReport(data, bundleID: bundleID), report.date > date else { return nil }
            return (report, written)
        }
        .sorted { $0.written < $1.written }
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
