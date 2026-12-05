import Foundation

/// What the floating tab bar draws around itself, decided by the screens
/// behind it.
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
