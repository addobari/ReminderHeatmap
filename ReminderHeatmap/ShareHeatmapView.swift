import SwiftUI

// MARK: - Share Button

struct ShareHeatmapView: View {
    let yearDays: [HeatmapDay]
    let year: Int

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Menu {
            Button {
                shareHeatmap()
            } label: {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
            Button {
                copyHeatmapToPasteboard()
            } label: {
                Label("Copy as Image", systemImage: "doc.on.doc")
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
        } label: {
            Label("Share Heatmap", systemImage: "square.and.arrow.up")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Share or copy your heatmap")
        .accessibilityLabel("Share heatmap")
    }

    // MARK: - Rendering

    @MainActor
    private func renderHeatmapImage() -> NSImage? {
        let totalCompletions = yearDays.reduce(0) { $0 + $1.count }
        let shareView = HeatmapShareImage(
            yearDays: yearDays,
            year: year,
            totalCompletions: totalCompletions
        )

        let renderer = ImageRenderer(content: shareView)
        renderer.scale = 2.0

        guard let cgImage = renderer.cgImage else { return nil }

        return NSImage(cgImage: cgImage, size: NSSize(
            width: cgImage.width / 2,
            height: cgImage.height / 2
        ))
    }

    // MARK: - Actions

    @MainActor
    private func shareHeatmap() {
        guard let nsImage = renderHeatmapImage() else { return }

        guard let button = NSApp.keyWindow?.contentView?.hitTest(
            NSApp.keyWindow?.mouseLocationOutsideOfEventStream ?? .zero
        ) else {
            // Fallback: use pasteboard
            writeToPasteboard(nsImage)
            return
        }

        let picker = NSSharingServicePicker(items: [nsImage])
        picker.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    @MainActor
    private func copyHeatmapToPasteboard() {
        guard let nsImage = renderHeatmapImage() else { return }
        writeToPasteboard(nsImage)
    }

    @MainActor
    private func writeToPasteboard(_ image: NSImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }
}

// MARK: - Rendered Share Image

private struct HeatmapShareImage: View {
    let yearDays: [HeatmapDay]
    let year: Int
    let totalCompletions: Int

    private let scheme: ColorScheme = .dark

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack(alignment: .firstTextBaseline) {
                Text("Plotted")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("\(year, format: .number.grouping(.never))")
                    .font(.system(size: 22, weight: .light, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(totalCompletions)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(HeatmapTheme.accentGreen(for: scheme))
                + Text(" completions")
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            // Grid
            YearHeatmapGrid(days: yearDays, year: year)

            // Footer
            HStack {
                Spacer()
                Text("github.com/addobari/ReminderHeatmap")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(20)
        .background(Color(red: 0.08, green: 0.08, blue: 0.08))
        .environment(\.colorScheme, scheme)
        .frame(width: 640)
    }
}
