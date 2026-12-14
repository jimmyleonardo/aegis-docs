import AppKit
import Observation
import SwiftUI

struct AccentColorPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let hex: String

    var color: Color { Color(hex: hex) ?? Color(red: 0.54, green: 0.42, blue: 0.98) }

    static let presets: [AccentColorPreset] = [
        AccentColorPreset(id: "violet", name: "Obsidian Violet", hex: "#8A6BFA"),
        AccentColorPreset(id: "blue", name: "Electric Blue", hex: "#3B82F6"),
        AccentColorPreset(id: "teal", name: "Emerald Teal", hex: "#10B981"),
        AccentColorPreset(id: "cyan", name: "Sky Cyan", hex: "#06B6D4"),
        AccentColorPreset(id: "amber", name: "Warm Amber", hex: "#F59E0B"),
        AccentColorPreset(id: "rose", name: "Rose Pink", hex: "#EC4899"),
        AccentColorPreset(id: "crimson", name: "Crimson Red", hex: "#EF4444"),
        AccentColorPreset(id: "indigo", name: "Deep Indigo", hex: "#6366F1")
    ]
}

@Observable
@MainActor
final class AegisThemeManager {
    static let shared = AegisThemeManager()

    var accentHex: String {
        didSet {
            UserDefaults.standard.set(accentHex, forKey: "AegisDocs.accentHex")
        }
    }

    var accentColor: Color {
        Color(hex: accentHex) ?? Color(red: 0.54, green: 0.42, blue: 0.98)
    }

    private init() {
        self.accentHex = UserDefaults.standard.string(forKey: "AegisDocs.accentHex") ?? "#8A6BFA"
    }

    func setCustomColor(_ color: Color) {
        if let hex = color.toHexString() {
            accentHex = hex
        }
    }
}

extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String? {
        guard let nsColor = NSColor(self).usingColorSpace(.deviceRGB) else { return nil }
        let r = Int((nsColor.redComponent * 255.0).rounded())
        let g = Int((nsColor.greenComponent * 255.0).rounded())
        let b = Int((nsColor.blueComponent * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

/// Single source of truth for AegisDocs spacing, sizing, corner radii, and button styles.
enum AegisDS {
    // Dynamic Brand Accent (live-updated from Settings!)
    @MainActor static var accent: Color { AegisThemeManager.shared.accentColor }
    @MainActor static var accentDark: Color { AegisThemeManager.shared.accentColor.opacity(0.84) }

    // Unified Geometry (Noura-inspired soft, airy, calm proportions)
    static let buttonHeight: CGFloat = 34
    static let controlRadius: CGFloat = 10
    static let cardRadius: CGFloat = 15
    static let cardPadding: CGFloat = 18

    // Unified Layout Padding & Reading Widths
    static let pageHorizontal: CGFloat = 36
    static let pageVertical: CGFloat = 28
    static let topBarHeight: CGFloat = 60
    static let topBarHorizontal: CGFloat = 32
    static let sectionSpacing: CGFloat = 24
    static let gridSpacing: CGFloat = 16
    static let contentMaxWidth: CGFloat = 1120
    static let readingMaxWidth: CGFloat = 740

    // Surfaces (soft Noura/Linear hairline borders & airy cards)
    static var cardFill: Color { Color.primary.opacity(0.028) }
    static var cardHoverFill: Color { Color.primary.opacity(0.052) }
    static var cardBorder: Color { Color.primary.opacity(0.075) }
    static var cardHoverBorder: Color { Color.primary.opacity(0.15) }
    static var subtleFill: Color { Color.primary.opacity(0.055) }
}

/// Smooth hover elevation & hairline border highlight for clickable cards & rows.
struct AegisHoverCardModifier: ViewModifier {
    var cornerRadius: CGFloat = AegisDS.cardRadius
    @State private var isHovered: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(isHovered ? AegisDS.cardHoverFill : AegisDS.cardFill)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(isHovered ? AegisDS.cardHoverBorder : AegisDS.cardBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(isHovered ? 0.07 : 0.0), radius: 10, y: 4)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

extension View {
    func aegisHoverCard(cornerRadius: CGFloat = AegisDS.cardRadius) -> some View {
        modifier(AegisHoverCardModifier(cornerRadius: cornerRadius))
    }
}

/// Unified modern 34pt Noura/Linear TextField style (replaces legacy 22pt macOS .roundedBorder everywhere).
struct AegisTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: AegisDS.buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(Color(nsColor: .textBackgroundColor).opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .stroke(AegisDS.cardBorder, lineWidth: 1)
            )
    }
}

/// Noura-style Modular Workspace Toggles: turn spaces & plugins ON/OFF cleanly without deleting any data.
@Observable
@MainActor
final class WorkspaceModulesManager {
    static let shared = WorkspaceModulesManager()

    var showGraph: Bool {
        didSet { UserDefaults.standard.set(showGraph, forKey: "AegisDocs.mod.graph") }
    }
    var showBlueprints: Bool {
        didSet { UserDefaults.standard.set(showBlueprints, forKey: "AegisDocs.mod.blueprints") }
    }
    var showCanvas: Bool {
        didSet { UserDefaults.standard.set(showCanvas, forKey: "AegisDocs.mod.canvas") }
    }
    var showPlanner: Bool {
        didSet { UserDefaults.standard.set(showPlanner, forKey: "AegisDocs.mod.planner") }
    }
    var enableAILibrarian: Bool {
        didSet { UserDefaults.standard.set(enableAILibrarian, forKey: "AegisDocs.mod.ai") }
    }
    var enableVoiceDictation: Bool {
        didSet { UserDefaults.standard.set(enableVoiceDictation, forKey: "AegisDocs.mod.voice") }
    }

    private init() {
        let ud = UserDefaults.standard
        showGraph = ud.object(forKey: "AegisDocs.mod.graph") as? Bool ?? true
        showBlueprints = ud.object(forKey: "AegisDocs.mod.blueprints") as? Bool ?? true
        showCanvas = ud.object(forKey: "AegisDocs.mod.canvas") as? Bool ?? true
        showPlanner = ud.object(forKey: "AegisDocs.mod.planner") as? Bool ?? true
        enableAILibrarian = ud.object(forKey: "AegisDocs.mod.ai") as? Bool ?? true
        enableVoiceDictation = ud.object(forKey: "AegisDocs.mod.voice") as? Bool ?? true
    }
}

// MARK: - Unified Page Header (Exact 56pt Top Bar Across Library, Graph, Blueprints, Canvas)

struct AegisPageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 17.5, weight: .bold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(minWidth: 120, alignment: .leading)
                .layoutPriority(1)

                Spacer(minLength: 8)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        actions()
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            actions()
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(.horizontal, AegisDS.topBarHorizontal)
            .frame(height: AegisDS.topBarHeight)
            .background(.bar)

            Divider().opacity(0.55)
        }
    }
}

// MARK: - Unified Filter Pill (Exact 34pt Height & 9pt Radius Across Library & Graph)

struct AegisFilterPillButton: View {
    let title: String
    var dotColor: Color? = nil
    var count: Int? = nil
    let isSelected: Bool
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        let resolvedTint = tint ?? AegisThemeManager.shared.accentColor
        Button(action: action) {
            HStack(spacing: 6) {
                if let dotColor {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(.system(size: 11, design: .monospaced))
                        .opacity(isSelected ? 0.85 : 0.6)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: AegisDS.buttonHeight)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(isSelected ? resolvedTint : AegisDS.subtleFill)
            )
            .foregroundStyle(isSelected ? .white : .primary)
            .contentShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Unified Zoom Control (Identical on Graph & Canvas)

struct AegisZoomControl: View {
    @Binding var zoomScale: CGFloat
    var minZoom: CGFloat = 0.4
    var maxZoom: CGFloat = 2.4
    let onReset: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button {
                zoomScale = max(minZoom, zoomScale - 0.15)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 32, height: AegisDS.buttonHeight)
            }
            .buttonStyle(.plain)

            Text("\(Int(zoomScale * 100))%")
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 46)

            Button {
                zoomScale = min(maxZoom, zoomScale + 0.15)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 32, height: AegisDS.buttonHeight)
            }
            .buttonStyle(.plain)

            Divider().frame(height: 16).opacity(0.4)

            Button(action: onReset) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 32, height: AegisDS.buttonHeight)
            }
            .buttonStyle(.plain)
            .help("Reset Zoom & Center")
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 4)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }
}

// MARK: - Unified Button Styles (Exact 34pt Height Everywhere)

struct AegisPrimaryButtonStyle: ButtonStyle {
    var tint: Color? = nil
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let resolvedTint = tint ?? AegisThemeManager.shared.accentColor
        return configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: AegisDS.buttonHeight)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(resolvedTint.opacity(configuration.isPressed ? 0.82 : 1.0))
            )
            .contentShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
    }
}

struct AegisSecondaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: AegisDS.buttonHeight)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.12 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .stroke(Color.primary.opacity(0.09), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
    }
}

struct AegisIconButtonStyle: ButtonStyle {
    var tint: Color = .primary
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let fg: Color = isDestructive ? .red : tint
        let bg: Color = isDestructive
            ? Color.red.opacity(configuration.isPressed ? 0.18 : 0.10)
            : Color.primary.opacity(configuration.isPressed ? 0.12 : 0.07)

        return configuration.label
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(fg)
            .frame(width: AegisDS.buttonHeight, height: AegisDS.buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .stroke(isDestructive ? Color.red.opacity(0.22) : Color.primary.opacity(0.09), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
    }
}
