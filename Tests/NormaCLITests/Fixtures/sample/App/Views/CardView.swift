import SwiftUI

struct CardView: View {
    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Text("Title").font(Theme.Fonts.title)
            Text("Body").font(.body)
            Text("Note").font(.footnote)
                .foregroundStyle(.secondary)
            Text("Price").font(.system(size: 13))
                .foregroundColor(.red)
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
    }
}
