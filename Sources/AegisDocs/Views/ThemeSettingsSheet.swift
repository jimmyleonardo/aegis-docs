import SwiftUI

struct ThemeSettingsSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var customColor: Color = AegisThemeManager.shared.accentColor

    var body: some View {
        let theme = AegisThemeManager.shared

        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "paintbrush.pointed")
                    .font(.title3)
                    .foregroundStyle(theme.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Appearance & Button Colors")
                        .font(.headline)
                    Text("Customize theme mode and primary accent color across AegisDocs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 60)
            .background(.bar)

            Divider().opacity(0.55)

            VStack(alignment: .leading, spacing: 22) {
                // 1. Light / Dark / System
                VStack(alignment: .leading, spacing: 10) {
                    Text("THEME MODE")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        ForEach(AppThemeMode.allCases) { mode in
                            let selected = store.themeMode == mode
                            Button {
                                store.setThemeMode(mode)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: mode.systemImage)
                                        .font(.system(size: 14))
                                    Text(mode.displayName)
                                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                        .fill(selected ? theme.accentColor : AegisDS.subtleFill)
                                )
                                .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 2. Button & Accent Color Presets
                VStack(alignment: .leading, spacing: 10) {
                    Text("BUTTON & ACCENT COLOR")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 10)], spacing: 10) {
                        ForEach(AccentColorPreset.presets) { preset in
                            let selected = theme.accentHex.caseInsensitiveCompare(preset.hex) == .orderedSame
                            Button {
                                theme.accentHex = preset.hex
                                customColor = preset.color
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(preset.color)
                                        .frame(width: 16, height: 16)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.white.opacity(selected ? 0.9 : 0), lineWidth: 2)
                                        )
                                    Text(preset.name)
                                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                        .fill(selected ? preset.color.opacity(0.16) : AegisDS.cardFill)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                        .stroke(selected ? preset.color : AegisDS.cardBorder, lineWidth: selected ? 1.5 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Custom Color Picker
                    HStack(spacing: 12) {
                        ColorPicker("Custom Color", selection: $customColor, supportsOpacity: false)
                            .font(.callout.weight(.medium))
                            .onChange(of: customColor) { _, newColor in
                                theme.setCustomColor(newColor)
                            }

                        Spacer()

                        Text(theme.accentHex)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AegisDS.subtleFill)
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        Button("Reset") {
                            theme.accentHex = "#8A6BFA"
                            customColor = theme.accentColor
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())
                    }
                    .padding(.top, 4)
                }

                // Live Preview
                VStack(alignment: .leading, spacing: 8) {
                    Text("LIVE PREVIEW")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Button {} label: {
                            Label("Primary Button", systemImage: "square.and.pencil")
                        }
                        .buttonStyle(AegisPrimaryButtonStyle())

                        Button {} label: {
                            Label("Secondary", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(AegisSecondaryButtonStyle())

                        AegisFilterPillButton(title: "Selected Tab", isSelected: true) {}
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AegisDS.cardFill)
                    .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
            }
            .padding(22)
        }
        .frame(width: 540)
    }
}
