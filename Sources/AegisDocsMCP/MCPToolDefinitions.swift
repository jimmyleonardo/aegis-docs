import Foundation

// JSON schemas for every MCP tool exposed by aegisdocs-mcp.
extension AegisDocsMCPServer {
    func toolDefinitions() -> [[String: Any]] {
        [
            [
                "name": "search_knowledge",
                "description": "Unified ranked full-text search across ALL AegisDocs knowledge: saved documentation URLs, code snippets, cheat sheets, step-by-step learning path lessons, and linked local project Markdown/OpenAPI files. Best first tool when answering coding questions.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "Search query (e.g. 'URLSession async', 'StateFlow', 'Compose', 'openapi auth')"],
                        "category": ["type": "string", "description": "Optional category filter (e.g. Swift, Android, Kotlin)"],
                        "limit": ["type": "integer", "description": "Max results (default 10)"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "get_doc",
                "description": "Retrieve the complete content of a documentation item, code snippet, or cheat sheet (including full code, Markdown notes, tags, and URL) by id or title.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "description": "UUID of the doc item"],
                        "title": ["type": "string", "description": "Partial or full title match"]
                    ]
                ]
            ],
            [
                "name": "fetch_doc_page",
                "description": "Fetch and extract clean readable text and code from a documentation page. Checks AegisDocs offline .webarchive cache first if docId is provided, or fetches live from the URL.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "docId": ["type": "string", "description": "Optional UUID of a saved AegisDocs URL item"],
                        "url": ["type": "string", "description": "Optional direct documentation URL to fetch"],
                        "maxChars": ["type": "integer", "description": "Maximum characters to return (default 12000)"]
                    ]
                ]
            ],
            [
                "name": "list_local_folders",
                "description": "List all local project documentation folders (Markdown, OpenAPI, YAML, JSON) linked in AegisDocs.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "search_local_docs",
                "description": "Search filenames and file contents across all linked local project documentation folders.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "Keyword to search in local Markdown/OpenAPI/YAML/JSON files"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "read_local_doc",
                "description": "Read the full contents of a file inside one of the linked local documentation folders.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "path": ["type": "string", "description": "Full path or relative path from search_local_docs"],
                        "maxChars": ["type": "integer", "description": "Maximum characters to return (default 16000)"]
                    ],
                    "required": ["path"]
                ]
            ],
            [
                "name": "get_needs_review",
                "description": "Return all lessons across all AegisDocs learning paths that the learner flagged as 'Needs Review', including their personal notes, so you can re-explain confusing concepts simply.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "create_learning_path",
                "description": "Create a new step-by-step tutorial / learning path folder in AegisDocs with markdown notes, runnable code examples, practice exercises, self-check quizzes, tags, and reference URLs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string", "description": "Course / folder title, e.g. 'Swift from Basics to Production'"],
                        "subtitle": ["type": "string", "description": "Short course description"],
                        "category": ["type": "string", "description": "Category: Swift, SwiftUI, iOS SDK, Android, Kotlin, Flutter, Python, Web & TS, Go, Rust, Java, C / C++, SQL & DB, DevOps & CLI, Other"],
                        "level": ["type": "string", "description": "Beginner, Intermediate, or Advanced"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "lessons": [
                            "type": "array",
                            "description": "Ordered step-by-step lessons",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "title": ["type": "string"],
                                    "summary": ["type": "string"],
                                    "contentMarkdown": ["type": "string"],
                                    "codeExample": ["type": "string"],
                                    "language": ["type": "string"],
                                    "exercisePrompt": ["type": "string"],
                                    "referenceURLs": ["type": "array", "items": ["type": "string"]],
                                    "tags": ["type": "array", "items": ["type": "string"]],
                                    "quiz": [
                                        "type": "array",
                                        "description": "Optional self-check multiple-choice quiz questions",
                                        "items": [
                                            "type": "object",
                                            "properties": [
                                                "question": ["type": "string"],
                                                "options": ["type": "array", "items": ["type": "string"]],
                                                "correctIndex": ["type": "integer"],
                                                "explanation": ["type": "string"]
                                            ],
                                            "required": ["question", "options", "correctIndex"]
                                        ]
                                    ]
                                ],
                                "required": ["title", "contentMarkdown"]
                            ]
                        ]
                    ],
                    "required": ["title", "lessons"]
                ]
            ],
            [
                "name": "add_lesson",
                "description": "Append a new step/lesson to an existing AegisDocs learning path.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pathId": ["type": "string"],
                        "title": ["type": "string"],
                        "summary": ["type": "string"],
                        "contentMarkdown": ["type": "string"],
                        "codeExample": ["type": "string"],
                        "language": ["type": "string"],
                        "exercisePrompt": ["type": "string"],
                        "referenceURLs": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["pathId", "title", "contentMarkdown"]
                ]
            ],
            [
                "name": "list_learning_paths",
                "description": "List all step-by-step learning paths in AegisDocs with lesson counts and completion progress.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "get_learning_path",
                "description": "Get full details and all lessons of a learning path by ID or title.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pathId": ["type": "string"],
                        "title": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "mark_lesson_completed",
                "description": "Mark a specific lesson step as completed or incomplete.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pathId": ["type": "string"],
                        "lessonOrder": ["type": "integer"],
                        "completed": ["type": "boolean"]
                    ],
                    "required": ["pathId", "lessonOrder", "completed"]
                ]
            ],
            [
                "name": "delete_learning_path",
                "description": "Delete a learning path folder by pathId.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["pathId": ["type": "string"]],
                    "required": ["pathId"]
                ]
            ],
            [
                "name": "list_docs",
                "description": "List or search saved documentation URLs, code snippets, and cheat sheets in AegisDocs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string"],
                        "category": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "add_doc_item",
                "description": "Add a documentation URL bookmark, code snippet, or cheat sheet to AegisDocs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "subtitle": ["type": "string"],
                        "kind": ["type": "string", "enum": ["note", "url", "snippet", "cheatSheet"]],
                        "category": ["type": "string"],
                        "urlString": ["type": "string"],
                        "code": ["type": "string"],
                        "language": ["type": "string"],
                        "notesMarkdown": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "folderName": ["type": "string", "description": "Optional folder/group name to organize this doc"]
                    ],
                    "required": ["title", "kind", "category"]
                ]
            ],
            [
                "name": "update_doc",
                "description": "Update an existing doc, Markdown note, or snippet by ID or title. Automatically saves a Version History snapshot tagged 'MCP' before modifying so the user can restore anytime.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "doc": ["type": "string", "description": "Doc UUID, 'doc:<uuid>', or exact/partial title"],
                        "title": ["type": "string"],
                        "subtitle": ["type": "string"],
                        "notesMarkdown": ["type": "string"],
                        "code": ["type": "string"],
                        "language": ["type": "string"],
                        "category": ["type": "string"],
                        "folderName": ["type": "string"],
                        "docStatus": ["type": "string", "enum": ["Draft", "Active", "In Review", "Done"]],
                        "tags": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["doc"]
                ]
            ],
            [
                "name": "append_to_doc",
                "description": "Append Markdown text, a new section, or a lesson learned to an existing doc/note without overwriting existing content. Automatically records a Version History snapshot.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "doc": ["type": "string", "description": "Doc UUID, 'doc:<uuid>', or title"],
                        "heading": ["type": "string", "description": "Optional Markdown heading for the appended section"],
                        "contentMarkdown": ["type": "string", "description": "Markdown content to append (may include [[WikiLinks]] and #tags)"]
                    ],
                    "required": ["doc", "contentMarkdown"]
                ]
            ],
            [
                "name": "list_folders",
                "description": "List all custom folders/groups in AegisDocs along with document counts.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "delete_doc_item",
                "description": "Delete a documentation item from AegisDocs by id.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["id": ["type": "string"]],
                    "required": ["id"]
                ]
            ],
            [
                "name": "link_docs",
                "description": "Create a typed Knowledge Graph link between any two docs, learning paths, or local files (by node ID like 'doc:<uuid>', 'path:<uuid>', 'local:<path>', raw UUID, or title). Enables docs to cross-learn and form clusters.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "source": ["type": "string", "description": "Source node ID, UUID, or document title"],
                        "target": ["type": "string", "description": "Target node ID, UUID, or document title"],
                        "relation": ["type": "string", "enum": ["references", "depends_on", "implements", "learned_from", "part_of", "related_to", "supersedes", "mcp_finding"]],
                        "note": ["type": "string", "description": "Why these two docs are connected"],
                        "sourceMCP": ["type": "string", "description": "Optional MCP server name creating this link (e.g. aegisceptor, aegisquery, aegisgate)"]
                    ],
                    "required": ["source", "target"]
                ]
            ],
            [
                "name": "unlink_docs",
                "description": "Remove a link from the Knowledge Graph by linkId or by source and target.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "linkId": ["type": "string"],
                        "source": ["type": "string"],
                        "target": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "get_graph_neighbors",
                "description": "GraphRAG retrieval: get 1-2 hop neighbors, backlinks, outgoing links, and summaries around a document or learning path.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "node": ["type": "string", "description": "Node ID, UUID, or document title"],
                        "depth": ["type": "integer", "description": "Traversal depth 1-3 (default 1)"]
                    ],
                    "required": ["node"]
                ]
            ],
            [
                "name": "get_clusters",
                "description": "List all Knowledge Graph clusters (grouped by link communities, tags, and categories) along with hub documents and member counts.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "get_build_context",
                "description": "Support-docs blueprint builder: given a topic, cluster name, or document title, retrieves a structured build context combining the core docs, 1-hop linked dependencies, code snippets, lessons, and cross-MCP findings.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "topic": ["type": "string", "description": "Feature topic, cluster name, tag, or seed doc title"],
                        "maxDocs": ["type": "integer", "description": "Max docs to include (default 8)"]
                    ],
                    "required": ["topic"]
                ]
            ],
            [
                "name": "publish_finding",
                "description": "Cross-MCP communication bus: publish a discovery, architecture note, API contract, or bug lesson from another MCP (e.g. aegisceptor, aegisquery, aegisgate) into AegisDocs as a reusable support doc and auto-link it to related docs/clusters.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "sourceMCP": ["type": "string", "description": "Name of the source MCP or agent (e.g. aegisceptor, aegisquery, aegisgate, antigravity)"],
                        "title": ["type": "string", "description": "Clear title for this support doc / finding"],
                        "clusterName": ["type": "string", "description": "Cluster / domain topic (e.g. Auth API, Checkout DB, SwiftUI Architecture)"],
                        "summary": ["type": "string", "description": "Short summary of the finding"],
                        "notesMarkdown": ["type": "string", "description": "Full Markdown documentation (may include [[WikiLinks]])"],
                        "code": ["type": "string", "description": "Optional code snippet, SQL, or OpenAPI excerpt"],
                        "language": ["type": "string", "description": "Code language (default markdown)"],
                        "category": ["type": "string", "description": "Doc category (e.g. Swift, Web & TS, SQL & DB, DevOps & CLI, Other)"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "folderName": ["type": "string", "description": "Optional folder/group name"],
                        "linkTo": ["type": "array", "items": ["type": "string"], "description": "Optional list of existing doc titles or node IDs to link to"],
                        "supersedes": ["type": "array", "items": ["type": "string"], "description": "Optional list of older doc titles or node IDs that this finding replaces/marks as Needs Update"]
                    ],
                    "required": ["sourceMCP", "title", "clusterName", "summary"]
                ]
            ],
            [
                "name": "find_orphans_and_suggest_links",
                "description": "Find isolated (orphan) documents with zero explicit links and suggest high-confidence connections based on shared tags and mentions.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "limit": ["type": "integer", "description": "Max orphan/suggestion entries to return (default 12)"]
                    ]
                ]
            ],
            [
                "name": "create_blueprint",
                "description": "Create a Project Blueprint (Build Mode support-docs bundle) combining a goal, architecture checklist, notes, and linked support docs/notes/courses.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "goal": ["type": "string"],
                        "status": ["type": "string", "enum": ["Planning", "Building", "Shipped"]],
                        "linkedDocs": ["type": "array", "items": ["type": "string"], "description": "List of doc titles or node IDs to attach"],
                        "tasks": ["type": "array", "items": ["type": "string"], "description": "Build checklist items"],
                        "notesMarkdown": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title"]
                ]
            ],
            [
                "name": "list_blueprints",
                "description": "List all Project Blueprints in AegisDocs with status, linked support-doc counts, and checklist progress.",
                "inputSchema": ["type": "object", "properties": [String: Any]()]
            ],
            [
                "name": "get_blueprint",
                "description": "Retrieve a full Project Blueprint including its goal, build checklist, architecture decisions, and full contents of all linked support docs.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "blueprintId": ["type": "string"],
                        "title": ["type": "string"]
                    ]
                ]
            ],
            [
                "name": "record_session_learning",
                "description": "Compounding session memory: save a structured problem/root-cause/solution learning from a coding or debugging session as a Markdown note, organize it into a folder, link it to related docs in the Knowledge Graph, and optionally attach it to a Project Blueprint.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string", "description": "Concise title of what was learned or solved"],
                        "problem": ["type": "string", "description": "What issue or requirement was encountered"],
                        "rootCause": ["type": "string", "description": "Why it happened (optional)"],
                        "solution": ["type": "string", "description": "How it was solved or implemented"],
                        "code": ["type": "string", "description": "Optional key code snippet"],
                        "language": ["type": "string", "description": "Code language (e.g. swift, typescript, sql)"],
                        "folderName": ["type": "string", "description": "Folder/group name (e.g. Backend, Auth, iOS)"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "linkTo": ["type": "array", "items": ["type": "string"], "description": "Doc titles or node IDs to link with 'learned_from'"],
                        "blueprint": ["type": "string", "description": "Optional Blueprint ID or title to attach this learning to"]
                    ],
                    "required": ["title", "problem", "solution"]
                ]
            ],
            [
                "name": "upsert_canvas_diagram",
                "description": "Create or update a visual Spatial Architecture Canvas board in AegisDocs with cards, directional arrows, and optional Guided Story walkthrough steps.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string", "description": "Canvas board title (updates existing board with same title or creates a new one)"],
                        "nodes": [
                            "type": "array",
                            "description": "Diagram cards/components to place on the canvas",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "title": ["type": "string"],
                                    "body": ["type": "string"],
                                    "colorIndex": ["type": "integer"],
                                    "linkedDoc": ["type": "string", "description": "Optional doc title or nodeID to link"]
                                ],
                                "required": ["title"]
                            ]
                        ],
                        "edges": [
                            "type": "array",
                            "description": "Directional connections between node titles",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "from": ["type": "string"],
                                    "to": ["type": "string"],
                                    "label": ["type": "string"]
                                ],
                                "required": ["from", "to"]
                            ]
                        ],
                        "storySteps": [
                            "type": "array",
                            "description": "Optional guided walkthrough steps referencing node titles",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "nodeTitle": ["type": "string"],
                                    "caption": ["type": "string"]
                                ],
                                "required": ["nodeTitle"]
                            ]
                        ]
                    ],
                    "required": ["title", "nodes"]
                ]
            ],
            [
                "name": "highlight_pr_impact",
                "description": "Archify-style PR / Diff Impact Walkthrough: given changed files or module names, finds all impacted docs and downstream dependents in the Knowledge Graph, creates a PR Impact Canvas board + summary note, and returns the blast-radius report.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "prTitle": ["type": "string", "description": "PR or branch title (e.g. 'PR #42: Refactor Auth Middleware')"],
                        "changedTerms": [
                            "type": "array",
                            "items": ["type": "string"],
                            "description": "Changed file names, module names, or doc keywords"
                        ],
                        "summary": ["type": "string", "description": "Short description of what changed"]
                    ],
                    "required": ["prTitle", "changedTerms"]
                ]
            ],
            [
                "name": "generate_explainer_page",
                "description": "Archify-style One-Page Explainer Generator: creates a Conclusion-First Blueprint in AegisDocs AND writes a standalone interactive HTML Explainer file (with 4 visual styles, Light/Dark toggle, synced walkthrough steps, and Print-to-PDF) to ~/Downloads or a custom outputPath.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "conclusion": ["type": "string", "description": "Top-level conclusion or answer shown first"],
                        "steps": ["type": "array", "items": ["type": "string"], "description": "Ordered walkthrough steps"],
                        "mermaidDiagram": ["type": "string", "description": "Optional Mermaid diagram source"],
                        "notesMarkdown": ["type": "string", "description": "Detailed technical explanation in Markdown"],
                        "outputPath": ["type": "string", "description": "Optional absolute path for the exported .html file (defaults to ~/Downloads/<slug>-explainer.html)"]
                    ],
                    "required": ["title", "conclusion"]
                ]
            ],
            [
                "name": "get_library_health",
                "description": "Living Library Health Radar: returns the Source-of-Truth health score (0-100), unconnected orphan docs, superseded/outdated docs, and unlinked mentions across the library.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "synthesize_cluster",
                "description": "Cross-Doc Synthesis: merges knowledge from all docs in a folder or tag into a single Master Source-of-Truth Markdown note with [[WikiLinks]], Mermaid map, and 'learned_from' graph edges.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "clusterName": ["type": "string", "description": "Folder name or tag to synthesize"]
                    ],
                    "required": ["clusterName"]
                ]
            ],
            [
                "name": "broadcast_mcp_message",
                "description": "Shared MCP Blackboard: broadcast a finding, breaking change, or cross-agent message into AegisDocs so all other MCP servers and coding agents see it, optionally linking to related docs or attaching to an active Blueprint.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "sourceMCP": ["type": "string", "description": "Sender MCP or agent name (e.g. aegisceptor, aegisquery, cursor)"],
                        "title": ["type": "string"],
                        "summary": ["type": "string"],
                        "tags": ["type": "array", "items": ["type": "string"]],
                        "relatedDocs": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["sourceMCP", "title", "summary"]
                ]
            ],
            [
                "name": "list_flashcards",
                "description": "Active Recall: extracts Q:/A: and #learn flashcards from AegisDocs notes for spaced-repetition review or AI-assisted quizzing.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "get_sync_status",
                "description": "Returns AegisDocs Live Sync status: active cloud storage path (iCloud Drive, Google Drive, Custom Cloud, or Local), count of Online Docs, Code Snippets, and linked Local Folders.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "create_task",
                "description": "Create a task in AegisDocs Planner linked to relevant Library docs (syncable to Apple Calendar).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "notes": ["type": "string"],
                        "priority": ["type": "string", "enum": ["Low", "Medium", "High"]],
                        "linkedDocTitles": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title"]
                ]
            ],
            [
                "name": "list_tasks",
                "description": "List open and completed tasks + upcoming meetings in AegisDocs Planner.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "create_meeting",
                "description": "Schedule a meeting in AegisDocs Planner linked to reference docs (syncable to Apple Calendar).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "agenda": ["type": "string"],
                        "locationOrLink": ["type": "string"],
                        "inHoursFromNow": ["type": "number", "description": "Optional hours from now for meeting start (default 1)"],
                        "linkedDocTitles": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["title"]
                ]
            ]
        ] + knowledgeToolDefinitions()
    }
}
