import NormaCore
import Testing

@Suite struct SpacingRuleTests {
    @Test func reportsSpacingOffTheScale() {
        let source = """
            Text("a").padding(13)
            Text("b").padding(.horizontal, 20)
            VStack(spacing: 6) {}
            HStack(alignment: .top, spacing: -3) {}
            let insets = EdgeInsets(top: 4, leading: 5, bottom: 4, trailing: 5)
            Spacer(minLength: 7)
            LazyVGrid(columns: cols, spacing: 9) {}
            GridItem(.flexible(), spacing: 10)
            Text("c").padding(.top, isLarge ? 12 : 8)
            Text("d").offset(x: 3, y: 8)
            Text("e").padding(CGFloat(11))
            """
        #expect(hits(source) == [
            Hit(.spacingScale, 1, "13"),
            Hit(.spacingScale, 2, "20"),
            Hit(.spacingScale, 3, "6"),
            Hit(.spacingScale, 4, "-3"),
            Hit(.spacingScale, 5, "5"),
            Hit(.spacingScale, 5, "5"),
            Hit(.spacingScale, 6, "7"),
            Hit(.spacingScale, 7, "9"),
            Hit(.spacingScale, 8, "10"),
            Hit(.spacingScale, 9, "12"),
            Hit(.spacingScale, 10, "3"),
            Hit(.spacingScale, 11, "CGFloat(11)"),
        ])
    }

    @Test func acceptsTokensScaleValuesZeroAndArithmetic() {
        let source = """
            Text("a").padding(Theme.Space.m)
            Text("b").padding(8)
            Text("c").padding(.vertical, -4)
            VStack(spacing: 0) {}
            Spacer(minLength: 0)
            Text("d").padding(Theme.Space.l * 2)
            Text("e").padding(.top, isOn ? Theme.Space.s - Theme.Space.m : 0)
            Text("f").padding()
            Text("g").frame(width: 13, height: 27)
            Text("h").lineSpacing(3)
            """
        #expect(hits(source).isEmpty)
    }

    @Test func noneLiteralPolicyWantsTokensEvenOnScale() {
        let json = """
            { "version": 1, "tokens": { "spacing": { "tokens": { "S.m": 8 }, "literals": "none" } } }
            """
        let found = SwiftFrontEndProbe.findings("Text(\"a\").padding(8)", json)
        #expect(found.map(\.found) == ["8"])
        #expect(found.first?.fix == "Use S.m (8).")
        #expect(found.first?.message == "Number used instead of a spacing token")
    }

    @Test func suggestsNearestSteps() {
        let found = SwiftFrontEndProbe.findings("Text(\"a\").padding(-10)", strictConfig)
        #expect(found.first?.fix.hasPrefix("Use the nearest step: -Theme.Space.m (-8) or -Theme.Space.l (-16)") == true)
    }
}

@Suite struct RadiusRuleTests {
    @Test func reportsRadiiThatAreNotTokens() {
        let source = """
            RoundedRectangle(cornerRadius: 10)
            Text("a").clipShape(.rect(cornerRadius: 8))
            Text("b").cornerRadius(6)
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomTrailingRadius: 16)
            let r = RectangleCornerRadii(topLeading: 3, bottomLeading: 0, bottomTrailing: 0, topTrailing: 3)
            view.layer.cornerRadius = 12
            """
        #expect(hits(source) == [
            Hit(.radiusScale, 1, "10"),
            Hit(.radiusScale, 2, "8"),
            Hit(.radiusScale, 3, "6"),
            Hit(.radiusScale, 4, "4"),
            Hit(.radiusScale, 4, "16"),
            Hit(.radiusScale, 5, "3"),
            Hit(.radiusScale, 5, "3"),
            Hit(.radiusScale, 6, "12"),
        ])
    }

    @Test func acceptsTokensAndZero() {
        let source = """
            RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
            Text("a").clipShape(.rect(cornerRadius: 0))
            Circle().cornerRadius(radius / 2)
            """
        #expect(hits(source).isEmpty)
    }
}
