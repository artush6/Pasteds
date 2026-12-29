import Foundation

/// A made-up crash report in the shape macOS writes, with things in it that must never be sent.
private func crash(at time: Date = .now, flags: String = "") -> Data {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSS Z"
    return Data(#"""
{"app_name":"Demo","app_version":"1.6","bundleID":"test.demo","bug_type":"309","name":"Demo"}
{\#(flags)"captureTime":"\#(format.string(from: time))","procPath":"/Users/ada/Demo.app/Contents/MacOS/Demo","userID":501,"crashReporterKey":"SECRET",
 "exception":{"type":"EXC_BREAKPOINT","signal":"SIGTRAP","codes":"0x1"},"faultingThread":1,
 "asi":{"libswiftCore.dylib":["Fatal error: could not read diary.txt"]},
 "threads":[{"frames":[{"imageIndex":1,"imageOffset":7,"symbol":"idle"}]},
  {"frames":[{"imageIndex":1,"imageOffset":16,"symbol":"_assertionFailure"},{"imageIndex":2,"imageOffset":5,"symbol":"adaSymbol"},{"imageIndex":0,"imageOffset":4660},{"imageIndex":0,"imageOffset":9,"symbol":"main"}]}],
 "usedImages":[{"name":"Demo","path":"/Users/ada/Demo.app/Contents/MacOS/Demo"},{"name":"libswiftCore.dylib","path":"/usr/lib/swift/libswiftCore.dylib"},
  {"name":"adaClient.dylib","path":"/Users/ada/adaClient.dylib"}]}
"""#.utf8)
}

@main
struct UsageTests {
    @MainActor static func main() async {
        crashReports()
        await reporting()
        print("PASS: usage and crash reports")
    }

    private static func crashReports() {
        let report = CrashReport(crash(), bundleID: "test.demo")
        precondition(report?.kind == "EXC_BREAKPOINT")
        precondition(report?.signal == "SIGTRAP")
        precondition(report?.appVersion == "1.6")
        precondition(report?.frames.map(\.function) == ["_assertionFailure", "other library", "Demo + 4660", "main"])
        precondition(report?.frames.map(\.isOwnCode) == [false, false, true, true])
        precondition(CrashReport(crash(), bundleID: "other.app") == nil, "another app’s crash is ignored")
        precondition(CrashReport(Data("not a report".utf8), bundleID: "test.demo") == nil, "a broken file is ignored")
        for flag in ["isNonFatal", "isSimulated"] {
            precondition(CrashReport(crash(flags: "\"\(flag)\":1,"), bundleID: "test.demo") == nil, "not a real crash")
        }
        let sentCrash = String(decoding: try! JSONSerialization.data(withJSONObject: report!.properties), as: UTF8.self)
        for secret in ["ada", "diary", "SECRET", "501"] { precondition(!sentCrash.contains(secret), "a crash never says \(secret)") }
        let stack = ((report!.properties["$exception_list"] as! [[String: Any]])[0]["stacktrace"] as! [String: Any])["frames"] as! [[String: Any]]
        precondition(stack.last?["function"] as? String == "_assertionFailure")
    }

    @MainActor private static func reporting() async {
        let suite = "UsageTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = FileManager.default.temporaryDirectory.appending(path: suite)
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        var sent: [[String: Any]] = []
        var online = true
        var duringSend: (() -> Void)?
        func open() -> UsageReporter {
            UsageReporter(defaults: defaults, bundleID: "test.demo", crashFolder: folder) { event in
                duringSend?()
                if online { sent.append(event) }
                return online
            }
        }
        func names() -> [String] {
            sent.map { event in (event["properties"] as! [String: Any])["feature"] as? String ?? event["event"] as! String }
        }
        func settle() async { try? await Task.sleep(for: .milliseconds(30)) }

        // Nothing is sent before the answer, and the question comes on the second launch.
        let first = open()
        first.start()
        first.used(.paste)
        await settle()
        precondition(!first.isOn && !first.shouldAsk && sent.isEmpty, "off until asked")
        let second = open()
        second.start()
        precondition(second.shouldAsk, "asks on the second launch")

        // A crash from before the answer isn't shared, also when its file was touched later.
        let old = folder.appending(path: "Demo-old.ips")
        try! crash(at: Date(timeIntervalSinceNow: -60)).write(to: old)
        try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: old.path)
        second.setSharing(true)
        second.used(.paste)
        second.used(.paste)
        await settle()
        second.used(.paste)
        await second.sendNewCrashes()
        await settle()
        precondition(names() == ["app_used", "paste"])

        // No connection: tried again the next time.
        online = false
        second.used(.pasteOneByOne)
        await settle()
        online = true
        second.used(.pasteOneByOne)
        await settle()
        precondition(names() == ["app_used", "paste", "paste_one_by_one"])

        // A new crash is sent once, on the next launch too.
        let new = folder.appending(path: "Demo-new.ips")
        try! crash(at: Date(timeIntervalSinceNow: 60)).write(to: new)
        try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 120)], ofItemAtPath: new.path)
        let third = open()
        await third.sendNewCrashes()
        await third.sendNewCrashes()
        precondition(names().last == "$exception")
        precondition(sent.count == 4)
        precondition(Set(sent.map { $0["distinct_id"] as! String }).count == 1)
        precondition(sent.allSatisfy { JSONSerialization.isValidJSONObject($0) }, "every event can be sent")

        // Turned off: the anonymous number is forgotten, and nothing more is sent.
        // That includes a report that hadn't left yet, and another open copy of the app.
        let other = open()
        third.used(.preview)
        third.setSharing(false)
        third.used(.pasteOneByOne)
        other.used(.preview)
        await settle()
        precondition(sent.count == 4)
        precondition(!open().isOn && !defaults.dictionaryRepresentation().values.contains { $0 as? String == sent[0]["distinct_id"] as? String }, "forgotten")
        precondition(defaults.object(forKey: "pasteds.usageID") == nil, "no new number either")

        // Off and on again while a crash is on its way: the new answer's date stays.
        third.setSharing(true)
        await settle()
        duringSend = {
            duringSend = nil
            third.setSharing(false)
            third.setSharing(true)
        }
        await third.sendNewCrashes()
        await settle()
        precondition((defaults.object(forKey: "pasteds.crashesSentUntil") as! Date) < Date(timeIntervalSinceNow: 30), "an old answer changes nothing")

        // The same from another open copy: what it still had waiting is dropped, and it can count again.
        let copy = open()
        var before = sent.count
        copy.used(.preview)
        third.setSharing(false)
        third.setSharing(true)
        await settle()
        copy.used(.preview)
        await settle()
        precondition(sent[before...].allSatisfy { $0["distinct_id"] as? String == defaults.string(forKey: "pasteds.usageID") }, "only the new number")
        precondition(names()[before...].filter { $0 == "preview" }.count == 1, "counted once, under the new answer")

        // An earlier crash that macOS wrote down later is still sent.
        await third.sendNewCrashes()
        before = sent.count
        let late = folder.appending(path: "Demo-late.ips")
        try! crash(at: Date(timeIntervalSinceNow: 30)).write(to: late)
        try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 180)], ofItemAtPath: late.path)
        await third.sendNewCrashes()
        precondition(sent.count == before + 1, "a late file isn't skipped")
    }
}
