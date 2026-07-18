import SwiftUI

struct TrendSparklineCard: View {
    let insight: TrendInsight
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Trend")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(insight.headline)
                    .font(.system(size: 18, weight: .regular, design: .rounded).monospacedDigit())
                    .foregroundStyle(headlineColor)
            }

            Spacer(minLength: 12)

            sparkline
                .frame(width: 130, height: 40)
        }
        .padding(16)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    private var headlineColor: Color {
        switch insight.direction {
        case .up:     return HeatmapTheme.accentGreen(for: colorScheme)
        case .down:   return HeatmapTheme.accentWarm(for: colorScheme)
        case .steady: return .primary
        }
    }

    private var lineColor: Color {
        switch insight.direction {
        case .up:     return HeatmapTheme.accentGreen(for: colorScheme)
        case .down:   return HeatmapTheme.accentWarm(for: colorScheme)
        case .steady: return Color.primary.opacity(0.55)
        }
    }

    @ViewBuilder
    private var sparkline: some View {
        GeometryReader { geo in
            let values = insight.weeklyTotals.map(Double.init)
            let count = values.count
            if count >= 2 {
                let maxVal = max(values.max() ?? 1, 1)
                let stepX = geo.size.width / CGFloat(count - 1)
                let points: [CGPoint] = values.enumerated().map { (i, v) in
                    let x = CGFloat(i) * stepX
                    let y = geo.size.height - CGFloat(v / maxVal) * geo.size.height
                    return CGPoint(x: x, y: y)
                }

                // Faint area fill
                Path { p in
                    p.move(to: CGPoint(x: 0, y: geo.size.height))
                    for pt in points { p.addLine(to: pt) }
                    p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    p.closeSubpath()
                }
                .fill(lineColor.opacity(0.12))

                // Stroke
                Path { p in
                    p.move(to: points[0])
                    for pt in points.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(
                    lineColor,
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                )

                // End-cap dot
                Circle()
                    .fill(lineColor)
                    .frame(width: 5, height: 5)
                    .position(points.last ?? .zero)
            }
        }
    }
}
