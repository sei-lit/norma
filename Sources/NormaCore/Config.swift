/// A project's norma settings, parsed and checked. Built only by `ConfigParser`
/// (from `norma.json`) or `Config.defaults` (no config file).
public struct Config: Sendable, Equatable {
    /// Paths (relative to the project root) to lint. `["."]` means the whole project.
    public let include: [String]
    /// Paths (relative to the project root) to skip.
    public let exclude: [String]
    /// Files that define the tokens. Project rules skip them, because literals are expected
    /// there. Universal rules still check them.
    public let tokenFiles: [String]
    public let rules: Rules
    /// Rules the config sets to `"off"`. Kept apart from rules that are off because their
    /// `tokens` section is missing, so the report can say why each rule did not run.
    public let turnedOff: Set<RuleID>
    /// Whether this came from a config file (`false` for `Config.defaults`).
    public let fromFile: Bool

    public init(include: [String], exclude: [String], tokenFiles: [String], rules: Rules, turnedOff: Set<RuleID> = [], fromFile: Bool = true) {
        self.include = include
        self.exclude = exclude
        self.tokenFiles = tokenFiles
        self.rules = rules
        self.turnedOff = turnedOff
        self.fromFile = fromFile
    }

    /// Why a rule is not evaluated under this config, or `nil` when it runs.
    public func notRunReason(_ rule: RuleID) -> NotEvaluated.Reason? {
        if rules.severity(of: rule) != nil { return nil }
        if turnedOff.contains(rule) { return .turnedOff }
        return fromFile ? .noTokens : .noConfig
    }

    /// Used when the project has no config file: universal rules only.
    public static let defaults = Config(
        include: ["."],
        exclude: [],
        tokenFiles: [],
        rules: Rules(
            noHardcodedColor: nil,
            spacingScale: nil,
            radiusScale: nil,
            noHardcodedFont: nil,
            minFontSize: Enabled(severity: .error, options: MinFontSizePolicy(points: MinFontSizePolicy.defaultPoints))
        ),
        fromFile: false
    )
}

/// A rule that is on, with its severity and the options it checks against.
/// A rule that is off is `nil`, so an enabled rule always has its options.
public struct Enabled<Options: Sendable & Equatable>: Sendable, Equatable {
    public let severity: Severity
    public let options: Options

    public init(severity: Severity, options: Options) {
        self.severity = severity
        self.options = options
    }
}

public struct Rules: Sendable, Equatable {
    public let noHardcodedColor: Enabled<ColorPolicy>?
    public let spacingScale: Enabled<ScalePolicy>?
    public let radiusScale: Enabled<ScalePolicy>?
    public let noHardcodedFont: Enabled<FontPolicy>?
    public let minFontSize: Enabled<MinFontSizePolicy>?

    public init(
        noHardcodedColor: Enabled<ColorPolicy>?,
        spacingScale: Enabled<ScalePolicy>?,
        radiusScale: Enabled<ScalePolicy>?,
        noHardcodedFont: Enabled<FontPolicy>?,
        minFontSize: Enabled<MinFontSizePolicy>?
    ) {
        self.noHardcodedColor = noHardcodedColor
        self.spacingScale = spacingScale
        self.radiusScale = radiusScale
        self.noHardcodedFont = noHardcodedFont
        self.minFontSize = minFontSize
    }

    /// The severity of a rule, or `nil` when it is off.
    public func severity(of rule: RuleID) -> Severity? {
        switch rule {
        case .noHardcodedColor: noHardcodedColor?.severity
        case .spacingScale: spacingScale?.severity
        case .radiusScale: radiusScale?.severity
        case .noHardcodedFont: noHardcodedFont?.severity
        case .minFontSize: minFontSize?.severity
        }
    }

    /// Only universal rules, with their settings unchanged. Used for token files.
    public var universalOnly: Rules {
        Rules(noHardcodedColor: nil, spacingScale: nil, radiusScale: nil, noHardcodedFont: nil, minFontSize: minFontSize)
    }
}

/// Either every name is allowed, or only the listed ones (an empty list allows none).
public enum NamePolicy<Name: Hashable & Sendable>: Sendable, Equatable {
    case any
    case only(Set<Name>)

    public func allows(_ name: Name) -> Bool {
        switch self {
        case .any: true
        case .only(let names): names.contains(name)
        }
    }
}

public struct ColorPolicy: Sendable, Equatable {
    /// Where the color tokens live, e.g. `Design.Palette`. Used only in messages.
    public let tokenGroup: String?
    /// Which named system colors (`.red`, `Color(.systemBackground)`) the project allows.
    public let systemColors: NamePolicy<SystemColorName>
    /// Which asset catalog colors (`Color("Brand")`) the project allows.
    public let assetColors: NamePolicy<String>

    public init(tokenGroup: String?, systemColors: NamePolicy<SystemColorName>, assetColors: NamePolicy<String>) {
        self.tokenGroup = tokenGroup
        self.systemColors = systemColors
        self.assetColors = assetColors
    }
}

/// A named value on a scale, e.g. `Design.Space.item` = 8.
public struct Token: Sendable, Equatable {
    public let name: String
    public let value: Double

    public init(name: String, value: Double) {
        self.name = name
        self.value = value
    }
}

/// Whether a bare number in the source is accepted when it equals a token's value.
public enum LiteralPolicy: String, Sendable, Equatable, CaseIterable {
    /// `12` is fine if some token is 12.
    case onScale = "on-scale"
    /// Write the token, not the number (except `alwaysAllowed`).
    case none
}

public struct ScalePolicy: Sendable, Equatable {
    /// Sorted by value, then name. Never empty.
    public let tokens: [Token]
    public let literals: LiteralPolicy
    /// Numbers that are always fine as literals, such as 0.
    public let alwaysAllowed: Set<Double>

    /// Fails when `tokens` is empty.
    public init?(tokens: [Token], literals: LiteralPolicy, alwaysAllowed: Set<Double>) {
        guard !tokens.isEmpty else { return nil }
        self.tokens = tokens.sorted { ($0.value, $0.name) < ($1.value, $1.name) }
        self.literals = literals
        self.alwaysAllowed = alwaysAllowed
    }

    public func allows(literal value: Double) -> Bool {
        if alwaysAllowed.contains(value) { return true }
        switch literals {
        case .onScale: return tokens.contains { $0.value == value }
        case .none: return false
        }
    }

    /// Tokens whose value equals `value`, or else the closest token below and above it.
    public func suggestions(for value: Double) -> [Token] {
        let exact = tokens.filter { $0.value == value }
        if !exact.isEmpty { return exact }
        let below = tokens.last { $0.value < value }
        let above = tokens.first { $0.value > value }
        return [below, above].compactMap { $0 }
    }
}

public struct FontPolicy: Sendable, Equatable {
    /// Where the type styles live, e.g. `Design.Typeface`. Used only in messages.
    public let tokenGroup: String?
    /// Which Dynamic Type text styles (`.font(.body)`) may be used directly.
    public let textStyles: NamePolicy<TextStyleName>

    public init(tokenGroup: String?, textStyles: NamePolicy<TextStyleName>) {
        self.tokenGroup = tokenGroup
        self.textStyles = textStyles
    }
}

public struct MinFontSizePolicy: Sendable, Equatable {
    /// Apple's Human Interface Guidelines give 11 pt as the smallest legible size on iOS.
    public static let defaultPoints: Double = 11
    public let points: Double

    public init(points: Double) {
        self.points = points
    }
}
