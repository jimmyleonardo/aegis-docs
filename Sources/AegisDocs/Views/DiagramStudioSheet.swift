import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum ArchifyDiagramType: String, CaseIterable, Identifiable {
    case architecture = "Architecture"
    case workflow = "Workflow"
    case sequence = "Sequence"
    case dataFlow = "Data Flow"
    case stateLifecycle = "State / Lifecycle"
    case databaseER = "Database ER"
    case deployment = "Deployment"
    case apiGateway = "API Request"
    case agentPipeline = "AI Agent Flow"
    case incidentTimeline = "Incident Flow"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .architecture: return "building.2"
        case .workflow: return "arrow.triangle.branch"
        case .sequence: return "arrow.left.arrow.right"
        case .dataFlow: return "waveform.path.ecg"
        case .stateLifecycle: return "circle.hexagongrid"
        case .databaseER: return "cylinder.split.1x2"
        case .deployment: return "cloud"
        case .apiGateway: return "network"
        case .agentPipeline: return "sparkles"
        case .incidentTimeline: return "exclamationmark.shield"
        }
    }

    var description: String {
        switch self {
        case .architecture: return "System components, gateways, services, and data stores"
        case .workflow: return "Decision branches, approvals, and operational steps"
        case .sequence: return "Time-ordered interactions between actors and services"
        case .dataFlow: return "Ingestion, transformation, caching, and analytics pipelines"
        case .stateLifecycle: return "Finite state machine transitions and lifecycle hooks"
        case .databaseER: return "Entity tables, primary keys, and foreign-key relationships"
        case .deployment: return "Cloud regions, CDN, load balancers, and container clusters"
        case .apiGateway: return "Client request, auth middleware, cache hit/miss, and DB"
        case .agentPipeline: return "LLM planner, tool router, MCP servers, and memory loop"
        case .incidentTimeline: return "Alert detection, triage, mitigation, and postmortem path"
        }
    }

    var starterMermaid: String {
        switch self {
        case .architecture:
            return """
            graph LR
              Client[Web / macOS App] --> Gateway[API Gateway]
              Gateway --> Auth[Auth Service]
              Gateway --> Core[Core API]
              Core --> Cache[(Redis Cache)]
              Core --> DB[(PostgreSQL)]
              Core --> Queue[[Event Bus]]
              Queue --> Worker[Async Worker]
            """
        case .workflow:
            return """
            flowchart TD
              Start([New Feature Request]) --> Spec[Write Blueprint]
              Spec --> Review{Approved?}
              Review -- Yes --> Build[Implement & Test]
              Review -- No --> Revise[Refine Scope]
              Revise --> Spec
              Build --> PR[PR Impact Check]
              PR --> Ship([Deploy to Prod])
            """
        case .sequence:
            return """
            sequenceDiagram
              participant Client
              participant API
              participant Redis
              participant Postgres
              Client->>API: GET /v1/projects
              API->>Redis: Lookup cache key
              alt Cache Hit
                Redis-->>API: Cached JSON
              else Cache Miss
                API->>Postgres: SELECT * FROM projects
                Postgres-->>API: Rows
                API->>Redis: SETEX (TTL 60s)
              end
              API-->>Client: 200 OK
            """
        case .dataFlow:
            return """
            flowchart LR
              Events[(App Events)] --> Ingest[Collector API]
              Ingest --> Stream[[Kafka / PubSub]]
              Stream --> ETL[Transform Worker]
              ETL --> Warehouse[(Analytics DB)]
              Warehouse --> BI[Metrics Dashboard]
            """
        case .stateLifecycle:
            return """
            stateDiagram-v2
              [*] --> Draft
              Draft --> InReview : Submit PR
              InReview --> Draft : Changes Requested
              InReview --> Active : Approved
              Active --> Deprecated : Superseded
              Deprecated --> [*]
            """
        case .databaseER:
            return """
            erDiagram
              USER ||--o{ PROJECT : owns
              PROJECT ||--o{ DOCUMENT : contains
              DOCUMENT ||--o{ LINK : references
              USER {
                uuid id PK
                string email
              }
              PROJECT {
                uuid id PK
                string name
              }
              DOCUMENT {
                uuid id PK
                string title
                string status
              }
            """
        case .deployment:
            return """
            graph TB
              DNS[Cloudflare DNS / CDN] --> LB[Load Balancer]
              subgraph Cluster [Kubernetes Cluster]
                LB --> PodA[API Pod A]
                LB --> PodB[API Pod B]
                PodA --> Sidecar[Telemetry Sidecar]
              end
              PodA --> PrimaryDB[(Primary DB)]
              PodB --> ReadReplica[(Read Replica)]
            """
        case .apiGateway:
            return """
            flowchart LR
              Req([HTTPS Request]) --> RateLimit[Rate Limiter]
              RateLimit --> JWT{Valid JWT?}
              JWT -- No --> Err401[401 Unauthorized]
              JWT -- Yes --> Router[Route Handler]
              Router --> Service[Domain Service]
              Service --> Resp([JSON Response])
            """
        case .agentPipeline:
            return """
            flowchart LR
              User([Developer Prompt]) --> Planner[AI Planner]
              Planner --> Context[AegisDocs MCP Context]
              Context --> Tools[Tool Execution]
              Tools --> Verify{Tests Pass?}
              Verify -- No --> Planner
              Verify -- Yes --> Record[Record Session Learning]
            """
        case .incidentTimeline:
            return """
            flowchart LR
              Alert([P99 Latency Alert]) --> Triage[Inspect Traces & Logs]
              Triage --> Isolate[Identify Failing Dependency]
              Isolate --> Mitigate[Rollback / Circuit Break]
              Mitigate --> Verify[Confirm SLA Recovery]
              Verify --> Postmortem[Publish Blueprint Postmortem]
            """
        }
    }
}

/// Archify-inspired Visual Architecture Diagram Studio:
/// Pick from 10 diagram types, live-edit Mermaid with real-time visual preview,
/// inspect parsed nodes, save directly into AegisDocs Library, or export standalone HTML.
struct DiagramStudioSheet: View {
    @Environment(DocStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedType: ArchifyDiagramType = .architecture
    @State private var diagramTitle: String = "System Architecture Diagram"
    @State private var mermaidCode: String = ArchifyDiagramType.architecture.starterMermaid
    @State private var selectedFolder: String = "Architecture"

    private var parsedNodeNames: [String] {
        var names: [String] = []
        var seen = Set<String>()
        let pattern = #"([A-Za-z0-9_\-]+)\s*[\[\(\{]+([^\]\)\}]+)[\]\)\}]+"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let matches = regex.matches(in: mermaidCode, range: NSRange(mermaidCode.startIndex..., in: mermaidCode))
            for m in matches where m.numberOfRanges > 2 {
                if let r = Range(m.range(at: 2), in: mermaidCode) {
                    let clean = String(mermaidCode[r]).replacingOccurrences(of: "\"", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty && !seen.contains(clean) {
                        seen.insert(clean)
                        names.append(clean)
                    }
                }
            }
        }
        return names
    }

    var body: some View {
        VStack(spacing: 0) {
            AegisPageHeader(
                title: "Visual Diagram Studio",
                subtitle: "10 interactive diagram types • Live preview, save to Library, or export offline HTML"
            ) {
                Button {
                    if InteractiveExporterService.exportMermaidDiagramHTML(
                        title: diagramTitle.isEmpty ? selectedType.rawValue : diagramTitle,
                        diagramType: selectedType.rawValue,
                        mermaidCode: mermaidCode
                    ) {
                        store.showToast("Exported Interactive Diagram HTML")
                    }
                } label: {
                    Label("Export HTML", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(AegisSecondaryButtonStyle())

                Button {
                    saveAsMarkdownNote()
                } label: {
                    Label("Save to Library", systemImage: "doc.badge.plus")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                Button("Close") { dismiss() }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            HSplitView {
                // Left: 10 Diagram Type Templates
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("10 DIAGRAM TYPES")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 10)

                        ForEach(ArchifyDiagramType.allCases) { type in
                            let isSelected = selectedType == type
                            Button {
                                selectedType = type
                                diagramTitle = "\(type.rawValue) Diagram"
                                mermaidCode = type.starterMermaid
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: type.icon)
                                        .font(.system(size: 13))
                                        .foregroundStyle(isSelected ? .white : AegisDS.accent)
                                        .frame(width: 20)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(type.rawValue)
                                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                            .foregroundStyle(isSelected ? .white : .primary)
                                        Text(type.description)
                                            .font(.caption2)
                                            .foregroundStyle(isSelected ? Color.white.opacity(0.82) : .secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: AegisDS.controlRadius)
                                        .fill(isSelected ? AegisDS.accent : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                }
                .frame(minWidth: 210, idealWidth: 235, maxWidth: 265)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))

                // Center: Title + Source Editor + Live Interactive Preview
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        TextField("Diagram Title...", text: $diagramTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 16, weight: .bold))
                        Spacer()
                        Text("\(parsedNodeNames.count) components")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)

                    Divider().opacity(0.45)

                    VSplitView {
                        ScrollView {
                            MermaidDiagramBlockView(source: mermaidCode)
                                .padding(16)
                        }
                        .frame(minHeight: 260)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("MERMAID SOURCE")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if !parsedNodeNames.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 5) {
                                            ForEach(parsedNodeNames.prefix(8), id: \.self) { name in
                                                Text(name)
                                                    .font(.caption2)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(AegisDS.subtleFill)
                                                    .clipShape(Capsule())
                                            }
                                        }
                                    }
                                    .frame(maxWidth: 420)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 8)

                            TextEditor(text: $mermaidCode)
                                .font(.system(size: 13, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 12)
                                .padding(.bottom, 10)
                        }
                        .frame(minHeight: 150)
                        .background(Color(nsColor: .textBackgroundColor))
                    }
                }
                .frame(minWidth: 560)
            }
        }
        .frame(width: 960, height: 660)
    }

    private func saveAsMarkdownNote() {
        let title = diagramTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "\(selectedType.rawValue) Diagram"
            : diagramTitle
        let md = """
        # \(title)

        > [!NOTE] Created with **Visual Diagram Studio** (\(selectedType.rawValue)).

        ```mermaid
        \(mermaidCode)
        ```

        ## Key Components
        \(parsedNodeNames.map { "- **\($0)**" }.joined(separator: "\n"))
        """
        store.createFolder(named: selectedFolder)
        let doc = DocItem(
            title: title,
            subtitle: "\(selectedType.rawValue) Diagram • \(parsedNodeNames.count) components",
            kind: .note,
            category: .other,
            notesMarkdown: md,
            tags: ["diagram", selectedType.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")],
            folderName: selectedFolder,
            docStatus: .active
        )
        store.items.insert(doc, at: 0)
        store.save()
        store.graphRevision += 1
        store.openInTab(doc)
        store.showToast("Saved '\(title)' to Library")
        dismiss()
    }
}
