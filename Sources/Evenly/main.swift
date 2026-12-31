import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "check" {
    // Taking a picture of a window needs a connection to the window server.
    _ = NSApplication.shared
    Task { exit(await CheckCommand(arguments.dropFirst()).run()) }
    RunLoop.main.run()
}
EvenlyApp.main()
