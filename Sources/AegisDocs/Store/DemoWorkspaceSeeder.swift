import Foundation

extension DocStore {
    /// Seeds a rich, realistic, interconnected demo workspace (5 Markdown notes in 3 folders,
    /// 3 runnable code snippets, 3 website articles, typed graph links, MCP findings with `supersedes`,
    /// 1 Project Blueprint, and 4 connected Architecture Canvas cards) without overwriting existing data.
    func loadDemoWorkspace() {
        let existingTitles = Dictionary(uniqueKeysWithValues: items.map { ($0.title.lowercased(), $0.id) })
        var titleToID = existingTitles

        func addIfMissing(_ doc: DocItem) -> UUID {
            let key = doc.title.lowercased()
            if let existing = titleToID[key] { return existing }
            items.insert(doc, at: 0)
            titleToID[key] = doc.id
            return doc.id
        }

        // 1. Folders
        for folder in ["Auth & Security", "Backend API", "iOS & SwiftUI", "Android & Kotlin", "DevOps & Infra", "AI & MCP"] {
            if !customFolders.contains(where: { $0.caseInsensitiveCompare(folder) == .orderedSame }) {
                customFolders.append(folder)
            }
        }
        customFolders.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        saveCustomFolders()

        // 2. 5 Interlinked Markdown Notes (.md)
        let archID = addIfMissing(DocItem(
            title: "Auth Architecture Overview",
            subtitle: "End-to-end authentication flow across iOS, Backend API, and PostgreSQL",
            kind: .note,
            category: .other,
            language: "markdown",
            notesMarkdown: """
            # Auth Architecture Overview

            > [!NOTE] Single source of truth for login & token refresh flow across the Aegis ecosystem.

            ## Core Components
            - Token lifecycle & rotation: [[JWT Token Flow]]
            - iOS HTTP client interceptor: [[Swift URLSession Auth Interceptor]]
            - Database table & indexes: [[Users Table Schema]]
            - Old contract (deprecated): [[Auth API v1 (Legacy)]]

            ## Architecture Summary
            | Layer | Technology | Responsibility |
            | --- | --- | --- |
            | Mobile Client | SwiftUI + URLSession | Keychain storage & auto-refresh |
            | Auth Gateway | REST API v2 | Issue short-lived JWT + rotate refresh token |
            | Database | PostgreSQL | Store hashed credentials & active sessions |

            ## Rollout Checklist
            - [x] Finalize JWT 15-min expiry policy
            - [x] Add composite index on `users(email, deleted_at)`
            - [ ] Migrate iOS client to `/v2/auth/refresh`

            #auth #architecture #backend
            """,
            tags: ["auth", "architecture", "security"],
            folderName: "Auth & Security",
            docStatus: .active,
            isFavorite: true
        ))

        let jwtFlowID = addIfMissing(DocItem(
            title: "JWT Token Flow",
            subtitle: "Short-lived access tokens with rotating refresh tokens",
            kind: .note,
            category: .other,
            language: "markdown",
            notesMarkdown: """
            # JWT Token Flow

            > [!TIP] Always store Refresh Tokens in macOS/iOS Keychain, never in `UserDefaults`.

            ## Token Lifecycle
            1. Client signs in to `POST /v2/auth/login` → receives `access_token` (15m) + `refresh_token` (14d).
            2. On `401 Unauthorized`, [[Swift URLSession Auth Interceptor]] automatically calls `POST /v2/auth/refresh`.
            3. To inspect JWT payloads locally, run [[JWT Payload Decoder (JS)]].

            ## References
            - Overview: [[Auth Architecture Overview]]
            - External spec: [[JWT.io Introduction & Best Practices]]

            #jwt #auth #security
            """,
            tags: ["auth", "jwt", "security"],
            folderName: "Auth & Security",
            docStatus: .done
        ))

        let legacyID = addIfMissing(DocItem(
            title: "Auth API v1 (Legacy)",
            subtitle: "Deprecated v1 static bearer token contract",
            kind: .note,
            category: .web,
            language: "markdown",
            notesMarkdown: """
            # Auth API v1 (Legacy)

            > [!WARNING] Endpoint `/v1/login` has been replaced by `/v2/auth/refresh` (detected by AegisCeptor).

            ## Old Endpoint
            `POST /v1/login` — returned a static 30-day bearer token without rotation.

            See the updated design in [[Auth Architecture Overview]].

            #api #auth #legacy
            """,
            tags: ["auth", "api", "legacy"],
            folderName: "Backend API",
            docStatus: .draft
        ))

        let schemaID = addIfMissing(DocItem(
            title: "Users Table Schema",
            subtitle: "PostgreSQL schema and indexing strategy for user authentication",
            kind: .note,
            category: .database,
            language: "markdown",
            notesMarkdown: """
            # Users Table Schema

            ## Table: `public.users`
            | Column | Type | Notes |
            | --- | --- | --- |
            | `id` | `uuid` | Primary Key |
            | `email` | `citext` | Unique partial index where `deleted_at IS NULL` |
            | `password_hash` | `text` | Argon2id |
            | `deleted_at` | `timestamptz` | Soft delete timestamp |

            ## Query & Performance
            - Optimized login query: [[PostgreSQL Indexed Login Query]]
            - Index reference: [[PostgreSQL Index Types Guide]]
            - Used by: [[Auth Architecture Overview]]

            #database #sql #postgresql
            """,
            tags: ["database", "postgresql", "auth"],
            folderName: "Backend API",
            docStatus: .active
        ))

        let swiftUIID = addIfMissing(DocItem(
            title: "SwiftUI Login Screen Notes",
            subtitle: "NavigationStack & async login state handling in SwiftUI",
            kind: .note,
            category: .swiftUI,
            language: "markdown",
            notesMarkdown: """
            # SwiftUI Login Screen Notes

            ## State Machine
            - `idle` → `submitting` → `authenticated` / `error(String)`
            - Uses [[Swift URLSession Auth Interceptor]] for automatic retry when tokens expire.
            - Post-login routing follows [[Apple SwiftUI NavigationStack Docs]].

            ## UI Checklist
            - [x] Loading indicator on Sign In button
            - [ ] Biometric FaceID shortcut
            - [ ] Offline error banner

            #swiftui #ios #auth
            """,
            tags: ["swiftui", "ios", "auth"],
            folderName: "iOS & SwiftUI",
            docStatus: .review
        ))

        // 3. 3 Code Snippets (including runnable JS!)
        let jsSnippetID = addIfMissing(DocItem(
            title: "JWT Payload Decoder (JS)",
            subtitle: "Runnable JavaScript snippet to decode and inspect a JWT payload locally",
            kind: .snippet,
            category: .web,
            code: """
            // Click 'Run Code' to execute natively via macOS JavaScriptCore!
            const sampleJWT = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyXzQyIiwicm9sZSI6ImFkbWluIiwiaWF0IjoxNzE2MjM5MDIyfQ.signature";

            function decodeBase64Url(str) {
              const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
              let s = str.replace(/-/g, "+").replace(/_/g, "/");
              while (s.length % 4) s += "=";
              let out = "";
              for (let i = 0; i < s.length; i += 4) {
                const n = (chars.indexOf(s[i]) << 18) | (chars.indexOf(s[i+1]) << 12) |
                          (chars.indexOf(s[i+2]) << 6) | chars.indexOf(s[i+3]);
                out += String.fromCharCode((n >> 16) & 255);
                if (s[i+2] !== "=") out += String.fromCharCode((n >> 8) & 255);
                if (s[i+3] !== "=") out += String.fromCharCode(n & 255);
              }
              return out;
            }

            const parts = sampleJWT.split(".");
            console.log("Header:", decodeBase64Url(parts[0]));
            console.log("Payload:", decodeBase64Url(parts[1]));
            """,
            language: "javascript",
            notesMarkdown: "Used to quickly inspect tokens from [[JWT Token Flow]]. #jwt #snippet",
            tags: ["jwt", "javascript", "auth", "snippet"],
            folderName: "Auth & Security",
            docStatus: .done,
            isFavorite: true
        ))

        let swiftSnippetID = addIfMissing(DocItem(
            title: "Swift URLSession Auth Interceptor",
            subtitle: "Actor-based Swift 6 token refresher with automatic 401 retry",
            kind: .snippet,
            category: .swift,
            code: """
            import Foundation

            actor AuthInterceptor {
                private var accessToken: String?
                private var refreshTask: Task<String, Error>?

                func authorizedRequest(_ request: URLRequest) async throws -> (Data, URLResponse) {
                    var req = request
                    if let token = accessToken {
                        req.setValue("Bearer \\(token)", forHTTPHeaderField: "Authorization")
                    }
                    let (data, response) = try await URLSession.shared.data(for: req)
                    if let http = response as? HTTPURLResponse, http.statusCode == 401 {
                        let newToken = try await refreshAccessToken()
                        req.setValue("Bearer \\(newToken)", forHTTPHeaderField: "Authorization")
                        return try await URLSession.shared.data(for: req)
                    }
                    return (data, response)
                }

                private func refreshAccessToken() async throws -> String {
                    if let existing = refreshTask { return try await existing.value }
                    let task = Task { () throws -> String in
                        defer { refreshTask = nil }
                        let fresh = "refreshed_jwt_token"
                        self.accessToken = fresh
                        return fresh
                    }
                    refreshTask = task
                    return try await task.value
                }
            }
            """,
            language: "swift",
            notesMarkdown: "Client implementation for [[JWT Token Flow]], used in [[SwiftUI Login Screen Notes]]. #swift #auth",
            tags: ["swift", "ios", "auth", "networking"],
            folderName: "iOS & SwiftUI",
            docStatus: .active
        ))

        let sqlSnippetID = addIfMissing(DocItem(
            title: "PostgreSQL Indexed Login Query",
            subtitle: "Fast partial-index lookup query for active user login",
            kind: .snippet,
            category: .database,
            code: """
            -- Composite partial index (eliminates seq scan on soft-deleted rows)
            CREATE UNIQUE INDEX CONCURRENTLY IF NOT EXISTS idx_users_active_email
            ON public.users (email)
            WHERE deleted_at IS NULL;

            -- Fast login lookup (< 0.4ms)
            SELECT id, email, password_hash, role
            FROM public.users
            WHERE email = $1
              AND deleted_at IS NULL
            LIMIT 1;
            """,
            language: "sql",
            notesMarkdown: "Optimized login query for [[Users Table Schema]]. #sql #postgresql",
            tags: ["sql", "postgresql", "database", "auth"],
            folderName: "Backend API",
            docStatus: .done
        ))

        // 4. 3 Website Articles / Bookmarks
        _ = addIfMissing(DocItem(
            title: "Apple SwiftUI NavigationStack Docs",
            subtitle: "Official Apple Developer documentation for NavigationStack & NavigationPath",
            kind: .url,
            category: .swiftUI,
            urlString: "https://developer.apple.com/documentation/swiftui/navigationstack",
            language: "swift",
            notesMarkdown: "Official reference for [[SwiftUI Login Screen Notes]]. #swiftui #ios",
            tags: ["swiftui", "apple", "ios"],
            folderName: "iOS & SwiftUI"
        ))

        _ = addIfMissing(DocItem(
            title: "JWT.io Introduction & Best Practices",
            subtitle: "Standard RFC 7519 guide on JSON Web Tokens structure and security",
            kind: .url,
            category: .web,
            urlString: "https://jwt.io/introduction",
            language: "markdown",
            notesMarkdown: "Standard reference for [[JWT Token Flow]]. #jwt #security",
            tags: ["jwt", "security", "auth"],
            folderName: "Auth & Security"
        ))

        _ = addIfMissing(DocItem(
            title: "PostgreSQL Index Types Guide",
            subtitle: "Official PostgreSQL documentation on B-Tree, GIN, and Partial Indexes",
            kind: .url,
            category: .database,
            urlString: "https://www.postgresql.org/docs/current/indexes-types.html",
            language: "sql",
            notesMarkdown: "Indexing reference for [[Users Table Schema]] and [[PostgreSQL Indexed Login Query]]. #postgresql #database",
            tags: ["postgresql", "database", "sql"],
            folderName: "Backend API"
        ))

        // 4B. Expanded Multi-Cluster Knowledge Base (24+ additional interconnected docs across 6 domains!)
        let oauthID = addIfMissing(DocItem(
            title: "OAuth2 PKCE Flow",
            subtitle: "Secure public-client OAuth2 flow for mobile apps",
            kind: .note, category: .other, language: "markdown",
            notesMarkdown: "# OAuth2 PKCE Flow\nUsed alongside [[JWT Token Flow]] and [[Keychain Token Storage]] to prevent authorization code interception.\nSee also [[Auth Architecture Overview]].\n#auth #security #oauth",
            tags: ["auth", "security", "oauth"], folderName: "Auth & Security", docStatus: .done
        ))
        let keychainID = addIfMissing(DocItem(
            title: "Keychain Token Storage",
            subtitle: "Hardware-backed encrypted credential storage on Apple platforms",
            kind: .snippet, category: .swift,
            code: "let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: \"refresh_token\"]",
            language: "swift",
            notesMarkdown: "Used by [[Swift URLSession Auth Interceptor]] and [[OAuth2 PKCE Flow]]. #security #swift #ios",
            tags: ["security", "swift", "ios"], folderName: "Auth & Security", docStatus: .done
        ))
        let rbacID = addIfMissing(DocItem(
            title: "RBAC Permission Matrix",
            subtitle: "Role-based access control rules for Admin, Member, and Viewer",
            kind: .note, category: .other, language: "markdown",
            notesMarkdown: "# RBAC Permission Matrix\n| Role | Read | Write | Deploy |\n| --- | --- | --- | --- |\n| Admin | Yes | Yes | Yes |\n| Member | Yes | Yes | No |\n\nConnected to [[Auth Architecture Overview]] and [[API Rate Limiting Strategy]]. #auth #security #rbac",
            tags: ["auth", "security", "rbac"], folderName: "Auth & Security", docStatus: .active
        ))

        // Backend API cluster
        let rateLimitID = addIfMissing(DocItem(
            title: "API Rate Limiting Strategy",
            subtitle: "Sliding-window Redis rate limiter per user & IP",
            kind: .note, category: .web, language: "markdown",
            notesMarkdown: "# API Rate Limiting Strategy\nUses [[Redis Session & Cache]] for a 100 req/min sliding-window token bucket.\nProtects [[Auth Architecture Overview]] and [[GraphQL Gateway Design]]. #api #backend #redis",
            tags: ["api", "backend", "redis"], folderName: "Backend API", docStatus: .active
        ))
        let redisID = addIfMissing(DocItem(
            title: "Redis Session & Cache",
            subtitle: "Low-latency session revocation and rate-limit counters",
            kind: .snippet, category: .database,
            code: "SETEX session:revoked:<jti> 900 \"1\"\nINCR ratelimit:ip:10.0.0.1",
            language: "bash",
            notesMarkdown: "Supports [[JWT Token Flow]] and [[API Rate Limiting Strategy]]. #redis #backend #cache",
            tags: ["redis", "backend", "cache"], folderName: "Backend API", docStatus: .done
        ))
        let graphqlID = addIfMissing(DocItem(
            title: "GraphQL Gateway Design",
            subtitle: "Federated API gateway aggregating Auth, Billing, and Docs services",
            kind: .note, category: .web, language: "markdown",
            notesMarkdown: "# GraphQL Gateway Design\nConnects [[Users Table Schema]], [[Webhook Retry Queue]], and [[API Rate Limiting Strategy]]. #api #graphql #backend",
            tags: ["api", "graphql", "backend"], folderName: "Backend API", docStatus: .review
        ))
        let webhookID = addIfMissing(DocItem(
            title: "Webhook Retry Queue",
            subtitle: "Exponential backoff & dead-letter queue for payment webhooks",
            kind: .note, category: .web, language: "markdown",
            notesMarkdown: "# Webhook Retry Queue\nRetries 5x with exponential jitter before routing to DLQ. Monitored in [[OpenTelemetry Tracing Setup]]. #backend #queue #api",
            tags: ["backend", "queue", "api"], folderName: "Backend API", docStatus: .active
        ))
        let migrationID = addIfMissing(DocItem(
            title: "Zero-Downtime DB Migrations",
            subtitle: "Expand-and-contract pattern for PostgreSQL schema changes",
            kind: .note, category: .database, language: "markdown",
            notesMarkdown: "# Zero-Downtime DB Migrations\nAlways use `CREATE INDEX CONCURRENTLY` as shown in [[PostgreSQL Indexed Login Query]] and [[Users Table Schema]]. #database #postgresql #devops",
            tags: ["database", "postgresql", "devops"], folderName: "Backend API", docStatus: .done
        ))

        // iOS & SwiftUI cluster
        let swiftDataID = addIfMissing(DocItem(
            title: "SwiftUI @Observable Architecture",
            subtitle: "Modern macOS 14+ & iOS 17+ reactive state management",
            kind: .note, category: .swiftUI, language: "markdown",
            notesMarkdown: "# SwiftUI @Observable Architecture\nReplaces `ObservableObject` for lighter view updates in [[SwiftUI Login Screen Notes]] and [[Offline Cache Sync (iOS)]]. #swiftui #swift #ios",
            tags: ["swiftui", "swift", "ios"], folderName: "iOS & SwiftUI", docStatus: .done
        ))
        let offlineIOSID = addIfMissing(DocItem(
            title: "Offline Cache Sync (iOS)",
            subtitle: "Local-first JSON + iCloud Drive background synchronization",
            kind: .note, category: .ios, language: "markdown",
            notesMarkdown: "# Offline Cache Sync (iOS)\nAutomatic background sync with [[SwiftUI @Observable Architecture]] and [[Swift URLSession Auth Interceptor]]. #ios #offline #swift",
            tags: ["ios", "offline", "swift"], folderName: "iOS & SwiftUI", docStatus: .active
        ))
        let metalCanvasID = addIfMissing(DocItem(
            title: "SwiftUI Canvas 60fps Tips",
            subtitle: "Optimizing force-directed graph rendering in SwiftUI Canvas",
            kind: .note, category: .swiftUI, language: "markdown",
            notesMarkdown: "# SwiftUI Canvas 60fps Tips\nAvoid unnecessary Path allocations inside render loops. Related to [[SwiftUI @Observable Architecture]]. #swiftui #performance #macos",
            tags: ["swiftui", "performance", "macos"], folderName: "iOS & SwiftUI", docStatus: .done
        ))

        // Android & Kotlin cluster
        let composeID = addIfMissing(DocItem(
            title: "Jetpack Compose Login Flow",
            subtitle: "Unidirectional StateFlow + Compose UI for Android authentication",
            kind: .note, category: .android, language: "markdown",
            notesMarkdown: "# Jetpack Compose Login Flow\nAndroid counterpart of [[SwiftUI Login Screen Notes]]. Uses [[OkHttp Auth Authenticator]] and [[Kotlin Coroutines Flow Cheat Sheet]]. #android #kotlin #compose",
            tags: ["android", "kotlin", "compose"], folderName: "Android & Kotlin", docStatus: .active
        ))
        let okHttpID = addIfMissing(DocItem(
            title: "OkHttp Auth Authenticator",
            subtitle: "Thread-safe Kotlin OkHttp Authenticator for 401 token refresh",
            kind: .snippet, category: .kotlin,
            code: "class TokenAuthenticator : Authenticator {\n    override fun authenticate(route: Route?, response: Response): Request? = null\n}",
            language: "kotlin",
            notesMarkdown: "Android counterpart of [[Swift URLSession Auth Interceptor]], following [[JWT Token Flow]]. #android #kotlin #auth",
            tags: ["android", "kotlin", "auth"], folderName: "Android & Kotlin", docStatus: .done
        ))
        let coroutinesID = addIfMissing(DocItem(
            title: "Kotlin Coroutines Flow Cheat Sheet",
            subtitle: "StateFlow, SharedFlow, and structured concurrency patterns",
            kind: .cheatSheet, category: .kotlin,
            code: "viewModelScope.launch { uiState.collectLatest { render(it) } }",
            language: "kotlin",
            notesMarkdown: "Used in [[Jetpack Compose Login Flow]] and [[Android ANR & Frame Audit]]. #kotlin #android #coroutines",
            tags: ["kotlin", "android", "coroutines"], folderName: "Android & Kotlin", docStatus: .done
        ))
        let anrAuditID = addIfMissing(DocItem(
            title: "Android ANR & Frame Audit",
            subtitle: "Using AegisGate to catch main-thread disk I/O and dropped frames",
            kind: .note, category: .android, language: "markdown",
            notesMarkdown: "# Android ANR & Frame Audit\nFindings from `aegisgate` while profiling [[Jetpack Compose Login Flow]]. Linked to [[Aegis MCP Ecosystem Bus]]. #android #performance #aegisgate",
            tags: ["android", "performance", "aegisgate"], folderName: "Android & Kotlin", docStatus: .review
        ))

        // DevOps & Infra cluster
        let dockerID = addIfMissing(DocItem(
            title: "Docker Multi-Stage Build Guide",
            subtitle: "Minimal production container images with distroless base",
            kind: .snippet, category: .devops,
            code: "FROM golang:1.23 AS builder\nRUN CGO_ENABLED=0 go build -o /app/server\nFROM gcr.io/distroless/static-debian12\nCOPY --from=builder /app/server /server",
            language: "bash",
            notesMarkdown: "Used by [[GitHub Actions CI/CD Pipeline]] and [[Kubernetes Zero-Downtime Rollout]]. #devops #docker #infra",
            tags: ["devops", "docker", "infra"], folderName: "DevOps & Infra", docStatus: .done
        ))
        let k8sID = addIfMissing(DocItem(
            title: "Kubernetes Zero-Downtime Rollout",
            subtitle: "Readiness probes, PodDisruptionBudget, and rolling updates",
            kind: .note, category: .devops, language: "markdown",
            notesMarkdown: "# Kubernetes Zero-Downtime Rollout\nRuns container images from [[Docker Multi-Stage Build Guide]] and monitored by [[OpenTelemetry Tracing Setup]]. #devops #kubernetes #infra",
            tags: ["devops", "kubernetes", "infra"], folderName: "DevOps & Infra", docStatus: .active
        ))
        let ciCdID = addIfMissing(DocItem(
            title: "GitHub Actions CI/CD Pipeline",
            subtitle: "Automated build, test, macOS notarization, and release publishing",
            kind: .note, category: .devops, language: "markdown",
            notesMarkdown: "# GitHub Actions CI/CD Pipeline\nBuilds [[Docker Multi-Stage Build Guide]] and triggers [[Kubernetes Zero-Downtime Rollout]]. #devops #cicd #github",
            tags: ["devops", "cicd", "github"], folderName: "DevOps & Infra", docStatus: .done
        ))
        let otelID = addIfMissing(DocItem(
            title: "OpenTelemetry Tracing Setup",
            subtitle: "Distributed traces across API Gateway, PostgreSQL, and Redis",
            kind: .note, category: .devops, language: "markdown",
            notesMarkdown: "# OpenTelemetry Tracing Setup\nTracks distributed latency across [[GraphQL Gateway Design]], [[Redis Session & Cache]], and [[Webhook Retry Queue]]. #devops #observability #tracing",
            tags: ["devops", "observability", "tracing"], folderName: "DevOps & Infra", docStatus: .active
        ))

        // AI & MCP Architecture cluster
        let mcpBusID = addIfMissing(DocItem(
            title: "Aegis MCP Ecosystem Bus",
            subtitle: "Shared Knowledge Graph memory connecting AegisCeptor, AegisQuery, AegisGate & AegisDocs",
            kind: .note, category: .other, language: "markdown",
            notesMarkdown: "# Aegis MCP Ecosystem Bus\n> [!TIP] AegisDocs acts as a shared *Blackboard Memory* across all MCP servers.\n\n- API traffic findings from `aegisceptor` → [[Auth Architecture Overview]]\n- DB latency findings from `aegisquery` → [[PostgreSQL Indexed Login Query]]\n- Mobile perf findings from `aegisgate` → [[Android ANR & Frame Audit]]\n- Retrieval strategy: [[Local GraphRAG Design]] & [[Prompt Engineering Playbook]].\n#mcp #ai #architecture",
            tags: ["mcp", "ai", "architecture"], folderName: "AI & MCP", docStatus: .active, isFavorite: true
        ))
        let graphRagID = addIfMissing(DocItem(
            title: "Local GraphRAG Design",
            subtitle: "Combining 2-hop graph traversal with offline Apple NLEmbedding similarity",
            kind: .note, category: .other, language: "markdown",
            notesMarkdown: "# Local GraphRAG Design\nCombines [[Aegis MCP Ecosystem Bus]] with offline semantic scoring for `get_build_context`. #ai #mcp #graphrag",
            tags: ["ai", "mcp", "graphrag"], folderName: "AI & MCP", docStatus: .done
        ))
        let promptPlaybookID = addIfMissing(DocItem(
            title: "Prompt Engineering Playbook",
            subtitle: "Reusable MCP prompts for feature building and cross-tool handoff",
            kind: .note, category: .other, language: "markdown",
            notesMarkdown: "# Prompt Engineering Playbook\nStandard agent prompts for [[Aegis MCP Ecosystem Bus]] and [[Local GraphRAG Design]]. #ai #mcp #prompts",
            tags: ["ai", "mcp", "prompts"], folderName: "AI & MCP", docStatus: .active
        ))

        save()

        // 5. Typed Knowledge Graph Links & Cross-MCP Findings
        let linkPairs: [(UUID, UUID, EdgeRelationType, String, String?)] = [
            (archID, jwtFlowID, .dependsOn, "Core token rotation spec", nil),
            (archID, schemaID, .dependsOn, "User credential storage", nil),
            (archID, oauthID, .dependsOn, "PKCE mobile flow", nil),
            (archID, rbacID, .partOf, "Role authorization matrix", nil),
            (oauthID, keychainID, .dependsOn, "Encrypted token storage", nil),
            (swiftSnippetID, jwtFlowID, .implements, "Auto-refresh 401 interceptor", nil),
            (swiftSnippetID, keychainID, .dependsOn, "Reads refresh token from Keychain", nil),
            (swiftUIID, swiftSnippetID, .references, "Uses interceptor for API calls", nil),
            (swiftUIID, swiftDataID, .implements, "Uses @Observable state", nil),
            (offlineIOSID, swiftDataID, .dependsOn, "Reactive local cache", nil),
            (metalCanvasID, swiftDataID, .relatedTo, "SwiftUI render optimization", nil),
            (sqlSnippetID, schemaID, .implements, "Partial index query", "aegisquery"),
            (migrationID, schemaID, .references, "Zero-downtime index rollout", nil),
            (rateLimitID, redisID, .dependsOn, "Sliding window counters", nil),
            (graphqlID, rateLimitID, .dependsOn, "Edge rate protection", nil),
            (graphqlID, webhookID, .references, "Async event dispatch", nil),
            (jwtFlowID, legacyID, .supersedes, "v2 rotating refresh token replaces v1 static token", "aegisceptor"),
            (jsSnippetID, jwtFlowID, .learnedFrom, "Quick local token debugging tool", nil),
            (composeID, okHttpID, .dependsOn, "Uses OkHttp 401 authenticator", nil),
            (composeID, coroutinesID, .implements, "StateFlow UI architecture", nil),
            (okHttpID, jwtFlowID, .implements, "Android token refresh flow", nil),
            (anrAuditID, composeID, .learnedFrom, "Main-thread audit findings", "aegisgate"),
            (k8sID, dockerID, .dependsOn, "Deploys distroless image", nil),
            (ciCdID, dockerID, .implements, "Builds & pushes container", nil),
            (ciCdID, k8sID, .references, "Triggers rolling deploy", nil),
            (otelID, k8sID, .partOf, "Cluster observability", nil),
            (otelID, graphqlID, .references, "Traces gateway requests", nil),
            (mcpBusID, graphRagID, .dependsOn, "2-hop semantic retrieval", nil),
            (mcpBusID, promptPlaybookID, .partOf, "Standard agent SOPs", nil),
            (mcpBusID, archID, .mcpFinding, "Synced API findings", "aegisceptor"),
            (mcpBusID, anrAuditID, .mcpFinding, "Synced Android perf findings", "aegisgate")
        ]

        for (src, tgt, rel, note, mcp) in linkPairs {
            let sID = KnowledgeNodeID.doc(src)
            let tID = KnowledgeNodeID.doc(tgt)
            if !knowledgeLinks.contains(where: { $0.sourceID == sID && $0.targetID == tID && $0.relation == rel }) {
                knowledgeLinks.insert(KnowledgeLink(sourceID: sID, targetID: tID, relation: rel, note: note, sourceMCP: mcp), at: 0)
            }
        }

        if !mcpFindings.contains(where: { $0.title.contains("/v2/auth/refresh") }) {
            mcpFindings.insert(MCPFindingRecord(
                sourceMCP: "aegisceptor",
                title: "Detected Refresh Token Rotation on /v2/auth/refresh",
                summary: "Captured live traffic showing 15m JWT expiry and rotating refresh tokens. Superseded legacy /v1/login contract.",
                clusterName: "Auth & Security",
                docNodeID: KnowledgeNodeID.doc(jwtFlowID),
                linkedNodeIDs: [KnowledgeNodeID.doc(archID)],
                tags: ["auth", "jwt", "aegisceptor"]
            ), at: 0)
        }
        if !mcpFindings.contains(where: { $0.title.contains("Composite Partial Index") }) {
            mcpFindings.insert(MCPFindingRecord(
                sourceMCP: "aegisquery",
                title: "Composite Partial Index Cut Login Latency from 42ms to 0.4ms",
                summary: "EXPLAIN ANALYZE confirmed seq scan on soft-deleted rows; partial index idx_users_active_email fixed it.",
                clusterName: "Backend API",
                docNodeID: KnowledgeNodeID.doc(sqlSnippetID),
                linkedNodeIDs: [KnowledgeNodeID.doc(schemaID)],
                tags: ["sql", "postgresql", "aegisquery"]
            ), at: 0)
        }
        saveKnowledgeGraph()

        // 6. Demo Project Blueprint
        if !blueprints.contains(where: { $0.title == "Auth & Login v2 Rollout" }) {
            blueprints.insert(ProjectBlueprint(
                title: "Auth & Login v2 Rollout",
                goal: "Ship secure JWT rotating refresh tokens across iOS SwiftUI app, REST API v2, and PostgreSQL.",
                status: .building,
                linkedNodeIDs: [
                    KnowledgeNodeID.doc(archID),
                    KnowledgeNodeID.doc(jwtFlowID),
                    KnowledgeNodeID.doc(swiftSnippetID),
                    KnowledgeNodeID.doc(schemaID),
                    KnowledgeNodeID.doc(sqlSnippetID),
                    KnowledgeNodeID.doc(legacyID)
                ],
                tasks: [
                    BlueprintTask(title: "Deploy idx_users_active_email partial index", isDone: true),
                    BlueprintTask(title: "Verify /v2/auth/refresh rotation with AegisCeptor", isDone: true),
                    BlueprintTask(title: "Wire AuthInterceptor into SwiftUI Login Screen", isDone: false),
                    BlueprintTask(title: "Remove deprecated /v1/login endpoint", isDone: false)
                ],
                notesMarkdown: "## Architecture Decisions\n- Using actor-based `AuthInterceptor` to coalesce concurrent 401 refresh calls.\n- Legacy v1 doc is flagged as **Needs Update (Superseded)**.",
                tags: ["auth", "v2", "rollout"]
            ), at: 0)
            saveBlueprints()
        }

        // 7. Demo Architecture Canvas (only if currently empty)
        if canvasBoard.cards.isEmpty {
            let c1 = CanvasCard(title: "SwiftUI Login Screen", bodyText: "iOS Client UI + Keychain token storage", linkedNodeID: KnowledgeNodeID.doc(swiftUIID), x: -260, y: -60, width: 230, height: 122, colorIndex: 2)
            let c2 = CanvasCard(title: "AuthInterceptor (Swift)", bodyText: "Auto-retries 401 with rotating refresh token", linkedNodeID: KnowledgeNodeID.doc(swiftSnippetID), x: 20, y: -60, width: 230, height: 122, colorIndex: 0)
            let c3 = CanvasCard(title: "JWT Token Flow (API v2)", bodyText: "15m access token + 14d refresh rotation", linkedNodeID: KnowledgeNodeID.doc(jwtFlowID), x: 300, y: -60, width: 230, height: 122, colorIndex: 1)
            let c4 = CanvasCard(title: "PostgreSQL Users DB", bodyText: "Partial index idx_users_active_email (<0.4ms)", linkedNodeID: KnowledgeNodeID.doc(schemaID), x: 300, y: 130, width: 230, height: 122, colorIndex: 3)
            canvasBoard.cards = [c1, c2, c3, c4]
            canvasBoard.connections = [
                CanvasConnection(fromCardID: c1.id, toCardID: c2.id, label: "calls"),
                CanvasConnection(fromCardID: c2.id, toCardID: c3.id, label: "refresh"),
                CanvasConnection(fromCardID: c3.id, toCardID: c4.id, label: "query")
            ]
            saveCanvasBoard()
        }

        graphRevision += 1
        showToast("Loaded Demo Workspace (11 docs, 3 folders, Blueprint & Canvas)!")
    }
}
