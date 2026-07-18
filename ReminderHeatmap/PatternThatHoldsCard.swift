import SwiftUI

struct PatternThatHoldsCard: View {
    let insight: PatternInsight
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pattern that holds")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            // Headline: trigger → outcome
            HStack(spacing: 6) {
                Text(insight.triggerName)
                    .font(.system(size: 15, weight: .semibold))
                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Text(insight.outcomeName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
                Spacer(minLength: 0)
            }
            .lineLimit(1)

            VStack(spacing: 6) {
                bar(label: "With", rate: insight.withRate, isAccent: true)
                bar(label: "Without", rate: insight.withoutRate, isAccent: false)
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    @ViewBuilder
    private func bar(label: String, rate: Double, isAccent: Bool) -> some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let muted = HeatmapTheme.emptyColor(for: colorScheme)
        let trackColor = HeatmapTheme.cardBackground(for: colorScheme).opacity(0.5)
        let fillColor: Color = isAccent ? green : muted
        let pctText = "\(Int((rate * 100).rounded()))%"

        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(trackColor)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(fillColor)
                        .frame(width: max(geo.size.width * CGFloat(rate), 4))
                }
            }
            .frame(height: 8)

            Text(pctText)
                .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(isAccent ? .primary : .secondary)
                .frame(width: 36, alignment: .trailing)
        }
    }
}
