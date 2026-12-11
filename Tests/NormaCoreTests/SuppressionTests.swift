import NormaCore
import Testing

@Suite struct SuppressionTests {
    func comment(_ line: Int, _ text: String) -> SourceComment {
        SourceComment(location: SourceLocation(file: "F.swift", line: line, column: 1), text: text)
    }

    func finding(_ rule: RuleID, line: Int) -> Finding {
        Finding(rule: rule, location: SourceLocation(file: "F.swift", line: line, column: 5),
                message: "m", found: "f", allowed: "a", fix: "x")
    }

    let rules = Rules(
        noHardcodedColor: Enabled(severity: .error, options: ColorPolicy(tokenGroup: nil, systemColors: .only([]), assetColors: .any)),
        spacingScale: Enabled(severity: .warning, options: ScalePolicy(tokens: [Token(name: "s", value: 4)], literals: .none, alwaysAllowed: [0])!),
        radiusScale: nil,
        noHardcodedFont: nil,
        minFontSize: Enabled(severity: .error, options: MinFontSizePolicy(points: 11))
    )

    @Test func parsesBothForms() {
        let (suppressions, problems) = SuppressionParser.parse([
            comment(3, "// norma-disable-next-line no-hardcoded-color -- brand red"),
            comment(7, "// norma-disable-line spacing-scale, min-font-size -- optical alignment"),
            comment(9, "/* norma-disable-line radius-scale -- matches system sheet */"),
            comment(10, "// an ordinary comment"),
        ])
        #expect(problems.isEmpty)
        #expect(suppressions.map(\.targetLine) == [4, 7, 9])
        #expect(suppressions[1].rules == [.spacingScale, .minFontSize])
        #expect(suppressions[0].reason == "brand red")
        #expect(suppressions[2].reason == "matches system sheet")
    }

    @Test(arguments: [
        ("// norma-disable-next-line no-hardcoded-color", "Add a reason"),
        ("// norma-disable-next-line no-hardcoded-color --   ", "Add a reason"),
        ("// norma-disable-next-line -- because", "Name the rule"),
        ("// norma-disable-next-line colour -- because", "Unknown rule \"colour\""),
        ("// norma-disable no-hardcoded-color -- because", "Unknown norma comment"),
        ("// norma-disable-next-lines spacing-scale -- because", "Unknown norma comment"),
    ])
    func rejectsInvalidSuppressions(text: String, message: String) {
        let (suppressions, problems) = SuppressionParser.parse([comment(1, text)])
        #expect(suppressions.isEmpty)
        #expect(problems.count == 1)
        #expect(problems.first?.kind == .invalidSuppression)
        #expect(problems.first?.severity == .error)
        #expect(problems.first?.message.contains(message) == true, "\(problems)")
    }

    @Test func appliesSuppressionsAndSeverities() {
        let result = Evaluation.evaluate(
            findings: [
                finding(.noHardcodedColor, line: 4),
                finding(.spacingScale, line: 4),
                finding(.spacingScale, line: 8),
                finding(.radiusScale, line: 9),
            ],
            comments: [comment(3, "// norma-disable-next-line no-hardcoded-color -- brand red")],
            rules: rules
        )
        #expect(result.suppressed.map(\.violation.rule) == [.noHardcodedColor])
        #expect(result.suppressed.first?.reason == "brand red")
        #expect(result.violations.map(\.rule) == [.spacingScale, .spacingScale], "radius-scale is off, so dropped")
        #expect(result.violations.allSatisfy { $0.severity == .warning })
        #expect(result.problems.isEmpty)
    }

    @Test func reportsUnusedSuppressionsOnlyForRulesThatAreOn() {
        let result = Evaluation.evaluate(
            findings: [],
            comments: [
                comment(1, "// norma-disable-next-line spacing-scale -- left over"),
                comment(5, "// norma-disable-next-line radius-scale -- rule is off here"),
            ],
            rules: rules
        )
        #expect(result.problems.map(\.kind) == [.unusedSuppression])
        #expect(result.problems.first?.location.line == 1)
        #expect(result.problems.first?.severity == .warning)
    }
}
