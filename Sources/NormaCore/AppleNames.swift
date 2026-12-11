/// Named colors that SwiftUI `Color`, UIKit `UIColor` and AppKit `NSColor` provide.
///
/// The config lists which of these a project allows. Listing a name that is not here is a
/// config error, so a typo cannot silently allow nothing.
///
/// Not listed, and never reported: the hierarchical styles (`primary`, `secondary`, `tertiary`,
/// `quaternary`, `quinary`), which follow the system's text hierarchy, and `clear`, which is
/// the absence of a color rather than a design value.
public enum SystemColorName: String, Sendable, CaseIterable, Comparable {
    // SwiftUI Color (most also exist on UIColor / NSColor)
    case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, brown
    case white, gray, black, accentColor
    case magenta, lightGray, darkGray
    // UIKit
    case systemRed, systemOrange, systemYellow, systemGreen, systemMint, systemTeal, systemCyan
    case systemBlue, systemIndigo, systemPurple, systemPink, systemBrown
    case systemGray, systemGray2, systemGray3, systemGray4, systemGray5, systemGray6
    case label, secondaryLabel, tertiaryLabel, quaternaryLabel
    case systemFill, secondarySystemFill, tertiarySystemFill, quaternarySystemFill
    case placeholderText
    case systemBackground, secondarySystemBackground, tertiarySystemBackground
    case systemGroupedBackground, secondarySystemGroupedBackground, tertiarySystemGroupedBackground
    case separator, opaqueSeparator, link, darkText, lightText, tintColor
    // AppKit
    case labelColor, secondaryLabelColor, tertiaryLabelColor, quaternaryLabelColor
    case textColor, textBackgroundColor, windowBackgroundColor, controlBackgroundColor
    case controlColor, controlTextColor, controlAccentColor, separatorColor, linkColor
    case selectedContentBackgroundColor, underPageBackgroundColor

    public static func < (lhs: SystemColorName, rhs: SystemColorName) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Dynamic Type text styles of SwiftUI `Font`.
public enum TextStyleName: String, Sendable, CaseIterable, Comparable {
    case extraLargeTitle, extraLargeTitle2
    case largeTitle, title, title2, title3
    case headline, subheadline, body, callout, footnote, caption, caption2

    public static func < (lhs: TextStyleName, rhs: TextStyleName) -> Bool { lhs.rawValue < rhs.rawValue }
}
