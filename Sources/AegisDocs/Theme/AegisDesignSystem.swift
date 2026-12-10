import SwiftUI

/// Single source of truth for AegisDocs spacing, sizing, corner radii, and button styles.
enum AegisDS {
    // Brand
    static let accent = Color(red: 0.54, green: 0.42, blue: 0.98)
    static let accentDark = Color(red: 0.42, green: 0.34, blue: 0.92)

    // Unified Geometry
    static let buttonHeight: CGFloat = 34
    static let controlRadius: CGFloat = 9
    static let cardRadius: CGFloat = 12
    static let cardPadding: CGFloat = 16

    // Unified Layout Padding
    static let pageHorizontal: CGFloat = 28
    static let pageVertical: CGFloat = 24
    static let topBarHeight: CGFloat = 56
    static let topBarHorizontal: CGFloat = 28
    static let sectionSpacing: CGFloat = 20
    static let gridSpacing: CGFloat = 14

    // Surfaces
    static var cardFill: Color { Color.primary.opacity(0.04) }
    static var cardBorder: Color { Color.primary.opacity(0.08) }
    static var subtleFill: Color { Color.primary.opacity(0.06) }
}

// MARK: - Unified Page Header (Exact 56pt Top Bar Across Library, Graph, Blueprints, Canvas)

struct AegisPageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold))
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    actions()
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
    var tint: Color = AegisDS.accent
    let action: () -> Void

    var body: some View {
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
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(isSelected ? tint : AegisDS.subtleFill)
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
    var tint: Color = AegisDS.accent
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: AegisDS.buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                    .fill(tint.opacity(configuration.isPressed ? 0.82 : 1.0))
            )
            .contentShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
    }
}

struct AegisSecondaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: AegisDS.buttonHeight)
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
