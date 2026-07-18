import SwiftUI

struct SystemView: View {
    let system: SystemIntelligence
    let behavior: BehaviorIntelligence
    let milestones: [Milestone]

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                let activeMilestones = milestones.filter { !$0.isExpired && system.compoundingCurves[$0.id] != nil }
                let hasGrowth = !activeMilestones.isEmpty
                let hasConnections = (connectionsNarrative != nil)
                let hasOverview = !system.domains.isEmpty || system.capacity.activeTrackers > 0
                let hasAnyContent = hasOverview || hasGrowth || hasConnections

                // Page header — serif identity statement + balance ring
                pageHeader
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 18)

                if hasOverview {
                    sectionLabel("OVERVIEW")
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 8)

                    VStack(spacing: 10) {
                        if !system.domains.isEmpty {
                            domainsCard
                        }
                        capacityCard
                    }
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 24)
                }

                if hasGrowth {
                    sectionLabel("GROWTH")
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 8)

                    VStack(spacing: 10) {
                        ForEach(activeMilestones) { milestone in
                            if let curve = system.compoundingCurves[milestone.id] {
                                compoundingCard(milestone: milestone, curve: curve)
                            }
                        }
                    }
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 24)
                }

                if hasConnections, let connections = connectionsNarrative {
                    sectionLabel("PATTERNS")
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 8)

                    NarrativeCard(
                        icon: "link.circle.fill",
                        iconColor: HeatmapTheme.accentGreen(for: colorScheme),
                        title: "Your system at a glance",
                        subtitle: connections.subtitle,
                        bullets: connections.bullets,
                        accentColor: HeatmapTheme.accentGreen(for: colorScheme)
                    )
                    .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                    .padding(.bottom, 24)
                }

                if !hasAnyContent {
                    emptyState
                        .padding(.horizontal, HeatmapTheme.pageHorizontalPadding)
                        .padding(.bottom, 24)
                }
            }
            .padding(.top, HeatmapTheme.pageTopPadding)
            .padding(.bottom, 18)
        }
        .navigationTitle("")
    }

    // MARK: - Section label (matches Insights style)

    private func sectionLabel(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(.tertiary)
            Spacer()
        }
    }

    // MARK: - Page Header (serif identity + balance ring)

    private var pageHeader: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(behavior.identityStatement)
                    .font(HeatmapTheme.pageHeaderFont)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)

                Text(system.health.message)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            balanceRing
        }
    }

    private var balanceRing: some View {
        ZStack {
            Circle()
                .stroke(HeatmapTheme.emptyColor(for: colorScheme), lineWidth: 5)
                .frame(width: 60, height: 60)
            Circle()
                .trim(from: 0, to: system.health.balanceScore)
                .stroke(
                    balanceColor,
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .frame(width: 60, height: 60)
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: system.health.balanceScore)
            VStack(spacing: 0) {
                Text("\(Int(system.health.balanceScore * 100))")
                    .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.3), value: system.health.balanceScore)
                Text("balance")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .tracking(0.4)
            }
        }
        .help("System balance — how evenly your activity is spread across domains")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("System balance, \(Int(system.health.balanceScore * 100)) out of 100")
        .accessibilityHint("How evenly your activity is spread across domains")
    }

    private var balanceColor: Color {
        let s = system.health.balanceScore
        if s > 0.7 { return HeatmapTheme.accentGreen(for: colorScheme) }
        if s > 0.4 { return HeatmapTheme.accentWarm(for: colorScheme) }
        return .secondary
    }

    // MARK: - Domains Card

    private var domainsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("DOMAINS")
                    .font(HeatmapTheme.cardEyebrowFont)
                    .tracking(HeatmapTheme.cardEyebrowTracking)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("PAST 30 DAYS")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(.tertiary)
            }

            VStack(spacing: 9) {
                ForEach(system.domains.prefix(6)) { domain in
                    domainRow(domain)
                }
            }
        }
        .padding(HeatmapTheme.cardPadding)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    private func domainRow(_ domain: SystemIntelligence.Domain) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(ListColorPalette.color(for: domain.colorIndex))
                .frame(width: 7, height: 7)
            Text(domain.name)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .frame(width: 96, alignment: .leading)

            // Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(HeatmapTheme.emptyColor(for: colorScheme))
                    Capsule()
                        .fill(ListColorPalette.color(for: domain.colorIndex).opacity(0.85))
                        .frame(width: max(geo.size.width * (domain.sharePercentage / 100), 3))
                        .animation(.easeOut(duration: 0.3), value: domain.sharePercentage)
                }
            }
            .frame(height: 6)

            Text("\(Int(domain.sharePercentage))%")
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)

            // Trend
            trendBadge(domain.trendPercentage)
                .frame(width: 38, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func trendBadge(_ pct: Double) -> some View {
        if abs(pct) < 5 {
            Text("→")
                .font(.system(size: 10))
                .foregroundStyle(.quaternary)
        } else if pct > 0 {
            Text("↑\(Int(pct))%")
                .font(.system(size: 9, weight: .medium).monospacedDigit())
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
        } else {
            Text("↓\(Int(abs(pct)))%")
                .font(.system(size: 9, weight: .medium).monospacedDigit())
                .foregroundStyle(HeatmapTheme.accentWarm(for: colorScheme))
        }
    }

    // MARK: - Capacity Card

    private var capacityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("CAPACITY")
                    .font(HeatmapTheme.cardEyebrowFont)
                    .tracking(HeatmapTheme.cardEyebrowTracking)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(loadLabel.uppercased())
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(loadColor)
            }

            // Single interpretive sentence — replaces the old big-number triplet.
            Text(capacitySentence)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(capacitySentence)

            // Load bar with thresholds — kept as a visualization, not a number listing.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(HeatmapTheme.emptyColor(for: colorScheme))
                    Capsule()
                        .fill(loadColor)
                        .frame(width: geo.size.width * min(system.capacity.loadRatio / 1.3, 1.0))
                        .animation(.easeOut(duration: 0.3), value: system.capacity.loadRatio)

                    // 100% threshold tick
                    let oneHundredX = geo.size.width * (1.0 / 1.3)
                    Rectangle()
                        .fill(Color.primary.opacity(0.18))
                        .frame(width: 1, height: 8)
                        .position(x: oneHundredX, y: 4)
                }
            }
            .frame(height: 6)
            .accessibilityLabel("Load \(Int((system.capacity.loadRatio * 100).rounded())) percent of your healthy ceiling")
        }
        .padding(HeatmapTheme.cardPadding)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    /// Sentence form of capacity. Combines load state with the underlying
    /// counts so the user gets interpretation + concrete shape in one line.
    private var capacitySentence: String {
        let goals = system.capacity.activeGoals
        let habits = system.capacity.activeTrackers
        let daily = system.capacity.avgDailyCompletions

        let goalsPart: String? = goals > 0
            ? "\(goals) \(goals == 1 ? "goal" : "goals")"
            : nil
        let habitsPart: String? = habits > 0
            ? "\(habits) \(habits == 1 ? "habit" : "habits")"
            : nil
        let dailyPart: String? = daily >= 0.1
            ? "about \(String(format: "%.1f", daily)) a day"
            : nil

        let parts = [goalsPart, habitsPart, dailyPart].compactMap { $0 }
        let shape = parts.isEmpty ? "" : " — \(parts.joined(separator: ", "))."

        switch system.capacity.loadRatio {
        case ..<0.7:
            return parts.isEmpty
                ? "Light load — plenty of room to add."
                : "Light load\(shape)"
        case ..<1.0:
            return "Healthy load\(shape)"
        case ..<1.3:
            return "Heavy load\(shape)"
        default:
            return "Overloaded\(shape)"
        }
    }

    private var loadLabel: String {
        let r = system.capacity.loadRatio
        if r <= 0.7 { return "Light load" }
        if r <= 1.0 { return "Healthy" }
        if r <= 1.3 { return "Heavy load" }
        return "Overloaded"
    }

    private var loadColor: Color {
        let r = system.capacity.loadRatio
        if r <= 0.7 { return HeatmapTheme.accentGreen(for: colorScheme) }
        if r <= 1.0 { return HeatmapTheme.accentGreen(for: colorScheme) }
        if r <= 1.3 { return HeatmapTheme.accentWarm(for: colorScheme) }
        return HeatmapTheme.accentWarm(for: colorScheme)
    }

    // MARK: - Compounding Curve

    private static let weekFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()

    private func compoundingCard(milestone: Milestone, curve: [SystemIntelligence.CurvePoint]) -> some View {
        let maxVal = max(curve.map(\.cumulativeSessions).max() ?? 1, 1)
        let total = curve.last?.cumulativeSessions ?? 0
        let weekDelta: Int = {
            guard curve.count >= 2 else { return 0 }
            let last = curve.last!.cumulativeSessions
            let prev = curve[curve.count - 2].cumulativeSessions
            return last - prev
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(milestone.name)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    if weekDelta > 0 {
                        Text("+\(weekDelta) this wk")
                            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme))
                    }
                    Text("\(total) sessions")
                        .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            // Mini curve
            GeometryReader { geo in
                Path { path in
                    guard curve.count >= 2 else { return }
                    let stepX = geo.size.width / CGFloat(curve.count - 1)
                    let height = geo.size.height

                    for (i, point) in curve.enumerated() {
                        let x = CGFloat(i) * stepX
                        let y = height - (CGFloat(point.cumulativeSessions) / CGFloat(maxVal) * height)
                        if i == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(
                    HeatmapTheme.accentGreen(for: colorScheme),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                )

                // Fill under curve
                Path { path in
                    guard curve.count >= 2 else { return }
                    let stepX = geo.size.width / CGFloat(curve.count - 1)
                    let height = geo.size.height

                    path.move(to: CGPoint(x: 0, y: height))
                    for (i, point) in curve.enumerated() {
                        let x = CGFloat(i) * stepX
                        let y = height - (CGFloat(point.cumulativeSessions) / CGFloat(maxVal) * height)
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                    path.addLine(to: CGPoint(x: geo.size.width, y: height))
                    path.closeSubpath()
                }
                .fill(HeatmapTheme.accentGreen(for: colorScheme).opacity(0.10))
            }
            .frame(height: 56)

            // Date labels
            if let first = curve.first, let last = curve.last {
                HStack {
                    Text(Self.weekFormatter.string(from: first.weekStart))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.quaternary)
                    Spacer()
                    Text(Self.weekFormatter.string(from: last.weekStart))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.quaternary)
                }
            }
        }
        .padding(14)
        .background(HeatmapTheme.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius))
    }

    // MARK: - Empty state

    private var emptyState: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "circle.grid.cross")
                .font(.system(size: 16))
                .foregroundStyle(HeatmapTheme.accentGreen(for: colorScheme).opacity(0.7))
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Your system view is just getting started")
                    .font(.system(size: 13, weight: .medium))
                Text("Domains, capacity, and growth curves appear once you've logged a few weeks of completions across your reminder lists.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            HeatmapTheme.cardBackground(for: colorScheme),
            in: RoundedRectangle(cornerRadius: HeatmapTheme.cardRadius)
        )
    }

    // MARK: - Connections (narrative)

    private var connectionsNarrative: (subtitle: String, bullets: [NarrativeBullet])? {
        var bullets: [NarrativeBullet] = []

        if let keystone = behavior.keystoneHabit {
            bullets.append(
                NarrativeBullet(
                    icon: "key.fill",
                    iconColor: HeatmapTheme.accentWarm(for: colorScheme),
                    text: keystone.message
                )
            )
        }

        for corr in behavior.correlations.prefix(3) {
            bullets.append(
                NarrativeBullet(
                    icon: "link",
                    iconColor: HeatmapTheme.accentGreen(for: colorScheme),
                    text: corr.message
                )
            )
        }

        if let signal = behavior.sustainability {
            bullets.append(
                NarrativeBullet(
                    icon: signal.trend == .spiking ? "exclamationmark.triangle" : "arrow.down.right",
                    iconColor: signal.trend == .spiking
                        ? HeatmapTheme.accentWarm(for: colorScheme)
                        : HeatmapTheme.mutedText(for: colorScheme),
                    text: signal.message
                )
            )
        }

        guard !bullets.isEmpty else { return nil }

        let subtitle: String
        if behavior.keystoneHabit != nil {
            subtitle = "Patterns linking your habits together"
        } else if !behavior.correlations.isEmpty {
            subtitle = "How your behaviors reinforce each other"
        } else {
            subtitle = "Signals from your recent activity"
        }

        return (subtitle, bullets)
    }
}
