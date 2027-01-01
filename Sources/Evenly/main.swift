import AppKit

private let usage = """
    Usage: evenly check     Measures an app or saved pictures
           evenly init      Checks the gaps each time an agent in this folder stops
           evenly accept    Takes the page in sight as it is, so that only new gaps count
           evenly <command> --help
    """

let arguments = Array(CommandLine.arguments.dropFirst()), rest = Array(arguments.dropFirst())
// Through a link, such as `evenly` in the PATH, macOS does not see that the program is in an app, and `init`
// would write down the link.
if let link = Bundle.main.executablePath, (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) != nil,
    let program = realpath(link, nil) {
    var words = ([CommandLine.arguments[0]] + (arguments.isEmpty ? ["help"] : arguments)).map { strdup($0) } + [nil]
    execv(program, &words)
}
let asksForHelp = rest.contains("--help") || rest.contains("-h")
let command: (() async -> Int32)? = switch arguments.first {
case "check": CheckCommand(rest).run
case "accept" where asksForHelp: { print(AcceptCommand.usage); return 0 }
case "init" where asksForHelp: { print(InitCommand.usage); return 0 }
case "hook" where asksForHelp: { print(usage); return 0 }
case "accept": AcceptCommand(arguments: rest).run
case "hook": HookCommand().run
case "init": InitCommand(arguments: rest).run
case "help", "--help", "-h": { print(usage); return 0 }
// `scan` is for the app itself, and macOS and Xcode start it with options of their own.
case let word? where word != "scan" && !word.hasPrefix("-"): { complain("\(word) is no command of Evenly\n\n\(usage)"); return 2 }
default: nil
}
if let command {
    // Taking a picture of a window needs a connection to the window server.
    _ = NSApplication.shared
    Task { exit(await command()) }
    RunLoop.main.run()
}
EvenlyApp.main()
