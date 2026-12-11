import Foundation
import SwiftSyntax

/// What a call expression calls, read from syntax alone.
struct Callee {
    /// `padding` in `x.padding(8)`, `Color` in `Color(red: 1)`.
    let name: String
    /// `x` in `x.padding(8)`; `nil` for `.padding(8)` and `Color(...)`.
    let base: ExprSyntax?
    /// True for `.name(...)` and `x.name(...)`.
    let isMember: Bool

    init?(_ call: FunctionCallExprSyntax) {
        if let ref = call.calledExpression.as(DeclReferenceExprSyntax.self) {
            name = ref.baseName.text
            base = nil
            isMember = false
        } else if let member = call.calledExpression.as(MemberAccessExprSyntax.self) {
            name = member.declName.baseName.text
            base = member.base
            isMember = true
        } else {
            return nil
        }
    }

    /// True for `.name(...)` with no base (an implicit member), or `Type.name(...)` where the
    /// base is one of `types`.
    func isStatic(on types: Set<String>) -> Bool {
        guard isMember else { return false }
        guard let base else { return true }
        return typeName(of: base).map(types.contains) ?? false
    }
}

/// Module names that may qualify a type, as in `SwiftUI.Color`.
private let moduleNames: Set<String> = ["SwiftUI", "UIKit", "AppKit", "CoreGraphics", "Foundation"]

/// `Color` for `Color` or `SwiftUI.Color`; `nil` for anything else.
func typeName(of expr: ExprSyntax) -> String? {
    if let ref = expr.as(DeclReferenceExprSyntax.self) {
        return ref.baseName.text
    }
    if let member = expr.as(MemberAccessExprSyntax.self),
       let base = member.base?.as(DeclReferenceExprSyntax.self),
       moduleNames.contains(base.baseName.text) {
        return member.declName.baseName.text
    }
    return nil
}

/// The type a call constructs: `Color(...)`, `SwiftUI.Color(...)` and `Color.init(...)` all give
/// `Color`. Only names that start with an uppercase letter count.
func constructedType(_ call: FunctionCallExprSyntax) -> String? {
    let name: String?
    if let member = call.calledExpression.as(MemberAccessExprSyntax.self),
       member.declName.baseName.text == "init",
       let base = member.base {
        name = typeName(of: base)
    } else {
        name = typeName(of: call.calledExpression)
    }
    guard let name, name.first?.isUppercase == true else { return nil }
    return name
}

extension LabeledExprListSyntax {
    func labeled(_ labels: Set<String>) -> [LabeledExprSyntax] {
        filter { $0.label.map { labels.contains($0.text) } ?? false }
    }

    var unlabeled: [LabeledExprSyntax] {
        filter { $0.label == nil }
    }

    func first(labeled label: String) -> LabeledExprSyntax? {
        first { $0.label?.text == label }
    }
}

/// Expressions that may stand for the value of `expr`: both branches of `a ? b : c`, the
/// inside of parentheses, otherwise `expr` itself.
func branches(of expr: ExprSyntax) -> [ExprSyntax] {
    if let ternary = expr.as(TernaryExprSyntax.self) {
        return branches(of: ternary.thenExpression) + branches(of: ternary.elseExpression)
    }
    if let tuple = expr.as(TupleExprSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first,
       only.label == nil {
        return branches(of: only.expression)
    }
    // The parser leaves operators unfolded: `a == 0 ? b : c` is the sequence `[a, ==, 0, ?b:, c]`.
    // The ternary binds loosest, so its branches are its middle and everything after it.
    if let sequence = expr.as(SequenceExprSyntax.self) {
        return sequenceBranches(Array(sequence.elements)) ?? [expr]
    }
    return [expr]
}

private func sequenceBranches(_ elements: [ExprSyntax]) -> [ExprSyntax]? {
    guard let index = elements.firstIndex(where: { $0.is(UnresolvedTernaryExprSyntax.self) }),
          let ternary = elements[index].as(UnresolvedTernaryExprSyntax.self) else { return nil }
    let rest = Array(elements[(index + 1)...])
    let elseBranches: [ExprSyntax]
    if rest.count == 1 {
        elseBranches = branches(of: rest[0])
    } else {
        // A nested ternary in the else part, or a compound expression that is not a single value.
        elseBranches = sequenceBranches(rest) ?? []
    }
    return branches(of: ternary.thenExpression) + elseBranches
}

/// The value of a number literal such as `8`, `-4`, `0.5`, `1_000` or `CGFloat(8)`.
func literalNumber(_ expr: ExprSyntax) -> Double? {
    if let int = expr.as(IntegerLiteralExprSyntax.self) {
        let text = int.literal.text.replacingOccurrences(of: "_", with: "")
        if text.hasPrefix("0x") { return Int(text.dropFirst(2), radix: 16).map(Double.init) }
        if text.hasPrefix("0o") { return Int(text.dropFirst(2), radix: 8).map(Double.init) }
        if text.hasPrefix("0b") { return Int(text.dropFirst(2), radix: 2).map(Double.init) }
        return Double(text)
    }
    if let float = expr.as(FloatLiteralExprSyntax.self) {
        return Double(float.literal.text.replacingOccurrences(of: "_", with: ""))
    }
    if let prefix = expr.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" {
        return literalNumber(prefix.expression).map { -$0 }
    }
    if let call = expr.as(FunctionCallExprSyntax.self),
       let type = constructedType(call), ["CGFloat", "Double", "Float", "Int"].contains(type),
       call.arguments.count == 1, let only = call.arguments.first, only.label == nil {
        return literalNumber(only.expression)
    }
    return nil
}

/// The names of implicit members at the root of `expr`: `red` for `.red`, `.red.opacity(0.5)`
/// and `cond ? .red : .blue` (which also gives `blue`). Explicit bases such as `Color.red` or
/// `Design.Palette.accent` give nothing.
func implicitRoots(_ expr: ExprSyntax) -> [(name: String, node: ExprSyntax)] {
    var result: [(String, ExprSyntax)] = []
    for branch in branches(of: expr) {
        if let member = branch.as(MemberAccessExprSyntax.self) {
            if let base = member.base {
                result += implicitRoots(base)
            } else {
                result.append((member.declName.baseName.text, branch))
            }
        } else if let call = branch.as(FunctionCallExprSyntax.self),
                  let member = call.calledExpression.as(MemberAccessExprSyntax.self),
                  let base = member.base {
            result += implicitRoots(base)
        } else if let array = branch.as(ArrayExprSyntax.self) {
            for element in array.elements { result += implicitRoots(element.expression) }
        }
    }
    return result
}

extension SyntaxProtocol {
    /// Source text on one line, shortened for messages.
    var shortText: String {
        let collapsed = trimmedDescription.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: " ")
        return collapsed.count > 120 ? String(collapsed.prefix(117)) + "..." : collapsed
    }
}
