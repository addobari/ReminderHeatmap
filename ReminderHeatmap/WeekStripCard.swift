import SwiftUI

struct WeekStripCard: View {
    let result: WeekStripResult
    @Environment(\.colorScheme) private var colorScheme

    private let cellSize: CGFloat = 22
    private let cellSpacing: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This week")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            HStack(spacing: cellSpacing) {
                ForEach(result.cells) { cell in
                    cellView(cell)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: cellSpacing) {
                ForEach(result.cells) { cell in
                    Text(cell.weekdayShort)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(cell.isToday ? .primary : .tertiary)
                        .frame(width: cellSize, alignment: .center)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, -4)

            Text(captionString)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    private var captionString: String {
        if result.hasForecast {
            return "\(result.doneSoFar) done · \(result.forecastTotal) forecast"
        }
        return "\(result.doneSoFar) done"
    }

    @ViewBuilder
    private func cellView(_ cell: WeekStripResult.Cell) -> some View {
        let green = HeatmapTheme.accentGreen(for: colorScheme)
        let empty = HeatmapTheme.emptyColor(for: colorScheme)

        ZStack {
            if cell.isFuture {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(
                        Color.secondary.opacity(0.25),
                        style: StrokeStyle(lineWidth: 1, dash: [2, 2])
                    )
                    .frame(width: cellSize, height: cellSize)
            } else if cell.count > 0 {
                RoundedRectangle(cornerRadius: 5)
                    .fill(green)
                    .frame(width: cellSize, height: cellSize)
            } else {
                RoundedRectangle(cornerRadius: 5)
                    .fill(empty)
                    .frame(width: cellSize, height: cellSize)
            }

            if cell.isToday {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(green, lineWidth: 1.5)
                    .frame(width: cellSize, height: cellSize)
            }
        }
    }
}
