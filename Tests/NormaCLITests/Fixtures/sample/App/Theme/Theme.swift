import SwiftUI

enum Theme {
    enum Colors {
        static let accent = Color(red: 0.9, green: 0.3, blue: 0.1)
    }
    enum Space {
        static let s: CGFloat = 4
        static let m: CGFloat = 8
        static let l: CGFloat = 16
    }
    enum Radius {
        static let card: CGFloat = 12
    }
    enum Fonts {
        static let title = Font.title.weight(.bold)
        static let fine = Font.system(size: 9)
    }
}
