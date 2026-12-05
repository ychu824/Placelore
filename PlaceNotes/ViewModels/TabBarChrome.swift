import Foundation

/// The bar is drawn by the shell, above every screen: a screen that needs
/// something of it says so here.
@MainActor
final class TabBarChrome: ObservableObject {
    @Published private var screensHidingScrim: Set<UUID> = []

    var showsScrim: Bool { screensHidingScrim.isEmpty }

    func setScrimHidden(_ hidden: Bool, by screen: UUID) {
        if hidden {
            screensHidingScrim.insert(screen)
        } else {
            screensHidingScrim.remove(screen)
        }
    }
}
