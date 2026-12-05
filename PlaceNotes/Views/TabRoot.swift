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
                    StackBridge(popRequest: popRequest)
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
        }
    }
}

/// Reaches the stack's navigation controller for what SwiftUI does not offer
/// here: a bottom inset that applies to every pushed screen (a
/// `safeAreaInset` outside the stack does not reach inside it), popping to
/// the root (the screens push with view-destination links, so there is no
/// path to clear), and scrolling the root back to its top.
private struct StackBridge: UIViewControllerRepresentable {
    let popRequest: Int

    final class Controller: UIViewController {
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

        override func viewSafeAreaInsetsDidChange() {
            super.viewSafeAreaInsetsDidChange()
            applyInset()
        }

        func applyInset() {
            guard let navigationController, let window = navigationController.viewIfLoaded?.window else { return }
            let inset = FloatingTabBar.contentInset(homeIndicator: window.safeAreaInsets.bottom)
            guard navigationController.additionalSafeAreaInsets.bottom != inset else { return }
            navigationController.additionalSafeAreaInsets.bottom = inset
        }

        func returnToStart() {
            guard let navigationController else { return }
            if navigationController.viewControllers.count > 1 {
                navigationController.popToRootViewController(animated: true)
            } else if let root = navigationController.viewControllers.first?.viewIfLoaded,
                      let scrollView = Self.verticalScrollView(in: root) {
                let top = CGPoint(x: scrollView.contentOffset.x, y: -scrollView.adjustedContentInset.top)
                scrollView.setContentOffset(top, animated: true)
            }
        }

        /// Kept-alive modes of one screen stay in the hierarchy at zero
        /// alpha, and a filter bar scrolls sideways: neither is the list the
        /// person is looking at.
        private static func verticalScrollView(in view: UIView) -> UIScrollView? {
            guard !view.isHidden, view.alpha > 0 else { return nil }
            if let scrollView = view as? UIScrollView,
               scrollView.contentSize.height > scrollView.bounds.height {
                return scrollView
            }
            for subview in view.subviews {
                if let scrollView = verticalScrollView(in: subview) {
                    return scrollView
                }
            }
            return nil
        }
    }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.handledPopRequest = popRequest
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.applyInset()
        guard controller.handledPopRequest != popRequest else { return }
        controller.handledPopRequest = popRequest
        // Popping changes the stack's state, which SwiftUI does not allow in
        // the middle of the view update this call is part of.
        DispatchQueue.main.async { [weak controller] in
            controller?.returnToStart()
        }
    }
}
