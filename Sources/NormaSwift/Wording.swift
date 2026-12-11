import NormaCore

/// The text of `allowed` and `fix` in findings.
enum Wording {
    static func number(_ value: Double) -> String {
        value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
    }

    static func useColorToken(_ policy: ColorPolicy) -> String {
        policy.tokenGroup.map { "Use a color from \($0)" } ?? "Use one of the project's color tokens"
    }

    static func colorFix(_ policy: ColorPolicy) -> String {
        "\(useColorToken(policy)); if none fits, add a token for this color in the token file."
    }

    static func allowedColors(_ policy: ColorPolicy) -> String {
        var text = policy.tokenGroup.map { "colors from \($0)" } ?? "the project's color tokens"
        switch policy.systemColors {
        case .any: text += ", or any system color"
        case .only(let names) where names.isEmpty: break
        case .only(let names): text += ", or the system colors \(names.sorted().map(\.rawValue).joined(separator: ", "))"
        }
        return text
    }

    static func useFontToken(_ policy: FontPolicy) -> String {
        policy.tokenGroup.map { "Use a type style from \($0)" } ?? "Use one of the project's type styles"
    }

    static func allowedFonts(_ policy: FontPolicy) -> String {
        var text = policy.tokenGroup.map { "type styles from \($0)" } ?? "the project's type styles"
        switch policy.textStyles {
        case .any: text += ", or any Dynamic Type text style"
        case .only(let names) where names.isEmpty: break
        case .only(let names): text += ", or the text styles \(names.sorted().map(\.rawValue).joined(separator: ", "))"
        }
        return text
    }

    static func allowedScale(_ policy: ScalePolicy, kind: String) -> String {
        let tokens = policy.tokens.map { "\($0.name) (\(number($0.value)))" }.joined(separator: ", ")
        var text = "\(kind) tokens: \(tokens)"
        if policy.literals == .onScale { text += "; a number equal to one of them is also fine" }
        let always = policy.alwaysAllowed.sorted().map(number)
        if !always.isEmpty { text += "; always fine: \(always.joined(separator: ", "))" }
        return text
    }

    static func scaleFix(_ policy: ScalePolicy, value: Double) -> String {
        let sign = value < 0 ? "-" : ""
        let suggestions = policy.suggestions(for: abs(value)).map { "\(sign)\($0.name) (\(sign)\(number($0.value)))" }
        if policy.tokens.contains(where: { $0.value == abs(value) }) {
            return "Use \(suggestions.joined(separator: " or "))."
        }
        return "Use the nearest step: \(suggestions.joined(separator: " or ")); if a new step is needed, add it to the token file and the config."
    }
}
