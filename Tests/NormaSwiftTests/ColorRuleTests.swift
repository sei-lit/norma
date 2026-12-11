import NormaCore
import Testing

@Suite struct ColorRuleTests {
    @Test func reportsColorsBuiltFromNumbers() {
        let source = """
            let a = Color(red: 1, green: 0.5, blue: 0)
            let b = UIColor(white: 0.2, alpha: 1)
            let c = Color(.sRGB, red: 0.1, green: 0.2, blue: 0.3, opacity: 1)
            let d = NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1)
            let e = SwiftUI.Color(hue: 0.5, saturation: 1, brightness: 1)
            let f = Color.init(red: 1, green: 1, blue: 1)
            let g = #colorLiteral(red: 1, green: 0, blue: 0, alpha: 1)
            let h = CGColor(gray: 0.5, alpha: 1)
            """
        #expect(hits(source).map(\.line) == [1, 2, 3, 4, 5, 6, 7, 8])
        #expect(hits(source).allSatisfy { $0.rule == .noHardcodedColor })
    }

    @Test func reportsHexColors() {
        let source = """
            let a = Color(hex: "#FF8800")
            let b = Color("#FF8800")
            let c = Color(0xFF8800)
            let d = UIColor(hex: 0x112233)
            """
        #expect(hits(source).map(\.line) == [1, 2, 3, 4])
    }

    @Test func reportsSystemColorsInColorPositions() {
        let source = """
            Text("a").foregroundColor(.red)
            Text("b").foregroundStyle(.orange.opacity(0.5))
            Button("c") {}.tint(isOn ? .green : .blue)
            Rectangle().fill(Color.black)
            let d = Color(.systemBackground)
            let e = UIColor.systemRed
            let f = LinearGradient(colors: [.pink, .purple], startPoint: .top, endPoint: .bottom)
            Text("g").shadow(color: .black, radius: 2)
            Circle().glassEffect(.regular.tint(.teal))
            """
        #expect(hits(source) == [
            Hit(.noHardcodedColor, 1, ".red"),
            Hit(.noHardcodedColor, 2, ".orange"),
            Hit(.noHardcodedColor, 3, ".green"),
            Hit(.noHardcodedColor, 3, ".blue"),
            Hit(.noHardcodedColor, 4, "Color.black"),
            Hit(.noHardcodedColor, 5, ".systemBackground"),
            Hit(.noHardcodedColor, 6, "UIColor.systemRed"),
            Hit(.noHardcodedColor, 7, ".pink"),
            Hit(.noHardcodedColor, 7, ".purple"),
            Hit(.noHardcodedColor, 8, ".black"),
            Hit(.noHardcodedColor, 9, ".teal"),
        ])
    }

    @Test func acceptsTokensHierarchicalStylesAndClear() {
        let source = """
            Text("a").foregroundStyle(Theme.Colors.accent)
            Text("b").foregroundStyle(.secondary)
            Text("c").foregroundStyle(Color.primary)
            Text("d").foregroundStyle(.tertiary)
            Rectangle().fill(Color.clear)
            Rectangle().background(.clear)
            Rectangle().background(.ultraThinMaterial)
            Text("e").foregroundStyle(.tint)
            let red = 3
            let x = Alignment.center
            let y = Edge.Set.horizontal
            Picker("f", selection: $mode) { Text("Red").tag(Mode.red) }
            """
        #expect(hits(source).isEmpty)
    }

    @Test func doesNotTreatOtherEnumCasesAsColors() {
        // `.red` outside a color position may be any enum case.
        let source = """
            let mode: Mode = .red
            switch light { case .green: break; default: break }
            send(.blue)
            """
        #expect(hits(source).isEmpty)
    }

    @Test func allowsListedSystemColors() {
        let json = """
            { "version": 1, "tokens": { "color": { "systemColors": ["red", "systemBackground"] } } }
            """
        let source = """
            Text("a").foregroundColor(.red)
            let b = Color(.systemBackground)
            Text("c").foregroundColor(.blue)
            """
        #expect(hits(source, config: json) == [Hit(.noHardcodedColor, 3, ".blue")])
    }

    @Test func allowsAnySystemColorWhenConfigured() {
        let json = #"{ "version": 1, "tokens": { "color": { "systemColors": "any" } } }"#
        #expect(hits("Text(\"a\").foregroundColor(.red)", config: json).isEmpty)
        #expect(hits("let a = Color(red: 1, green: 0, blue: 0)", config: json).count == 1)
    }

    @Test func checksAssetColorsOnlyWhenListed() {
        let listed = #"{ "version": 1, "tokens": { "color": { "systemColors": [], "assetColors": ["Brand"] } } }"#
        let source = """
            let a = Color("Brand")
            let b = Color("Other")
            let c = UIColor(named: "Other")
            """
        #expect(hits(source, config: listed).map(\.line) == [2, 3])
        #expect(hits(source).isEmpty, "assetColors defaults to any")
    }

    @Test func ignoresNumbersInStringsAndComments() {
        let source = """
            // Color(red: 1, green: 0, blue: 0)
            let s = "Color(red: 1, green: 0, blue: 0)"
            """
        #expect(hits(source).isEmpty)
    }
}
