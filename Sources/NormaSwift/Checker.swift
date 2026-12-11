import NormaCore
import SwiftSyntax

/// Walks a Swift syntax tree and collects findings for the rules that are on.
final class Checker: SyntaxVisitor {
    private let file: String
    private let rules: Rules
    private let converter: SourceLocationConverter
    private(set) var findings: [Finding] = []
    /// Guards against reporting the same expression twice for the same rule.
    private var reported = Set<Key>()

    private struct Key: Hashable {
        let rule: RuleID
        let offset: Int
    }

    init(file: String, rules: Rules, converter: SourceLocationConverter) {
        self.file = file
        self.rules = rules
        self.converter = converter
        super.init(viewMode: .sourceAccurate)
    }

    // MARK: - Visits

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let policy = rules.noHardcodedColor?.options { checkColor(node, policy) }
        if let policy = rules.spacingScale?.options { checkSpacing(node, policy) }
        if let policy = rules.radiusScale?.options { checkRadius(node, policy) }
        if let policy = rules.noHardcodedFont?.options { checkFont(node, policy) }
        if let policy = rules.minFontSize?.options { checkMinFontSize(node, policy) }
        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        guard let base = node.base, let type = typeName(of: base) else { return .visitChildren }
        let name = node.declName.baseName.text
        if let policy = rules.noHardcodedColor?.options, Names.colorTypes.contains(type),
           let color = SystemColorName(rawValue: name) {
            reportSystemColor(color, at: ExprSyntax(node), policy)
        }
        if let policy = rules.noHardcodedFont?.options, type == "Font", let style = TextStyleName(rawValue: name) {
            reportTextStyle(style, at: ExprSyntax(node), policy)
        }
        return .visitChildren
    }

    override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
        if let policy = rules.noHardcodedColor?.options, node.macroName.text == "colorLiteral" {
            report(.noHardcodedColor, at: node,
                   message: "Hard-coded color", allowed: Wording.allowedColors(policy), fix: Wording.colorFix(policy))
        }
        return .visitChildren
    }

    /// `view.layer.cornerRadius = 12` (UIKit/AppKit).
    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard let policy = rules.radiusScale?.options else { return .visitChildren }
        let elements = Array(node.elements)
        if elements.count == 3,
           elements[1].is(AssignmentExprSyntax.self),
           let target = elements[0].as(MemberAccessExprSyntax.self),
           target.declName.baseName.text == "cornerRadius" {
            checkScale(elements[2], .radiusScale, policy)
        }
        return .visitChildren
    }

    // MARK: - no-hardcoded-color

    private func checkColor(_ call: FunctionCallExprSyntax, _ policy: ColorPolicy) {
        guard let callee = Callee(call) else { return }
        let args = call.arguments

        if let type = constructedType(call), Names.colorTypes.contains(type) {
            if !args.labeled(Names.colorComponentLabels).isEmpty || args.first(labeled: "hex") != nil {
                report(.noHardcodedColor, at: call,
                       message: "Hard-coded color", allowed: Wording.allowedColors(policy), fix: Wording.colorFix(policy))
                return
            }
            if let first = args.first, first.label == nil || first.label?.text == "named" {
                if first.expression.is(IntegerLiteralExprSyntax.self) {
                    report(.noHardcodedColor, at: call,
                           message: "Hard-coded color", allowed: Wording.allowedColors(policy), fix: Wording.colorFix(policy))
                    return
                }
                if let name = stringLiteral(first.expression) {
                    if Names.isHexColor(name) {
                        report(.noHardcodedColor, at: call,
                               message: "Hard-coded color", allowed: Wording.allowedColors(policy), fix: Wording.colorFix(policy))
                    } else if !policy.assetColors.allows(name) {
                        report(.noHardcodedColor, at: call,
                               message: "Asset color not listed in the config", allowed: Wording.allowedColors(policy),
                               fix: "Use a color token, or add \"\(name)\" to tokens.color.assetColors if the project accepts it.")
                    }
                    return
                }
            }
            // `Color(.systemRed)`, `Color(uiColor: .label)`
            for arg in args where arg.label == nil || ["uiColor", "nsColor"].contains(arg.label?.text ?? "") {
                checkColorExpression(arg.expression, policy)
            }
            return
        }

        if callee.isMember, Names.colorModifiers.contains(callee.name) {
            for arg in args.unlabeled { checkColorExpression(arg.expression, policy) }
        }
        for arg in args.labeled(["color", "colors"]) { checkColorExpression(arg.expression, policy) }
    }

    /// Reports implicit system colors such as `.red` in an expression that is known to be a
    /// color. Explicit ones (`Color.red`) are reported by `visit(MemberAccessExprSyntax)`.
    private func checkColorExpression(_ expr: ExprSyntax, _ policy: ColorPolicy) {
        for root in implicitRoots(expr) {
            if let color = SystemColorName(rawValue: root.name) {
                reportSystemColor(color, at: root.node, policy)
            }
        }
    }

    private func reportSystemColor(_ color: SystemColorName, at node: ExprSyntax, _ policy: ColorPolicy) {
        guard !policy.systemColors.allows(color) else { return }
        report(.noHardcodedColor, at: node,
               message: "System color not allowed by the project", allowed: Wording.allowedColors(policy),
               fix: "\(Wording.useColorToken(policy)), or add \"\(color.rawValue)\" to tokens.color.systemColors if the project accepts it.")
    }

    // MARK: - spacing-scale

    private func checkSpacing(_ call: FunctionCallExprSyntax, _ policy: ScalePolicy) {
        guard let callee = Callee(call) else { return }
        let args = call.arguments
        if callee.isMember, Names.paddingModifiers.contains(callee.name) {
            for arg in args.unlabeled { checkScale(arg.expression, .spacingScale, policy) }
        }
        if callee.isMember, callee.name == "offset" {
            for arg in args.labeled(Names.offsetLabels) { checkScale(arg.expression, .spacingScale, policy) }
        }
        guard let type = constructedType(call) else { return }
        if Names.edgeInsetTypes.contains(type) {
            for arg in args.labeled(Names.edgeInsetLabels) { checkScale(arg.expression, .spacingScale, policy) }
        } else if Names.stackTypes.contains(type) {
            for arg in args.labeled(Names.spacingLabels) { checkScale(arg.expression, .spacingScale, policy) }
        } else if type == "Spacer", let minLength = args.first(labeled: "minLength") {
            checkScale(minLength.expression, .spacingScale, policy)
        }
    }

    // MARK: - radius-scale

    private func checkRadius(_ call: FunctionCallExprSyntax, _ policy: ScalePolicy) {
        guard let callee = Callee(call) else { return }
        let args = call.arguments
        for arg in args.labeled(Names.radiusLabels) { checkScale(arg.expression, .radiusScale, policy) }
        if callee.isMember, callee.name == "cornerRadius", let first = args.first, first.label == nil {
            checkScale(first.expression, .radiusScale, policy)
        }
        if constructedType(call) == "RectangleCornerRadii" {
            for arg in args.labeled(Names.cornerRadiiLabels) { checkScale(arg.expression, .radiusScale, policy) }
        }
    }

    private func checkScale(_ expr: ExprSyntax, _ rule: RuleID, _ policy: ScalePolicy) {
        for branch in branches(of: expr) {
            guard let value = literalNumber(branch), !policy.allows(literal: abs(value)) else { continue }
            let onScale = policy.tokens.contains { $0.value == abs(value) }
            let kind = rule == .spacingScale ? "spacing" : "corner radius"
            report(rule, at: branch,
                   message: onScale ? "Number used instead of a \(kind) token" : "\(kind.prefix(1).uppercased() + kind.dropFirst()) not on the scale",
                   allowed: Wording.allowedScale(policy, kind: kind),
                   fix: Wording.scaleFix(policy, value: value))
        }
    }

    // MARK: - no-hardcoded-font

    private func checkFont(_ call: FunctionCallExprSyntax, _ policy: FontPolicy) {
        guard let callee = Callee(call) else { return }
        let args = call.arguments

        if callee.isStatic(on: ["Font"]) {
            if callee.name == "system" {
                if args.first(labeled: "size") != nil {
                    report(.noHardcodedFont, at: call,
                           message: "Fixed-size font", allowed: Wording.allowedFonts(policy),
                           fix: "\(Wording.useFontToken(policy)). A fixed size does not follow Dynamic Type.")
                } else if let first = args.first, first.label == nil {
                    checkTextStyleExpression(first.expression, policy)
                }
                return
            }
            if callee.name == "custom", args.first?.label == nil,
               args.first(labeled: "size") != nil || args.first(labeled: "fixedSize") != nil {
                report(.noHardcodedFont, at: call,
                       message: "Custom font outside the type styles", allowed: Wording.allowedFonts(policy),
                       fix: "Define this font once as a type style (with relativeTo: so it scales) and use that style here.")
                return
            }
        }

        if let type = constructedType(call), Names.platformFontTypes.contains(type), args.first(labeled: "size") != nil {
            report(.noHardcodedFont, at: call,
                   message: "Font built in place", allowed: Wording.allowedFonts(policy), fix: "\(Wording.useFontToken(policy)).")
            return
        }
        if callee.isStatic(on: Names.platformFontTypes), Names.platformFontFactories.contains(callee.name) {
            report(.noHardcodedFont, at: call,
                   message: "Fixed-size font", allowed: Wording.allowedFonts(policy),
                   fix: "\(Wording.useFontToken(policy)). A fixed size does not follow Dynamic Type.")
            return
        }

        if callee.isMember, callee.name == "font", let first = args.first, first.label == nil {
            checkTextStyleExpression(first.expression, policy)
        }
    }

    private func checkTextStyleExpression(_ expr: ExprSyntax, _ policy: FontPolicy) {
        for root in implicitRoots(expr) {
            if let style = TextStyleName(rawValue: root.name) { reportTextStyle(style, at: root.node, policy) }
        }
    }

    private func reportTextStyle(_ style: TextStyleName, at node: ExprSyntax, _ policy: FontPolicy) {
        guard !policy.textStyles.allows(style) else { return }
        report(.noHardcodedFont, at: node,
               message: "Text style used directly", allowed: Wording.allowedFonts(policy),
               fix: "\(Wording.useFontToken(policy)), or add \"\(style.rawValue)\" to tokens.font.textStyles if the project accepts it.")
    }

    // MARK: - min-font-size

    private func checkMinFontSize(_ call: FunctionCallExprSyntax, _ policy: MinFontSizePolicy) {
        guard let callee = Callee(call) else { return }
        let args = call.arguments
        let sizeArgument: LabeledExprSyntax?
        if callee.isStatic(on: ["Font"]), ["system", "custom"].contains(callee.name) {
            sizeArgument = args.first(labeled: "size") ?? args.first(labeled: "fixedSize")
        } else if let type = constructedType(call), Names.platformFontTypes.contains(type) {
            sizeArgument = args.first(labeled: "size")
        } else if callee.isStatic(on: Names.platformFontTypes), Names.platformFontFactories.contains(callee.name) {
            sizeArgument = args.first(labeled: "ofSize")
        } else {
            sizeArgument = nil
        }
        guard let sizeArgument else { return }
        for branch in branches(of: sizeArgument.expression) {
            guard let size = literalNumber(branch), size < policy.points else { continue }
            report(.minFontSize, at: branch,
                   message: "Font smaller than \(Wording.number(policy.points)) pt",
                   allowed: "\(Wording.number(policy.points)) pt or larger",
                   fix: "Use a text style, or a size of at least \(Wording.number(policy.points)) pt.")
        }
    }

    // MARK: - Reporting

    private func stringLiteral(_ expr: ExprSyntax) -> String? {
        guard let literal = expr.as(StringLiteralExprSyntax.self), literal.segments.count == 1,
              let segment = literal.segments.first?.as(StringSegmentSyntax.self) else { return nil }
        return segment.content.text
    }

    private func report(_ rule: RuleID, at node: some SyntaxProtocol, message: String, allowed: String, fix: String) {
        let position = node.positionAfterSkippingLeadingTrivia
        guard reported.insert(Key(rule: rule, offset: position.utf8Offset)).inserted else { return }
        let location = converter.location(for: position)
        findings.append(Finding(
            rule: rule,
            location: SourceLocation(file: file, line: location.line, column: location.column),
            message: message,
            found: node.shortText,
            allowed: allowed,
            fix: fix
        ))
    }
}
