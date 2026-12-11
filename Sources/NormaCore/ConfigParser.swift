import Foundation

/// A problem in the config file, with the JSON path where it was found.
public struct ConfigError: Error, Sendable, Equatable, CustomStringConvertible {
    public let path: String
    public let message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }

    public var description: String { path.isEmpty ? message : "\(path): \(message)" }
}

/// Turns the text of `norma.json` into a `Config`. Unknown keys, wrong types and unknown
/// names are errors.
public enum ConfigParser {
    public static let fileName = "norma.json"
    public static let supportedVersion = 1

    public static func parse(_ data: Data) throws(ConfigError) -> Config {
        do {
            return try parseChecked(data)
        } catch let error as ConfigError {
            throw error
        } catch {
            throw ConfigError(path: "", message: "\(error)")
        }
    }

    /// Every error thrown here is a `ConfigError`.
    private static func parseChecked(_ data: Data) throws -> Config {
        let root: JSONValue
        do {
            root = try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            throw ConfigError(path: "", message: "not valid JSON (\(describe(error)))")
        }
        let top = try Object(root, path: "")
        try top.allowOnly(["version", "include", "exclude", "tokenFiles", "tokens", "universal", "rules"])

        let version = try top.required("version") { try integer($0, $1) }
        guard version == supportedVersion else {
            throw ConfigError(path: "version", message: "must be \(supportedVersion)")
        }
        let include = try top.optional("include") { try paths($0, $1, allowRoot: true) } ?? ["."]
        if include.isEmpty { throw ConfigError(path: "include", message: "must list at least one path") }
        let exclude = try top.optional("exclude") { try paths($0, $1, allowRoot: false) } ?? []
        let tokenFiles = try top.optional("tokenFiles") { try paths($0, $1, allowRoot: false) } ?? []

        let tokens = try top.optional("tokens") { try Object($0, path: $1) }
        try tokens?.allowOnly(["color", "spacing", "radius", "font"])
        let color = try tokens?.optional("color") { try colorPolicy($0, $1) }
        let spacing = try tokens?.optional("spacing") { try scalePolicy($0, $1) }
        let radius = try tokens?.optional("radius") { try scalePolicy($0, $1) }
        let font = try tokens?.optional("font") { try fontPolicy($0, $1) }

        let universal = try top.optional("universal") { try Object($0, path: $1) }
        try universal?.allowOnly(["minimumFontSize"])
        let minimumFontSize = try universal?.optional("minimumFontSize") { try positiveNumber($0, $1) }
            ?? MinFontSizePolicy.defaultPoints

        let settings = try top.optional("rules") { try ruleSettings($0, $1) } ?? [:]

        func project<Options>(_ rule: RuleID, _ options: Options?, section: String) throws -> Enabled<Options>? {
            let setting = settings[rule]
            guard let options else {
                if case .on = setting {
                    throw ConfigError(
                        path: "rules.\(rule.rawValue)",
                        message: "this rule needs tokens.\(section); add that section or set the rule to \"off\""
                    )
                }
                return nil
            }
            switch setting ?? RuleSetting.on(.error) {
            case .off: return nil
            case .on(let severity): return Enabled(severity: severity, options: options)
            }
        }
        func universalRule<Options>(_ rule: RuleID, _ options: Options) -> Enabled<Options>? {
            switch settings[rule] ?? RuleSetting.on(.error) {
            case .off: nil
            case .on(let severity): Enabled(severity: severity, options: options)
            }
        }

        let rules = Rules(
            noHardcodedColor: try project(.noHardcodedColor, color, section: "color"),
            spacingScale: try project(.spacingScale, spacing, section: "spacing"),
            radiusScale: try project(.radiusScale, radius, section: "radius"),
            noHardcodedFont: try project(.noHardcodedFont, font, section: "font"),
            minFontSize: universalRule(.minFontSize, MinFontSizePolicy(points: minimumFontSize))
        )
        let turnedOff = Set(settings.compactMap { rule, setting in
            if case .off = setting { rule } else { nil }
        })
        return Config(include: include, exclude: exclude, tokenFiles: tokenFiles, rules: rules, turnedOff: turnedOff)
    }

    // MARK: - Sections

    private enum RuleSetting {
        case off
        case on(Severity)
    }

    private static func ruleSettings(_ value: JSONValue, _ path: String) throws -> [RuleID: RuleSetting] {
        let object = try Object(value, path: path)
        var result: [RuleID: RuleSetting] = [:]
        for (key, value) in object.fields {
            let keyPath = "\(path).\(key)"
            guard let rule = RuleID(rawValue: key) else {
                throw ConfigError(path: keyPath, message: "unknown rule; known rules: \(RuleID.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            let text = try string(value, keyPath)
            if text == "off" {
                result[rule] = .off
            } else if let severity = Severity(rawValue: text) {
                result[rule] = .on(severity)
            } else {
                throw ConfigError(path: keyPath, message: "must be \"off\", \"warning\" or \"error\"")
            }
        }
        return result
    }

    private static func colorPolicy(_ value: JSONValue, _ path: String) throws -> ColorPolicy {
        let object = try Object(value, path: path)
        try object.allowOnly(["tokenGroup", "systemColors", "assetColors"])
        return ColorPolicy(
            tokenGroup: try object.optional("tokenGroup") { try nonEmptyString($0, $1) },
            systemColors: try object.required("systemColors") { try namePolicy($0, $1, SystemColorName.init(rawValue:)) },
            assetColors: try object.optional("assetColors") { try namePolicy($0, $1) { Optional($0) } } ?? .any
        )
    }

    private static func fontPolicy(_ value: JSONValue, _ path: String) throws -> FontPolicy {
        let object = try Object(value, path: path)
        try object.allowOnly(["tokenGroup", "textStyles"])
        return FontPolicy(
            tokenGroup: try object.optional("tokenGroup") { try nonEmptyString($0, $1) },
            textStyles: try object.required("textStyles") { try namePolicy($0, $1, TextStyleName.init(rawValue:)) }
        )
    }

    private static func scalePolicy(_ value: JSONValue, _ path: String) throws -> ScalePolicy {
        let object = try Object(value, path: path)
        try object.allowOnly(["tokens", "literals", "alwaysAllowed"])
        let tokens = try object.required("tokens") { (value, path) throws -> [Token] in
            let map = try Object(value, path: path)
            var tokens: [Token] = []
            for (name, value) in map.fields {
                if name.isEmpty { throw ConfigError(path: path, message: "token names must not be empty") }
                tokens.append(Token(name: name, value: try nonNegativeNumber(value, "\(path).\(name)")))
            }
            return tokens
        }
        let literals = try object.required("literals") { (value, path) throws -> LiteralPolicy in
            let text = try string(value, path)
            guard let policy = LiteralPolicy(rawValue: text) else {
                throw ConfigError(path: path, message: "must be \"on-scale\" or \"none\"")
            }
            return policy
        }
        let alwaysAllowed = try object.optional("alwaysAllowed") { (value, path) throws -> Set<Double> in
            guard case .array(let items) = value else { throw typeError(path, "an array of numbers", value) }
            var numbers = Set<Double>()
            for (index, item) in items.enumerated() {
                numbers.insert(try nonNegativeNumber(item, "\(path)[\(index)]"))
            }
            return numbers
        } ?? [0]
        guard let policy = ScalePolicy(tokens: tokens, literals: literals, alwaysAllowed: alwaysAllowed) else {
            throw ConfigError(path: "\(path).tokens", message: "must declare at least one token")
        }
        return policy
    }

    /// `"any"`, or an array of names.
    private static func namePolicy<Name>(
        _ value: JSONValue, _ path: String, _ make: (String) -> Name?
    ) throws -> NamePolicy<Name> {
        switch value {
        case .string("any"):
            return .any
        case .array(let items):
            var names = Set<Name>()
            for (index, item) in items.enumerated() {
                let text = try string(item, "\(path)[\(index)]")
                guard let name = make(text) else {
                    throw ConfigError(path: "\(path)[\(index)]", message: "unknown name \"\(text)\"")
                }
                names.insert(name)
            }
            return .only(names)
        default:
            throw typeError(path, "\"any\" or an array of names", value)
        }
    }

    // MARK: - Values

    private static func paths(_ value: JSONValue, _ path: String, allowRoot: Bool) throws -> [String] {
        guard case .array(let items) = value else { throw typeError(path, "an array of paths", value) }
        var result: [String] = []
        for (index, item) in items.enumerated() {
            let itemPath = "\(path)[\(index)]"
            let raw = try string(item, itemPath)
            guard let normalized = ProjectPath.normalize(raw) else {
                throw ConfigError(path: itemPath, message: "must be a path inside the project, relative to it (no leading /, no ..)")
            }
            if normalized == "." && !allowRoot {
                throw ConfigError(path: itemPath, message: "must not be the whole project")
            }
            result.append(normalized)
        }
        return result
    }

    private static func string(_ value: JSONValue, _ path: String) throws -> String {
        guard case .string(let text) = value else { throw typeError(path, "a string", value) }
        return text
    }

    private static func nonEmptyString(_ value: JSONValue, _ path: String) throws -> String {
        let text = try string(value, path)
        if text.isEmpty { throw ConfigError(path: path, message: "must not be empty") }
        return text
    }

    private static func integer(_ value: JSONValue, _ path: String) throws -> Int {
        guard case .number(let number) = value, number.rounded() == number, abs(number) < 1e9 else {
            throw typeError(path, "a whole number", value)
        }
        return Int(number)
    }

    private static func nonNegativeNumber(_ value: JSONValue, _ path: String) throws -> Double {
        guard case .number(let number) = value, number.isFinite, number >= 0 else {
            throw typeError(path, "a number of 0 or more", value)
        }
        return number
    }

    private static func positiveNumber(_ value: JSONValue, _ path: String) throws -> Double {
        guard case .number(let number) = value, number.isFinite, number > 0 else {
            throw typeError(path, "a number greater than 0", value)
        }
        return number
    }

    private static func typeError(_ path: String, _ expected: String, _ value: JSONValue) -> ConfigError {
        ConfigError(path: path, message: "expected \(expected), found \(value.typeName)")
    }

    private static func describe(_ error: any Error) -> String {
        if case DecodingError.dataCorrupted(let context) = error {
            return (context.underlyingError as NSError?)?.localizedDescription ?? context.debugDescription
        }
        return "\(error)"
    }

    /// A JSON object with its path, for key checks.
    private struct Object {
        let fields: [String: JSONValue]
        let path: String

        init(_ value: JSONValue, path: String) throws {
            guard case .object(let fields) = value else {
                throw ConfigParser.typeError(path.isEmpty ? "(top level)" : path, "an object", value)
            }
            self.fields = fields
            self.path = path
        }

        func allowOnly(_ keys: Set<String>) throws {
            for key in fields.keys.sorted() where !keys.contains(key) {
                throw ConfigError(
                    path: child(key),
                    message: "unknown key; allowed keys here: \(keys.sorted().joined(separator: ", "))"
                )
            }
        }

        func required<T>(_ key: String, _ parse: (JSONValue, String) throws -> T) throws -> T {
            guard let value = fields[key] else { throw ConfigError(path: child(key), message: "is required") }
            return try parse(value, child(key))
        }

        func optional<T>(_ key: String, _ parse: (JSONValue, String) throws -> T) throws -> T? {
            guard let value = fields[key] else { return nil }
            return try parse(value, child(key))
        }

        private func child(_ key: String) -> String { path.isEmpty ? key : "\(path).\(key)" }
    }
}
