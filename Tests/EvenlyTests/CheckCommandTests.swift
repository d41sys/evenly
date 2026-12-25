import Testing

@testable import Evenly

struct CheckCommandTests {
    /// None of these has anything to measure, so none may end with "clean".
    @Test(arguments: [
        [], ["--al", "a.png"], ["--scale"], ["--scale", "0", "a.png"], ["--scale=nan", "a.png"], ["--against", "--json", "a.png"],
        ["--app"], ["--app", "a", "b.png"], ["--app", "a", "--scale", "2"], ["--all=1", "a.png"], ["/nowhere/a.png"],
        ["--scale=2", "--", "--a.png"], ["--against", "/nowhere/a.json", "a.png"],
    ])
    func aWrongCommandEndsWithTwo(arguments: [String]) async {
        #expect(await CheckCommand(arguments).run() == 2)
    }

    @Test func helpIsNoMistake() async {
        #expect(await CheckCommand(["--help"]).run() == 0)
    }
}
