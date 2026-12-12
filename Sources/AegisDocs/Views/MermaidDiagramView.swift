import AppKit
import SwiftUI
import WebKit

/// Renders ```mermaid fenced blocks as interactive Light/Dark-synced diagrams.
/// Uses Mermaid.js in WKWebView when online, with an automatic pure-SVG offline fallback for flowcharts & sequence diagrams.
struct MermaidDiagramBlockView: View {
    let source: String
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSourceCode: Bool = false
    @State private var height: CGFloat = 280

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label("MERMAID DIAGRAM", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.caption2.monospaced().bold())
                    .foregroundStyle(AegisDS.accent)
                Spacer()
                Button {
                    showSourceCode.toggle()
                } label: {
                    Text(showSourceCode ? "Visual" : "Source")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(source, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Copy Mermaid Source")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AegisDS.subtleFill)

            Divider().opacity(0.45)

            if showSourceCode {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(source)
                        .font(.system(size: 12.5, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(12)
                }
            } else {
                MermaidWebView(source: source, isDark: colorScheme == .dark, contentHeight: $height)
                    .frame(height: max(180, min(560, height)))
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
    }
}

private struct MermaidWebView: NSViewRepresentable {
    let source: String
    let isDark: Bool
    @Binding var contentHeight: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(contentHeight: $contentHeight)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "mermaidHeight")
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        loadDiagram(in: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastSource != source || context.coordinator.lastIsDark != isDark {
            context.coordinator.lastSource = source
            context.coordinator.lastIsDark = isDark
            loadDiagram(in: webView)
        }
    }

    private func loadDiagram(in webView: WKWebView) {
        let escaped = source
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let jsEscaped = (try? JSONEncoder().encode(source)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        let theme = isDark ? "dark" : "default"
        let fg = isDark ? "#e6e9f2" : "#1c1f2b"
        let boxBg = isDark ? "#232738" : "#ffffff"
        let boxBorder = isDark ? "#8A6BFA" : "#7c5cf6"

        let html = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8" />
        <style>
          body { margin:0; padding:14px; background:transparent; color:\(fg); font-family:-apple-system,BlinkMacSystemFont,sans-serif; display:flex; justify-content:center; align-items:flex-start; overflow:auto; }
          .mermaid { width:100%; display:flex; justify-content:center; }
          svg { max-width:100%; height:auto; }
        </style>
        </head>
        <body>
        <div id="stage" class="mermaid">\(escaped)</div>
        <script>
        const RAW = \(jsEscaped);
        function reportHeight(){
          const h = Math.max(180, document.body.scrollHeight + 16);
          if(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.mermaidHeight){
            window.webkit.messageHandlers.mermaidHeight.postMessage(h);
          }
        }
        function renderOfflineFallback(){
          const lines = RAW.split('\\n').map(l=>l.trim()).filter(l=>l && !l.startsWith('%%'));
          const edges = [];
          const nodes = new Map();
          const re = /^([A-Za-z0-9_\\-]+)(?:\\[(.*?)\\]|\\((.*?)\\))?\\s*(?:-->|-.->|==>|->|->>)\\s*(?:\\|(.*?)\\|\\s*)?([A-Za-z0-9_\\-]+)(?:\\[(.*?)\\]|\\((.*?)\\))?/;
          lines.forEach(l=>{
            const m = l.match(re);
            if(m){
              const a = m[1], aLbl = m[2]||m[3]||a;
              const lbl = m[4]||'';
              const b = m[5], bLbl = m[6]||m[7]||b;
              if(!nodes.has(a)) nodes.set(a, aLbl);
              if(!nodes.has(b)) nodes.set(b, bLbl);
              edges.push({a,b,lbl});
            }
          });
          if(!nodes.size){ reportHeight(); return; }
          const arr = Array.from(nodes.entries());
          const colW = 190, rowH = 74;
          const cols = Math.min(4, Math.max(1, arr.length));
          const pos = {};
          arr.forEach(([id, lbl], i)=>{
            const c = i % cols, r = Math.floor(i / cols);
            pos[id] = { x: 24 + c * colW, y: 24 + r * rowH, lbl };
          });
          const W = Math.max(420, cols * colW + 40);
          const H = Math.max(180, (Math.floor((arr.length-1)/cols)+1) * rowH + 40);
          let svg = `<svg viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" xmlns="http://www.w3.org/2000/svg">`;
          edges.forEach(e=>{
            const p1 = pos[e.a], p2 = pos[e.b];
            svg += `<line x1="${p1.x+72}" y1="${p1.y+22}" x2="${p2.x+72}" y2="${p2.y+22}" stroke="\(boxBorder)" stroke-width="2" opacity="0.75"/>`;
          });
          arr.forEach(([id, lbl])=>{
            const p = pos[id];
            svg += `<rect x="${p.x}" y="${p.y}" width="144" height="44" rx="10" fill="\(boxBg)" stroke="\(boxBorder)" stroke-width="1.5"/>`;
            svg += `<text x="${p.x+72}" y="${p.y+26}" text-anchor="middle" font-size="12" font-weight="600" fill="\(fg)">${lbl.slice(0,20)}</text>`;
          });
          svg += `</svg>`;
          document.getElementById('stage').innerHTML = svg;
          reportHeight();
        }
        </script>
        <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js" onload="mermaid.initialize({startOnLoad:false, theme:'\(theme)', securityLevel:'loose'}); mermaid.run({querySelector:'.mermaid'}).then(reportHeight).catch(renderOfflineFallback);" onerror="renderOfflineFallback()"></script>
        </body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        @Binding var contentHeight: CGFloat
        var lastSource: String = ""
        var lastIsDark: Bool = false

        init(contentHeight: Binding<CGFloat>) {
            _contentHeight = contentHeight
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if let num = message.body as? NSNumber {
                DispatchQueue.main.async {
                    self.contentHeight = CGFloat(num.doubleValue)
                }
            }
        }
    }
}

/// Checks whether a doc's Git-pinned source file has changed since its recorded commit hash.
enum GitFreshnessStatus: Equatable {
    case unpinned
    case fresh(commit: String)
    case stale(pinned: String, latest: String)
}

enum GitFreshnessService {
    static func currentCommitHash(forFilePath path: String) -> String? {
        let dir = (path as NSString).deletingLastPathComponent
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = ["-C", dir, "log", "-n", "1", "--format=%h", "--", path]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (out?.isEmpty == false) ? out : nil
        } catch {
            return nil
        }
    }

    static func evaluate(filePath: String?, pinnedCommit: String?) -> GitFreshnessStatus {
        guard let filePath, !filePath.isEmpty, let pinnedCommit, !pinnedCommit.isEmpty else {
            return .unpinned
        }
        guard let latest = currentCommitHash(forFilePath: filePath) else {
            return .fresh(commit: pinnedCommit)
        }
        return latest == pinnedCommit ? .fresh(commit: pinnedCommit) : .stale(pinned: pinnedCommit, latest: latest)
    }
}
