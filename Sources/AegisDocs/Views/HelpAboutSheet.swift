import SwiftUI

struct HelpAboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: HelpTab = .guide

    enum HelpTab: String, CaseIterable, Identifiable {
        case guide = "Panduan Fitur"
        case mcp = "MCP & AI"
        case shortcuts = "Shortcuts"

        var id: String { rawValue }
    }

    private let accentViolet = Color(red: 0.54, green: 0.42, blue: 0.98)

    var body: some View {
        VStack(spacing: 0) {
            // Header / About Banner
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 60, height: 60)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("AegisDocs")
                            .font(.title2.bold())
                        Text("v2.0")
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accentViolet.opacity(0.16))
                            .foregroundStyle(accentViolet)
                            .clipShape(Capsule())
                    }
                    Text("Knowledge Graph, Markdown Notes, Project Blueprints & MCP Hub")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Created by **Jimmy Leonardo** · MIT Open Source")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Button("Tutup") { dismiss() }
                    .buttonStyle(AegisPrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)
            .background(.bar)

            // Clean Tab Selector
            HStack {
                Picker("Section", selection: $selectedTab) {
                    ForEach(HelpTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 360)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .guide:
                        guideTabContent
                    case .mcp:
                        mcpTabContent
                    case .shortcuts:
                        shortcutsTabContent
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 720, height: 640)
    }

    // MARK: - Tab 1: Panduan Fitur Lengkap

    @ViewBuilder
    private var guideTabContent: some View {
        helpCard(
            icon: "doc.text",
            color: accentViolet,
            title: "1. Library & Markdown Notes (⌘N)",
            subtitle: "Tempat menyimpan semua catatan Markdown (.md), course, file lokal, dan dokumentasi.",
            points: [
                "Klik tombol ungu **New Note (⌘N)** untuk langsung membuat halaman Markdown kosong — tersimpan otomatis saat mengetik.",
                "Ketik **`[[`** di dalam catatan untuk memunculkan **autocomplete link** ke catatan/course lain (seperti Obsidian). Klik `[[Link]]` di mode Preview untuk langsung lompat ke dokumen tujuan.",
                "Ketik **`/`** di awal baris untuk membuka **Slash Menu** ala Notion (`/h1`, `/code`, `/checklist`, `/callout`, `/table`, `/link`).",
                "Saat membuka dokumen apa pun, klik tombol **`Connections`** di pojok kanan atas untuk melihat **Mini Local Graph**, **Backlinks**, **Suggested Connections** (otomatis mendeteksi kemiripan makna), dan **MCP Bus**."
            ]
        )

        helpCard(
            icon: "point.3.connected.trianglepath.dotted",
            color: Color(red: 0.22, green: 0.80, blue: 0.65),
            title: "2. Knowledge Graph & Clusters (⌘G)",
            subtitle: "Peta visual seluruh pengetahuan kamu yang otomatis dikelompokkan menjadi cluster topik.",
            points: [
                "Setiap titik (**node**) adalah dokumen/catatan/course, dan garis adalah hubungan antar-dokumen.",
                "Dokumen yang saling terhubung atau mirip topiknya otomatis membentuk **Cluster** berwarna lengkap dengan labelnya.",
                "**Klik 1x** pada node untuk melihat ringkasan & jumlah koneksi; **Double-click** untuk langsung membuka dokumennya.",
                "Klik ikon **slider** di pojok kanan atas Graph untuk mengatur filter cluster, mode grouping (*Auto-Cluster / Category / Type / Tag*), **Auto-Link**, atau menarik koneksi baru secara manual."
            ]
        )

        helpCard(
            icon: "compass.drawing",
            color: .orange,
            title: "3. Project Blueprints (Mode Membangun Fitur)",
            subtitle: "Kumpulkan support docs, checklist, dan keputusan arsitektur untuk membangun sebuah fitur/proyek.",
            points: [
                "Buat 1 Blueprint untuk setiap proyek/fitur yang sedang dibangun (misal: *Auth Service v2* atau *Payment Flow*).",
                "Lampirkan catatan, snippet, API spec, atau temuan AI terkait lewat tombol **Add Support Doc**.",
                "Klik **`Copy AI Build Context`** untuk menyalin seluruh paket konteks proyek (goal + checklist + semua support docs) agar siap ditempel ke AI atau dibaca langsung lewat MCP."
            ]
        )

        helpCard(
            icon: "rectangle.3.group",
            color: .blue,
            title: "4. Architecture Canvas (Papan Visual 2D)",
            subtitle: "Kanvas bebas untuk merancang alur sistem, diagram ide, dan menyusun kartu dokumen.",
            points: [
                "Klik **Add Card** untuk membuat kartu catatan bebas, atau **Drop Doc** untuk menaruh dokumen dari Library ke kanvas.",
                "**Drag** kartu ke mana saja, **double-click** untuk mengedit teks atau membuka dokumen aslinya.",
                "Klik ikon panah **`→`** di sudut kartu lalu klik kartu tujuan untuk menggambar garis koneksi melengkung."
            ]
        )

        helpCard(
            icon: "ellipsis.circle",
            color: .secondary,
            title: "5. Menu Lainnya (Ikon ⋯ di Kiri Bawah)",
            subtitle: "Akses fitur tambahan tanpa memenuhi layar utama.",
            points: [
                "**Theme**: Pilih tampilan **Light**, **Dark**, atau **System**.",
                "**Tools**: Buka **Learning Dashboard**, **Code Playground** (jalankan Swift, JS, Python, Bash), atau download **Docs Packs**.",
                "**Local .md Vault**: Link folder `.md` di Mac kamu agar bisa diedit langsung di AegisDocs, atau ekspor semua catatan ke folder `.md` murni (kompatibel Git & Obsidian) lewat **Export .md Vault Folder**.",
                "**iCloud Sync**: Aktifkan sinkronisasi antar-Mac lewat iCloud Drive."
            ]
        )
    }

    // MARK: - Tab 2: MCP & Kolaborasi AI

    @ViewBuilder
    private var mcpTabContent: some View {
        helpCard(
            icon: "antenna.radiowaves.left.and.right",
            color: .green,
            title: "Cara Menghubungkan MCP (26 Tools Siap Pakai)",
            subtitle: "AI (Antigravity, Claude, Cursor, Windsurf, Gemini CLI) dan MCP lain bisa membaca & memperbarui AegisDocs secara langsung.",
            points: [
                "Klik tombol **Connect MCP** di pojok kiri bawah sidebar → klik **Connect** pada AI client yang kamu pakai, lalu restart AI client.",
                "Semua perubahan dari AI (catatan baru, link antar-doc, Blueprint, atau temuan MCP) otomatis muncul live di AegisDocs."
            ]
        )

        helpCard(
            icon: "sparkles",
            color: accentViolet,
            title: "Contoh Prompt yang Bisa Kamu Pakai ke AI",
            subtitle: "AegisDocs bertindak sebagai memori bersama (*Shared Knowledge Bus*) untuk membangun proyek.",
            points: [
                "**Tarik konteks sebelum ngoding**: \"Panggil `get_build_context` di aegisdocs untuk topik Auth API, lalu bantu saya implementasi flow login.\"",
                "**Simpan temuan dari MCP lain (`aegisceptor` / `aegisquery` / `aegisgate`)**: \"Simpan hasil investigasi endpoint ini ke aegisdocs pakai `publish_finding` di cluster Auth API dan hubungkan ke doc JWT.\"",
                "**Tandai doc lama yang kedaluwarsa**: Saat AI memanggil `publish_finding` dengan parameter `supersedes`, dokumen lama otomatis diberi banner merah **Needs Update (Superseded)**.",
                "**Buat Project Blueprint otomatis**: \"Buat Blueprint di aegisdocs pakai `create_blueprint` untuk fitur Checkout dengan checklist dan tautkan semua doc terkait.\"",
                "**Rapikan graph otomatis**: \"Jalankan `find_orphans_and_suggest_links` di aegisdocs lalu hubungkan dokumen yang relevan pakai `link_docs`.\""
            ]
        )
    }

    // MARK: - Tab 3: Keyboard Shortcuts

    @ViewBuilder
    private var shortcutsTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pintasan Keyboard Utama")
                .font(.headline)

            VStack(spacing: 8) {
                shortcutRow("⌘N", "Buat Markdown Note baru secara instan")
                shortcutRow("⌘⇧N", "Buat file .md lokal asli di disk/folder")
                shortcutRow("⌘G", "Buka Knowledge Graph & Clusters")
                shortcutRow("⌘K", "Fokus ke kotak Search")
                shortcutRow("⌘\\", "Sembunyikan / Tampilkan Sidebar kiri")
                shortcutRow("⌘⌥\\", "Buka / Tutup panel Connections (Backlinks & Local Graph)")
                shortcutRow("⌘⇧D", "Global Hotkey — panggil AegisDocs dari aplikasi mana saja")
                shortcutRow("⌘T / ⌘W", "Buka Web Tab baru / Tutup tab aktif")
                shortcutRow("⌘R", "Jalankan kode di Playground")
                shortcutRow("⌘?", "Buka jendela Panduan & Help ini")
            }
            .padding(14)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.07), lineWidth: 1))
        }
    }

    // MARK: - Components

    private func helpCard(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        points: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                ForEach(points, id: \.self) { point in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .foregroundStyle(color)
                            .fontWeight(.bold)
                        Text(markdownInline(point))
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.leading, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.038))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.075), lineWidth: 1))
    }

    private func shortcutRow(_ keys: String, _ desc: String) -> some View {
        HStack(spacing: 14) {
            Text(keys)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(minWidth: 88)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(desc)
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.88))
            Spacer()
        }
    }

    private func markdownInline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}
