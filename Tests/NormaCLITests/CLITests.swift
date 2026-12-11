@testable import NormaCLI
import NormaCore
import Foundation
import Testing

private let fixtures = Bundle.module.resourceURL!.appendingPathComponent("Fixtures")
private let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func json(_ text: String) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

@Suite struct CLITests {
    @Test func sampleProjectMatchesTheExpectedReport() throws {
        let outcome = NormaCommand.run(arguments: [fixtures.appendingPathComponent("sample").path, "--format", "json"])
        #expect(outcome.exitCode == .failed)
        #expect(outcome.standardError.isEmpty)
        let expected = try String(contentsOf: fixtures.appendingPathComponent("sample.expected.json"), encoding: .utf8)
        let actual = try json(outcome.standardOutput) as NSDictionary
        #expect(actual == (try json(expected)) as NSDictionary, "regenerate sample.expected.json only for an intended change")
    }

    @Test func textOutputUsesCompilerStyleLines() {
        let outcome = NormaCommand.run(arguments: [fixtures.appendingPathComponent("sample").path])
        let lines = outcome.standardOutput.split(separator: "\n")
        #expect(lines.contains("App/Views/CardView.swift:13:18: error: Spacing not on the scale: 12 [spacing-scale]"))
        #expect(lines.last == "5 errors, 2 warnings, 2 problems in 3 files (2 suppressed).")
    }

    @Test func excludedHiddenAndGeneratedFilesAreSkipped() throws {
        let outcome = NormaCommand.run(arguments: [fixtures.appendingPathComponent("sample").path, "--format", "json"])
        #expect(!outcome.standardOutput.contains("Ignored.swift"))
        #expect(!outcome.standardOutput.contains("Hidden.swift"))
    }

    @Test func withoutConfigOnlyUniversalRulesRun() throws {
        let outcome = NormaCommand.run(arguments: [fixtures.appendingPathComponent("clean").path, "--format", "json"])
        let report = try json(outcome.standardOutput)
        #expect(report["configFile"] is NSNull)
        let violations = try #require(report["violations"] as? [[String: Any]])
        #expect(violations.map { $0["rule"] as? String } == ["min-font-size"])
        #expect(violations.first?["layer"] as? String == "universal")
        #expect(outcome.exitCode == .failed)
    }

    @Test func passingRunExitsZero() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("norma-pass-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try "Text(\"ok\").font(.body)\n".write(to: dir.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)
        let outcome = NormaCommand.run(arguments: [dir.path, "--format", "json"])
        #expect(outcome.exitCode == .passed)
        #expect(try json(outcome.standardOutput)["passed"] as? Bool == true)
    }

    @Test func badConfigCannotRun() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("norma-bad-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try #"{ "version": 1, "colour": {} }"#.write(to: dir.appendingPathComponent("norma.json"), atomically: true, encoding: .utf8)
        let outcome = NormaCommand.run(arguments: [dir.path])
        #expect(outcome.exitCode == .unusable)
        #expect(outcome.standardError.contains("colour: unknown key"))
        #expect(outcome.standardOutput.isEmpty)
    }

    @Test func missingTokenFileCannotRun() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("norma-token-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try #"{ "version": 1, "tokenFiles": ["Design.swift"] }"#.write(to: dir.appendingPathComponent("norma.json"), atomically: true, encoding: .utf8)
        let outcome = NormaCommand.run(arguments: [dir.path])
        #expect(outcome.exitCode == .unusable)
        #expect(outcome.standardError.contains("tokenFiles: Design.swift does not exist"))
    }

    @Test(arguments: [
        (["--format", "xml"], "--format must be text or json"),
        (["--bogus"], "unknown option --bogus"),
        (["a", "b"], "give only one project path"),
        (["--config"], "--config needs a file path"),
        (["/no/such/dir"], "/no/such/dir is not a directory"),
    ])
    func usageErrors(arguments: [String], message: String) {
        let outcome = NormaCommand.run(arguments: arguments)
        #expect(outcome.exitCode == .unusable)
        #expect(outcome.standardError.contains(message))
    }

    @Test func listsEveryRule() {
        let outcome = NormaCommand.run(arguments: ["--list-rules"])
        for rule in RuleID.allCases {
            #expect(outcome.standardOutput.contains(rule.rawValue))
        }
        #expect(outcome.standardOutput.contains("error (must)"))
        #expect(outcome.exitCode == .passed)
    }

    private func notEvaluated(_ report: [String: Any]) throws -> [String: String] {
        let items = try #require(report["notEvaluated"] as? [[String: Any]])
        return Dictionary(uniqueKeysWithValues: items.map { ($0["rule"] as! String, $0["reason"] as! String) })
    }

    private func project(_ files: [String: String]) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("norma-ne-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (name, text) in files {
            try text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        return dir
    }

    @Test func withoutConfigProjectRulesAreNotEvaluated() throws {
        let outcome = NormaCommand.run(arguments: [fixtures.appendingPathComponent("clean").path, "--format", "json"])
        #expect(try notEvaluated(json(outcome.standardOutput)) == [
            "no-hardcoded-color": "no-config", "spacing-scale": "no-config",
            "radius-scale": "no-config", "no-hardcoded-font": "no-config",
        ])
    }

    @Test func withNoSourceFilesEveryRuleIsNotEvaluated() throws {
        let dir = try project(["README.md": "no swift here\n"])
        defer { try? FileManager.default.removeItem(at: dir) }
        let outcome = NormaCommand.run(arguments: [dir.path, "--format", "json"])
        let report = try json(outcome.standardOutput)
        #expect(try notEvaluated(report)["min-font-size"] == "no-source-files")
        #expect(try notEvaluated(report).count == RuleID.allCases.count)
        // The exit status and passed stay as they were; callers read notEvaluated.
        #expect(outcome.exitCode == .passed)
        let text = NormaCommand.run(arguments: [dir.path]).standardOutput
        #expect(text.contains("Not evaluated: min-font-size (no-source-files)."))
    }

    @Test func missingSectionAndOffAreToldApart() throws {
        let config = #"""
            { "version": 1,
              "tokens": { "spacing": { "tokens": { "S.m": 8 }, "literals": "on-scale" },
                          "radius": { "tokens": { "R.m": 8 }, "literals": "on-scale" } },
              "rules": { "radius-scale": "off" } }
            """#
        let dir = try project(["norma.json": config, "A.swift": "Text(\"ok\").padding(8)\n"])
        defer { try? FileManager.default.removeItem(at: dir) }
        let report = try json(NormaCommand.run(arguments: [dir.path, "--format", "json"]).standardOutput)
        #expect(try notEvaluated(report) == [
            "radius-scale": "turned-off", "no-hardcoded-color": "no-tokens", "no-hardcoded-font": "no-tokens",
        ])
    }
}

/// The JSON output and `docs/report.schema.json` must describe the same keys.
@Suite struct ReportSchemaTests {
    func schema() throws -> [String: Any] {
        let data = try Data(contentsOf: repoRoot.appendingPathComponent("docs/report.schema.json"))
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func report() throws -> [String: Any] {
        let outcome = NormaCommand.run(arguments: [fixtures.appendingPathComponent("sample").path, "--format", "json"])
        return try json(outcome.standardOutput)
    }

    func keys(_ schemaObject: [String: Any]) -> Set<String> {
        Set((schemaObject["properties"] as? [String: Any] ?? [:]).keys)
    }

    func required(_ schemaObject: [String: Any]) -> Set<String> {
        Set(schemaObject["required"] as? [String] ?? [])
    }

    @Test func topLevelKeysMatchTheSchema() throws {
        let schema = try schema()
        let report = try report()
        #expect(Set(report.keys) == keys(schema))
        #expect(required(schema) == keys(schema))
        #expect(report["schemaVersion"] as? Int == Report.schemaVersion)
    }

    @Test func nestedKeysMatchTheSchema() throws {
        let schema = try schema()
        let properties = try #require(schema["properties"] as? [String: Any])
        let defs = try #require(schema["$defs"] as? [String: Any])
        let report = try report()

        let summarySchema = try #require(properties["summary"] as? [String: Any])
        #expect(Set(try #require(report["summary"] as? [String: Any]).keys) == required(summarySchema))

        let violationSchema = try #require(defs["violation"] as? [String: Any])
        let violations = try #require(report["violations"] as? [[String: Any]])
        #expect(!violations.isEmpty)
        for violation in violations {
            #expect(Set(violation.keys) == required(violationSchema))
            #expect(Set(violation.keys) == keys(violationSchema))
        }

        let problemSchema = try #require(((properties["problems"] as? [String: Any])?["items"]) as? [String: Any])
        for problem in try #require(report["problems"] as? [[String: Any]]) {
            #expect(Set(problem.keys) == required(problemSchema))
        }

        let notEvaluatedSchema = try #require(((properties["notEvaluated"] as? [String: Any])?["items"]) as? [String: Any])
        for item in try #require(report["notEvaluated"] as? [[String: Any]]) {
            #expect(Set(item.keys) == required(notEvaluatedSchema))
        }

        let suppressedSchema = try #require(((properties["suppressed"] as? [String: Any])?["items"]) as? [String: Any])
        for item in try #require(report["suppressed"] as? [[String: Any]]) {
            #expect(Set(item.keys) == required(suppressedSchema))
        }
    }

    @Test func enumsInTheSchemaMatchTheTypes() throws {
        let defs = try #require(try schema()["$defs"] as? [String: Any])
        let ruleIds = try #require((defs["ruleId"] as? [String: Any])?["enum"] as? [String])
        #expect(Set(ruleIds) == Set(RuleID.allCases.map(\.rawValue)))
        let severities = try #require((defs["severity"] as? [String: Any])?["enum"] as? [String])
        #expect(Set(severities) == Set(Severity.allCases.map(\.rawValue)))
        let layers = try #require(((defs["violation"] as? [String: Any])?["properties"] as? [String: Any])?["layer"] as? [String: Any])
        #expect(Set(layers["enum"] as? [String] ?? []) == Set(Layer.allCases.map(\.rawValue)))
        let properties = try #require(try schema()["properties"] as? [String: Any])
        let item = try #require(((properties["notEvaluated"] as? [String: Any])?["items"]) as? [String: Any])
        let reason = try #require((item["properties"] as? [String: Any])?["reason"] as? [String: Any])
        #expect(Set(reason["enum"] as? [String] ?? []) == Set(NotEvaluated.Reason.allCases.map(\.rawValue)))
    }
}
