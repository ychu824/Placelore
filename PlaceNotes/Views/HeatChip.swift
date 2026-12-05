import SwiftUI

struct HeatChip: View {
    let intensity: FlameIntensity

    var body: some View {
        if let palette = intensity.palette {
            HStack(spacing: 2) {
                Image(systemName: "flame.fill")
                    .accessibilityHidden(true)
                Text(intensity.label)
            }
            .font(.caption2.bold())
            .foregroundStyle(.theme(palette.text))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.theme(palette.fill), in: Capsule())
        }
    }
}
