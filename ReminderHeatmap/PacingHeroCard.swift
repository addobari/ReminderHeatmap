import SwiftUI

struct PacingHeroCard: View {
    let result: PacingResult
    @Environment(\.colorScheme) private var colorScheme

    private let chartHeight: CGFloat = 96
    private let hourStart: Int = 6
    private let hourEnd: Int = 23   // inclusive

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Tiny eyebrow: TODAY · WEDNESDAY
            HStack(spacing: 6) {
                Text("TODAY")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.tertiary)
                Text("·")
                    .font(.system(size: 10))
                    .foregroundStyle(.quaternary)
                Text(result.weekdayName.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            }

            headerRow

            if result.isInsufficient {
                insufficientBody
            } else {
                chart
                    .frame(height: chartHeight)

                hourLabels

                legendRow
            }
        }
        .padding(16)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(result.state.label)
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .foregroundStyle(stateColor)
                Text(stateSubtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if !result.isInsufficient {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(result.projectedQ25)–\(result.projectedQ75)")
                        .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text("PROJECTED")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var stateSubtitle: String {
        let day = result.weekdayName
        switch result.state {
        case .strong:       return "Ahead of a typical \(day)"
        case .onPace:       return "Right where a typical \(day) lands"
        case .quiet:        return "Quiet start — plenty of day left"
        case .behind:       return "Slower than a typical \(day)"
        case .insufficient: return "Building your \(day) pattern"
        }
    }

    // MARK: - Insufficient state

    private var insufficientBody: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "hourglass")
                .font(.system(size: 14))
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Not enough \(result.weekdayName)s yet")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                Text("Pacing turns on after a few weeks of completions on this weekday.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Legend

    private var legendRow: some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        return HStack(spacing: 14) {
            legendItem(swatch: AnyView(
                Capsule().fill(green).frame(width: 12, height: 2)
            ), label: "you")

            legendItem(swatch: AnyView(
                ZStack {
                    Capsule().fill(Color.primary.opacity(0.25)).frame(width: 12, height: 1)
                }
                .overlay(
                    HStack(spacing: 1) {
                        Capsule().fill(Color.primary.opacity(0.35)).frame(width: 3, height: 1)
                        Capsule().fill(Color.clear).frame(width: 2, height: 1)
                        Capsule().fill(Color.primary.opacity(0.35)).frame(width: 3, height: 1)
                        Capsule().fill(Color.clear).frame(width: 2, height: 1)
                        Capsule().fill(Color.primary.opacity(0.35)).frame(width: 2, height: 1)
                    }
                )
                .frame(width: 12)
            ), label: "\(result.weekdayName) typical")

            legendItem(swatch: AnyView(
                RoundedRectangle(cornerRadius: 1)
                    .fill(green.opacity(0.18))
                    .frame(width: 12, height: 6)
            ), label: "usual range")

            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private func legendItem(swatch: AnyView, label: String) -> some View {
        HStack(spacing: 5) {
            swatch
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
    }

    private var stateColor: Color {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let warm = HeatmapTheme.accentWarm(for: colorScheme)
        switch result.state {
        case .strong:       return green
        case .onPace:       return .primary
        case .quiet:        return .secondary
        case .behind:       return warm
        case .insufficient: return .secondary
        }
    }

    // MARK: - Chart

    private var chart: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let hours = hourEnd - hourStart + 1
            let stepX = width / CGFloat(hours - 1)

            // Domain: typical cumulative (median) — used for max scaling.
            let maxValue = max(
                result.typicalCumulativeQ75.last ?? 1,
                Double(result.yourCumulativeByHour.last ?? 0),
                1
            )

            ZStack(alignment: .topLeading) {
                // Reference band: typical IQR fill (q25 → q75)
                referenceBand(
                    width: width,
                    height: height,
                    stepX: stepX,
                    maxValue: maxValue
                )

                // Typical median line
                typicalMedianLine(
                    width: width,
                    height: height,
                    stepX: stepX,
                    maxValue: maxValue
                )

                // Your cumulative line
                yourLine(
                    width: width,
                    height: height,
                    stepX: stepX,
                    maxValue: maxValue
                )

                // "Now" marker
                nowMarker(
                    width: width,
                    height: height,
                    stepX: stepX
                )
            }
        }
    }

    @ViewBuilder
    private func referenceBand(
        width: CGFloat, height: CGFloat, stepX: CGFloat, maxValue: Double
    ) -> some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let q25 = sliceForChart(result.typicalCumulativeQ25)
        let q75 = sliceForChart(result.typicalCumulativeQ75)

        Path { path in
            guard q25.count == q75.count, !q25.isEmpty else { return }
            // Top edge: q75
            path.move(to: pointFor(value: q75[0], hourIndex: 0, height: height, stepX: stepX, maxValue: maxValue))
            for i in 1..<q75.count {
                path.addLine(to: pointFor(value: q75[i], hourIndex: i, height: height, stepX: stepX, maxValue: maxValue))
            }
            // Bottom edge: q25, reversed
            for i in stride(from: q25.count - 1, through: 0, by: -1) {
                path.addLine(to: pointFor(value: q25[i], hourIndex: i, height: height, stepX: stepX, maxValue: maxValue))
            }
            path.closeSubpath()
        }
        .fill(green.opacity(0.10))
    }

    @ViewBuilder
    private func typicalMedianLine(
        width: CGFloat, height: CGFloat, stepX: CGFloat, maxValue: Double
    ) -> some View {
        let typical = sliceForChart(result.typicalCumulative)
        Path { path in
            guard !typical.isEmpty else { return }
            path.move(to: pointFor(value: typical[0], hourIndex: 0, height: height, stepX: stepX, maxValue: maxValue))
            for i in 1..<typical.count {
                path.addLine(to: pointFor(value: typical[i], hourIndex: i, height: height, stepX: stepX, maxValue: maxValue))
            }
        }
        .stroke(
            Color.primary.opacity(0.25),
            style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round, dash: [3, 3])
        )
    }

    @ViewBuilder
    private func yourLine(
        width: CGFloat, height: CGFloat, stepX: CGFloat, maxValue: Double
    ) -> some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let your = sliceForChart(result.yourCumulativeByHour.map(Double.init))
        // Only draw line up to currentHour (inclusive).
        let cutoff = min(max(0, result.currentHour - hourStart), your.count - 1)
        let visibleCount = max(cutoff + 1, 1)

        Path { path in
            guard visibleCount >= 1 else { return }
            path.move(to: pointFor(value: your[0], hourIndex: 0, height: height, stepX: stepX, maxValue: maxValue))
            for i in 1..<visibleCount {
                path.addLine(to: pointFor(value: your[i], hourIndex: i, height: height, stepX: stepX, maxValue: maxValue))
            }
        }
        .stroke(
            green,
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
        )

        // Dot at "now"
        let dotPoint = pointFor(value: your[cutoff], hourIndex: cutoff, height: height, stepX: stepX, maxValue: maxValue)
        Circle()
            .fill(green)
            .frame(width: 7, height: 7)
            .position(dotPoint)
    }

    @ViewBuilder
    private func nowMarker(width: CGFloat, height: CGFloat, stepX: CGFloat) -> some View {
        let i = max(0, result.currentHour - hourStart)
        let inRange = i >= 0 && i < (hourEnd - hourStart + 1)
        if inRange {
            let x = CGFloat(i) * stepX
            Path { p in
                p.move(to: CGPoint(x: x, y: 0))
                p.addLine(to: CGPoint(x: x, y: height))
            }
            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
        }
    }

    // MARK: - Hour labels

    private var hourLabels: some View {
        let stops: [Int] = [6, 9, 12, 15, 18, 21]
        let total = hourEnd - hourStart + 1
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                ForEach(stops, id: \.self) { h in
                    let i = h - hourStart
                    let frac = CGFloat(i) / CGFloat(total - 1)
                    let x = frac * geo.size.width
                    Text(label(for: h))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .position(x: x, y: 6)
                }
            }
        }
        .frame(height: 12)
    }

    private func label(for hour: Int) -> String {
        switch hour {
        case 0:  return "12a"
        case 12: return "12p"
        case let h where h < 12: return "\(h)a"
        default: return "\(hour - 12)p"
        }
    }

    // MARK: - Helpers

    /// Returns the values trimmed to [hourStart, hourEnd].
    private func sliceForChart(_ values: [Double]) -> [Double] {
        guard values.count == 24 else { return [] }
        return Array(values[hourStart...hourEnd])
    }

    private func pointFor(value: Double, hourIndex: Int, height: CGFloat, stepX: CGFloat, maxValue: Double) -> CGPoint {
        let x = CGFloat(hourIndex) * stepX
        let y = height - CGFloat(value / maxValue) * height
        return CGPoint(x: x, y: y)
    }
}
