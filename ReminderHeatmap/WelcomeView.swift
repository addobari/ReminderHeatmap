import SwiftUI
import EventKit

// MARK: - Welcome flow
//
// First-launch cinema. Three calm, editorial pages that share the
// register of the rest of the app: serif sentence-led hero, soft motion,
// no marketing voice. Avoids the generic SF-symbol + caption pattern.

struct WelcomeView: View {
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var manager: ReminderManager

    @State private var currentPage = 0
    @State private var isRequestingAccess = false
    /// Drives the page-1 hero heatmap staggered fade-in. Bumped each time
    /// we land on page 1 so navigating back replays the animation.
    @State private var heroAnimationToken = 0

    private let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            // Skip — quiet top-right.
            HStack {
                Spacer()
                Button {
                    finish()
                } label: {
                    Text("Skip")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Skip welcome")
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)

            Spacer(minLength: 12)

            // Page body — cross-faded so transitions feel quiet.
            ZStack {
                if currentPage == 0 { page1 }
                if currentPage == 1 { page2 }
                if currentPage == 2 { page3 }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.28), value: currentPage)

            Spacer(minLength: 12)

            // Step dots
            HStack(spacing: 8) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Circle()
                        .fill(index == currentPage
                            ? HeatmapTheme.accentGreen(for: colorScheme)
                            : HeatmapTheme.emptyColor(for: colorScheme))
                        .frame(width: 7, height: 7)
                        .animation(.easeOut(duration: 0.2), value: currentPage)
                }
            }
            .padding(.bottom, 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(currentPage + 1) of \(pageCount)")

            primaryButton
                .padding(.horizontal, 40)
                .padding(.bottom, 28)
        }
        .frame(width: 480, height: 540)
        .background(HeatmapTheme.cardBackground(for: colorScheme))
        .onAppear { if currentPage == 0 { heroAnimationToken += 1 } }
    }

    // MARK: - Page 1: hero

    /// First-impression page. Mini animated heatmap stands in for the
    /// product, with a serif sentence that names what Plotted does.
    private var page1: some View {
        VStack(alignment: .leading, spacing: 22) {
            MiniHeatmapHero(token: heroAnimationToken)
                .frame(height: 96)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text("A year of small wins, plotted.")
                    .font(.system(size: 26, weight: .regular, design: .serif))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Plotted reads your completed Apple Reminders and shows you the rhythm underneath — one quiet surface, no signup.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Page 2: access + privacy

    /// Permission page. Leads with the privacy promise so the access ask
    /// reads as a calm consequence, not a demand.
    private var page2: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Nothing leaves your Mac.")
                .font(.system(size: 26, weight: .regular, design: .serif))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 14) {
                privacyBullet(
                    icon: "lock.shield.fill",
                    text: "Plotted reads your reminders locally. No accounts, no servers, no analytics."
                )
                privacyBullet(
                    icon: "icloud.slash",
                    text: "Your data stays on this Mac unless you turn on iCloud sync yourself."
                )
                privacyBullet(
                    icon: "checkmark.seal.fill",
                    text: "macOS will ask you to allow access on the next screen — that's the only ask."
                )
            }
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func privacyBullet(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme).opacity(0.85))
                .frame(width: 18, alignment: .center)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.primary.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Page 3: surfaces

    /// Final page. Tells the user where Plotted shows up in their day so
    /// the app doesn't feel like one window they have to remember to open.
    private var page3: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("It shows up wherever you are.")
                .font(.system(size: 26, weight: .regular, design: .serif))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 14) {
                surfaceBullet(
                    icon: "menubar.rectangle",
                    title: "In your menu bar",
                    detail: "A live glance at today's count and streak."
                )
                surfaceBullet(
                    icon: "macwindow.on.rectangle",
                    title: "On your desktop",
                    detail: "Add the Plotted widget for a calm progress view."
                )
                surfaceBullet(
                    icon: "bolt.fill",
                    title: "In Shortcuts and Focus",
                    detail: "Complete reminders, run weekly reviews, hush nudges during Focus."
                )
            }
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func surfaceBullet(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
                .frame(width: 22, alignment: .center)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Primary CTA

    @ViewBuilder
    private var primaryButton: some View {
        if currentPage == 1 {
            // Access page: explicit consent flow.
            // Deployment target is macOS 14.0; .authorized is never returned —
            // .fullAccess covers the granted state.
            switch manager.remindersAuthorizationStatus {
            case .fullAccess:
                ctaButton(label: "Continue", action: advance)
            case .denied, .restricted:
                ctaButton(label: "Open System Settings") {
                    ReminderManager.openRemindersPrivacySettings()
                }
            default:
                ctaButton(
                    label: isRequestingAccess ? "Requesting…" : "Grant access",
                    isDisabled: isRequestingAccess
                ) {
                    Task {
                        isRequestingAccess = true
                        await manager.requestAccess()
                        isRequestingAccess = false
                        if manager.remindersAuthorizationStatus == .fullAccess {
                            advance()
                        }
                    }
                }
            }
        } else {
            ctaButton(
                label: currentPage < pageCount - 1 ? "Continue" : "Open Plotted",
                action: advance
            )
        }
    }

    private func ctaButton(label: String, isDisabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    HeatmapTheme.accentGreen(for: colorScheme).opacity(isDisabled ? 0.6 : 1.0),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .keyboardShortcut(.defaultAction)
    }

    private func advance() {
        if currentPage < pageCount - 1 {
            withAnimation(.easeInOut(duration: 0.28)) {
                currentPage += 1
                if currentPage == 0 { heroAnimationToken += 1 }
            }
        } else {
            finish()
        }
    }

    private func finish() {
        hasSeenWelcome = true
        dismiss()
    }
}

// MARK: - Mini Heatmap Hero

/// Small 7×12 contribution-grid that mimics the real heatmap. Cells
/// fade in with a staggered cascade so the first thing the user sees
/// is the product's signature shape coming to life — no SF symbol.
private struct MiniHeatmapHero: View {
    let token: Int

    @Environment(\.colorScheme) private var colorScheme
    @State private var revealedCount: Int = 0

    private let rows = 7
    private let columns = 12

    /// Deterministic "intensity" 0…4 for each cell. Hand-tuned so the
    /// shape reads as a real-looking activity year, not noise.
    private static let intensities: [Int] = {
        // 7 rows × 12 cols, row-major. Values 0…4.
        let raw = """
        0 1 0 2 1 0 1 0 3 2 1 0
        1 2 3 2 1 2 3 4 2 3 4 3
        0 1 2 3 4 3 2 1 0 2 3 2
        2 3 4 3 2 3 4 3 2 1 2 3
        0 1 0 2 3 4 3 2 1 2 1 2
        1 0 2 3 2 1 0 1 2 3 2 1
        0 0 1 2 1 0 1 0 1 2 1 0
        """
        return raw.split(whereSeparator: { $0.isWhitespace }).map { Int($0) ?? 0 }
    }()

    var body: some View {
        let cellSize: CGFloat = 10
        let cellSpacing: CGFloat = 3

        HStack(spacing: cellSpacing) {
            ForEach(0..<columns, id: \.self) { col in
                VStack(spacing: cellSpacing) {
                    ForEach(0..<rows, id: \.self) { row in
                        let index = col * rows + row
                        let intensity = Self.intensities[safe: index] ?? 0
                        let revealed = index < revealedCount

                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(HeatmapTheme.levelColors(for: colorScheme)[intensity])
                            .frame(width: cellSize, height: cellSize)
                            .scaleEffect(revealed ? 1.0 : 0.6)
                            .opacity(revealed ? 1.0 : 0.0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .onChange(of: token) { _, _ in animate() }
        .onAppear { animate() }
    }

    private func animate() {
        revealedCount = 0
        let total = rows * columns
        for i in 0..<total {
            let delay = Double(i) * 0.012
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    if revealedCount < total { revealedCount = i + 1 }
                }
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
