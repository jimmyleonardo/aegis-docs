# Panduan AegisDocs

AegisDocs adalah **sumber kebenaran** untuk docs, task, dan agent AI kamu. Panduan yang sama ada di dalam app: **Home → Guide**.

## Mulai dalam 5 langkah
1. **Isi library**: klik **New Note** (⌘N), atau buka folder vault (⚙︎ di Home → *Show in Finder*) lalu taruh file `.md` di sana. File itu akan masuk otomatis.
2. **Pilih AI**: *Settings → AI Librarian*, lalu pilih Claude/OpenAI (isi API key) atau Ollama (lokal). Tanpa AI, pencarian dan heal tetap jalan; hanya jawaban tertulis yang tidak.
3. **Tekan Heal now** di Home. Ini membangun index pencarian dan memeriksa library: link rusak, duplikat, docs usang.
4. **Hubungkan Claude Code / Cursor**: klik **Connect MCP** di kiri bawah. Agent di IDE langsung bisa membaca docs dan Work Items.
5. **Petakan repo**: buka **Architecture → Choose repo** untuk melihat modul mana yang belum punya docs.

## Layar-layar
| Layar | Untuk apa | Yang perlu diketahui |
|---|---|---|
| **Home** | Ringkasan kesehatan library | *Review* = semua perbaikan menunggu persetujuanmu; *Auto* = perbaikan kecil yang aman langsung diterapkan. *Heal now* menjalankan pemeriksaan (otomatis juga tiap 10 menit). |
| **Ask Library** | Bertanya ke docs kamu | Jawaban hanya dari docs, dengan sumber `[1] [2]` yang bisa diklik. *Save as doc* menyimpan jawaban bagus sebagai doc baru. |
| **Work Items** | Ide, PRD, bug, task | Isi *acceptance criteria* (syarat selesai yang bisa dites). *Draft criteria* / *Break into tasks* memakai AI. Geser kartu Inbox → Spec'd → **Ready**; agent mengambil task dari Ready. Tanpa MCP: *Copy agent context*. |
| **Heal Queue** | Usulan perbaikan | Lihat diff (merah = hapus, hijau = tambah), lalu *Apply* atau *Dismiss*. Semua perubahan bisa di-undo lewat version history. *Code drift* = doc lebih tua dari kodenya. |
| **Architecture** | Peta repo | "no docs" merah = belum terdokumentasi; segitiga oranye = docs usang; garis merah putus-putus = dependensi melingkar. |
| **Databases** | Tabel / board ala Notion | Ubah status lewat kolom Status, atau geser kartu di Board. |
| **Insights** | Mengukur kualitas | *RAG Evals*: MRR lebih tinggi = pencarian lebih baik, lalu *Use best configuration*. *Usage*: pemakaian AI dan token. *Healing*: persentase usulan yang kamu terima. |

## Privasi (⚙︎ di Home)
- **Local-only**: tidak ada data yang dikirim ke AI online (pakai embedding Apple + Ollama).
- **Redact secrets**: API key, token, password, dan email disensor sebelum dikirim ke AI online.

## Alur kerja dengan Claude Code
1. Buat Work Item (di app, atau minta agent: *"create an aegisdocs work item: bug …"*).
2. Lengkapi acceptance criteria, lalu pindahkan ke **Ready**.
3. Di Claude Code:
   > Use aegisdocs: call `next_task` for my repo, then `get_task_context`. Implement it with tests, run the build, then `report_progress` with status review and any lesson learned.
4. Cek hasilnya di **Work Items** (status *In Review*, log agent, hasil test), lalu review PR-nya.
5. Kalau ada doc yang jadi usang, agent memanggil `report_outdated`, dan doc itu muncul di **Heal Queue**.

## Tanya-jawab
- **Library saya kosong / angka 0 semua?** Isi docs dulu (langkah 1), lalu tekan *Heal now*.
- **Ask Library tidak menulis jawaban?** Pilih AI provider (langkah 2). Tanpa AI, yang ditampilkan adalah potongan docs yang paling relevan.
- **Aman tidak perbaikan otomatisnya?** Mode *Review* tidak mengubah apa pun tanpa persetujuanmu, dan setiap perubahan bisa di-undo.
- **Di mana file saya?** ⚙︎ di Home → *Markdown vault → Show in Finder*.
