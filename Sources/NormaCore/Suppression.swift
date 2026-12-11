/// A comment in a source file, as the front end found it (including `//` or `/* */`).
public struct SourceComment: Sendable, Hashable {
    public let location: SourceLocation
    public let text: String

    public init(location: SourceLocation, text: String) {
        self.location = location
        self.text = text
    }
}

/// An inline suppression:
///
///     // norma-disable-next-line no-hardcoded-color -- brand red from the logo file
///     Text("x").foregroundStyle(Color(red: 0.9, green: 0.1, blue: 0.1))
///
///     .padding(3) // norma-disable-line spacing-scale -- optical alignment with the icon
///
/// Rule ids and a reason after ` -- ` are required. There is no way to switch off every rule
/// at once.
public struct Suppression: Sendable, Hashable {
    public let location: SourceLocation
    /// The line whose findings this suppresses.
    public let targetLine: Int
    public let rules: Set<RuleID>
    public let reason: String
}

/// Something wrong with how norma is used in a file (not a design violation), such as a
/// suppression without a reason.
public struct Problem: Sendable, Hashable, Comparable {
    public enum Kind: String, Sendable, Codable {
        case invalidSuppression = "invalid-suppression"
        case unusedSuppression = "unused-suppression"
        case parseError = "parse-error"
    }

    public let kind: Kind
    public let location: SourceLocation
    public let message: String

    public init(kind: Kind, location: SourceLocation, message: String) {
        self.kind = kind
        self.location = location
        self.message = message
    }

    /// Invalid suppressions fail the run. Unused suppressions warn. A file the parser cannot
    /// fully read also warns: it is still checked, but findings near the error may be missing.
    public var severity: Severity {
        switch kind {
        case .invalidSuppression: .error
        case .unusedSuppression, .parseError: .warning
        }
    }

    public static func < (lhs: Problem, rhs: Problem) -> Bool {
        (lhs.location, lhs.kind.rawValue) < (rhs.location, rhs.kind.rawValue)
    }
}

public enum SuppressionParser {
    static let nextLine = "norma-disable-next-line"
    static let sameLine = "norma-disable-line"
    static let prefix = "norma-"

    /// Reads the suppressions in a file's comments. Comments that start with `norma-` but
    /// are not valid suppressions become problems, so a mistyped one is not silently ignored.
    public static func parse(_ comments: [SourceComment]) -> (suppressions: [Suppression], problems: [Problem]) {
        var suppressions: [Suppression] = []
        var problems: [Problem] = []
        for comment in comments {
            let body = strip(comment.text)
            guard body.hasPrefix(prefix) else { continue }
            func invalid(_ message: String) {
                problems.append(Problem(kind: .invalidSuppression, location: comment.location, message: message))
            }
            let targetLine: Int
            let rest: Substring
            if body.hasPrefix(nextLine), body.dropFirst(nextLine.count).first?.isWhitespace ?? true {
                targetLine = comment.location.line + 1
                rest = body.dropFirst(nextLine.count)
            } else if body.hasPrefix(sameLine), body.dropFirst(sameLine.count).first?.isWhitespace ?? true {
                targetLine = comment.location.line
                rest = body.dropFirst(sameLine.count)
            } else {
                invalid("Unknown norma comment. Use \"\(nextLine) <rule> -- <reason>\" or \"\(sameLine) <rule> -- <reason>\".")
                continue
            }
            let parts = rest.split(separator: "--", maxSplits: 1, omittingEmptySubsequences: false)
            let ruleText = parts[0]
            let reason = parts.count > 1 ? parts[1].trimmed : ""
            let names = ruleText.split(whereSeparator: { $0 == "," || $0.isWhitespace })
            if names.isEmpty {
                invalid("Name the rule to suppress, e.g. \"\(nextLine) spacing-scale -- <reason>\".")
                continue
            }
            var rules = Set<RuleID>()
            var unknown: [Substring] = []
            for name in names {
                if let rule = RuleID(rawValue: String(name)) { rules.insert(rule) } else { unknown.append(name) }
            }
            if !unknown.isEmpty {
                invalid("Unknown rule \(unknown.map { "\"\($0)\"" }.joined(separator: ", ")).")
                continue
            }
            if reason.isEmpty {
                invalid("Add a reason after \" -- \", e.g. \"\(nextLine) \(names[0]) -- matches the system tab bar\".")
                continue
            }
            suppressions.append(Suppression(location: comment.location, targetLine: targetLine, rules: rules, reason: reason))
        }
        return (suppressions, problems)
    }

    private static func strip(_ text: String) -> String {
        var body = Substring(text)
        if body.hasPrefix("//") {
            body = body.drop(while: { $0 == "/" })
        } else if body.hasPrefix("/*") {
            body = body.dropFirst(2)
            if body.hasSuffix("*/") { body = body.dropLast(2) }
        }
        return body.trimmed
    }
}

private extension StringProtocol {
    var trimmed: String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
