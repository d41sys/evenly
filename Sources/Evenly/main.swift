import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "check" {
    exit(CheckCommand(arguments.dropFirst()).run())
}
EvenlyApp.main()
