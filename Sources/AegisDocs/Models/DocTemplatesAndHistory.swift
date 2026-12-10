import Foundation

struct DocTemplate: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let icon: String
    let defaultTitle: String
    let tags: [String]
    let markdownBody: String

    static let all: [DocTemplate] = [
        DocTemplate(
            id: "adr",
            name: "Architecture Decision (ADR)",
            subtitle: "Document context, decision, and trade-offs",
            icon: "building.columns",
            defaultTitle: "ADR: Decision Title",
            tags: ["adr", "architecture"],
            markdownBody: """
            ## Status
            Proposed / Accepted

            ## Context
            What problem or requirement are we solving? Link related specs: [[Related Doc]]

            ## Decision
            What architectural approach did we choose and why?

            ## Consequences & Trade-offs
            - **Pros:**
            - **Cons / Risks:**
            - **Mitigation:**

            #adr #architecture
            """
        ),
        DocTemplate(
            id: "api-spec",
            name: "API Endpoint Spec",
            subtitle: "Request/response schema, auth, and error cases",
            icon: "network",
            defaultTitle: "API Spec: Endpoint Name",
            tags: ["api", "contract"],
            markdownBody: """
            ## Endpoint
            `POST /api/v1/resource`

            ## Authentication
            Bearer JWT — see [[Auth Flow]]

            ## Request Payload
            ```json
            {
              "id": "string",
              "amount": 100
            }
            ```

            ## Response (`200 OK`)
            ```json
            {
              "status": "ok"
            }
            ```

            ## Error Cases
            - `400 Bad Request` — Validation failed
            - `401 Unauthorized` — Token expired

            #api #contract
            """
        ),
        DocTemplate(
            id: "postmortem",
            name: "Bug Root-Cause & Fix",
            subtitle: "Capture symptoms, root cause, fix, and prevention",
            icon: "ladybug",
            defaultTitle: "Bug Fix: Issue Summary",
            tags: ["bug", "postmortem"],
            markdownBody: """
            ## Symptoms
            What happened and how to reproduce it?

            ## Root Cause
            Why did it happen? Link related components: [[Related Service]]

            ## Fix Applied
            ```swift
            // Paste key fix snippet here
            ```

            ## Prevention Checklist
            - [ ] Unit/regression test added
            - [ ] Docs updated

            #bug #postmortem
            """
        ),
        DocTemplate(
            id: "feature-spec",
            name: "Feature Design Spec",
            subtitle: "Goals, user flow, data model, and rollout plan",
            icon: "sparkles",
            defaultTitle: "Feature Spec: Feature Name",
            tags: ["feature", "spec"],
            markdownBody: """
            ## Goal
            What user problem does this feature solve?

            ## User Flow
            1. Step 1
            2. Step 2

            ## Data Model & Dependencies
            - Related docs: [[Architecture Overview]]

            ## Implementation Checklist
            - [ ] Data model & persistence
            - [ ] UI & edge cases
            - [ ] Verification

            #feature #spec
            """
        ),
        DocTemplate(
            id: "mcp-finding",
            name: "MCP Investigation Note",
            subtitle: "Log cross-tool findings from AegisCeptor / AegisQuery / AegisGate",
            icon: "antenna.radiowaves.left.and.right",
            defaultTitle: "Finding: Investigation Topic",
            tags: ["mcp", "finding"],
            markdownBody: """
            ## Source Tool
            `aegisceptor` / `aegisquery` / `aegisgate`

            ## Key Findings
            - Finding 1
            - Finding 2

            ## Related Architecture
            - Links to: [[Related Doc]]

            ## Action Items
            - [ ] Follow-up task

            #mcp #finding
            """
        )
    ]
}

// MARK: - Version History Model

struct DocVersionSnapshot: Identifiable, Codable, Hashable {
    var id: UUID
    var docID: UUID
    var title: String
    var notesMarkdown: String
    var code: String
    var tags: [String]
    var source: String // "Edit", "MCP", "Pre-Restore"
    var savedAt: Date

    init(
        id: UUID = UUID(),
        docID: UUID,
        title: String,
        notesMarkdown: String,
        code: String,
        tags: [String],
        source: String = "Edit",
        savedAt: Date = Date()
    ) {
        self.id = id
        self.docID = docID
        self.title = title
        self.notesMarkdown = notesMarkdown
        self.code = code
        self.tags = tags
        self.source = source
        self.savedAt = savedAt
    }

    var lineCount: Int {
        let content = notesMarkdown.isEmpty ? code : notesMarkdown
        if content.isEmpty { return 0 }
        return content.components(separatedBy: "\n").count
    }
}
