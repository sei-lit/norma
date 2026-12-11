import NormaCore
import SwiftParser
import SwiftSyntax

/// Reads one Swift file and reports findings for the rules that are on.
///
/// It works on the syntax tree, not on text, so a number inside a string or a comment is never
/// reported, and every finding points at the exact expression. It has no type information, so
/// it only reports patterns whose meaning is clear from syntax alone (see the README for what
/// it does not catch).
public enum SwiftFrontEnd {
    public struct Result: Sendable {
        public let findings: [Finding]
        public let comments: [SourceComment]
        public let problems: [Problem]
    }

    /// - Parameters:
    ///   - file: path relative to the project root, used in locations.
    ///   - rules: the rules to check. Pass `rules.universalOnly` for token files.
    public static func analyze(source: String, file: String, rules: Rules) -> Result {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: file, tree: tree)
        let checker = Checker(file: file, rules: rules, converter: converter)
        checker.walk(tree)

        var problems: [Problem] = []
        if tree.hasError {
            problems.append(Problem(
                kind: .parseError,
                location: SourceLocation(file: file, line: 1, column: 1),
                message: "The Swift parser could not fully read this file. It was still checked, but findings near the error may be missing."
            ))
        }
        return Result(
            findings: checker.findings.sorted { ($0.location, $0.rule) < ($1.location, $1.rule) },
            comments: comments(in: tree, file: file, converter: converter),
            problems: problems
        )
    }

    static func comments(in tree: SourceFileSyntax, file: String, converter: SourceLocationConverter) -> [SourceComment] {
        var result: [SourceComment] = []
        func collect(_ trivia: Trivia, from start: AbsolutePosition) {
            var position = start
            for piece in trivia {
                switch piece {
                case .lineComment(let text), .blockComment(let text):
                    let location = converter.location(for: position)
                    result.append(SourceComment(
                        location: SourceLocation(file: file, line: location.line, column: location.column),
                        text: text
                    ))
                default:
                    break
                }
                position = position.advanced(by: piece.sourceLength.utf8Length)
            }
        }
        for token in tree.tokens(viewMode: .sourceAccurate) {
            collect(token.leadingTrivia, from: token.position)
            collect(token.trailingTrivia, from: token.endPositionBeforeTrailingTrivia)
        }
        return result
    }
}
