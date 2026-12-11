/// Parsed command-line arguments.
enum Command: Equatable {
    case lint(Options)
    case listRules
    case version
    case help
}

enum OutputFormat: String, Equatable, CaseIterable {
    case text
    case json
}

struct Options: Equatable {
    /// The project root. Paths in the config and in the output are relative to it.
    var path: String = "."
    /// An explicit config file. When `nil`, `<path>/norma.json` is used if it exists.
    var config: String?
    var format: OutputFormat = .text
}

struct UsageError: Error, Equatable {
    let message: String
}

enum ArgumentParser {
    static func parse(_ arguments: [String]) throws(UsageError) -> Command {
        var options = Options()
        var pathSeen = false
        var iterator = arguments.makeIterator()
        while let argument = iterator.next() {
            switch argument {
            case "-h", "--help": return .help
            case "--version": return .version
            case "--list-rules": return .listRules
            case "--config":
                guard let value = iterator.next() else { throw UsageError(message: "--config needs a file path") }
                options.config = value
            case "--format":
                guard let value = iterator.next(), let format = OutputFormat(rawValue: value) else {
                    throw UsageError(message: "--format must be text or json")
                }
                options.format = format
            default:
                if argument.hasPrefix("-") { throw UsageError(message: "unknown option \(argument)") }
                if pathSeen { throw UsageError(message: "give only one project path") }
                options.path = argument
                pathSeen = true
            }
        }
        return .lint(options)
    }

    static let usage = """
        Usage: norma [<project-path>] [--config <file>] [--format text|json]
               norma --list-rules | --version | --help

        Checks the Swift files of a project against design rules and prints the violations.

          <project-path>     Project root (default: current directory). Paths in the config
                             and in the output are relative to it.
          --config <file>    Config file (default: <project-path>/norma.json if present;
                             without one, only universal rules run).
          --format <format>  text (default) or json.
          --list-rules       Print every rule with its layer and default severity.

        Exit status: 0 no errors, 1 errors found, 2 could not run (bad arguments or config).
        """
}
