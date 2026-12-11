/// The SwiftUI, UIKit and AppKit names each rule looks for.
enum Names {
    static let colorTypes: Set<String> = ["Color", "UIColor", "NSColor", "CGColor"]

    /// Argument labels that mean a color is built from numbers: `Color(red:green:blue:)`,
    /// `UIColor(white:alpha:)`, `NSColor(calibratedRed:...)`, `CGColor(gray:alpha:)`.
    static let colorComponentLabels: Set<String> = [
        "red", "green", "blue", "hue", "saturation", "brightness", "white", "gray",
        "displayP3Red", "srgbRed", "calibratedRed", "deviceRed", "calibratedWhite", "deviceWhite",
        "calibratedHue", "deviceHue",
    ]

    /// Modifiers whose unlabeled arguments are colors or shape styles.
    static let colorModifiers: Set<String> = [
        "foregroundColor", "foregroundStyle", "tint", "accentColor", "background", "backgroundStyle",
        "fill", "stroke", "strokeBorder", "border", "listRowBackground", "overlay", "toolbarBackground",
        "listRowSeparatorTint", "listSectionSeparatorTint",
    ]

    static let paddingModifiers: Set<String> = [
        "padding", "safeAreaPadding", "contentMargins", "listRowSpacing", "listSectionSpacing",
    ]
    /// `.offset(x: 4, y: 8)`. `.offset(CGSize(...))` is not checked.
    static let offsetLabels: Set<String> = ["x", "y"]
    static let edgeInsetTypes: Set<String> = ["EdgeInsets", "NSDirectionalEdgeInsets", "UIEdgeInsets", "NSEdgeInsets"]
    static let edgeInsetLabels: Set<String> = ["top", "leading", "bottom", "trailing", "left", "right"]
    static let stackTypes: Set<String> = [
        "VStack", "HStack", "LazyVStack", "LazyHStack", "LazyVGrid", "LazyHGrid", "Grid", "GridItem",
        "VStackLayout", "HStackLayout",
    ]
    static let spacingLabels: Set<String> = ["spacing", "horizontalSpacing", "verticalSpacing"]

    /// `RoundedRectangle(cornerRadius:)`, `.rect(cornerRadius:)`, `UnevenRoundedRectangle(topLeadingRadius:...)`.
    static let radiusLabels: Set<String> = [
        "cornerRadius", "topLeadingRadius", "bottomLeadingRadius", "bottomTrailingRadius", "topTrailingRadius",
    ]
    static let cornerRadiiLabels: Set<String> = ["topLeading", "bottomLeading", "bottomTrailing", "topTrailing"]

    static let platformFontTypes: Set<String> = ["UIFont", "NSFont"]
    static let platformFontFactories: Set<String> = [
        "systemFont", "boldSystemFont", "italicSystemFont", "monospacedSystemFont", "monospacedDigitSystemFont",
    ]

    /// `#RGB`, `#RRGGBB`, `#RRGGBBAA`, with or without `#`, or `0x` in front.
    static func isHexColor(_ text: String) -> Bool {
        var digits = Substring(text)
        if digits.hasPrefix("#") { digits = digits.dropFirst() } else if digits.hasPrefix("0x") { digits = digits.dropFirst(2) }
        else { return text.count >= 6 && isHex(digits) && [6, 8].contains(digits.count) && digits.contains(where: \.isNumber) }
        return [3, 4, 6, 8].contains(digits.count) && isHex(digits)
    }

    private static func isHex(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy(\.isHexDigit)
    }
}
