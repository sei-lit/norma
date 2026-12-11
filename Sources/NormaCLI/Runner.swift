import NormaCore
import NormaSwift
import Foundation

public enum ExitCode: Int32, Sendable {
    /// No error-severity violations or problems.
    case passed = 0
    /// Error-severity violations or problems were found.
    case failed = 1
    /// Could not run: bad arguments, unreadable or invalid config.
    case unusable = 2
}

public struct Outcome: Sendable {
    public let standardOutput: String
    public let standardError: String
    public let exitCode: ExitCode
}

public enum NormaCommand {
    public static let version = "0.2.0"

    public static func run(arguments: [String]) -> Outcome {
        let command: Command
        do {
            command = try ArgumentParser.parse(arguments)
        } catch {
            return Outcome(standardOutput: "", standardError: "norma: \(error.message)\n\n\(ArgumentParser.usage)\n", exitCode: .unusable)
        }
        switch command {
        case .help:
            return Outcome(standardOutput: ArgumentParser.usage + "\n", standardError: "", exitCode: .passed)
        case .version:
            return Outcome(standardOutput: version + "\n", standardError: "", exitCode: .passed)
        case .listRules:
            func column(_ text: String, _ width: Int) -> String { text.padding(toLength: width, withPad: " ", startingAt: 0) }
            let header = "\(column("RULE", 20)) \(column("LAYER", 10)) \(column("DEFAULT", 15)) SUMMARY"
            let lines = [header] + RuleID.allCases.map {
                "\(column($0.rawValue, 20)) \(column($0.layer.rawValue, 10)) \(column("\($0.defaultSeverity.rawValue) (\($0.defaultSeverity.strength))", 15)) \($0.summary)"
            }
            return Outcome(standardOutput: lines.joined(separator: "\n") + "\n", standardError: "", exitCode: .passed)
        case .lint(let options):
            do {
                let report = try lint(options)
                let output = switch options.format {
                case .text: ReportFormatter.text(report)
                case .json: ReportFormatter.json(report)
                }
                return Outcome(standardOutput: output + "\n", standardError: "", exitCode: report.failed ? .failed : .passed)
            } catch {
                return Outcome(standardOutput: "", standardError: "norma: \(error.message)\n", exitCode: .unusable)
            }
        }
    }

    struct RunError: Error {
        let message: String
    }

    static func lint(_ options: Options) throws(RunError) -> Report {
        let fileManager = FileManager.default
        let root = URL(fileURLWithPath: options.path, isDirectory: true).standardizedFileURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw RunError(message: "\(options.path) is not a directory")
        }

        let configURL: URL?
        if let explicit = options.config {
            configURL = URL(fileURLWithPath: explicit)
        } else {
            let candidate = root.appendingPathComponent(ConfigParser.fileName)
            configURL = fileManager.fileExists(atPath: candidate.path) ? candidate : nil
        }

        let config: Config
        if let configURL {
            guard let data = fileManager.contents(atPath: configURL.path) else {
                throw RunError(message: "cannot read config file \(configURL.path)")
            }
            do {
                config = try ConfigParser.parse(data)
            } catch {
                throw RunError(message: "\(configURL.path): \(error.description)")
            }
        } else {
            config = .defaults
        }

        for tokenFile in config.tokenFiles where !fileManager.fileExists(atPath: root.appendingPathComponent(tokenFile).path) {
            throw RunError(message: "tokenFiles: \(tokenFile) does not exist under \(root.path)")
        }
        for path in config.include where !fileManager.fileExists(atPath: root.appendingPathComponent(path).path) {
            throw RunError(message: "include: \(path) does not exist under \(root.path)")
        }

        let files = FileDiscovery.swiftFiles(root: root, include: config.include, exclude: config.exclude)
        var violations: [Violation] = []
        var suppressed: [SuppressedViolation] = []
        var problems: [Problem] = []
        for file in files {
            let url = root.appendingPathComponent(file)
            guard let data = fileManager.contents(atPath: url.path) else {
                throw RunError(message: "cannot read \(url.path)")
            }
            let source = String(decoding: data, as: UTF8.self)
            let rules = config.tokenFiles.contains(file) ? config.rules.universalOnly : config.rules
            let analysis = SwiftFrontEnd.analyze(source: source, file: file, rules: rules)
            let result = Evaluation.evaluate(findings: analysis.findings, comments: analysis.comments, rules: rules)
            violations += result.violations
            suppressed += result.suppressed
            problems += analysis.problems + result.problems
        }

        return Report(
            toolVersion: version,
            configFile: configURL.map { relativePath(of: $0, to: root) },
            filesChecked: files.count,
            violations: violations,
            suppressed: suppressed,
            problems: problems,
            notEvaluated: NotEvaluated.list(config: config, filesChecked: files.count)
        )
    }

    /// `norma.json` for a config inside the root; the absolute path otherwise.
    private static func relativePath(of url: URL, to root: URL) -> String {
        let path = url.standardizedFileURL.path
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return path.hasPrefix(rootPath) ? String(path.dropFirst(rootPath.count)) : path
    }
}
