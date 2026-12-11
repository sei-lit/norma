import SwiftUI

struct BadgeView: View {
    var body: some View {
        // norma-disable-next-line no-hardcoded-color -- brand red from the logo guidelines
        Text("New").foregroundStyle(Color(red: 0.86, green: 0.1, blue: 0.2))
            .padding(3) // norma-disable-line spacing-scale -- optical alignment with the icon
            // norma-disable-next-line radius-scale
            .clipShape(.rect(cornerRadius: 12))
            // norma-disable-next-line spacing-scale -- nothing to suppress here
            .padding(Theme.Space.s)
    }
}
