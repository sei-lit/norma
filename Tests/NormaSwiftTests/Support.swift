import NormaCore
import NormaSwift
import Foundation

/// A config with every rule on, small scales and nothing extra allowed.
let strictConfig = """
{
  "version": 1,
  "tokens": {
    "color": { "tokenGroup": "Theme.Colors", "systemColors": [] },
    "spacing": {
      "tokens": { "Theme.Space.s": 4, "Theme.Space.m": 8, "Theme.Space.l": 16 },
      "literals": "on-scale"
    },
    "radius": {
      "tokens": { "Theme.Radius.small": 8, "Theme.Radius.large": 16 },
      "literals": "none"
    },
    "font": { "tokenGroup": "Theme.Fonts", "textStyles": [] }
  }
}
"""

func config(_ json: String) -> Config {
    try! ConfigParser.parse(Data(json.utf8))
}

struct Hit: Equatable, CustomStringConvertible {
    let rule: RuleID
    let line: Int
    let found: String

    init(_ rule: RuleID, _ line: Int, _ found: String) {
        self.rule = rule
        self.line = line
        self.found = found
    }

    var description: String { "\(rule.rawValue)@\(line): \(found)" }
}

/// Findings for `source`, as (rule, line, found text).
func hits(_ source: String, config json: String = strictConfig, only rule: RuleID? = nil) -> [Hit] {
    SwiftFrontEnd.analyze(source: source, file: "Fixture.swift", rules: config(json).rules)
        .findings
        .filter { rule == nil || $0.rule == rule }
        .map { Hit($0.rule, $0.location.line, $0.found) }
}
