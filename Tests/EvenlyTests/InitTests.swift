import Foundation
import Testing

@testable import Evenly

struct InitTests {
    private static let settings = """
        {
          "permissions": {
            "deny": ["Read(./.env)"],
            "allow": []
          },
          "hooks": {
            "Stop": [
              {
                "matcher": "*",
                "hooks": [
                  {
                    "type": "command",
                    "command": "say \\"done\\" \\u2713",
                    "timeout": 1.50
                  }
                ]
              }
            ],
            "PreToolUse": []
          },
          "env": {
            "B": "2",
            "A": "1"
          }
        }

        """

    /// A folder of its own, that is gone afterwards.
    private func inFolder(_ body: (URL, InitCommand) throws -> Void) throws {
        let root = URL.temporaryDirectory.appending(path: "EvenlyTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: ".claude"), withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: HookState.file(of: root))
        }
        try body(root, InitCommand(arguments: [], root: root, program: NSHomeDirectory() + "/It's here/Evenly"))
    }

    private func text(_ path: String, _ root: URL) -> String? { try? String(contentsOf: root.appending(path: path), encoding: .utf8) }

    @Test func whatWasThereStaysAndComesBack() throws {
        try inFolder { root, command in
            // As it is written, and as a person may have typed it.
            let tidy = try #require(OrderedJSON(Data(Self.settings.utf8))).formatted() + "\n"
            try Data(tidy.utf8).write(to: root.appending(path: ".claude/settings.json"))
            try Data("# Rules\n\nBe kind.\n".utf8).write(to: root.appending(path: "AGENTS.md"))

            try command.add("My \"App\"")
            let once = [".claude/settings.json", ".evenly/config.json", "AGENTS.md"].map { text($0, root) }
            #expect(once[0]!.contains(#"say \"done\" \u2713"#) && once[0]!.contains("1.50") && once[0]!.contains(#"It'\\''s here"#))
            #expect(once[2]!.hasPrefix("# Rules\n\nBe kind.\n\n<!-- evenly"))
            #expect(try Project(at: root.appending(path: ".claude"))?.config.app == "My \"App\"")
            // The hook is told the folder by another name when there is a link on the way.
            let link = root.appending(path: "link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
            #expect(HookState.file(of: link) == HookState.file(of: root))
            #expect(try Project(at: link).map { HookState(of: $0.root).done == $0.interface().sum } == true)
            try FileManager.default.removeItem(at: link)

            try command.add("My \"App\"")
            #expect([".claude/settings.json", ".evenly/config.json", "AGENTS.md"].map { text($0, root) } == once)

            try command.remove()
            #expect(text(".claude/settings.json", root) == tidy)
            #expect(text("AGENTS.md", root) == "# Rules\n\nBe kind.\n")
            #expect(try Project(at: root) == nil)
        }
    }

    @Test func anEmptyFolderIsEmptyAgain() throws {
        try inFolder { root, command in
            try command.add("App")
            #expect(text("AGENTS.md", root)?.contains("Evenly accept") == true)
            try command.remove()
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false)).isEmpty)
        }
    }

    @Test func aGuideThatIsNotReadIsLeft() throws {
        try inFolder { root, command in
            let old = Data([0x43, 0x61, 0x66, 0xE9])
            try old.write(to: root.appending(path: "CLAUDE.md"))
            try Data("{}".utf8).write(to: root.appending(path: ".claude/settings.json"))
            #expect(throws: Failure.self) { try command.add("App") }
            try command.remove()
            #expect(try Data(contentsOf: root.appending(path: "CLAUDE.md")) == old)
            #expect(text(".claude/settings.json", root) == "{}" && text(".evenly/config.json", root) == nil)
        }
    }

    @Test(arguments: ["{ // a comment\n}", "[]", #"{"hooks": {"Stop": {}}}"#])
    func aFileThatIsNotUnderstoodIsLeft(settings: String) throws {
        try inFolder { root, command in
            try Data(settings.utf8).write(to: root.appending(path: ".claude/settings.json"))
            #expect(throws: Failure.self) { try command.add("App") }
            #expect(text(".claude/settings.json", root) == settings)
            #expect(text("AGENTS.md", root) == nil && text(".evenly/config.json", root) == nil)
        }
    }
}
