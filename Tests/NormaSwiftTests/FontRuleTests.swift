import NormaCore
import NormaSwift
import Foundation
import Testing

enum SwiftFrontEndProbe {
    static func findings(_ source: String, _ json: String) -> [Finding] {
        SwiftFrontEnd.analyze(source: source, file: "Fixture.swift", rules: config(json).rules).findings
    }
}

@Suite struct FontRuleTests {
    @Test func reportsFontsBuiltInPlace() {
        let source = """
            Text("a").font(.system(size: 13))
            Text("b").font(Font.system(size: 15, weight: .bold))
            Text("c").font(.custom("Avenir", size: 14))
            Text("d").font(.custom("Avenir", fixedSize: 14))
            let e = UIFont.systemFont(ofSize: 14)
            let f = UIFont(name: "Avenir", size: 14)
            let g: Font = .system(size: 20)
            """
        #expect(hits(source, only: .noHardcodedFont).map(\.line) == [1, 2, 3, 4, 5, 6, 7])
    }

    @Test func reportsTextStylesUsedDirectly() {
        let source = """
            Text("a").font(.body)
            Text("b").font(.largeTitle.weight(.bold))
            Text("c").font(isLead ? .title : .caption.monospacedDigit())
            let d = Font.headline
            Text("e").font(.system(.title2, design: .rounded))
            """
        #expect(hits(source) == [
            Hit(.noHardcodedFont, 1, ".body"),
            Hit(.noHardcodedFont, 2, ".largeTitle"),
            Hit(.noHardcodedFont, 3, ".title"),
            Hit(.noHardcodedFont, 3, ".caption"),
            Hit(.noHardcodedFont, 4, "Font.headline"),
            Hit(.noHardcodedFont, 5, ".title2"),
        ])
    }

    @Test func acceptsTypeStyleTokens() {
        let source = """
            Text("a").font(Theme.Fonts.body)
            Text("b").font(Theme.Fonts.title.weight(.bold))
            let style = UIFont.preferredFont(forTextStyle: .body)
            Text("c").bold()
            """
        #expect(hits(source).isEmpty)
    }

    @Test func allowsListedTextStyles() {
        let json = #"{ "version": 1, "tokens": { "font": { "textStyles": ["body"] } } }"#
        #expect(hits("Text(\"a\").font(.body)\nText(\"b\").font(.title)", config: json) == [Hit(.noHardcodedFont, 2, ".title")])
    }
}

@Suite struct MinFontSizeRuleTests {
    @Test func reportsSmallFixedSizesWithoutAnyConfig() {
        let source = """
            Text("a").font(.system(size: 9))
            Text("b").font(.custom("Avenir", size: 10.5))
            let c = UIFont.systemFont(ofSize: 8)
            Text("d").font(.system(size: 11))
            Text("e").font(.system(size: isSmall ? 6 : 14))
            """
        let rules = Config.defaults.rules
        let found = SwiftFrontEnd.analyze(source: source, file: "F.swift", rules: rules).findings
        #expect(found.map(\.location.line) == [1, 2, 3, 5])
        #expect(found.allSatisfy { $0.rule == .minFontSize && $0.rule.layer == .universal })
        #expect(found.first?.found == "9")
    }

    @Test func usesTheConfiguredMinimum() {
        let json = #"{ "version": 1, "universal": { "minimumFontSize": 12 } }"#
        #expect(hits("Text(\"a\").font(.system(size: 11))", config: json) == [Hit(.minFontSize, 1, "11")])
    }

    @Test func runsInTokenFiles() {
        let rules = config(strictConfig).rules.universalOnly
        let found = SwiftFrontEnd.analyze(source: "static let tiny = Font.system(size: 9)", file: "T.swift", rules: rules).findings
        #expect(found.map(\.rule) == [.minFontSize])
    }
}

@Suite struct LocationTests {
    @Test func pointsAtTheExpression() {
        let source = "struct V: View {\n    var body: some View {\n        Text(\"a\").padding(13)\n    }\n}\n"
        let finding = SwiftFrontEndProbe.findings(source, strictConfig).first
        #expect(finding?.location == SourceLocation(file: "Fixture.swift", line: 3, column: 27))
    }

    @Test func collectsCommentsWithLines() {
        let source = "let a = 1 // one\n/* two */\nlet b = 2\n"
        let comments = SwiftFrontEnd.analyze(source: source, file: "F.swift", rules: Config.defaults.rules).comments
        #expect(comments.map(\.location.line) == [1, 2])
        #expect(comments.map(\.text) == ["// one", "/* two */"])
    }
}

@Suite struct ParseProblemTests {
    @Test func reportsFilesThatDoNotParseButStillChecksThem() {
        let result = SwiftFrontEnd.analyze(source: "Text(\"a\").padding(13\nlet = ", file: "F.swift", rules: config(strictConfig).rules)
        #expect(result.problems.map(\.kind) == [.parseError])
        #expect(result.problems.first?.severity == .warning)
        #expect(result.findings.map(\.found) == ["13"])
    }
}
