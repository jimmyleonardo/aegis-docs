import SwiftUI

struct LearningDashboardView: View {
    @Environment(DocStore.self) private var store

    private var totalSteps: Int {
        store.learningPaths.reduce(0) { $0 + $1.lessons.count }
    }

    private var completedSteps: Int {
        store.learningPaths.reduce(0) { $0 + $1.completedCount }
    }

    private var continueCandidate: LearningPath? {
        store.learningPaths
            .sorted { ($0.lastOpenedAt ?? $0.updatedAt) > ($1.lastOpenedAt ?? $1.updatedAt) }
            .first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Learning Dashboard")
                            .font(.largeTitle.bold())
                        Text("Track your step-by-step progress, review tricky concepts, and explore your knowledge base.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        store.isPresentingNewCourseSheet = true
                    } label: {
                        Label("New Course", systemImage: "graduationcap.fill")
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .controlSize(.large)
                }

                // Stats Row
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 14)], spacing: 14) {
                    statCard(title: "Courses", value: "\(store.learningPaths.count)", icon: "graduationcap.fill", color: .purple)
                    statCard(title: "Steps Completed", value: "\(completedSteps) / \(totalSteps)", icon: "checkmark.circle.fill", color: .green)
                    statCard(title: "Needs Review", value: "\(store.allNeedsReviewEntries.count)", icon: "exclamationmark.triangle.fill", color: .orange)
                    statCard(title: "Saved Docs", value: "\(store.items.count)", icon: "books.vertical.fill", color: .blue)
                }

                // Continue Learning Card
                if let course = continueCandidate {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Continue Learning", systemImage: "play.circle.fill")
                            .font(.headline)

                        HStack(spacing: 16) {
                            Image(systemName: course.docCategory.systemImage)
                                .font(.title)
                                .foregroundStyle(.white)
                                .frame(width: 54, height: 54)
                                .background(course.docCategory.accentColor.gradient)
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            VStack(alignment: .leading, spacing: 5) {
                                Text(course.title)
                                    .font(.title3.bold())
                                if !course.subtitle.isEmpty {
                                    Text(course.subtitle)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                HStack(spacing: 10) {
                                    ProgressView(value: course.progress)
                                        .frame(width: 220)
                                        .tint(course.progress >= 1.0 ? .green : course.docCategory.accentColor)
                                    Text("\(Int(course.progress * 100))% (\(course.completedCount)/\(course.lessons.count))")
                                        .font(.caption.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            Button {
                                store.openLearningPathInTab(course)
                            } label: {
                                Label("Continue", systemImage: "arrow.right.circle.fill")
                            }
                            .buttonStyle(AegisPrimaryButtonStyle())
                            .controlSize(.large)
                        }
                        .padding(16)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                        )
                    }
                } else {
                    // Empty Quick Start Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Start Your First Learning Path")
                            .font(.title3.bold())
                        Text("Connect AegisDocs MCP and ask your AI to generate a complete step-by-step course with code playgrounds and quizzes, or download curated documentation packs.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Button {
                                store.isShowingMCPSetup = true
                            } label: {
                                Label("Connect MCP", systemImage: "cpu.fill")
                            }
                            .buttonStyle(AegisPrimaryButtonStyle())
                            .tint(.purple)
                            .controlSize(.large)

                            Button {
                                store.isShowingDocsetCatalog = true
                            } label: {
                                Label("Download Docs Packs", systemImage: "arrow.down.circle.fill")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                            .controlSize(.large)

                            Button {
                                store.isPresentingNewCourseSheet = true
                            } label: {
                                Label("Create Course Manually", systemImage: "plus.circle")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                            .controlSize(.large)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(Color.purple.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.purple.opacity(0.28), lineWidth: 1)
                    )
                }

                // Needs Review Section
                if !store.allNeedsReviewEntries.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Needs Review (\(store.allNeedsReviewEntries.count))", systemImage: "exclamationmark.triangle.fill")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button {
                                let prompt = "Use aegisdocs MCP tool `get_needs_review` to check the lessons I flagged as Needs Review, then explain each concept again using simpler analogies and runnable examples."
                                store.copyToClipboard(prompt, label: "Copied AI Review Prompt!")
                            } label: {
                                Label("Copy AI Review Prompt", systemImage: "sparkles")
                            }
                            .buttonStyle(AegisSecondaryButtonStyle())
                            .controlSize(.regular)
                        }

                        ForEach(store.allNeedsReviewEntries, id: \.lesson.id) { entry in
                            HStack(spacing: 12) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(entry.path.title) → Step \(entry.lesson.order): \(entry.lesson.title)")
                                        .font(.callout.weight(.semibold))
                                    if !entry.lesson.personalNotes.isEmpty {
                                        Text("Your note: \(entry.lesson.personalNotes)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Button("Open Step") {
                                    store.openLearningPathInTab(entry.path, lessonID: entry.lesson.id)
                                }
                                .buttonStyle(AegisSecondaryButtonStyle())
                                .controlSize(.regular)
                            }
                            .padding(12)
                            .background(Color.orange.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }

                // Tag Explorer
                if !store.allCombinedTags.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Tags (\(store.allCombinedTags.count))", systemImage: "tag.fill")
                            .font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(store.allCombinedTags, id: \.self) { tag in
                                Button {
                                    store.selectedFilter = .tag(tag)
                                } label: {
                                    Text("#\(tag)")
                                        .font(.subheadline.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity)
                                        .background(Color.secondary.opacity(0.12))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(28)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                Spacer()
            }
            Text(value)
                .font(.title.bold().monospacedDigit())
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }
}
