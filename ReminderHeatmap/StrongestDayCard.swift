import SwiftUI

struct StrongestDayCard: View {
    let insight: StrongestDayInsight
    @Environment(\.colorScheme) private var colorScheme

    private let labels = ["M", "T", "W", "T", "F", "S", "S"]
    private let order  = [2, 3, 4, 5, 6, 7, 1]   // Mon..Sun → Calendar weekday

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Strongest day")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(insight.name)
                    .font(.system(size: 18, weight: .regular, design: .rounded))
                    .foregroundStyle(.primary)
            }

            Spacer(minLength: 12)

            bars
                .frame(width: 150, height: 44)
        }
        .padding(16)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    @ViewBuilder
    private var bars: some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let muted = HeatmapTheme.emptyColor(for: colorScheme)
        let maxVal = max(insight.barsMonSun.max() ?? 1, 0.1)

        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let v = insight.barsMonSun[i]
                    let h = max(CGFloat(v / maxVal) * 32, 2)
                    let isStrongest = order[i] == insight.weekday
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isStrongest ? green : muted)
                        .frame(width: 12, height: h)
                }
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let isStrongest = order[i] == insight.weekday
                    Text(labels[i])
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(isStrongest ? .primary : .tertiary)
                        .frame(width: 12)
                }
            }
        }
    }
}
