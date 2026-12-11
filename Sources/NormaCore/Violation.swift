/// A place in a source file. `line` and `column` are 1-based; `column` counts UTF-8 bytes,
/// the same way the Swift compiler reports columns.
public struct SourceLocation: Sendable, Hashable, Comparable {
    /// Path relative to the project root, with `/` separators.
    public let file: String
    public let line: Int
    public let column: Int

    public init(file: String, line: Int, column: Int) {
        self.file = file
        self.line = line
        self.column = column
    }

    public static func < (lhs: SourceLocation, rhs: SourceLocation) -> Bool {
        (lhs.file, lhs.line, lhs.column) < (rhs.file, rhs.line, rhs.column)
    }
}

/// What a front end reports: a rule broken at a place. Severity is decided later from the config.
public struct Finding: Sendable, Hashable {
    public let rule: RuleID
    public let location: SourceLocation
    /// Short statement of the problem, e.g. "Hard-coded color".
    public let message: String
    /// The offending source text, e.g. `Color(red: 1, green: 0, blue: 0)`.
    public let found: String
    /// What the project allows instead.
    public let allowed: String
    /// One-line fix hint.
    public let fix: String

    public init(rule: RuleID, location: SourceLocation, message: String, found: String, allowed: String, fix: String) {
        self.rule = rule
        self.location = location
        self.message = message
        self.found = found
        self.allowed = allowed
        self.fix = fix
    }
}

/// A finding with the severity the config gives its rule.
public struct Violation: Sendable, Hashable, Comparable {
    public let finding: Finding
    public let severity: Severity

    public init(finding: Finding, severity: Severity) {
        self.finding = finding
        self.severity = severity
    }

    public var rule: RuleID { finding.rule }
    public var layer: Layer { finding.rule.layer }
    public var location: SourceLocation { finding.location }

    public static func < (lhs: Violation, rhs: Violation) -> Bool {
        (lhs.location, lhs.rule) < (rhs.location, rhs.rule)
    }
}
