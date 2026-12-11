import Foundation

/// The result of one run over a project.
public struct Report: Sendable, Equatable {
    public static let schemaVersion = 1

    public let toolVersion: String
    /// The config file used, relative to the project root, or `nil` when none was found.
    public let configFile: String?
    public let filesChecked: Int
    public let violations: [Violation]
    public let suppressed: [SuppressedViolation]
    public let problems: [Problem]
    /// Rules that did not run, with the reason. A rule listed here was not checked, so its
    /// absence from `violations` says nothing about the code.
    public let notEvaluated: [NotEvaluated]

    public init(
        toolVersion: String,
        configFile: String?,
        filesChecked: Int,
        violations: [Violation],
        suppressed: [SuppressedViolation],
        problems: [Problem],
        notEvaluated: [NotEvaluated] = []
    ) {
        self.toolVersion = toolVersion
        self.configFile = configFile
        self.filesChecked = filesChecked
        self.violations = violations.sorted()
        self.suppressed = suppressed.sorted()
        self.problems = problems.sorted()
        self.notEvaluated = notEvaluated.sorted()
    }

    public var errorCount: Int { violations.count { $0.severity == .error } }
    public var warningCount: Int { violations.count { $0.severity == .warning } }

    /// True when the run should fail: an error-severity violation, or an error-severity problem
    /// (an invalid suppression).
    public var failed: Bool {
        errorCount > 0 || problems.contains { $0.severity == .error }
    }

    /// Violation counts by rule, for summaries.
    public var countsByRule: [RuleID: Int] {
        Dictionary(grouping: violations, by: \.rule).mapValues(\.count)
    }
}

// MARK: - JSON

/// The JSON shape. Keys and meanings are documented in the README and in
/// `docs/report.schema.json`; changing them means raising `schemaVersion`.
struct ReportJSON: Codable, Equatable {
    struct Tool: Codable, Equatable {
        let name: String
        let version: String
    }

    struct Summary: Codable, Equatable {
        let filesChecked: Int
        let errors: Int
        let warnings: Int
        let suppressed: Int
        let problems: Int
        let byRule: [String: Int]
    }

    struct ViolationJSON: Codable, Equatable {
        let rule: RuleID
        let layer: Layer
        let severity: Severity
        let file: String
        let line: Int
        let column: Int
        let message: String
        let found: String
        let allowed: String
        let fix: String
    }

    struct SuppressedJSON: Codable, Equatable {
        let violation: ViolationJSON
        let reason: String
    }

    struct ProblemJSON: Codable, Equatable {
        let kind: Problem.Kind
        let severity: Severity
        let file: String
        let line: Int
        let column: Int
        let message: String
    }

    struct NotEvaluatedJSON: Codable, Equatable {
        let rule: RuleID
        let layer: Layer
        let reason: NotEvaluated.Reason
        let message: String
    }

    let schemaVersion: Int
    let tool: Tool
    let configFile: String?
    let passed: Bool
    let summary: Summary
    let violations: [ViolationJSON]
    let suppressed: [SuppressedJSON]
    let problems: [ProblemJSON]
    let notEvaluated: [NotEvaluatedJSON]

    init(_ report: Report) {
        func violation(_ v: Violation) -> ViolationJSON {
            ViolationJSON(
                rule: v.rule, layer: v.layer, severity: v.severity,
                file: v.location.file, line: v.location.line, column: v.location.column,
                message: v.finding.message, found: v.finding.found, allowed: v.finding.allowed, fix: v.finding.fix
            )
        }
        schemaVersion = Report.schemaVersion
        tool = Tool(name: "norma", version: report.toolVersion)
        configFile = report.configFile
        passed = !report.failed
        summary = Summary(
            filesChecked: report.filesChecked,
            errors: report.errorCount,
            warnings: report.warningCount,
            suppressed: report.suppressed.count,
            problems: report.problems.count,
            byRule: Dictionary(uniqueKeysWithValues: report.countsByRule.map { ($0.key.rawValue, $0.value) })
        )
        violations = report.violations.map(violation)
        suppressed = report.suppressed.map { SuppressedJSON(violation: violation($0.violation), reason: $0.reason) }
        problems = report.problems.map {
            ProblemJSON(
                kind: $0.kind, severity: $0.severity,
                file: $0.location.file, line: $0.location.line, column: $0.location.column,
                message: $0.message
            )
        }
        notEvaluated = report.notEvaluated.map {
            NotEvaluatedJSON(rule: $0.rule, layer: $0.rule.layer, reason: $0.reason, message: $0.message)
        }
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, tool, configFile, passed, summary, violations, suppressed, problems, notEvaluated
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(tool, forKey: .tool)
        // Always present, `null` when no config file was found.
        try container.encode(configFile, forKey: .configFile)
        try container.encode(passed, forKey: .passed)
        try container.encode(summary, forKey: .summary)
        try container.encode(violations, forKey: .violations)
        try container.encode(suppressed, forKey: .suppressed)
        try container.encode(problems, forKey: .problems)
        try container.encode(notEvaluated, forKey: .notEvaluated)
    }
}

public enum ReportFormatter {
    public static func json(_ report: Report) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Encoding plain structs of strings and numbers cannot fail.
        let data = try! encoder.encode(ReportJSON(report))
        return String(decoding: data, as: UTF8.self)
    }

    /// Compiler-style lines (`file:line:column: error: ...`) so editors and Xcode can jump to
    /// them, each followed by what is allowed and how to fix it.
    public static func text(_ report: Report) -> String {
        var lines: [String] = []
        for v in report.violations {
            let l = v.location
            lines.append("\(l.file):\(l.line):\(l.column): \(v.severity.rawValue): \(v.finding.message): \(v.finding.found) [\(v.rule.rawValue)]")
            lines.append("    allowed: \(v.finding.allowed)")
            lines.append("    fix: \(v.finding.fix)")
        }
        for p in report.problems {
            let l = p.location
            lines.append("\(l.file):\(l.line):\(l.column): \(p.severity.rawValue): \(p.message) [\(p.kind.rawValue)]")
        }
        if !lines.isEmpty { lines.append("") }
        // Only when something was expected to run and did not: a missing config is already
        // said in the summary line, and rules set to "off" were chosen.
        let unexpected = report.notEvaluated.filter { $0.reason == .noSourceFiles || $0.reason == .noTokens }
        if !unexpected.isEmpty {
            let names = unexpected.map { "\($0.rule.rawValue) (\($0.reason.rawValue))" }.joined(separator: ", ")
            lines.append("Not evaluated: \(names).")
        }
        lines.append(summaryLine(report))
        return lines.joined(separator: "\n")
    }

    static func summaryLine(_ report: Report) -> String {
        func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        var parts = [plural(report.errorCount, "error"), plural(report.warningCount, "warning")]
        if !report.problems.isEmpty { parts.append(plural(report.problems.count, "problem")) }
        var line = "\(parts.joined(separator: ", ")) in \(plural(report.filesChecked, "file"))"
        if !report.suppressed.isEmpty { line += " (\(report.suppressed.count) suppressed)" }
        if report.configFile == nil { line += ". No \(ConfigParser.fileName) found, so only universal rules ran" }
        return line + "."
    }
}
