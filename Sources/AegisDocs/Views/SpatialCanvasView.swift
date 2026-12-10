import SwiftUI

struct SpatialCanvasView: View {
    @Environment(DocStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var panOffset: CGSize = .zero
    @State private var dragStartPan: CGSize = .zero
    @State private var zoomScale: CGFloat = 1.0
    @State private var selectedCardID: UUID?
    @State private var connectingFromCardID: UUID?
    @State private var isShowingDocPicker: Bool = false
    @State private var docPickerQuery: String = ""
    @State private var editingCardID: UUID?

    private var isDark: Bool { colorScheme == .dark }
    private var bgColor: Color {
        isDark ? Color(red: 0.085, green: 0.09, blue: 0.115) : Color(red: 0.96, green: 0.965, blue: 0.98)
    }
    private var cardBg: Color {
        isDark ? Color(red: 0.14, green: 0.145, blue: 0.185) : Color.white
    }

    var body: some View {
        let board = store.canvasBoard

        ZStack {
            bgColor.ignoresSafeArea()

            // Subtle dot grid + curved connection arrows
            GeometryReader { geo in
                Canvas { context, size in
                    drawGrid(context: &context, size: size)
                    drawConnections(context: &context, size: size, board: board)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onChanged { val in
                            if val.translation == .zero { dragStartPan = panOffset }
                            panOffset = CGSize(
                                width: dragStartPan.width + val.translation.width,
                                height: dragStartPan.height + val.translation.height
                            )
                        }
                        .onEnded { _ in
                            dragStartPan = panOffset
                        }
                )
                .onTapGesture {
                    selectedCardID = nil
                    connectingFromCardID = nil
                    editingCardID = nil
                }

                // Draggable Cards Layer
                ForEach(board.cards) { card in
                    canvasCardView(card: card, in: geo.size)
                }
            }

            // Top Floating Toolbar
            VStack {
                HStack(spacing: 10) {
                    Label("Architecture Canvas", systemImage: "rectangle.3.group")
                        .font(.callout.weight(.bold))

                    Divider().frame(height: 18)

                    Button {
                        addFreeTextCard()
                    } label: {
                        Label("Add Card", systemImage: "plus.rectangle")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.56, green: 0.44, blue: 1.0))
                    .controlSize(.regular)

                    Button {
                        isShowingDocPicker.toggle()
                    } label: {
                        Label("Drop Doc", systemImage: "doc.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .popover(isPresented: $isShowingDocPicker, arrowEdge: .bottom) {
                        dropDocPopover
                    }

                    if let fromID = connectingFromCardID,
                       let fromCard = board.cards.first(where: { $0.id == fromID }) {
                        HStack(spacing: 6) {
                            Text("Click another card to connect from \"\(fromCard.title)\"")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.orange)
                            Button("Cancel") { connectingFromCardID = nil }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }

                    Spacer()

                    if !board.cards.isEmpty {
                        Button(role: .destructive) {
                            store.clearCanvasBoard()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .help("Clear Canvas")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(cardBg.opacity(0.95))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.1), lineWidth: 1))
                .shadow(color: .black.opacity(isDark ? 0.35 : 0.08), radius: 10, y: 3)
                .padding(14)

                Spacer()

                // Bottom Zoom Bar
                HStack {
                    if board.cards.isEmpty {
                        Text("Add Cards or Drop Docs to visually plan system architecture, then connect them with arrows.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(cardBg.opacity(0.92))
                            .clipShape(Capsule())
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        Button { zoomScale = max(0.45, zoomScale - 0.15) } label: {
                            Image(systemName: "minus").frame(width: 28, height: 28)
                        }.buttonStyle(.plain)
                        Text("\(Int(zoomScale * 100))%").font(.caption2.monospaced()).frame(width: 42)
                        Button { zoomScale = min(2.0, zoomScale + 0.15) } label: {
                            Image(systemName: "plus").frame(width: 28, height: 28)
                        }.buttonStyle(.plain)
                        Button {
                            withAnimation { panOffset = .zero; dragStartPan = .zero; zoomScale = 1.0 }
                        } label: {
                            Image(systemName: "viewfinder").frame(width: 28, height: 28)
                        }.buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .background(cardBg.opacity(0.94))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.1), lineWidth: 1))
                }
                .padding(14)
            }
        }
    }

    private func cardScreenCenter(_ card: CanvasCard, in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width / 2 + panOffset.width + CGFloat(card.x) * zoomScale,
            y: size.height / 2 + panOffset.height + CGFloat(card.y) * zoomScale
        )
    }

    private func canvasCardView(card: CanvasCard, in size: CGSize) -> some View {
        let isSelected = (selectedCardID == card.id)
        let isConnectingSource = (connectingFromCardID == card.id)
        let accent = KnowledgeCluster.palette[card.colorIndex % KnowledgeCluster.palette.count]
        let center = cardScreenCenter(card, in: size)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 8, height: 8)
                if editingCardID == card.id {
                    TextField("Title", text: Binding(
                        get: { card.title },
                        set: { newTitle in
                            var updated = card
                            updated.title = newTitle
                            store.updateCanvasCard(updated)
                        }
                    ))
                    .textFieldStyle(.plain)
                    .font(.callout.weight(.semibold))
                } else {
                    Text(card.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                }
                Spacer()

                Button {
                    if connectingFromCardID == nil {
                        connectingFromCardID = card.id
                    } else if connectingFromCardID == card.id {
                        connectingFromCardID = nil
                    } else if let fromID = connectingFromCardID {
                        store.addCanvasConnection(from: fromID, to: card.id)
                        connectingFromCardID = nil
                    }
                } label: {
                    Image(systemName: isConnectingSource ? "arrow.right.circle.fill" : "arrow.right.circle")
                        .font(.caption)
                        .foregroundStyle(isConnectingSource ? .orange : .secondary)
                }
                .buttonStyle(.plain)
                .help("Connect arrow to another card")

                Button {
                    store.deleteCanvasCard(card.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }

            if editingCardID == card.id {
                TextEditor(text: Binding(
                    get: { card.bodyText },
                    set: { newBody in
                        var updated = card
                        updated.bodyText = newBody
                        store.updateCanvasCard(updated)
                    }
                ))
                .font(.caption)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: .infinity)
            } else {
                Text(card.bodyText.isEmpty ? "Double-click to edit or open linked doc..." : card.bodyText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            if let nodeID = card.linkedNodeID {
                HStack {
                    Button {
                        store.openNode(id: nodeID)
                    } label: {
                        Label("Open Linked Doc", systemImage: "arrow.up.right.square")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.link)
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(width: CGFloat(card.width) * zoomScale, height: CGFloat(card.height) * zoomScale)
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(isConnectingSource ? Color.orange : (isSelected ? accent : accent.opacity(0.35)), lineWidth: isSelected || isConnectingSource ? 2 : 1)
        )
        .shadow(color: .black.opacity(isDark ? 0.35 : 0.10), radius: 8, y: 3)
        .position(center)
        .onTapGesture(count: 2) {
            if let nodeID = card.linkedNodeID {
                store.openNode(id: nodeID)
            } else {
                editingCardID = (editingCardID == card.id) ? nil : card.id
            }
        }
        .onTapGesture(count: 1) {
            if let fromID = connectingFromCardID, fromID != card.id {
                store.addCanvasConnection(from: fromID, to: card.id)
                connectingFromCardID = nil
            } else {
                selectedCardID = card.id
            }
        }
        .gesture(
            DragGesture()
                .onChanged { val in
                    var updated = card
                    updated.x = Double((val.location.x - size.width / 2 - panOffset.width) / zoomScale)
                    updated.y = Double((val.location.y - size.height / 2 - panOffset.height) / zoomScale)
                    store.updateCanvasCard(updated, persist: false)
                }
                .onEnded { _ in
                    store.saveCanvasBoard()
                }
        )
    }

    private func drawGrid(context: inout GraphicsContext, size: CGSize) {
        let spacing: CGFloat = max(22, 34 * zoomScale)
        let ox = (panOffset.width + size.width / 2).truncatingRemainder(dividingBy: spacing)
        let oy = (panOffset.height + size.height / 2).truncatingRemainder(dividingBy: spacing)
        let dot = isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.08)
        var x = ox
        while x < size.width {
            var y = oy
            while y < size.height {
                context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(dot))
                y += spacing
            }
            x += spacing
        }
    }

    private func drawConnections(context: inout GraphicsContext, size: CGSize, board: SpatialCanvasBoard) {
        let cardsByID = Dictionary(uniqueKeysWithValues: board.cards.map { ($0.id, $0) })
        let strokeColor = Color(red: 0.56, green: 0.44, blue: 1.0).opacity(0.82)

        for conn in board.connections {
            guard let fromCard = cardsByID[conn.fromCardID],
                  let toCard = cardsByID[conn.toCardID] else { continue }
            let p1 = cardScreenCenter(fromCard, in: size)
            let p2 = cardScreenCenter(toCard, in: size)
            let ctrl = CGPoint(x: (p1.x + p2.x) / 2, y: min(p1.y, p2.y) - 36)

            var path = Path()
            path.move(to: p1)
            path.addQuadCurve(to: p2, control: ctrl)
            context.stroke(path, with: .color(strokeColor), lineWidth: 2.2)

            // Midpoint dot
            let mid = CGPoint(x: 0.25 * p1.x + 0.5 * ctrl.x + 0.25 * p2.x, y: 0.25 * p1.y + 0.5 * ctrl.y + 0.25 * p2.y)
            context.fill(Path(ellipseIn: CGRect(x: mid.x - 4, y: mid.y - 4, width: 8, height: 8)), with: .color(strokeColor))
        }
    }

    private func addFreeTextCard() {
        let idx = store.canvasBoard.cards.count
        let offset = Double((idx % 5) * 44 - 88)
        let card = CanvasCard(
            title: "Architecture Block \(idx + 1)",
            bodyText: "Double-click to edit notes...",
            x: offset,
            y: Double((idx / 5) * 44),
            colorIndex: idx
        )
        store.addCanvasCard(card)
        selectedCardID = card.id
        editingCardID = card.id
    }

    private var dropDocPopover: some View {
        let snapshot = store.buildGraphSnapshot(includeSharedTags: false)
        let q = docPickerQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = snapshot.nodes.filter {
            q.isEmpty || $0.title.lowercased().contains(q) || $0.category.lowercased().contains(q)
        }

        return VStack(alignment: .leading, spacing: 8) {
            Text("Drop Document onto Canvas")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            TextField("Search notes, snippets, courses...", text: $docPickerQuery)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(matches.prefix(20)) { node in
                        Button {
                            let idx = store.canvasBoard.cards.count
                            let card = CanvasCard(
                                title: node.title,
                                bodyText: node.subtitle,
                                linkedNodeID: node.id,
                                x: Double((idx % 4) * 70 - 105),
                                y: Double((idx / 4) * 55 - 40),
                                colorIndex: idx
                            )
                            store.addCanvasCard(card)
                            isShowingDocPicker = false
                            docPickerQuery = ""
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: node.kind.systemImage)
                                    .foregroundStyle(node.kind.defaultColor)
                                Text(node.title)
                                    .font(.callout)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 240)
        }
        .padding(12)
        .frame(width: 320)
    }
}
