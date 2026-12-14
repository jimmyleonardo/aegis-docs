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
    @State private var isCreatingCanvas: Bool = false
    @State private var isRenamingCanvas: Bool = false
    @State private var canvasNameInput: String = ""
    @State private var isStoryMode: Bool = false
    @State private var storyStepIndex: Int = 0

    private var isDark: Bool { colorScheme == .dark }
    private var bgColor: Color {
        isDark ? Color(red: 0.085, green: 0.09, blue: 0.115) : Color(red: 0.96, green: 0.965, blue: 0.98)
    }
    private var cardBg: Color {
        isDark ? Color(red: 0.14, green: 0.145, blue: 0.185) : Color.white
    }

    var body: some View {
        let board = store.canvasBoard

        VStack(spacing: 0) {
            AegisPageHeader(
                title: board.title,
                subtitle: board.cards.isEmpty
                    ? "\(store.canvasBoards.count) canvas board(s) • Add cards or drop docs to map flows"
                    : "\(board.cards.count) cards • \(board.connections.count) connections"
            ) {
                if let fromID = connectingFromCardID,
                   let fromCard = board.cards.first(where: { $0.id == fromID }) {
                    Text("Click target card for \"\(fromCard.title)\"")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Button("Cancel") { connectingFromCardID = nil }
                        .buttonStyle(AegisSecondaryButtonStyle())
                }

                // Multi-Canvas Switcher Menu
                Menu {
                    ForEach(store.canvasBoards) { b in
                        Button {
                            store.activeCanvasID = b.id
                            selectedCardID = nil
                            connectingFromCardID = nil
                            editingCardID = nil
                        } label: {
                            Label(
                                b.id == board.id ? "\(b.title) ✓" : b.title,
                                systemImage: "rectangle.3.group"
                            )
                        }
                    }
                    Divider()
                    Button {
                        canvasNameInput = ""
                        isCreatingCanvas = true
                    } label: {
                        Label("New Canvas Board...", systemImage: "plus.rectangle.on.rectangle")
                    }
                    Button {
                        canvasNameInput = board.title
                        isRenamingCanvas = true
                    } label: {
                        Label("Rename Current Canvas...", systemImage: "pencil")
                    }
                    if store.canvasBoards.count > 1 {
                        Divider()
                        Button(role: .destructive) {
                            store.deleteActiveCanvas()
                        } label: {
                            Label("Delete Current Canvas", systemImage: "trash")
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.stack")
                        Text("Boards (\(store.canvasBoards.count))")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                if !board.cards.isEmpty {
                    Button {
                        if isStoryMode {
                            isStoryMode = false
                        } else {
                            storyStepIndex = 0
                            isStoryMode = true
                            focusStoryCard(in: board, index: 0)
                        }
                    } label: {
                        Label(isStoryMode ? "Exit Story" : "Story", systemImage: isStoryMode ? "stop.circle" : "play.circle")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .help("Guided Step-by-Step Walkthrough Mode")

                    Button {
                        if InteractiveExporterService.exportCanvasToInteractiveHTML(board: board) {
                            store.showToast("Exported Interactive Canvas HTML")
                        }
                    } label: {
                        Label("Export HTML", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .help("Export standalone interactive HTML with Story Mode")
                }

                Button {
                    isShowingDocPicker.toggle()
                } label: {
                    Label("Drop Doc", systemImage: "doc.badge.plus")
                }
                .buttonStyle(AegisSecondaryButtonStyle())
                .popover(isPresented: $isShowingDocPicker, arrowEdge: .bottom) {
                    dropDocPopover
                }

                Button {
                    addFreeTextCard()
                } label: {
                    Label("Add Card", systemImage: "plus.rectangle")
                }
                .buttonStyle(AegisPrimaryButtonStyle())

                if !board.cards.isEmpty {
                    Button(role: .destructive) {
                        store.clearCanvasBoard()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(AegisIconButtonStyle(isDestructive: true))
                    .help("Clear Current Canvas")
                }
            }
            .alert("New Canvas Board", isPresented: $isCreatingCanvas) {
                TextField("Canvas name (e.g., Payment Flow, Mobile Architecture)", text: $canvasNameInput)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    store.createCanvasBoard(title: canvasNameInput)
                }
            }
            .alert("Rename Canvas", isPresented: $isRenamingCanvas) {
                TextField("Canvas name", text: $canvasNameInput)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    store.renameActiveCanvas(to: canvasNameInput)
                }
            }

            ZStack {
                bgColor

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

                // Bottom Zoom Bar + Guided Story Walkthrough HUD
                VStack {
                    Spacer()
                    HStack(alignment: .bottom, spacing: 12) {
                        if isStoryMode, !resolvedStorySteps(for: board).isEmpty {
                            let steps = resolvedStorySteps(for: board)
                            let safeIdx = min(max(0, storyStepIndex), steps.count - 1)
                            let step = steps[safeIdx]
                            HStack(spacing: 12) {
                                Button {
                                    storyStepIndex = (safeIdx - 1 + steps.count) % steps.count
                                    focusStoryCard(in: board, index: storyStepIndex)
                                } label: {
                                    Image(systemName: "chevron.left")
                                }
                                .buttonStyle(AegisIconButtonStyle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Step \(safeIdx + 1) of \(steps.count) — \(step.title)")
                                        .font(.callout.weight(.semibold))
                                        .lineLimit(1)
                                    if !step.caption.isEmpty {
                                        Text(step.caption)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                .frame(minWidth: 220, maxWidth: 420, alignment: .leading)

                                Button {
                                    storyStepIndex = (safeIdx + 1) % steps.count
                                    focusStoryCard(in: board, index: storyStepIndex)
                                } label: {
                                    Label("Next", systemImage: "chevron.right")
                                }
                                .buttonStyle(AegisPrimaryButtonStyle())
                            }
                            .padding(10)
                            .background(.regularMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: AegisDS.cardRadius))
                            .overlay(RoundedRectangle(cornerRadius: AegisDS.cardRadius).stroke(AegisDS.accent.opacity(0.45), lineWidth: 1))
                            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                        } else if board.cards.isEmpty {
                            Text("Click Add Card or Drop Doc to start mapping your architecture.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 14)
                                .frame(height: AegisDS.buttonHeight)
                                .background(.regularMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: AegisDS.controlRadius))
                        }
                        Spacer()
                        AegisZoomControl(zoomScale: $zoomScale, minZoom: 0.45, maxZoom: 2.0) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                panOffset = .zero
                                dragStartPan = .zero
                                zoomScale = 1.0
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func resolvedStorySteps(for board: SpatialCanvasBoard) -> [CanvasStoryStep] {
        if !board.storySteps.isEmpty { return board.storySteps }
        return board.cards.enumerated().map { idx, card in
            CanvasStoryStep(
                cardID: card.id,
                title: card.title,
                caption: card.bodyText.isEmpty ? "Card #\(idx + 1) in \(board.title)" : card.bodyText
            )
        }
    }

    private func focusStoryCard(in board: SpatialCanvasBoard, index: Int) {
        let steps = resolvedStorySteps(for: board)
        guard steps.indices.contains(index) else { return }
        let cardID = steps[index].cardID
        guard let card = board.cards.first(where: { $0.id == cardID }) else { return }
        selectedCardID = card.id
        withAnimation(.easeInOut(duration: 0.35)) {
            panOffset = CGSize(width: -CGFloat(card.x) * zoomScale, height: -CGFloat(card.y) * zoomScale)
            dragStartPan = panOffset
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
                .textFieldStyle(AegisTextFieldStyle())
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
