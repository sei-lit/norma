/// Which kind of rule this is.
///
/// - `universal`: breaks a design in any project (too-small text, low contrast). On by default.
/// - `project`: enforces one project's design system (tokens, scales). Runs only when the
///   project's config declares the tokens the rule checks against.
public enum Layer: String, Sendable, Codable, CaseIterable {
    case universal
    case project
}

/// How strongly a rule binds. `error` is a rule that must be followed (必ず守る): it fails the
/// run. `warning` is a rule that should be followed (原則守る): an exception is fine when there
/// is a reason, written as a suppression comment. A choice that is free (選んでよい) is not a
/// rule, so it has no severity here; set a rule to `"off"` in the config to make it free.
public enum Severity: String, Sendable, Codable, CaseIterable, Comparable {
    case warning
    case error

    /// The must / should word, for `--list-rules` and people reading the output.
    public var strength: String {
        switch self {
        case .error: "must"
        case .warning: "should"
        }
    }

    public static func < (lhs: Severity, rhs: Severity) -> Bool {
        lhs == .warning && rhs == .error
    }
}

/// Every rule the tool knows. Rule ids describe the design fact, not the language, so a later
/// web front end reports the same ids for the same problems.
public enum RuleID: String, Sendable, Codable, CaseIterable, Comparable {
    case noHardcodedColor = "no-hardcoded-color"
    case spacingScale = "spacing-scale"
    case radiusScale = "radius-scale"
    case noHardcodedFont = "no-hardcoded-font"
    case minFontSize = "min-font-size"

    public var layer: Layer {
        switch self {
        case .noHardcodedColor, .spacingScale, .radiusScale, .noHardcodedFont: .project
        case .minFontSize: .universal
        }
    }

    /// The severity a rule has when the config does not set one.
    public var defaultSeverity: Severity { .error }

    /// One line for `--list-rules` and the README.
    public var summary: String {
        switch self {
        case .noHardcodedColor:
            "Colors come from the project's color tokens, not from RGB/hex values or unlisted system colors."
        case .spacingScale:
            "Padding and stack spacing use the project's spacing scale."
        case .radiusScale:
            "Corner radii use the project's radius scale."
        case .noHardcodedFont:
            "Fonts come from the project's type styles, not from fixed sizes or font names."
        case .minFontSize:
            "Fixed font sizes are at least the minimum size (11 pt by default)."
        }
    }

    public static func < (lhs: RuleID, rhs: RuleID) -> Bool { lhs.rawValue < rhs.rawValue }
}
