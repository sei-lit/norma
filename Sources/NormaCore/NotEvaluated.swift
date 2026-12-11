/// A rule that did not run, and why. norma does not guess: a rule that could not be
/// checked is listed here instead of counting as passed.
public struct NotEvaluated: Sendable, Hashable, Comparable {
    public enum Reason: String, Sendable, Codable, CaseIterable {
        /// No source file was found under `include`, so nothing was checked.
        case noSourceFiles = "no-source-files"
        /// A project rule, and there is no config file to give it tokens.
        case noConfig = "no-config"
        /// A project rule whose `tokens` section is missing from the config.
        case noTokens = "no-tokens"
        /// The config sets the rule to `"off"`.
        case turnedOff = "turned-off"
    }

    public let rule: RuleID
    public let reason: Reason

    public init(rule: RuleID, reason: Reason) {
        self.rule = rule
        self.reason = reason
    }

    /// One line for people. Not for parsing; use `reason`.
    public var message: String {
        switch reason {
        case .noSourceFiles: "No source files were found under the include paths, so this rule checked nothing."
        case .noConfig: "No \(ConfigParser.fileName) found; this project rule needs the project's tokens."
        case .noTokens: "\(ConfigParser.fileName) has no tokens.\(rule.tokensSection ?? "") section, which this rule checks against."
        case .turnedOff: "\(ConfigParser.fileName) sets this rule to \"off\"."
        }
    }

    public static func < (lhs: NotEvaluated, rhs: NotEvaluated) -> Bool { lhs.rule < rhs.rule }

    /// The rules that did not run for this config and number of files checked.
    public static func list(config: Config, filesChecked: Int) -> [NotEvaluated] {
        RuleID.allCases.compactMap { rule in
            if let reason = config.notRunReason(rule) { return NotEvaluated(rule: rule, reason: reason) }
            if filesChecked == 0 { return NotEvaluated(rule: rule, reason: .noSourceFiles) }
            return nil
        }
    }
}

extension RuleID {
    /// The `tokens` section a project rule reads, or `nil` for a universal rule.
    public var tokensSection: String? {
        switch self {
        case .noHardcodedColor: "color"
        case .spacingScale: "spacing"
        case .radiusScale: "radius"
        case .noHardcodedFont: "font"
        case .minFontSize: nil
        }
    }
}
