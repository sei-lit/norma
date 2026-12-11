import NormaCore
import Foundation
import Testing

@Suite struct ConfigParserTests {
    func parse(_ json: String) throws(ConfigError) -> Config {
        try ConfigParser.parse(Data(json.utf8))
    }

    func error(_ json: String) -> ConfigError? {
        do {
            _ = try parse(json)
            return nil
        } catch {
            return error
        }
    }

    @Test func minimalConfigRunsUniversalRulesOnly() throws {
        let config = try parse(#"{ "version": 1 }"#)
        #expect(config.include == ["."])
        #expect(config.rules.minFontSize == Enabled(severity: .error, options: MinFontSizePolicy(points: 11)))
        #expect(config.rules.noHardcodedColor == nil)
        #expect(config.rules.spacingScale == nil)
        #expect(config.rules == Config.defaults.rules)
        #expect(config.fromFile && !Config.defaults.fromFile)
    }

    @Test func projectRulesTurnOnWithTheirTokens() throws {
        let config = try parse("""
            {
              "version": 1,
              "include": ["./App/", "Shared"],
              "exclude": ["App/Tests"],
              "tokenFiles": ["Shared/Design.swift"],
              "tokens": {
                "spacing": { "tokens": { "S.l": 16, "S.s": 4 }, "literals": "on-scale", "alwaysAllowed": [0, 1] },
                "color": { "tokenGroup": "Palette", "systemColors": ["white"], "assetColors": ["Brand"] }
              },
              "rules": { "spacing-scale": "warning", "min-font-size": "off" }
            }
            """)
        #expect(config.include == ["App", "Shared"])
        #expect(config.rules.spacingScale?.severity == .warning)
        #expect(config.rules.spacingScale?.options.tokens == [Token(name: "S.s", value: 4), Token(name: "S.l", value: 16)])
        #expect(config.rules.spacingScale?.options.alwaysAllowed == [0, 1])
        #expect(config.rules.noHardcodedColor?.severity == .error)
        #expect(config.rules.noHardcodedColor?.options.systemColors == .only([.white]))
        #expect(config.rules.noHardcodedColor?.options.assetColors == .only(["Brand"]))
        #expect(config.rules.minFontSize == nil)
        #expect(config.rules.radiusScale == nil)
    }

    @Test(arguments: [
        (#"{ "version": 1, "colour": {} }"#, "colour", "unknown key"),
        (#"{ "version": 2 }"#, "version", "must be 1"),
        (#"{ }"#, "version", "is required"),
        (#"{ "version": 1, "tokens": { "color": { "systemColors": ["systemred"] } } }"#, "tokens.color.systemColors[0]", "unknown name \"systemred\""),
        (#"{ "version": 1, "tokens": { "color": {} } }"#, "tokens.color.systemColors", "is required"),
        (#"{ "version": 1, "tokens": { "font": { "textStyles": ["bodyy"] } } }"#, "tokens.font.textStyles[0]", "unknown name \"bodyy\""),
        (#"{ "version": 1, "tokens": { "spacing": { "tokens": {}, "literals": "none" } } }"#, "tokens.spacing.tokens", "at least one token"),
        (#"{ "version": 1, "tokens": { "spacing": { "tokens": { "a": -1 }, "literals": "none" } } }"#, "tokens.spacing.tokens.a", "0 or more"),
        (#"{ "version": 1, "tokens": { "spacing": { "tokens": { "a": 1 }, "literals": "some" } } }"#, "tokens.spacing.literals", "on-scale"),
        (#"{ "version": 1, "tokens": { "spacing": { "tokens": { "a": "8" }, "literals": "none" } } }"#, "tokens.spacing.tokens.a", "found a string"),
        (#"{ "version": 1, "rules": { "spacing-scale": "error" } }"#, "rules.spacing-scale", "needs tokens.spacing"),
        (#"{ "version": 1, "rules": { "no-colors": "off" } }"#, "rules.no-colors", "unknown rule"),
        (#"{ "version": 1, "rules": { "min-font-size": "on" } }"#, "rules.min-font-size", "\"off\", \"warning\" or \"error\""),
        (#"{ "version": 1, "include": ["../other"] }"#, "include[0]", "inside the project"),
        (#"{ "version": 1, "include": ["/abs"] }"#, "include[0]", "inside the project"),
        (#"{ "version": 1, "include": [] }"#, "include", "at least one"),
        (#"{ "version": 1, "exclude": ["."] }"#, "exclude[0]", "whole project"),
        (#"{ "version": 1, "universal": { "minimumFontSize": 0 } }"#, "universal.minimumFontSize", "greater than 0"),
        (#"{ "version": true }"#, "version", "whole number"),
        (#"[1]"#, "(top level)", "an object"),
        (#"{ "version": 1, "#, "", "not valid JSON"),
    ])
    func rejectsInvalidConfig(json: String, path: String, message: String) {
        let found = error(json)
        #expect(found?.path == path)
        #expect(found?.message.contains(message) == true, "\(String(describing: found))")
    }

    @Test func offRulesNeedNoTokens() throws {
        let config = try parse(#"{ "version": 1, "rules": { "spacing-scale": "off" } }"#)
        #expect(config.rules.spacingScale == nil)
    }

    @Test func anyNamePolicy() throws {
        let config = try parse(#"{ "version": 1, "tokens": { "font": { "textStyles": "any" } } }"#)
        #expect(config.rules.noHardcodedFont?.options.textStyles == .any)
    }
}

@Suite struct ScalePolicyTests {
    let policy = ScalePolicy(
        tokens: [Token(name: "m", value: 8), Token(name: "s", value: 4), Token(name: "l", value: 16)],
        literals: .onScale, alwaysAllowed: [0]
    )!

    @Test func emptyScaleIsNotRepresentable() {
        #expect(ScalePolicy(tokens: [], literals: .none, alwaysAllowed: []) == nil)
    }

    @Test func allowsScaleValuesAndAlwaysAllowed() {
        #expect(policy.allows(literal: 8))
        #expect(policy.allows(literal: 0))
        #expect(!policy.allows(literal: 5))
    }

    @Test func suggestsExactOrNeighbours() {
        #expect(policy.suggestions(for: 8).map(\.name) == ["m"])
        #expect(policy.suggestions(for: 10).map(\.name) == ["m", "l"])
        #expect(policy.suggestions(for: 2).map(\.name) == ["s"])
        #expect(policy.suggestions(for: 99).map(\.name) == ["l"])
    }
}

@Suite struct ProjectPathTests {
    @Test func normalizes() {
        #expect(ProjectPath.normalize("./App//Views/") == "App/Views")
        #expect(ProjectPath.normalize(".") == ".")
        #expect(ProjectPath.normalize("a/../b") == nil)
        #expect(ProjectPath.normalize("/a") == nil)
    }

    @Test func containment() {
        #expect(ProjectPath.isWithin("App/A.swift", "App"))
        #expect(!ProjectPath.isWithin("AppTests/A.swift", "App"))
        #expect(ProjectPath.isWithin("App/A.swift", "."))
        #expect(ProjectPath.isWithin("App/A.swift", "App/A.swift"))
    }
}
