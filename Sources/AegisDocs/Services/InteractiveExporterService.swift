import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Archify-inspired Exporter: generates self-contained offline Interactive HTML files
/// (with Light/Dark toggle, search, node details, and Upstream/Downstream reach)
/// and crisp 1200x630 Share Card PNGs for Knowledge Graph & Spatial Canvas.
@MainActor
enum InteractiveExporterService {

    // MARK: - 1. Export Knowledge Graph as Standalone Interactive HTML

    static func exportGraphToInteractiveHTML(
        snapshot: GraphSnapshot,
        positions: [String: CGPoint],
        title: String = "AegisDocs Knowledge Graph",
        highlightedNodeIDs: Set<String>? = nil,
        traceSummary: String? = nil
    ) -> Bool {
        let panel = NSSavePanel()
        panel.title = "Export Interactive HTML Graph"
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = "aegisdocs-graph.html"
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        let html = buildInteractiveGraphHTML(
            snapshot: snapshot,
            positions: positions,
            title: title,
            highlightedNodeIDs: highlightedNodeIDs,
            traceSummary: traceSummary
        )
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 2. Export Knowledge Graph as 1200x630 Share Card PNG

    static func exportGraphShareCardPNG(
        snapshot: GraphSnapshot,
        positions: [String: CGPoint],
        highlightedNodeIDs: Set<String>?,
        highlightedEdgeIDs: Set<String>?,
        traceTitle: String?,
        isDark: Bool
    ) -> Bool {
        let panel = NSSavePanel()
        panel.title = "Export Graph Share Card (PNG)"
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "aegisdocs-share-card.png"
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        let size = CGSize(width: 1200, height: 630)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * 2),
            pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep, let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        let cg = ctx.cgContext
        cg.scaleBy(x: 2.0, y: 2.0)

        // Flip to top-left origin
        cg.translateBy(x: 0, y: size.height)
        cg.scaleBy(x: 1, y: -1)

        // Background
        let bg = isDark ? NSColor(red: 0.075, green: 0.08, blue: 0.11, alpha: 1) : NSColor(red: 0.97, green: 0.975, blue: 0.99, alpha: 1)
        cg.setFillColor(bg.cgColor)
        cg.fill(CGRect(origin: .zero, size: size))

        // Normalize positions to fit inside card margins
        let pts = snapshot.nodes.compactMap { positions[$0.id] }
        let minX = pts.map(\.x).min() ?? -200
        let maxX = pts.map(\.x).max() ?? 200
        let minY = pts.map(\.y).min() ?? -150
        let maxY = pts.map(\.y).max() ?? 150
        let spanX = max(120, maxX - minX)
        let spanY = max(120, maxY - minY)

        let drawRect = CGRect(x: 70, y: 92, width: size.width - 140, height: size.height - 150)
        let scale = min(drawRect.width / spanX, drawRect.height / spanY) * 0.88
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2

        func mapPt(_ p: CGPoint) -> CGPoint {
            CGPoint(
                x: drawRect.midX + (p.x - centerX) * scale,
                y: drawRect.midY + (p.y - centerY) * scale
            )
        }

        // Draw edges
        for edge in snapshot.edges {
            guard let pA = positions[edge.sourceID], let pB = positions[edge.targetID] else { continue }
            let a = mapPt(pA)
            let b = mapPt(pB)
            let isEdgeHighlighted = highlightedEdgeIDs?.contains(edge.id) ?? false
            let isDimmed = (highlightedNodeIDs != nil) && !isEdgeHighlighted
            let strokeColor: NSColor = isEdgeHighlighted
                ? NSColor(red: 0.56, green: 0.44, blue: 1.0, alpha: 0.95)
                : (isDark ? NSColor.white.withAlphaComponent(isDimmed ? 0.05 : 0.22) : NSColor.black.withAlphaComponent(isDimmed ? 0.05 : 0.18))
            cg.setStrokeColor(strokeColor.cgColor)
            cg.setLineWidth(isEdgeHighlighted ? 2.6 : 1.2)
            cg.move(to: a)
            cg.addLine(to: b)
            cg.strokePath()
        }

        // Draw nodes
        for node in snapshot.nodes {
            guard let wp = positions[node.id] else { continue }
            let p = mapPt(wp)
            let isHi = highlightedNodeIDs?.contains(node.id) ?? true
            let r: CGFloat = min(14, 6 + CGFloat(node.degree) * 0.8)
            let baseColor = NSColor(snapshot.clustersByID[node.clusterID]?.color ?? .purple)
            cg.setFillColor(baseColor.withAlphaComponent(isHi ? 0.95 : 0.18).cgColor)
            cg.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))

            if isHi && (highlightedNodeIDs != nil || node.degree >= 2 || snapshot.nodes.count <= 24) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: isDark ? NSColor.white.withAlphaComponent(0.92) : NSColor.black.withAlphaComponent(0.88)
                ]
                let label = String(node.title.prefix(24))
                let ns = label as NSString
                let sz = ns.size(withAttributes: attrs)
                ns.draw(at: CGPoint(x: p.x - sz.width / 2, y: p.y + r + 4), withAttributes: attrs)
            }
        }

        // Top Header Bar
        let headerTitle = traceTitle ?? "AegisDocs Knowledge Graph"
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .bold),
            .foregroundColor: isDark ? NSColor.white : NSColor.black
        ]
        (headerTitle as NSString).draw(at: CGPoint(x: 36, y: 24), withAttributes: titleAttrs)

        let subText = "\(snapshot.nodes.count) docs  •  \(snapshot.edges.count) links  •  \(snapshot.clusters.count) clusters"
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: isDark ? NSColor.white.withAlphaComponent(0.6) : NSColor.black.withAlphaComponent(0.55)
        ]
        (subText as NSString).draw(at: CGPoint(x: 36, y: 54), withAttributes: subAttrs)

        // Footer watermark
        let footer = "Generated with AegisDocs"
        let footAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor(red: 0.56, green: 0.44, blue: 1.0, alpha: 0.9)
        ]
        let fSize = (footer as NSString).size(withAttributes: footAttrs)
        (footer as NSString).draw(at: CGPoint(x: size.width - fSize.width - 36, y: size.height - 32), withAttributes: footAttrs)

        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try pngData.write(to: url, options: .atomic)
            NSWorkspace.shared.open(url)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 3. Export Spatial Canvas Board as Standalone Interactive HTML (with Story Mode!)

    static func exportCanvasToInteractiveHTML(board: SpatialCanvasBoard) -> Bool {
        let panel = NSSavePanel()
        panel.title = "Export Interactive Canvas HTML"
        panel.allowedContentTypes = [.html]
        let slug = board.title.lowercased().replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(slug.isEmpty ? "canvas" : slug).html"
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        let html = buildInteractiveCanvasHTML(board: board)
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 4. Export Visual Diagram Studio Mermaid as Standalone Interactive HTML

    static func exportMermaidDiagramHTML(title: String, diagramType: String, mermaidCode: String) -> Bool {
        let panel = NSSavePanel()
        panel.title = "Export Interactive Diagram HTML"
        panel.allowedContentTypes = [.html]
        let slug = title.lowercased().replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(slug.isEmpty ? "diagram" : slug).html"
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        let escaped = mermaidCode
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let html = """
        <!DOCTYPE html>
        <html lang="en" data-theme="dark">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width,initial-scale=1" />
        <title>\(title) — AegisDocs Diagram</title>
        <style>
          :root[data-theme="dark"] { --bg:#101219; --panel:#1a1e2b; --border:#2b3145; --text:#eef0f8; --muted:#9aa3b8; --accent:#8A6BFA; }
          :root[data-theme="light"] { --bg:#f5f6fa; --panel:#ffffff; --border:#dfe3ee; --text:#181b26; --muted:#5c6478; --accent:#7c5cf6; }
          * { box-sizing:border-box; margin:0; padding:0; font-family:-apple-system,BlinkMacSystemFont,system-ui,sans-serif; }
          body { background:var(--bg); color:var(--text); height:100vh; display:flex; flex-direction:column; }
          header { height:56px; padding:0 22px; background:var(--panel); border-bottom:1px solid var(--border); display:flex; align-items:center; gap:10px; }
          header h1 { font-size:16px; font-weight:700; }
          .pill { font-size:11px; font-weight:600; padding:3px 9px; border-radius:99px; background:rgba(138,107,250,0.16); color:var(--accent); margin-right:auto; }
          button { height:34px; padding:0 12px; border-radius:9px; border:1px solid var(--border); background:var(--panel); color:var(--text); font-size:12.5px; font-weight:600; cursor:pointer; }
          main { flex:1; overflow:auto; display:flex; justify-content:center; align-items:center; padding:32px; }
          #stage { transform-origin:center center; transition:transform 0.15s ease; }
          @media print { header { display:none; } body { background:#fff; color:#000; } }
        </style>
        </head>
        <body>
        <header>
          <h1>\(title)</h1>
          <span class="pill">\(diagramType)</span>
          <button onclick="zoom(-0.15)">−</button>
          <button onclick="resetZoom()">100%</button>
          <button onclick="zoom(0.15)">+</button>
          <button onclick="toggleTheme()">Light / Dark</button>
          <button onclick="window.print()">Print / PDF</button>
        </header>
        <main><div id="stage"><div class="mermaid" id="m">\(escaped)</div></div></main>
        <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"></script>
        <script>
        let sc = 1.0;
        const src = document.getElementById('m').textContent;
        function zoom(d){ sc = Math.max(0.4, Math.min(2.4, sc + d)); document.getElementById('stage').style.transform = `scale(${sc})`; }
        function resetZoom(){ sc = 1.0; document.getElementById('stage').style.transform = 'scale(1)'; }
        function renderM(){
          const th = document.documentElement.getAttribute('data-theme') === 'dark' ? 'dark' : 'default';
          mermaid.initialize({ startOnLoad:false, theme:th, securityLevel:'loose' });
          const el = document.getElementById('m');
          el.removeAttribute('data-processed');
          el.textContent = src;
          mermaid.run({ querySelector:'.mermaid' });
        }
        function toggleTheme(){
          const el = document.documentElement;
          el.setAttribute('data-theme', el.getAttribute('data-theme') === 'dark' ? 'light' : 'dark');
          renderM();
        }
        renderM();
        </script>
        </body>
        </html>
        """
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 5. Export Archify-Style One-Page Explainer HTML (Conclusion-First + Synced Diagram + 4 Styles)

    static func exportOnePageExplainerHTML(
        title: String,
        conclusion: String,
        steps: [(title: String, done: Bool)],
        notesMarkdown: String,
        linkedDocs: [(title: String, subtitle: String, kind: String)]
    ) -> Bool {
        let panel = NSSavePanel()
        panel.title = "Export One-Page Explainer (HTML)"
        panel.allowedContentTypes = [.html]
        let slug = title.lowercased().replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(slug.isEmpty ? "explainer" : slug)-explainer.html"
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        let html = buildOnePageExplainerHTML(
            title: title,
            conclusion: conclusion,
            steps: steps,
            notesMarkdown: notesMarkdown,
            linkedDocs: linkedDocs
        )
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            return true
        } catch {
            return false
        }
    }

    static func buildOnePageExplainerHTML(
        title: String,
        conclusion: String,
        steps: [(title: String, done: Bool)],
        notesMarkdown: String,
        linkedDocs: [(title: String, subtitle: String, kind: String)]
    ) -> String {
        let stepsHTML = steps.enumerated().map { idx, s in
            """
            <div class="step-card" onclick="focusStep(\(idx))" id="step-\(idx)">
              <div class="step-num \(s.done ? "done" : "")">\(idx + 1)</div>
              <div class="step-body">
                <div class="step-title">\(htmlEscape(s.title))</div>
                <div class="step-meta">\(s.done ? "Completed" : "Planned")</div>
              </div>
            </div>
            """
        }.joined(separator: "\n")

        let docsHTML = linkedDocs.enumerated().map { idx, d in
            """
            <div class="node-box" id="doc-\(idx)" onclick="focusDoc(\(idx))">
              <div class="node-kind">\(htmlEscape(d.kind))</div>
              <div class="node-title">\(htmlEscape(d.title))</div>
              <div class="node-sub">\(htmlEscape(d.subtitle))</div>
            </div>
            """
        }.joined(separator: "\n")

        let safeNotes = htmlEscape(notesMarkdown)

        return """
        <!DOCTYPE html>
        <html lang="en" data-theme="dark" data-style="technical">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width,initial-scale=1" />
        <title>\(htmlEscape(title)) — One-Page Explainer</title>
        <style>
          :root[data-theme="dark"] { --bg:#0f1118; --panel:#181b26; --card:#1f2332; --border:#2b3145; --text:#eef0f8; --muted:#9aa3b8; --accent:#8A6BFA; }
          :root[data-theme="light"] { --bg:#f6f7fb; --panel:#ffffff; --card:#ffffff; --border:#e0e4ef; --text:#181b26; --muted:#5c6478; --accent:#7c5cf6; }
          :root[data-style="editorial"] { --accent:#d97706; --font:Georgia,serif; }
          :root[data-style="executive"] { --accent:#2563eb; --font:-apple-system,BlinkMacSystemFont,sans-serif; }
          :root[data-style="minimal"] { --accent:#10b981; --font:-apple-system,BlinkMacSystemFont,sans-serif; }
          :root[data-style="technical"] { --font:-apple-system,BlinkMacSystemFont,"SF Pro Text",sans-serif; }
          * { box-sizing:border-box; margin:0; padding:0; }
          body { background:var(--bg); color:var(--text); font-family:var(--font,-apple-system,sans-serif); line-height:1.55; }
          header { position:sticky; top:0; z-index:10; height:56px; padding:0 24px; background:var(--panel); border-bottom:1px solid var(--border); display:flex; align-items:center; gap:8px; }
          header .brand { font-weight:700; font-size:14px; margin-right:auto; color:var(--accent); }
          button, select { height:34px; padding:0 12px; border-radius:9px; border:1px solid var(--border); background:var(--card); color:var(--text); font-size:12.5px; font-weight:600; cursor:pointer; }
          .wrap { max-width:1120px; margin:0 auto; padding:28px 24px 64px; display:flex; flex-direction:column; gap:24px; }
          .hero { background:var(--panel); border:1px solid var(--border); border-left:4px solid var(--accent); border-radius:14px; padding:22px 24px; }
          .hero .kicker { font-size:11px; font-weight:700; letter-spacing:0.08em; color:var(--accent); text-transform:uppercase; margin-bottom:6px; }
          .hero h1 { font-size:26px; font-weight:800; margin-bottom:8px; }
          .hero p { font-size:15px; color:var(--muted); }
          .split { display:grid; grid-template-columns:1.1fr 0.9fr; gap:20px; align-items:start; }
          @media(max-width:860px){ .split { grid-template-columns:1fr; } }
          .panel { background:var(--panel); border:1px solid var(--border); border-radius:14px; padding:18px; }
          .panel h2 { font-size:12px; font-weight:700; letter-spacing:0.07em; color:var(--muted); text-transform:uppercase; margin-bottom:12px; }
          .step-card { display:flex; gap:12px; padding:12px; border-radius:10px; border:1px solid var(--border); background:var(--card); margin-bottom:8px; cursor:pointer; transition:border-color 0.15s, transform 0.15s; }
          .step-card.active { border-color:var(--accent); box-shadow:0 0 0 2px rgba(138,107,250,0.22); }
          .step-num { width:26px; height:26px; border-radius:99px; background:rgba(138,107,250,0.16); color:var(--accent); font-size:12px; font-weight:700; display:flex; align-items:center; justify-content:center; flex-shrink:0; }
          .step-num.done { background:rgba(16,185,129,0.18); color:#10b981; }
          .step-title { font-size:13.5px; font-weight:600; }
          .step-meta { font-size:11.5px; color:var(--muted); margin-top:2px; }
          .node-grid { display:grid; grid-template-columns:repeat(auto-fill,minmax(170px,1fr)); gap:10px; }
          .node-box { padding:12px; border-radius:10px; border:1px solid var(--border); background:var(--card); cursor:pointer; transition:border-color 0.15s; }
          .node-box.active { border-color:var(--accent); box-shadow:0 0 0 2px rgba(138,107,250,0.28); }
          .node-kind { font-size:10.5px; font-weight:700; color:var(--accent); text-transform:uppercase; }
          .node-title { font-size:13px; font-weight:700; margin-top:4px; }
          .node-sub { font-size:11.5px; color:var(--muted); margin-top:3px; }
          pre.notes { white-space:pre-wrap; font-family:ui-monospace,SFMono-Regular,monospace; font-size:12.5px; color:var(--text); background:var(--card); padding:14px; border-radius:10px; border:1px solid var(--border); }
          @media print { header { display:none; } body { background:#fff; color:#000; } }
        </style>
        </head>
        <body>
        <header>
          <div class="brand">AegisDocs One-Page Explainer</div>
          <select onchange="document.documentElement.setAttribute('data-style', this.value)">
            <option value="technical">Style: Technical</option>
            <option value="editorial">Style: Editorial</option>
            <option value="executive">Style: Executive</option>
            <option value="minimal">Style: Minimal</option>
          </select>
          <button onclick="const el=document.documentElement; el.setAttribute('data-theme', el.getAttribute('data-theme')==='dark'?'light':'dark')">Light / Dark</button>
          <button onclick="window.print()">Print / PDF</button>
        </header>
        <div class="wrap">
          <section class="hero">
            <div class="kicker">Conclusion First</div>
            <h1>\(htmlEscape(title))</h1>
            <p>\(htmlEscape(conclusion.isEmpty ? "Interactive architecture explainer generated from AegisDocs." : conclusion))</p>
          </section>

          <section class="split">
            <div class="panel">
              <h2>Walkthrough Steps (\(steps.count))</h2>
              \(stepsHTML.isEmpty ? "<p style='color:var(--muted);font-size:13px'>No checklist steps added yet.</p>" : stepsHTML)
            </div>
            <div class="panel">
              <h2>Linked Support Docs & Components (\(linkedDocs.count))</h2>
              <div class="node-grid">
                \(docsHTML.isEmpty ? "<p style='color:var(--muted);font-size:13px'>Attach support docs to map components here.</p>" : docsHTML)
              </div>
            </div>
          </section>

          \(notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : """
          <section class="panel">
            <h2>Architecture Notes & References</h2>
            <pre class="notes">\(safeNotes)</pre>
          </section>
          """)
        </div>
        <script>
        function focusStep(i){
          document.querySelectorAll('.step-card').forEach((e,idx)=>e.classList.toggle('active', idx===i));
          const docs = document.querySelectorAll('.node-box');
          if(docs.length){ docs.forEach((d,idx)=>d.classList.toggle('active', idx === (i % docs.length))); }
        }
        function focusDoc(i){
          document.querySelectorAll('.node-box').forEach((e,idx)=>e.classList.toggle('active', idx===i));
        }
        </script>
        </body>
        </html>
        """
    }

    private static func htmlEscape(_ str: String) -> String {
        str.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: - HTML Builders

    private static func jsonEscape(_ str: String) -> String {
        guard let data = try? JSONEncoder().encode(str),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }

    private static func buildInteractiveGraphHTML(
        snapshot: GraphSnapshot,
        positions: [String: CGPoint],
        title: String,
        highlightedNodeIDs: Set<String>?,
        traceSummary: String?
    ) -> String {
        let palette = ["#8A6BFA", "#3B82F6", "#10B981", "#F59E0B", "#EC4899", "#06B6D4", "#EF4444"]
        var clusterIndexMap: [String: Int] = [:]
        for (i, c) in snapshot.clusters.enumerated() {
            clusterIndexMap[c.id] = i % palette.count
        }

        let nodesJSON = snapshot.nodes.map { node -> String in
            let pt = positions[node.id] ?? .zero
            let col = palette[clusterIndexMap[node.clusterID] ?? 0]
            let clusterName = snapshot.clustersByID[node.clusterID]?.name ?? node.category
            let isHi = highlightedNodeIDs?.contains(node.id) ?? false
            return """
            {"id":\(jsonEscape(node.id)),"title":\(jsonEscape(node.title)),"subtitle":\(jsonEscape(node.subtitle)),"cluster":\(jsonEscape(clusterName)),"color":"\(col)","degree":\(node.degree),"tags":[\(node.tags.map(jsonEscape).joined(separator: ","))],"x":\(String(format: "%.1f", pt.x)),"y":\(String(format: "%.1f", pt.y)),"hi":\(isHi ? "true" : "false")}
            """
        }.joined(separator: ",\n")

        let edgesJSON = snapshot.edges.map { edge -> String in
            return """
            {"source":\(jsonEscape(edge.sourceID)),"target":\(jsonEscape(edge.targetID)),"relation":\(jsonEscape(edge.relation.displayName)),"implicit":\(edge.isImplicit ? "true" : "false")}
            """
        }.joined(separator: ",\n")

        return """
        <!DOCTYPE html>
        <html lang="en" data-theme="dark">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width,initial-scale=1" />
        <title>\(title)</title>
        <style>
          :root[data-theme="dark"] { --bg:#11131a; --panel:#1a1d28; --border:#2b3042; --text:#eef0f8; --muted:#9aa3b8; --accent:#8A6BFA; }
          :root[data-theme="light"] { --bg:#f5f6fa; --panel:#ffffff; --border:#dfe3ee; --text:#181b26; --muted:#5c6478; --accent:#7c5cf6; }
          * { box-sizing:border-box; margin:0; padding:0; font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif; }
          body { background:var(--bg); color:var(--text); height:100vh; display:flex; flex-direction:column; overflow:hidden; }
          header { height:56px; padding:0 20px; background:var(--panel); border-bottom:1px solid var(--border); display:flex; align-items:center; gap:12px; }
          header h1 { font-size:16px; font-weight:700; }
          header .sub { font-size:12px; color:var(--muted); margin-right:auto; }
          input.search { height:34px; padding:0 12px; border-radius:9px; border:1px solid var(--border); background:var(--bg); color:var(--text); font-size:13px; width:220px; }
          button { height:34px; padding:0 12px; border-radius:9px; border:1px solid var(--border); background:var(--panel); color:var(--text); font-size:12.5px; font-weight:600; cursor:pointer; }
          button.primary { background:var(--accent); color:#fff; border-color:transparent; }
          main { flex:1; position:relative; overflow:hidden; }
          svg { width:100%; height:100%; cursor:grab; }
          svg:active { cursor:grabbing; }
          .hud { position:absolute; left:18px; bottom:18px; width:340px; background:var(--panel); border:1px solid var(--border); border-radius:12px; padding:14px; box-shadow:0 12px 32px rgba(0,0,0,0.25); display:none; }
          .hud.show { display:block; }
          .hud h3 { font-size:14px; margin-bottom:4px; }
          .hud p { font-size:12px; color:var(--muted); margin-bottom:10px; }
          .hud .btns { display:flex; gap:6px; flex-wrap:wrap; }
          .badge { display:inline-block; padding:2px 8px; border-radius:99px; font-size:11px; background:rgba(138,107,250,0.16); color:var(--accent); margin-bottom:8px; }
        </style>
        </head>
        <body>
        <header>
          <h1>\(title)</h1>
          <span class="sub">\(traceSummary ?? "\(snapshot.nodes.count) docs • \(snapshot.edges.count) links")</span>
          <input class="search" id="q" placeholder="Search node or #tag..." />
          <button id="resetBtn">Reset View</button>
          <button id="themeBtn">Toggle Theme</button>
        </header>
        <main>
          <svg id="svg"><g id="vp"></g></svg>
          <div class="hud" id="hud">
            <span class="badge" id="hudCluster"></span>
            <h3 id="hudTitle"></h3>
            <p id="hudSub"></p>
            <div class="btns">
              <button class="primary" id="btnUp">Upstream Reach</button>
              <button class="primary" id="btnDown">Downstream Reach</button>
              <button id="btnClear">Clear Trace</button>
            </div>
          </div>
        </main>
        <script>
        const NODES = [\(nodesJSON)];
        const EDGES = [\(edgesJSON)];
        const svg = document.getElementById('svg');
        const vp = document.getElementById('vp');
        const hud = document.getElementById('hud');
        let scale = 0.9, panX = window.innerWidth/2, panY = (window.innerHeight-56)/2;
        let selected = null, traceSet = null, traceEdges = null, query = '';

        function updateTransform(){ vp.setAttribute('transform', `translate(${panX},${panY}) scale(${scale})`); }
        function bfs(start, dir){
          const vis = new Set([start]), eSet = new Set(), q = [start];
          while(q.length){
            const cur = q.shift();
            EDGES.forEach((e, idx)=>{
              if(e.implicit) return;
              if(dir==='up' && e.source===cur){ eSet.add(idx); if(!vis.has(e.target)){ vis.add(e.target); q.push(e.target); } }
              if(dir==='down' && e.target===cur){ eSet.add(idx); if(!vis.has(e.source)){ vis.add(e.source); q.push(e.source); } }
            });
          }
          return {vis, eSet};
        }

        function render(){
          vp.innerHTML = '';
          const byId = Object.fromEntries(NODES.map(n=>[n.id,n]));
          EDGES.forEach((e, idx)=>{
            const a = byId[e.source], b = byId[e.target]; if(!a||!b) return;
            const hi = traceEdges ? traceEdges.has(idx) : (selected && (e.source===selected || e.target===selected));
            const dim = (traceEdges || selected) && !hi;
            const line = document.createElementNS('http://www.w3.org/2000/svg','line');
            line.setAttribute('x1', a.x); line.setAttribute('y1', a.y);
            line.setAttribute('x2', b.x); line.setAttribute('y2', b.y);
            line.setAttribute('stroke', hi ? '#8A6BFA' : (e.implicit ? 'rgba(150,160,190,0.18)' : 'rgba(150,160,190,0.42)'));
            line.setAttribute('stroke-width', hi ? 2.6 : 1.2);
            line.setAttribute('opacity', dim ? 0.12 : 1);
            if(e.implicit) line.setAttribute('stroke-dasharray','4,4');
            vp.appendChild(line);
          });
          NODES.forEach(n=>{
            const matchQ = !query || n.title.toLowerCase().includes(query) || n.cluster.toLowerCase().includes(query) || n.tags.some(t=>t.includes(query));
            const hi = traceSet ? traceSet.has(n.id) : (selected ? n.id===selected : matchQ);
            const dim = !matchQ || ((traceSet || selected) && !hi);
            const g = document.createElementNS('http://www.w3.org/2000/svg','g');
            g.style.cursor = 'pointer';
            g.setAttribute('opacity', dim ? 0.16 : 1);
            const c = document.createElementNS('http://www.w3.org/2000/svg','circle');
            const r = Math.min(14, 6 + n.degree * 0.7);
            c.setAttribute('cx', n.x); c.setAttribute('cy', n.y); c.setAttribute('r', r);
            c.setAttribute('fill', n.color);
            c.setAttribute('stroke', n.id===selected ? '#fff' : 'rgba(255,255,255,0.35)');
            c.setAttribute('stroke-width', n.id===selected ? 2.5 : 1);
            const t = document.createElementNS('http://www.w3.org/2000/svg','text');
            t.setAttribute('x', n.x); t.setAttribute('y', n.y + r + 14);
            t.setAttribute('text-anchor','middle'); t.setAttribute('font-size','11');
            t.setAttribute('fill','currentColor'); t.textContent = n.title.slice(0,26);
            g.appendChild(c); g.appendChild(t);
            g.onclick = (ev)=>{ ev.stopPropagation(); selectNode(n); };
            vp.appendChild(g);
          });
          updateTransform();
        }

        function selectNode(n){
          selected = n.id; traceSet = null; traceEdges = null;
          document.getElementById('hudCluster').textContent = n.cluster;
          document.getElementById('hudTitle').textContent = n.title;
          document.getElementById('hudSub').textContent = n.subtitle || n.tags.map(t=>'#'+t).join(' ');
          hud.classList.add('show');
          render();
        }

        document.getElementById('btnUp').onclick = ()=>{ if(!selected) return; const r = bfs(selected,'up'); traceSet=r.vis; traceEdges=r.eSet; render(); };
        document.getElementById('btnDown').onclick = ()=>{ if(!selected) return; const r = bfs(selected,'down'); traceSet=r.vis; traceEdges=r.eSet; render(); };
        document.getElementById('btnClear').onclick = ()=>{ selected=null; traceSet=null; traceEdges=null; hud.classList.remove('show'); render(); };
        document.getElementById('q').oninput = (e)=>{ query = e.target.value.trim().toLowerCase(); render(); };
        document.getElementById('resetBtn').onclick = ()=>{ scale=0.9; panX=window.innerWidth/2; panY=(window.innerHeight-56)/2; updateTransform(); };
        document.getElementById('themeBtn').onclick = ()=>{ const el=document.documentElement; el.setAttribute('data-theme', el.getAttribute('data-theme')==='dark'?'light':'dark'); };

        let dragging=false, sx=0, sy=0;
        svg.onmousedown = (e)=>{ dragging=true; sx=e.clientX-panX; sy=e.clientY-panY; };
        window.onmousemove = (e)=>{ if(!dragging) return; panX=e.clientX-sx; panY=e.clientY-sy; updateTransform(); };
        window.onmouseup = ()=>{ dragging=false; };
        svg.onwheel = (e)=>{ e.preventDefault(); scale = Math.max(0.2, Math.min(2.5, scale * (e.deltaY>0 ? 0.92 : 1.08))); updateTransform(); };
        svg.onclick = ()=>{ selected=null; traceSet=null; traceEdges=null; hud.classList.remove('show'); render(); };
        render();
        </script>
        </body>
        </html>
        """
    }

    private static func buildInteractiveCanvasHTML(board: SpatialCanvasBoard) -> String {
        let palette = ["#8A6BFA", "#3B82F6", "#10B981", "#F59E0B", "#EC4899"]
        let cardsJSON = board.cards.map { c -> String in
            let col = palette[abs(c.colorIndex) % palette.count]
            return """
            {"id":\(jsonEscape(c.id.uuidString)),"title":\(jsonEscape(c.title)),"body":\(jsonEscape(c.bodyText)),"x":\(Int(c.x)),"y":\(Int(c.y)),"w":\(Int(c.width)),"h":\(Int(c.height)),"color":"\(col)"}
            """
        }.joined(separator: ",\n")

        let connsJSON = board.connections.map { cn -> String in
            return """
            {"from":\(jsonEscape(cn.fromCardID.uuidString)),"to":\(jsonEscape(cn.toCardID.uuidString)),"label":\(jsonEscape(cn.label))}
            """
        }.joined(separator: ",\n")

        let stepsJSON = board.storySteps.map { s -> String in
            return """
            {"cardID":\(jsonEscape(s.cardID.uuidString)),"title":\(jsonEscape(s.title)),"caption":\(jsonEscape(s.caption))}
            """
        }.joined(separator: ",\n")

        return """
        <!DOCTYPE html>
        <html lang="en" data-theme="dark">
        <head>
        <meta charset="utf-8" />
        <title>\(board.title) — AegisDocs Canvas</title>
        <style>
          :root[data-theme="dark"] { --bg:#11131a; --card:#1b1f2c; --border:#2c3246; --text:#eef0f8; --muted:#9aa3b8; --accent:#8A6BFA; }
          :root[data-theme="light"] { --bg:#f5f6fa; --card:#ffffff; --border:#dde2ee; --text:#181b26; --muted:#5c6478; --accent:#7c5cf6; }
          * { box-sizing:border-box; margin:0; padding:0; font-family:-apple-system,BlinkMacSystemFont,system-ui,sans-serif; }
          body { background:var(--bg); color:var(--text); height:100vh; display:flex; flex-direction:column; overflow:hidden; }
          header { height:56px; padding:0 20px; background:var(--card); border-bottom:1px solid var(--border); display:flex; align-items:center; gap:10px; }
          header h1 { font-size:16px; font-weight:700; margin-right:auto; }
          button { height:34px; padding:0 12px; border-radius:9px; border:1px solid var(--border); background:var(--card); color:var(--text); font-size:12.5px; font-weight:600; cursor:pointer; }
          button.primary { background:var(--accent); color:#fff; border-color:transparent; }
          #stage { flex:1; position:relative; overflow:hidden; }
          #world { position:absolute; inset:0; transform-origin:0 0; }
          .card { position:absolute; background:var(--card); border:1.5px solid var(--border); border-radius:12px; padding:12px 14px; box-shadow:0 8px 24px rgba(0,0,0,0.2); transition:box-shadow 0.2s, border-color 0.2s; }
          .card.active { border-color:var(--accent); box-shadow:0 0 0 3px rgba(138,107,250,0.35), 0 12px 32px rgba(0,0,0,0.3); }
          .card h3 { font-size:13.5px; margin-bottom:6px; }
          .card p { font-size:12px; color:var(--muted); white-space:pre-wrap; line-height:1.45; }
          .storybar { position:absolute; left:50%; bottom:20px; transform:translateX(-50%); background:var(--card); border:1px solid var(--border); border-radius:14px; padding:12px 16px; display:none; align-items:center; gap:14px; max-width:680px; box-shadow:0 14px 36px rgba(0,0,0,0.3); }
          .storybar.show { display:flex; }
        </style>
        </head>
        <body>
        <header>
          <h1>\(board.title)</h1>
          <button class="primary" id="storyBtn">Story Walkthrough</button>
          <button id="themeBtn">Toggle Theme</button>
        </header>
        <div id="stage">
          <div id="world">
            <svg id="lines" style="position:absolute;inset:0;width:4000px;height:4000px;overflow:visible;pointer-events:none;"></svg>
          </div>
          <div class="storybar" id="storybar">
            <button id="prevStep">Prev</button>
            <div style="flex:1">
              <div id="stepTitle" style="font-weight:700;font-size:13.5px"></div>
              <div id="stepCaption" style="font-size:12px;color:var(--muted);margin-top:2px"></div>
            </div>
            <button class="primary" id="nextStep">Next</button>
          </div>
        </div>
        <script>
        const CARDS = [\(cardsJSON)];
        const CONNS = [\(connsJSON)];
        const STEPS = [\(stepsJSON)];
        const world = document.getElementById('world');
        const lines = document.getElementById('lines');
        const byId = Object.fromEntries(CARDS.map(c=>[c.id,c]));

        CONNS.forEach(cn=>{
          const a = byId[cn.from], b = byId[cn.to]; if(!a||!b) return;
          const l = document.createElementNS('http://www.w3.org/2000/svg','line');
          l.setAttribute('x1', a.x+a.w/2); l.setAttribute('y1', a.y+a.h/2);
          l.setAttribute('x2', b.x+b.w/2); l.setAttribute('y2', b.y+b.h/2);
          l.setAttribute('stroke','#8A6BFA'); l.setAttribute('stroke-width','2'); l.setAttribute('opacity','0.65');
          lines.appendChild(l);
        });

        CARDS.forEach(c=>{
          const el = document.createElement('div');
          el.className = 'card'; el.id = 'card-'+c.id;
          el.style.left = c.x+'px'; el.style.top = c.y+'px';
          el.style.width = c.w+'px'; el.style.minHeight = c.h+'px';
          el.style.borderTop = '3px solid '+c.color;
          el.innerHTML = `<h3>${c.title}</h3><p>${c.body}</p>`;
          world.appendChild(el);
        });

        let stepIdx = -1;
        function focusStep(i){
          const list = STEPS.length ? STEPS : CARDS.map((c,idx)=>({cardID:c.id,title:`Step ${idx+1}: ${c.title}`,caption:c.body}));
          if(!list.length) return;
          stepIdx = (i + list.length) % list.length;
          const s = list[stepIdx];
          document.querySelectorAll('.card').forEach(e=>e.classList.remove('active'));
          const cardEl = document.getElementById('card-'+s.cardID);
          if(cardEl) cardEl.classList.add('active');
          const c = byId[s.cardID];
          if(c){
            const tx = window.innerWidth/2 - (c.x + c.w/2);
            const ty = (window.innerHeight-56)/2 - (c.y + c.h/2);
            world.style.transition = 'transform 0.4s ease';
            world.style.transform = `translate(${tx}px,${ty}px)`;
          }
          document.getElementById('stepTitle').textContent = `${stepIdx+1}/${list.length} — ${s.title}`;
          document.getElementById('stepCaption').textContent = s.caption;
          document.getElementById('storybar').classList.add('show');
        }
        document.getElementById('storyBtn').onclick = ()=>focusStep(0);
        document.getElementById('nextStep').onclick = ()=>focusStep(stepIdx+1);
        document.getElementById('prevStep').onclick = ()=>focusStep(stepIdx-1);
        document.getElementById('themeBtn').onclick = ()=>{ const el=document.documentElement; el.setAttribute('data-theme', el.getAttribute('data-theme')==='dark'?'light':'dark'); };
        </script>
        </body>
        </html>
        """
    }

    // MARK: - 5. Export Spatial Canvas to High-Res PNG Image

    static func exportCanvasToPNG(board: SpatialCanvasBoard, isDark: Bool) -> Bool {
        guard !board.cards.isEmpty else { return false }

        let padding: CGFloat = 90
        let minX = board.cards.map { CGFloat($0.x - $0.width / 2) }.min() ?? -300
        let maxX = board.cards.map { CGFloat($0.x + $0.width / 2) }.max() ?? 300
        let minY = board.cards.map { CGFloat($0.y - $0.height / 2) }.min() ?? -200
        let maxY = board.cards.map { CGFloat($0.y + $0.height / 2) }.max() ?? 200

        let contentW = max(800, (maxX - minX) + padding * 2)
        let contentH = max(500, (maxY - minY) + padding * 2)
        let scale: CGFloat = 2.0
        let pixelW = Int(min(4096, contentW * scale))
        let pixelH = Int(min(4096, contentH * scale))
        let actualScale = min(CGFloat(pixelW) / contentW, CGFloat(pixelH) / contentH)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return false }

        NSGraphicsContext.saveGraphicsState()
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return false
        }
        NSGraphicsContext.current = ctx
        let cg = ctx.cgContext

        // Flip coordinates so top-left is (0, 0)
        cg.translateBy(x: 0, y: CGFloat(pixelH))
        cg.scaleBy(x: actualScale, y: -actualScale)

        // Background
        let bg = isDark ? NSColor(red: 0.085, green: 0.09, blue: 0.115, alpha: 1) : NSColor(red: 0.97, green: 0.975, blue: 0.99, alpha: 1)
        bg.setFill()
        cg.fill(CGRect(x: 0, y: 0, width: contentW, height: contentH))

        func toPt(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: CGFloat(x) - minX + padding, y: CGFloat(y) - minY + padding)
        }

        let palette: [NSColor] = [
            NSColor(red: 0.54, green: 0.42, blue: 0.98, alpha: 1),
            NSColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1),
            NSColor(red: 0.06, green: 0.73, blue: 0.51, alpha: 1),
            NSColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 1),
            NSColor(red: 0.93, green: 0.29, blue: 0.60, alpha: 1),
            NSColor(red: 0.02, green: 0.71, blue: 0.83, alpha: 1)
        ]

        // 1. Groups first
        for card in board.cards where card.kind == .group {
            let c = toPt(card.x, card.y)
            let rect = CGRect(x: c.x - card.width / 2, y: c.y - card.height / 2, width: card.width, height: card.height)
            let accent = palette[card.colorIndex % palette.count]
            let path = CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil)
            cg.setFillColor(accent.withAlphaComponent(isDark ? 0.10 : 0.08).cgColor)
            cg.addPath(path)
            cg.fillPath()
            cg.setStrokeColor(accent.withAlphaComponent(0.45).cgColor)
            cg.setLineWidth(1.5)
            cg.setLineDash(phase: 0, lengths: [6, 5])
            cg.addPath(path)
            cg.strokePath()
            cg.setLineDash(phase: 0, lengths: [])

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: accent
            ]
            (card.title as NSString).draw(at: CGPoint(x: rect.minX + 14, y: rect.minY + 12), withAttributes: attrs)
        }

        // 2. Connections with arrowheads & labels
        let cardsByID = Dictionary(uniqueKeysWithValues: board.cards.map { ($0.id, $0) })
        let connColor = NSColor(red: 0.54, green: 0.42, blue: 0.98, alpha: 0.85)
        for conn in board.connections {
            guard let from = cardsByID[conn.fromCardID], let to = cardsByID[conn.toCardID] else { continue }
            let p1 = toPt(from.x, from.y)
            let p2 = toPt(to.x, to.y)
            let ctrl = CGPoint(x: (p1.x + p2.x) / 2, y: min(p1.y, p2.y) - 34)
            cg.setStrokeColor(connColor.cgColor)
            cg.setLineWidth(2.2)
            if conn.isDashed { cg.setLineDash(phase: 0, lengths: [6, 5]) }
            cg.move(to: p1)
            cg.addQuadCurve(to: p2, control: ctrl)
            cg.strokePath()
            cg.setLineDash(phase: 0, lengths: [])

            if !conn.label.isEmpty {
                let mid = CGPoint(x: 0.25 * p1.x + 0.5 * ctrl.x + 0.25 * p2.x, y: 0.25 * p1.y + 0.5 * ctrl.y + 0.25 * p2.y)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: isDark ? NSColor.white : NSColor.black
                ]
                let sz = (conn.label as NSString).size(withAttributes: attrs)
                let pill = CGRect(x: mid.x - sz.width / 2 - 8, y: mid.y - sz.height / 2 - 4, width: sz.width + 16, height: sz.height + 8)
                let pPath = CGPath(roundedRect: pill, cornerWidth: 8, cornerHeight: 8, transform: nil)
                cg.setFillColor((isDark ? NSColor(red: 0.14, green: 0.15, blue: 0.19, alpha: 0.96) : NSColor.white).cgColor)
                cg.addPath(pPath)
                cg.fillPath()
                cg.setStrokeColor(connColor.withAlphaComponent(0.6).cgColor)
                cg.setLineWidth(1)
                cg.addPath(pPath)
                cg.strokePath()
                (conn.label as NSString).draw(at: CGPoint(x: pill.minX + 8, y: pill.minY + 4), withAttributes: attrs)
            }
        }

        // 3. Regular cards & stickies
        for card in board.cards where card.kind != .group {
            let c = toPt(card.x, card.y)
            let rect = CGRect(x: c.x - card.width / 2, y: c.y - card.height / 2, width: card.width, height: card.height)
            let accent = palette[card.colorIndex % palette.count]
            let path = CGPath(roundedRect: rect, cornerWidth: 12, cornerHeight: 12, transform: nil)

            let fillCol: NSColor
            if card.kind == .sticky {
                fillCol = accent.withAlphaComponent(isDark ? 0.28 : 0.20)
            } else {
                fillCol = isDark ? NSColor(red: 0.14, green: 0.145, blue: 0.185, alpha: 1) : NSColor.white
            }
            cg.setFillColor(fillCol.cgColor)
            cg.addPath(path)
            cg.fillPath()
            cg.setStrokeColor(accent.withAlphaComponent(0.55).cgColor)
            cg.setLineWidth(1.4)
            cg.addPath(path)
            cg.strokePath()

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold),
                .foregroundColor: isDark ? NSColor.white : NSColor.black
            ]
            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11.5),
                .foregroundColor: (isDark ? NSColor.white : NSColor.black).withAlphaComponent(0.68)
            ]
            (card.title as NSString).draw(in: CGRect(x: rect.minX + 14, y: rect.minY + 12, width: rect.width - 28, height: 22), withAttributes: titleAttrs)
            (card.bodyText as NSString).draw(in: CGRect(x: rect.minX + 14, y: rect.minY + 38, width: rect.width - 28, height: max(20, rect.height - 50)), withAttributes: bodyAttrs)
        }

        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
        let safeTitle = board.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let panel = NSSavePanel()
        panel.title = "Export Canvas as PNG"
        panel.nameFieldStringValue = "\(safeTitle.isEmpty ? "Canvas" : safeTitle).png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let dest = panel.url else { return false }
        do {
            try pngData.write(to: dest, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([dest])
            return true
        } catch {
            return false
        }
    }
}
