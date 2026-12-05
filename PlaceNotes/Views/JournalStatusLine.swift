import SwiftUI

/// The date and the tracking status, as the first thing in each Journal
/// mode's scroll view, so they give their room back on scroll.
struct JournalStatusLine: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var showTrackingSheet = false
    @State private var today = Date()

    var body: some View {
        LineOrStack(spacing: Theme.Spacing.cardGap) {
            Text(DateText.weekdayAndDay(today))
                .font(.subheadline)
                .foregroundStyle(.theme(.textSecondary))
            TrackingChip { showTrackingSheet = true }
        }
        // The chip stops growing here, and the date beside it with it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Stacked, the date is the first thing under the bar and would
        // touch its edge.
        .padding(.top, Theme.Spacing.small / 2)
        .sheet(isPresented: $showTrackingSheet) {
            TrackingSheet()
        }
        // The date moves at midnight and while the app is away. Neither
        // needs a timer running behind another tab.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            today = Date()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                today = Date()
            }
        }
        .onReturnToScreen {
            today = Date()
        }
    }
}

/// The first view at the leading edge and the last at the trailing one, on
/// one line; one above the other when the line cannot hold them.
/// `ViewThatFits` decides the same but builds every candidate, and each
/// tracking chip observes the tracker.
private struct LineOrStack: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? lineWidth(of: ideal)
        if lineWidth(of: ideal) <= width {
            return CGSize(width: width, height: ideal.map(\.height).max() ?? 0)
        }
        let stacked = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
        return CGSize(width: width, height: stacked.reduce(0) { $0 + $1.height })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        guard lineWidth(of: ideal) <= bounds.width else {
            var y = bounds.minY
            for subview in subviews {
                let column = ProposedViewSize(width: bounds.width, height: nil)
                subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: column)
                y += subview.sizeThatFits(column).height
            }
            return
        }
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let isTrailing = index > 0 && index == subviews.count - 1
            subview.place(
                at: CGPoint(x: isTrailing ? bounds.maxX - ideal[index].width : x, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(ideal[index])
            )
            x += ideal[index].width + spacing
        }
    }

    private func lineWidth(of sizes: [CGSize]) -> CGFloat {
        sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, sizes.count - 1))
    }
}
