import SwiftUI

struct OnboardingWizardSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var step: Int = 0
    private let totalSteps = 4

    private var accent: Color { AegisThemeManager.shared.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            // Top progress header
            HStack {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 26, height: 26)
                    Text("Welcome to AegisDocs")
                        .font(.headline)
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        Capsule()
                            .fill(idx == step ? accent : Color.primary.opacity(0.15))
                            .frame(width: idx == step ? 22 : 7, height: 7)
                            .animation(.easeInOut(duration: 0.2), value: step)
                    }
                }
            }
            .padding(.horizontal, 24)
            .frame(height: 58)
            .background(.bar)

            Divider().opacity(0.5)

            // Step content
            Group {
                switch step {
                case 0: stepWelcomeAndTheme
                case 1: stepFourSpaces
                case 2: stepMCPAndGraph
                default: stepReadyToStart
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(28)

            Divider().opacity(0.5)

            // Footer navigation (100% uniform AegisDS 34pt buttons)
            HStack {
                if step > 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { step -= 1 }
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                } else {
                    Button("Skip") {
                        finishOnboarding()
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                }

                Spacer()

                if step < totalSteps - 1 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { step += 1 }
                    } label: {
                        HStack(spacing: 6) {
                            Text("Next")
                            Image(systemName: "chevron.right")
                        }
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                } else {
                    Button("Start Using AegisDocs") {
                        finishOnboarding()
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                }
            }
            .padding(.horizontal, 24)
            .frame(height: 62)
            .background(.bar)
        }
        .frame(width: 640, height: 500)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Step 1: Welcome + Theme & Accent Color Picker

    private var stepWelcomeAndTheme: some View {
        let theme = AegisThemeManager.shared
        return VStack(spacing: 20) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 72, height: 72)

            VStack(spacing: 6) {
                Text("Your Living Knowledge Library & MCP Hub")
                    .font(.title2.bold())
                Text("Build a single Source of Truth where Markdown notes, Mermaid diagrams, 4-mode graphs, and 37 MCP tools continuously learn from each other.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }

            // Quick Theme Mode
            VStack(alignment: .leading, spacing: 8) {
                Text("CHOOSE YOUR THEME & ACCENT COLOR")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)

                HStack(spacing: 8) {
                    ForEach(AppThemeMode.allCases) { mode in
                        let selected = store.themeMode == mode
                        Button {
                            store.setThemeMode(mode)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mode.systemImage)
                                Text(mode.displayName)
                            }
                            .font(.system(size: 13, weight: selected ? .semibold : .medium))
                            .frame(maxWidth: .infinity)
                            .frame(height: AegisDS.buttonHeight)
                            .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(selected ? accent : AegisDS.subtleFill))
                            .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 380)
                .frame(maxWidth: .infinity)

                HStack(spacing: 10) {
                    ForEach(AccentColorPreset.presets) { preset in
                        let selected = theme.accentHex.caseInsensitiveCompare(preset.hex) == .orderedSame
                        Button {
                            theme.accentHex = preset.hex
                        } label: {
                            Circle()
                                .fill(preset.color)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: selected ? 2.5 : 0)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(preset.name)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
            }
        }
    }

    // MARK: - Step 2: 4 Core Spaces

    private var stepFourSpaces: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("4 Focused Spaces in the Left Sidebar")
                    .font(.title3.bold())
                Text("Everything is organized into four clean workspaces so you never feel overwhelmed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                featureTile(
                    icon: "doc.text",
                    title: "Library",
                    desc: "All your Markdown notes, runnable code snippets, web bookmarks, courses, and folders — switchable between Grid and List view."
                )
                featureTile(
                    icon: "point.3.connected.trianglepath.dotted",
                    title: "4-Mode Knowledge Graph",
                    desc: "Switch between Glass Cards, Radial Atlas, Orbital Rings, and Layered Columns — with Upstream/Downstream Reach & Route tracing."
                )
                featureTile(
                    icon: "compass.drawing",
                    title: "Blueprints & Explainers",
                    desc: "Bundle support docs & checklists, toggle Conclusion-First Explainer View, or export standalone offline HTML explainers."
                )
                featureTile(
                    icon: "rectangle.3.group",
                    title: "Canvas & Diagram Studio",
                    desc: "Map systems across multiple 2D boards with Story Walkthroughs, or generate 10 interactive Mermaid diagram types in 1 click."
                )
            }
        }
    }

    // MARK: - Step 3: Writing Magic & MCP Collaboration

    private var stepMCPAndGraph: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Interlinked Docs & AI Collaboration (MCP)")
                    .font(.title3.bold())
                Text("Write naturally — AegisDocs keeps your graph, iCloud Drive, and AI agents in sync automatically.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 10) {
                tipRow(icon: "link", title: "Type [[ for Autocomplete Links & # for Inline Tags", desc: "Type [[Title]] to link two notes, or #topic anywhere in Markdown to group related docs into clusters.")
                tipRow(icon: "photo", title: "Insert Images & Interactive Checklists", desc: "Click the Photo icon to insert or paste images (synced via iCloud), and toggle checkboxes right inside Preview.")
                tipRow(icon: "magnifyingglass", title: "Press ⌘K (Command Palette) & ⌘D (Daily Note)", desc: "Jump to any note, launch Smart Templates (ADR, API Spec, Bug Fix), or open today's Daily Note in one shortcut.")
                tipRow(icon: "antenna.radiowaves.left.and.right", title: "30 MCP Tools + Resources + Prompts", desc: "Connect Antigravity, Claude, or Cursor so AI agents can pull GraphRAG build context and publish cross-MCP findings.")
            }
        }
    }

    // MARK: - Step 4: Choose How to Start

    private var stepReadyToStart: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 46))
                .foregroundStyle(.green)

            VStack(spacing: 6) {
                Text("You're All Set!")
                    .font(.title2.bold())
                Text("Pick how you want to get started. You can reopen this guide anytime from the ? button in the bottom-left sidebar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 12) {
                Button {
                    finishOnboarding()
                    store.loadDemoWorkspace()
                } label: {
                    Label("Load Demo Workspace (33 Docs)", systemImage: "sparkles")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Button {
                    finishOnboarding()
                    store.isShowingMCPSetup = true
                } label: {
                    Label("Connect MCP", systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    finishOnboarding()
                    store.createInstantMarkdownNote()
                } label: {
                    Label("Create New Note", systemImage: "square.and.pencil")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
            }
        }
    }

    private func featureTile(icon: String, title: String, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 28, height: 28)
                    .background(accent.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                Text(title)
                    .font(.callout.weight(.bold))
            }
            Text(desc)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func tipRow(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 30, height: 30)
                .background(accent.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(11)
        .background(AegisDS.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "AegisDocs.hasCompletedOnboarding")
        dismiss()
    }
}
