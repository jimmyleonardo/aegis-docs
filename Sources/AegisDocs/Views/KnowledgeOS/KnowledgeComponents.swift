import SwiftUI

// MARK: - Shared building blocks for Knowledge OS screens

struct KOSCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.cardRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AegisDS.cardRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07))
            )
    }
}

struct KOSSectionHeader: View {
    let title: String
    let icon: String
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AegisDS.accent)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

struct KOSPill: View {
    let text: String
    var tint: Color = .secondary
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9.5, weight: .semibold)) }
            Text(text).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(tint.opacity(0.12)))
        .fixedSize()
    }
}

struct KOSStatTile: View {
    let title: String
    let value: String
    let caption: String
    let icon: String
    var tint: Color = AegisDS.accent
    var progress: Double? = nil

    var body: some View {
        KOSCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon).foregroundStyle(tint).font(.system(size: 13, weight: .semibold))
                    Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Spacer()
                }
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                // Always reserve the bar's space so all tiles share the same height.
                ProgressView(value: min(1, max(0, progress ?? 0)))
                    .tint(tint)
                    .controlSize(.small)
                    .opacity(progress == nil ? 0 : 1)
                Text(caption).font(.system(size: 11)).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
    }
}

struct KOSEmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 28)).foregroundStyle(.tertiary)
            Text(title).font(.headline)
            Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: 360)
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

struct KOSScreenHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 22, weight: .bold))
                Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

/// Segmented Auto / Review switch used in several screens.
struct HealModePicker: View {
    @Bindable var kos = KnowledgeOS.shared

    var body: some View {
        Picker("Heal mode", selection: $kos.healMode) {
            ForEach(HealMode.allCases) { m in
                Text(m.rawValue).tag(m)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 140)
        .help(kos.healMode.explanation)
    }
}

extension Date {
    var kosRelative: String {
        if abs(timeIntervalSinceNow) < 10 { return "just now" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: self, relativeTo: Date())
    }
}
