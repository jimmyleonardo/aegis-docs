import SwiftUI

/// In-app guide for the Knowledge OS. Mirrors docs/USER_GUIDE.md.
struct KnowledgeGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onNavigate: (WorkspaceSpace) -> Void = { _ in }

    struct Step: Identifiable { let id = UUID(); let title: String; let detail: String }
    struct Section: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let summary: String
        let space: WorkspaceSpace?
        let steps: [Step]
    }

    private let quickStart: [Step] = [
        Step(title: "Isi library", detail: "Klik New Note (⌘N), atau buka folder vault (⚙︎ di Home → Show in Finder) lalu taruh file .md di sana. File itu akan masuk otomatis."),
        Step(title: "Pilih AI", detail: "Settings → AI Librarian: pilih Claude/OpenAI (isi API key) atau Ollama (lokal). Tanpa AI, fitur pencarian dan heal tetap jalan, hanya jawaban tertulis yang tidak."),
        Step(title: "Tekan Heal now", detail: "Di Home. Ini membangun index pencarian dan memeriksa library (link rusak, duplikat, docs usang)."),
        Step(title: "Hubungkan Claude Code / Cursor", detail: "Klik Connect MCP di kiri bawah. Agent di IDE kamu langsung bisa membaca docs dan Work Items."),
        Step(title: "Petakan repo", detail: "Architecture → Choose repo. Kamu akan melihat modul mana yang belum punya docs.")
    ]

    private var sections: [Section] {
        [
            Section(icon: "house", title: "Home", summary: "Ringkasan kesehatan library: apa yang rusak, apa yang sedang dikerjakan.", space: .home, steps: [
                Step(title: "Health", detail: "100% = tidak ada masalah. Turun kalau ada link rusak, docs usang, atau duplikat."),
                Step(title: "Auto / Review", detail: "Review: semua perbaikan menunggu persetujuanmu. Auto: perbaikan kecil yang aman langsung diterapkan."),
                Step(title: "Heal now", detail: "Jalankan pemeriksaan sekarang (otomatis juga tiap 10 menit).")
            ]),
            Section(icon: "sparkles", title: "Ask Library", summary: "Tanya apa saja; jawaban hanya dari docs kamu, selalu dengan sumber.", space: .ask, steps: [
                Step(title: "Tanya", detail: "Ketik pertanyaan, tekan Enter. Nomor [1] [2] di jawaban = sumbernya; klik untuk membuka doc."),
                Step(title: "Simpan jawaban", detail: "Save as doc menyimpan jawaban bagus sebagai doc baru, jadi library makin pintar.")
            ]),
            Section(icon: "tray.full", title: "Work Items", summary: "Tempat ide, PRD, bug, dan task. Ini yang dibaca agent AI.", space: .workItems, steps: [
                Step(title: "Buat", detail: "Klik New. Pilih tipe (Idea/PRD/Bug/Task), tulis deskripsi dan acceptance criteria (syarat selesai yang bisa dites)."),
                Step(title: "Pakai AI", detail: "Draft criteria = AI menulis syarat selesai. Break into tasks = AI memecah PRD jadi task kecil."),
                Step(title: "Alur kerja", detail: "Geser kartu: Inbox → Spec'd → Ready. Task di Ready bisa diambil agent (Claude Code) lewat MCP; agent memindahkannya ke Running lalu In Review."),
                Step(title: "Tanpa MCP", detail: "Klik Copy agent context lalu tempel ke chat agent mana pun.")
            ]),
            Section(icon: "cross.case", title: "Heal Queue", summary: "Daftar perbaikan yang diusulkan untuk library kamu.", space: .heal, steps: [
                Step(title: "Apply / Dismiss", detail: "Lihat diff merah (-) / hijau (+), lalu Apply atau Dismiss. Semua perubahan masuk version history, jadi bisa di-undo."),
                Step(title: "Code drift", detail: "Doc lebih tua dari kodenya. Generate AI update = AI menulis ulang doc sesuai kode terbaru. Mark reviewed = kamu sudah cek, doc masih benar."),
                Step(title: "Belajar dari kamu", detail: "Jenis perbaikan yang sering kamu Dismiss akan jarang diterapkan otomatis.")
            ]),
            Section(icon: "point.3.filled.connected.trianglepath.dotted", title: "Architecture", summary: "Peta repo: modul, dependensi, dan modul yang belum punya docs.", space: .architecture, steps: [
                Step(title: "Petakan", detail: "Choose repo → pilih folder repo. Klik modul untuk melihat docs, dependensi, dan file terbesar."),
                Step(title: "Tanda", detail: "Merah 'no docs' = belum terdokumentasi. Segitiga oranye = docs-nya usang. Garis merah putus-putus = dependensi melingkar."),
                Step(title: "Actions", detail: "Save diagnosis as doc, walkthrough commit terakhir, atau export HTML interaktif.")
            ]),
            Section(icon: "tablecells", title: "Databases", summary: "Semua doc dan task sebagai tabel atau board, ala Notion.", space: .databases, steps: [
                Step(title: "Status", detail: "Klik kolom Status untuk mengubahnya, atau geser kartu di mode Board.")
            ]),
            Section(icon: "chart.xyaxis.line", title: "Insights", summary: "Mengukur kualitas pencarian dan pemakaian AI.", space: .insights, steps: [
                Step(title: "RAG Evals", detail: "Run eval membandingkan beberapa cara pencarian. MRR lebih tinggi = lebih baik. Use best configuration memakai yang terbaik."),
                Step(title: "Usage", detail: "Berapa kali pencarian, panggilan AI, token, dan tool agent dipakai."),
                Step(title: "Healing", detail: "Berapa persen usulan perbaikan yang kamu terima per jenis.")
            ]),
            Section(icon: "lock.shield", title: "Privasi", summary: "Pengaturan di ⚙︎ pada Home.", space: nil, steps: [
                Step(title: "Local-only", detail: "Tidak ada data yang dikirim ke AI online. Pakai embedding Apple dan Ollama."),
                Step(title: "Redact secrets", detail: "API key, token, password, dan email disensor otomatis sebelum dikirim ke AI online.")
            ])
        ]
    }

    private let agentPrompt = "Use aegisdocs: call next_task for my repo, then get_task_context. Implement it with tests, run the build, then report_progress with status review and any lesson learned."

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Panduan AegisDocs").font(.title2.bold())
                    Text("Sumber kebenaran untuk docs, task, dan agent AI kamu.").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Selesai") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    KOSCard {
                        VStack(alignment: .leading, spacing: 10) {
                            KOSSectionHeader(title: "Mulai dalam 5 langkah", icon: "flag.checkered")
                            ForEach(Array(quickStart.enumerated()), id: \.element.id) { i, step in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(i + 1)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                                        .frame(width: 22, height: 22).background(Circle().fill(AegisDS.accent))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(step.title).font(.system(size: 13, weight: .semibold))
                                        Text(step.detail).font(.system(size: 12.5)).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    ForEach(sections) { section in
                        KOSCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(section.title, systemImage: section.icon).font(.system(size: 14, weight: .semibold))
                                    Spacer()
                                    if let space = section.space {
                                        Button("Buka") { dismiss(); onNavigate(space) }.buttonStyle(.link)
                                    }
                                }
                                Text(section.summary).font(.system(size: 12.5)).foregroundStyle(.secondary)
                                ForEach(section.steps) { step in
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text("•").foregroundStyle(AegisDS.accent)
                                        Text("**\(step.title)**: \(step.detail)").font(.system(size: 12.5))
                                    }
                                }
                            }
                        }
                    }

                    KOSCard {
                        VStack(alignment: .leading, spacing: 8) {
                            KOSSectionHeader(title: "Contoh perintah untuk Claude Code", icon: "terminal")
                            Text(agentPrompt).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                            Button("Salin") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(agentPrompt, forType: .string)
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 640, height: 720)
    }
}
