import SwiftUI

/// One tab's navigation stack, inset so every screen in it scrolls clear of
/// the floating tab bar.
struct TabRoot<Content: View>: View {
    private let popRequest: Int
    private let content: Content

    init(popRequest: Int, @ViewBuilder content: () -> Content) {
        self.popRequest = popRequest
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            content
                .background {
                    StackBridge(popRequest: popRequest, bottomInset: FloatingTabBar.height + 8)
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
        }
    }
}

/// Reaches the stack's navigation controller for two things SwiftUI does not
/// offer here: a bottom inset that applies to every pushed screen (a
/// `safeAreaInset` outside the stack does not reach inside it), and popping
/// to the root (the screens push with view-destination links, so there is no
/// path to clear).
private struct StackBridge: UIViewControllerRepresentable {
    let popRequest: Int
    let bottomInset: CGFloat

    final class Controller: UIViewController {
        var bottomInset: CGFloat = 0
        var handledPopRequest = 0

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            applyInset()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            applyInset()
        }

        func applyInset() {
            guard let navigationController,
                  navigationController.additionalSafeAreaInsets.bottom != bottomInset else { return }
            navigationController.additionalSafeAreaInsets.bottom = bottomInset
        }
    }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.bottomInset = bottomInset
        controller.handledPopRequest = popRequest
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.bottomInset = bottomInset
        controller.applyInset()
        guard controller.handledPopRequest != popRequest else { return }
        controller.handledPopRequest = popRequest
        controller.navigationController?.popToRootViewController(animated: true)
    }
}
