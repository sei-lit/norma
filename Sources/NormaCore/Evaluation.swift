/// A violation that an inline suppression switched off, with the reason given.
public struct SuppressedViolation: Sendable, Hashable, Comparable {
    public let violation: Violation
    public let reason: String

    public static func < (lhs: SuppressedViolation, rhs: SuppressedViolation) -> Bool {
        lhs.violation < rhs.violation
    }
}

/// The outcome for one file.
public struct FileResult: Sendable, Equatable {
    public let violations: [Violation]
    public let suppressed: [SuppressedViolation]
    public let problems: [Problem]

    public init(violations: [Violation], suppressed: [SuppressedViolation], problems: [Problem]) {
        self.violations = violations
        self.suppressed = suppressed
        self.problems = problems
    }
}

public enum Evaluation {
    /// Gives each finding its severity from `rules`, drops findings of rules that are off, and
    /// applies the file's inline suppressions.
    public static func evaluate(findings: [Finding], comments: [SourceComment], rules: Rules) -> FileResult {
        let (suppressions, parseProblems) = SuppressionParser.parse(comments)
        var used = Set<Suppression>()
        var violations: [Violation] = []
        var suppressed: [SuppressedViolation] = []

        for finding in findings {
            guard let severity = rules.severity(of: finding.rule) else { continue }
            let violation = Violation(finding: finding, severity: severity)
            if let suppression = suppressions.first(where: {
                $0.targetLine == finding.location.line && $0.rules.contains(finding.rule)
            }) {
                used.insert(suppression)
                suppressed.append(SuppressedViolation(violation: violation, reason: suppression.reason))
            } else {
                violations.append(violation)
            }
        }

        var problems = parseProblems
        for suppression in suppressions where !used.contains(suppression) {
            // A suppression for a rule that is off here (a token file, or the rule set to "off")
            // has nothing to match; it is not reported as unused.
            guard suppression.rules.contains(where: { rules.severity(of: $0) != nil }) else { continue }
            let names = suppression.rules.sorted().map(\.rawValue).joined(separator: ", ")
            problems.append(Problem(
                kind: .unusedSuppression,
                location: suppression.location,
                message: "This suppression of \(names) matches nothing on line \(suppression.targetLine). Remove it."
            ))
        }
        return FileResult(violations: violations.sorted(), suppressed: suppressed.sorted(), problems: problems.sorted())
    }
}
