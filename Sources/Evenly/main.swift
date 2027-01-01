import AppKit

let arguments = Array(CommandLine.arguments.dropFirst()), rest = Array(arguments.dropFirst())
let command: (() async -> Int32)? = switch arguments.first {
case "check": CheckCommand(rest).run
case "accept": AcceptCommand(arguments: rest).run
case "hook": HookCommand().run
case "init": InitCommand(arguments: rest).run
default: nil
}
if let command {
    // Taking a picture of a window needs a connection to the window server.
    _ = NSApplication.shared
    Task { exit(await command()) }
    RunLoop.main.run()
}
EvenlyApp.main()
