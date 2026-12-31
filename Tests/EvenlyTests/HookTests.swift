import CoreGraphics
import EvenlyCore
import Foundation
import Testing

@testable import Evenly

struct HookTests {
    private func date(_ minute: Double) -> Date { Date(timeIntervalSinceReferenceDate: 60 * minute) }

    /// A change, then a build, then the app: any other order measures an old app.
    @Test func onlyAnAppThatHasTheChangeIsMeasured() {
        func old(change: Double, build: Double, open: Double) -> String? {
            HookCommand.old("App", ("/App", date(build), date(open)), ("Row.swift", date(change)))
        }
        #expect(old(change: 1, build: 2, open: 3) == nil)
        #expect(old(change: 2, build: 1, open: 3)?.contains("Build it") == true)
        #expect(old(change: 1, build: 3, open: 2)?.contains("Close it and open it again") == true)
    }

    /// The answers to one agent that stops again and again without a fix.
    @Test func anAgentIsLetGoAfterFourTries() {
        var state = HookState()
        func stop(_ session: String, again: Bool, _ outcome: HookCommand.Outcome = .block("Fix it.", left: "One is left.")) -> HookCommand.Reply? {
            state.reply(to: outcome, .init(cwd: nil, session_id: session, stop_hook_active: again), "sum", [], app: "App")
        }
        for index in 0..<4 {
            // Two agents of one project take turns.
            for session in ["a", "b"] {
                let reply = stop(session, again: index > 0)
                #expect(reply?.decision == "block" && reply?.reason?.contains("try \(index + 1) of 4") == true)
            }
        }
        #expect(state.done == nil)
        #expect(stop("a", again: true) == .init(systemMessage: "Evenly let the agent stop after 4 tries. One is left."))
        #expect(state.done == "sum")
        // A new turn starts from one.
        #expect(stop("b", again: false)?.reason?.contains("try 1 of 4") == true)
    }

    @Test func whatWasNotMeasuredIsSaidOnceToEachAgentAndKeepsNone() {
        var state = HookState()
        func stop(_ session: String) -> HookCommand.Reply? {
            state.reply(to: .unmeasured("It is closed."), .init(session_id: session), "sum", [], app: "App")
        }
        #expect(stop("a") == .init(systemMessage: "Evenly did not check the gaps of App. It is closed."))
        #expect(stop("a") == nil && stop("b") != nil)
        #expect(state.done == nil)
    }

    @Test func aFileThatIsGoneIsAChangeOfNow() throws {
        let root = URL.temporaryDirectory.appending(path: "EvenlyTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for path in [".evenly/config.json", "Sources/A.swift", "Sources/Old/B.swift"] {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(#"{"app": "App"}"#.utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: date(1)], ofItemAtPath: file.path(percentEncoded: false))
        }
        let project = try #require(try Project(at: root)), before = project.interface()
        try FileManager.default.removeItem(at: root.appending(path: "Sources/Old"))
        let after = project.interface(before: before.files)
        #expect(after.newest?.path == "Sources/Old/B.swift")
        #expect(try #require(after.newest).date > date(1))
        #expect(after.sum != before.sum)
        // Something else in the folder changes later.
        try FileManager.default.setAttributes([.modificationDate: Date.distantFuture], ofItemAtPath: root.appending(path: "Sources").path(percentEncoded: false))
        #expect(project.interface(before: before.files, gone: after.gone).newest?.date == after.newest?.date)
        #expect(project.interface(before: after.files, gone: after.gone).gone.isEmpty)
    }

    @Test func aChangeOfTheInterfaceIsSeenAndOneOfATestIsNot() throws {
        let root = URL.temporaryDirectory.appending(path: "EvenlyTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        func write(_ path: String, _ text: String, _ minute: Double) throws {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: date(minute)], ofItemAtPath: file.path(percentEncoded: false))
        }
        try write(".evenly/config.json", #"{"app": "App"}"#, 0)
        try write("Sources/Row.swift", "a", 1)
        let project = try #require(try Project(at: root.appending(path: "Sources"))), before = project.interface()
        #expect(before.newest?.path == "Sources/Row.swift" && before.newest?.date == date(1))
        for path in ["Tests/AppTests/RowTests.swift", "src/Row.test.tsx", "Package.swift", "README.md", "build/Row.swift", ".evenly/x.css"] {
            try write(path, "b", 5)
        }
        #expect(project.interface().sum == before.sum)
        try write("Sources/Row.swift", "c", 6)
        #expect(project.interface().sum != before.sum && project.interface().newest?.date == date(6))

        try write(".evenly/config.json", #"{"app": "App", "files": ["Sources/UI/*.swift"]}"#, 0)
        try write("Sources/UI/Deep/Card.swift", "d", 7)
        #expect(try Project(at: root)?.interface().newest?.path == "Sources/UI/Deep/Card.swift")
        try FileManager.default.removeItem(at: root.appending(path: "Sources/UI"))
        #expect(try Project(at: root)?.interface().newest == nil)
    }

    /// macOS sometimes never answers.
    @Test func whatNeverEndsIsLeft() async throws {
        #expect(try await Again.within(.milliseconds(50)) { try await Task.sleep(for: .seconds(60)); return 1 } == nil)
        #expect(try await Again.within(.seconds(60)) { 1 } == 1)
        await #expect(throws: Failure.self) { try await Again.within(.seconds(60)) { throw Failure("no") } as Int? }
    }

    @Test func aBrokenProjectSaysSo() throws {
        let root = URL.temporaryDirectory.appending(path: "EvenlyTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appending(path: ".evenly"), withIntermediateDirectories: true)
        #expect(try Project(at: root) == nil)
        try Data("{".utf8).write(to: Project.configFile(in: root))
        #expect(throws: Failure.self) { try Project(at: root) }
    }

    @Test func theOrderOfAFileStays() throws {
        let text = #"{"b": [1.0, -2e3, true, null, []], "a": {"é\"}": "\\", "": {}}}"#
        let json = try #require(OrderedJSON(Data(text.utf8)))
        #expect(OrderedJSON(Data(json.formatted().utf8)) == json)
        #expect(json.formatted().filter { !$0.isWhitespace } == text.filter { !$0.isWhitespace })
        #expect(OrderedJSON(Data("{,}".utf8)) == nil && OrderedJSON(Data()) == nil)
    }
}
