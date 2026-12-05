import SwiftUI

struct PhotoFeedEmptyState: View {
    var body: some View {
        ContentUnavailableView(
            "No photos yet",
            systemImage: "photo.on.rectangle.angled",
            description: Text("Pull down from the top to capture your first place")
        )
    }
}

#Preview {
    PhotoFeedEmptyState()
}
