import SwiftUI

struct FloatingTabBar: View {
    static let height: CGFloat = 64

    /// Without a home indicator the bar would sit on the screen edge.
    static func lift(homeIndicator: CGFloat) -> CGFloat {
        homeIndicator > 0 ? 0 : 8
    }

    static func contentInset(homeIndicator: CGFloat) -> CGFloat {
        height + Theme.Spacing.small + lift(homeIndicator: homeIndicator)
    }

    let selection: AppTab
    let canCapture: Bool
    let onTap: (AppTab) -> Void
    let onCapture: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.cardGap) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    TabBarItem(tab: tab, isSelected: tab == selection) {
                        onTap(tab)
                    }
                }
            }
            .padding(6)
            .frame(height: Self.height)
            .background(.regularMaterial, in: Capsule())
            .overlay {
                Capsule().strokeBorder(Color.theme(.cardBorder), lineWidth: 1)
            }
            .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isTabBar)

            captureButton
        }
        // A tap that misses a button by a few points must not open the row
        // scrolling underneath. The margins beside the bar stay open: a back
        // swipe starts there.
        .background {
            TouchAbsorber()
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Spacing.screenMargin)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var captureButton: some View {
        Button(action: onCapture) {
            Image(systemName: "camera.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.theme(.onAccent))
                .frame(width: 56, height: 56)
                .background(.theme(.accent), in: Circle())
                .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(!canCapture)
        .opacity(canCapture ? 1 : 0.5)
        .accessibilityLabel("Capture photo")
    }
}

/// A plain view ends hit-testing where it is; a SwiftUI gesture on a clear
/// shape is not reported to UIKit the same way on every iOS version.
private struct TouchAbsorber: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        UIView()
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

private struct TabBarItem: View {
    let tab: AppTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(tab.title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.theme(isSelected ? .accent : .textSecondary))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    Capsule().fill(Color.theme(.fill))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(tab.title)
            } icon: {
                Image(systemName: tab.symbol)
            }
        }
    }
}
