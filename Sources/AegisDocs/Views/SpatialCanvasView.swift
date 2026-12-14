import AppKit
import SwiftUI

struct SpatialCanvasView: View {
    @Environment(DocStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    // Camera
    @State private var panOffset: CGSize = .zero
    @State private var dragStartPan: CGSize = .zero
    @State private var zoomScale: CGFloat = 1.0
    @State private var pinchStartZoom: CGFloat? = nil
    @State private var canvasViewportSize: CGSize = CGSize(width: 960, height: 640)

    // Selection & Editing
    @State private var selectedCardID: UUID?
    @State private var connectingFromCardID: UUID?
    @State private var editingCardID: UUID?
    @State private var editingConnectionID: UUID?
    @State private var connectionLabelDraft: String = ""

    // Tools & Popovers
    @State private var snapToGrid: Bool = true
    @State private var isShowingDocPicker: Bool = false
    @State private var docPickerQuery: String = ""
    @State private var isCreatingCanvas: Bool = false
    @State private var isRenamingCanvas: Bool = false
    @State private var canvasNameInput: String = ""

    // Story Mode
    @State private var isStoryMode: Bool = false
    @State private var storyStepIndex: Int = 0

    // Drag/Resize Tracking
    @State private var draggingCardID: UUID?
    @State private var dragStartCardOrigin: CGPoint = .zero
    @State private var resizingCardID: UUID?
    @State private var resizeStartSize: CGSize = .zero

    private let gridStep: Double = 24

    private var isDark: Bool { colorScheme == .dark }
    private var bgColor: Color {
        isDark ? Color(red: 0.082, green: 0.086, blue: 0.112) : Color(red: 0.965, green: 0.968, blue: 0.982)
    }
    private var cardBg: Color {
        isDark ? Color(red: 0.135, green: 0.140, blue: 0.178) : Color.white
    }

    var body: some View {
        let board = store.canvasBoard

        VStack(spacing: 0) {
            AegisPageHeader(
                title: board.title,
                subtitle: board.cards.isEmpty
                    ? "\(store.canvasBoards.count) board(s) • Double-click canvas or use the dock below"
                    : "\(board.cards.count) items • \(board.connections.count) connections"
            ) {
                if let fromID = connectingFromCardID,
                   let fromCard = board.cards.first(where: { $0.id == fromID }) {
                    HStack(spacing: 6) {
                        Circle().fill(Color.orange).frame(width: 7, height: 7)
                        Text("Click target for \"\(fromCard.title)\"")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    Button("Cancel") { connectingFromCardID = nil }
                        .buttonStyle(AegisSecondaryButtonStyle())
                }

                // Multi-Canvas Switcher
                Menu {
                    ForEach(store.canvasBoards) { b in
                        Button {
                            store.activeCanvasID = b.id
                            resetSelectionState()
                        } label: {
                            Label(b.id == board.id ? "\(b.title) ✓" : b.title, systemImage: "rectangle.3.group")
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
                    if !board.cards.isEmpty {
                        Divider()
                        Button(role: .destructive) {
                            store.clearCanvasBoard()
                            resetSelectionState()
                        } label: {
                            Label("Clear Current Canvas", systemImage: "eraser")
                        }
                    }
                    if store.canvasBoards.count > 1 {
                        Button(role: .destructive) {
                            store.deleteActiveCanvas()
                            resetSelectionState()
                        } label: {
                            Label("Delete Current Canvas", systemImage: "trash")
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.stack")
                        Text("Boards (\(store.canvasBoards.count))")
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .frame(height: AegisDS.buttonHeight)
                    .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.subtleFill))
                    .overlay(RoundedRectangle(cornerRadius: AegisDS.controlRadius).stroke(AegisDS.cardBorder, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                if !board.cards.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            store.autoLayoutActiveCanvas()
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            fitAllToView(board: store.canvasBoard)
                        }
                    } label: {
                        Label("Tidy Up", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())
                    .help("Auto-Arrange connected cards left-to-right & tidy grid")

                    Button {
                        fitAllToView(board: board)
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(AegisIconButtonStyle())
                    .help("Fit All Cards to Screen")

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

                    Menu {
                        Button {
                            store.promoteActiveCanvasToMarkdownDoc()
                        } label: {
                            Label("Promote to Markdown Doc (+ Mermaid)", systemImage: "doc.text.fill")
                        }
                        Divider()
                        Button {
                            if InteractiveExporterService.exportCanvasToPNG(board: board, isDark: isDark) {
                                store.showToast("Exported Canvas PNG")
                            }
                        } label: {
                            Label("Export PNG Image...", systemImage: "photo")
                        }
                        Button {
                            if InteractiveExporterService.exportCanvasToInteractiveHTML(board: board) {
                                store.showToast("Exported Interactive Canvas HTML")
                            }
                        } label: {
                            Label("Export Interactive HTML...", systemImage: "safari")
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Export")
                                .font(.system(size: 13, weight: .medium))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: AegisDS.buttonHeight)
                        .background(RoundedRectangle(cornerRadius: AegisDS.controlRadius).fill(AegisDS.accent))
                        .foregroundStyle(.white)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }
            .alert("New Canvas Board", isPresented: $isCreatingCanvas) {
                TextField("Canvas name (e.g., Payment Flow, Mobile Architecture)", text: $canvasNameInput)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    store.createCanvasBoard(title: canvasNameInput)
                    resetSelectionState()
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

                GeometryReader { geo in
                    let groups = board.cards.filter { $0.kind == .group }
                    let regularCards = board.cards.filter { $0.kind != .group }

                    ZStack {
                        // 1. Dot grid + curved arrow connections
                        Canvas(rendersAsynchronously: false) { context, size in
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
                        .onTapGesture(count: 2) { location in
                            let world = screenToWorld(location, in: geo.size)
                            addCard(kind: .note, at: world)
                        }
                        .onTapGesture(count: 1) {
                            selectedCardID = nil
                            connectingFromCardID = nil
                            editingCardID = nil
                            editingConnectionID = nil
                        }

                        // 2. Group / Zone Frames (rendered BEHIND cards)
                        ForEach(groups) { group in
                            canvasGroupView(card: group, in: geo.size)
                        }

                        // 3. Interactive Connection Midpoint Pills (click to label / style / delete!)
                        ForEach(board.connections) { conn in
                            if let mid = connectionMidpoint(conn, board: board, in: geo.size) {
                                connectionPillView(conn: conn, at: mid)
                            }
                        }

                        // 4. Regular Cards, Sticky Notes & Image Cards
                        ForEach(regularCards) { card in
                            canvasCardView(card: card, in: geo.size)
                        }

                        // 5. Floating Contextual Toolbar above Selected Card/Group
                        if let selID = selectedCardID,
                           let selCard = board.cards.first(where: { $0.id == selID }),
                           editingCardID != selID {
                            floatingCardActionBar(for: selCard, in: geo.size)
                        }
                    }
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { val in
                                if pinchStartZoom == nil { pinchStartZoom = zoomScale }
                                let base = pinchStartZoom ?? zoomScale
                                zoomScale = max(0.35, min(2.2, base * val.magnification))
                            }
                            .onEnded { _ in
                                pinchStartZoom = nil
                            }
                    )
                    .onAppear { canvasViewportSize = geo.size }
                    .onChange(of: geo.size) { _, newSize in canvasViewportSize = newSize }
                }

                // Bottom Overlay: Story HUD + FigJam Floating Tool Dock + Zoom Control
                VStack {
                    Spacer()
                    HStack(alignment: .bottom, spacing: 12) {
                        if isStoryMode, !resolvedStorySteps(for: board).isEmpty {
                            storyHUD(board: board)
                        }

                        Spacer()

                        if !isStoryMode {
                            floatingToolDock
                        }

                        Spacer()

                        AegisZoomControl(zoomScale: $zoomScale, minZoom: 0.35, maxZoom: 2.2) {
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

    // MARK: - FigJam-Style Floating Bottom Tool Dock

    private var floatingToolDock: some View {
        HStack(spacing: 6) {
            dockButton(icon: "rectangle.and.pencil", title: "Card", tint: AegisDS.accent) {
                addCard(kind: .note, at: viewportCenterWorld())
            }

            dockButton(icon: "note.text", title: "Sticky", tint: .orange) {
                addCard(kind: .sticky, at: viewportCenterWorld())
            }

            dockButton(icon: "rectangle.dashed", title: "Group", tint: .teal) {
                addCard(kind: .group, at: viewportCenterWorld())
            }

            dockButton(icon: "photo", title: "Image", tint: .blue) {
                if let img = store.importImageForCanvasCard() {
                    let pt = viewportCenterWorld()
                    let card = CanvasCard(
                        title: img.title,
                        bodyText: "",
                        x: snap(pt.x),
                        y: snap(pt.y),
                        width: 280,
                        height: 210,
                        colorIndex: 1,
                        kind: .image,
                        imageAttachment: img.filename
                    )
                    store.addCanvasCard(card)
                    selectedCardID = card.id
                }
            }

            Button {
                isShowingDocPicker.toggle()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.purple)
                    Text("Doc")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 48, height: 42)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.05)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $isShowingDocPicker, arrowEdge: .top) {
                dropDocPopover
            }

            Divider().frame(height: 26).opacity(0.45)

            Button {
                snapToGrid.toggle()
                store.showToast(snapToGrid ? "Snap to Grid ON" : "Snap to Grid OFF")
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "grid")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(snapToGrid ? AegisDS.accent : .secondary)
                    Text("Snap")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(snapToGrid ? AegisDS.accent : .secondary)
                }
                .frame(width: 46, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 9)
                        .fill(snapToGrid ? AegisDS.accent.opacity(0.14) : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Toggle Snap to Grid")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AegisDS.cardBorder, lineWidth: 1))
        .shadow(color: .black.opacity(isDark ? 0.35 : 0.12), radius: 14, y: 5)
    }

    private func dockButton(icon: String, title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 48, height: 42)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Floating Contextual Toolbar Above Selected Card

    private func floatingCardActionBar(for card: CanvasCard, in size: CGSize) -> some View {
        let center = cardScreenCenter(card, in: size)
        let barY = center.y - (CGFloat(card.height) * zoomScale) / 2 - 28

        return HStack(spacing: 6) {
            // 6 Quick Color Swatches
            HStack(spacing: 5) {
                ForEach(0..<min(6, KnowledgeCluster.palette.count), id: \.self) { idx in
                    let col = KnowledgeCluster.palette[idx]
                    Button {
                        var updated = card
                        updated.colorIndex = idx
                        store.updateCanvasCard(updated)
                    } label: {
                        Circle()
                            .fill(col)
                            .frame(width: 14, height: 14)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: card.colorIndex == idx ? 2 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)

            Divider().frame(height: 16).opacity(0.45)

            if card.kind != .group {
                Button {
                    connectingFromCardID = (connectingFromCardID == card.id) ? nil : card.id
                } label: {
                    Image(systemName: "arrow.right.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(connectingFromCardID == card.id ? .orange : .primary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help("Connect Arrow to Another Card")
            }

            Button {
                let copy = store.duplicateCanvasCard(card)
                selectedCardID = copy.id
            } label: {
                Image(systemName: "plus.square.on.square")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("d", modifiers: .command)
            .help("Duplicate (⌘D)")

            Button {
                editingCardID = card.id
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .help("Edit Content")

            if let nodeID = card.linkedNodeID {
                Button {
                    store.openNode(id: nodeID)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AegisDS.accent)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help("Open Linked Document")
            }

            Button {
                store.deleteCanvasCard(card.id)
                selectedCardID = nil
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.red)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .help("Delete")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.regularMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(AegisDS.cardBorder, lineWidth: 1))
        .shadow(color: .black.opacity(0.20), radius: 10, y: 3)
        .position(x: center.x, y: max(26, barY))
    }

    // MARK: - Group / Zone Frame View

    private func canvasGroupView(card: CanvasCard, in size: CGSize) -> some View {
        let isSelected = (selectedCardID == card.id)
        let accent = KnowledgeCluster.palette[card.colorIndex % KnowledgeCluster.palette.count]
        let center = cardScreenCenter(card, in: size)
        let w = CGFloat(card.width) * zoomScale
        let h = CGFloat(card.height) * zoomScale

        return ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "square.dashed")
                        .font(.system(size: max(10, 12 * zoomScale), weight: .bold))
                        .foregroundStyle(accent)
                    if editingCardID == card.id {
                        TextField("Zone Name", text: Binding(
                            get: { card.title },
                            set: { val in
                                var u = card
                                u.title = val
                                store.updateCanvasCard(u)
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: max(11, 13 * zoomScale), weight: .bold))
                        .foregroundStyle(accent)
                        .onSubmit { editingCardID = nil }
                    } else {
                        Text(card.title.uppercased())
                            .font(.system(size: max(10, 12 * zoomScale), weight: .bold, design: .rounded))
                            .tracking(0.5)
                            .foregroundStyle(accent)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14 * zoomScale)
                .padding(.top, 10 * zoomScale)
                Spacer()
            }
            .frame(width: w, height: h)
            .background(accent.opacity(isDark ? 0.08 : 0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16 * zoomScale))
            .overlay(
                RoundedRectangle(cornerRadius: 16 * zoomScale)
                    .stroke(
                        accent.opacity(isSelected ? 0.85 : 0.40),
                        style: StrokeStyle(lineWidth: isSelected ? 2 : 1.3, dash: [7, 5])
                    )
            )

            resizeHandle(for: card, accent: accent)
        }
        .position(center)
        .onTapGesture(count: 2) {
            selectedCardID = card.id
            editingCardID = card.id
        }
        .onTapGesture(count: 1) {
            selectedCardID = card.id
        }
        .gesture(cardDragGesture(for: card))
    }

    // MARK: - Regular Card / Sticky Note / Image Card View

    private func canvasCardView(card: CanvasCard, in size: CGSize) -> some View {
        let isSelected = (selectedCardID == card.id)
        let isConnectingSource = (connectingFromCardID == card.id)
        let accent = KnowledgeCluster.palette[card.colorIndex % KnowledgeCluster.palette.count]
        let center = cardScreenCenter(card, in: size)
        let w = CGFloat(card.width) * zoomScale
        let h = CGFloat(card.height) * zoomScale

        let surfaceBg: Color = {
            if card.kind == .sticky {
                return accent.opacity(isDark ? 0.26 : 0.18)
            }
            return cardBg
        }()

        return ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 6) {
                // Header
                HStack(spacing: 6) {
                    if card.kind == .sticky {
                        Image(systemName: "note.text")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(accent)
                    } else if card.kind == .image {
                        Image(systemName: "photo")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(accent)
                    } else {
                        Circle().fill(accent).frame(width: 8, height: 8)
                    }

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
                        .font(.system(size: 13.5, weight: .semibold))
                        .onSubmit { editingCardID = nil }
                    } else {
                        Text(card.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                    }

                    Spacer()

                    if editingCardID == card.id {
                        Button("Done") { editingCardID = nil }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accent)
                            .buttonStyle(.plain)
                    }
                }

                // Body (Image or Editable Markdown/Text)
                if card.kind == .image, let imgName = card.imageAttachment {
                    let imgURL = store.attachmentFileURL(for: imgName)
                    if let nsImg = NSImage(contentsOf: imgURL) {
                        Image(nsImage: nsImg)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    } else {
                        Text("Image not found: \(imgName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if editingCardID == card.id {
                    TextEditor(text: Binding(
                        get: { card.bodyText },
                        set: { newBody in
                            var updated = card
                            updated.bodyText = newBody
                            store.updateCanvasCard(updated)
                        }
                    ))
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .frame(maxHeight: .infinity)
                } else {
                    Text(card.bodyText.isEmpty ? "Double-click to edit..." : card.bodyText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(card.bodyText.isEmpty ? .tertiary : .secondary)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                if let nodeID = card.linkedNodeID {
                    HStack {
                        Button {
                            store.openNode(id: nodeID)
                        } label: {
                            Label("Open Linked Doc", systemImage: "arrow.up.right.square")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
            }
            .padding(13)
            .frame(width: w, height: h)
            .background(surfaceBg)
            .clipShape(RoundedRectangle(cornerRadius: card.kind == .sticky ? 8 : 12))
            .overlay(
                RoundedRectangle(cornerRadius: card.kind == .sticky ? 8 : 12)
                    .stroke(
                        isConnectingSource ? Color.orange : (isSelected ? accent : accent.opacity(card.kind == .sticky ? 0.45 : 0.28)),
                        lineWidth: isSelected || isConnectingSource ? 2 : 1
                    )
            )
            .shadow(color: .black.opacity(isDark ? 0.34 : 0.09), radius: isSelected ? 14 : 8, y: isSelected ? 5 : 3)

            if isSelected {
                resizeHandle(for: card, accent: accent)
            }
        }
        .position(center)
        .onTapGesture(count: 2) {
            if let nodeID = card.linkedNodeID {
                store.openNode(id: nodeID)
            } else {
                selectedCardID = card.id
                editingCardID = (editingCardID == card.id) ? nil : card.id
            }
        }
        .onTapGesture(count: 1) {
            if let fromID = connectingFromCardID, fromID != card.id {
                store.addCanvasConnection(from: fromID, to: card.id)
                connectingFromCardID = nil
            } else {
                selectedCardID = card.id
                editingConnectionID = nil
            }
        }
        .gesture(cardDragGesture(for: card))
    }

    private func resizeHandle(for card: CanvasCard, accent: Color) -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(accent)
            .frame(width: 20, height: 20)
            .background(Circle().fill(cardBg))
            .overlay(Circle().stroke(accent.opacity(0.6), lineWidth: 1))
            .offset(x: 6, y: 6)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { val in
                        if resizingCardID != card.id {
                            resizingCardID = card.id
                            resizeStartSize = CGSize(width: card.width, height: card.height)
                        }
                        var updated = card
                        let rawW = Double(resizeStartSize.width) + Double(val.translation.width / zoomScale)
                        let rawH = Double(resizeStartSize.height) + Double(val.translation.height / zoomScale)
                        let minW: Double = card.kind == .group ? 240 : 160
                        let minH: Double = card.kind == .group ? 160 : 92
                        updated.width = max(minW, snap(rawW))
                        updated.height = max(minH, snap(rawH))
                        store.updateCanvasCard(updated, persist: false)
                    }
                    .onEnded { _ in
                        resizingCardID = nil
                        store.saveCanvasBoard()
                    }
            )
    }

    private func cardDragGesture(for card: CanvasCard) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { val in
                if draggingCardID != card.id {
                    draggingCardID = card.id
                    dragStartCardOrigin = CGPoint(x: card.x, y: card.y)
                    selectedCardID = card.id
                }
                var updated = card
                let nx = Double(dragStartCardOrigin.x) + Double(val.translation.width / zoomScale)
                let ny = Double(dragStartCardOrigin.y) + Double(val.translation.height / zoomScale)
                updated.x = snap(nx)
                updated.y = snap(ny)
                store.updateCanvasCard(updated, persist: false)
            }
            .onEnded { _ in
                draggingCardID = nil
                store.saveCanvasBoard()
            }
    }

    // MARK: - Interactive Connection Label / Style Pill

    private func connectionPillView(conn: CanvasConnection, at point: CGPoint) -> some View {
        let isEditing = (editingConnectionID == conn.id)
        return Button {
            connectionLabelDraft = conn.label
            editingConnectionID = conn.id
        } label: {
            if conn.label.isEmpty {
                Circle()
                    .fill(AegisDS.accent)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().stroke(cardBg, lineWidth: 1.5))
            } else {
                Text(conn.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(cardBg.opacity(0.96))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(AegisDS.accent.opacity(0.6), lineWidth: 1))
            }
        }
        .buttonStyle(.plain)
        .position(point)
        .popover(isPresented: Binding(
            get: { isEditing },
            set: { if !$0 { editingConnectionID = nil } }
        ), arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Edit Connection")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                TextField("Label (e.g. JWT, gRPC, Event)...", text: $connectionLabelDraft)
                    .textFieldStyle(AegisTextFieldStyle())
                    .onSubmit {
                        var u = conn
                        u.label = connectionLabelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.updateCanvasConnection(u)
                        editingConnectionID = nil
                    }

                HStack(spacing: 8) {
                    Button {
                        var u = conn
                        u.isDashed.toggle()
                        store.updateCanvasConnection(u)
                    } label: {
                        Label(conn.isDashed ? "Dashed" : "Solid", systemImage: conn.isDashed ? "line.diagonal" : "minus")
                    }
                    .buttonStyle(AegisSecondaryButtonStyle())

                    Spacer()

                    Button(role: .destructive) {
                        store.deleteCanvasConnection(conn.id)
                        editingConnectionID = nil
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(AegisIconButtonStyle(isDestructive: true))

                    Button("Save") {
                        var u = conn
                        u.label = connectionLabelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.updateCanvasConnection(u)
                        editingConnectionID = nil
                    }
                    .buttonStyle(AegisPrimaryButtonStyle())
                }
            }
            .padding(12)
            .frame(width: 260)
        }
    }

    // MARK: - Story Walkthrough HUD

    private func storyHUD(board: SpatialCanvasBoard) -> some View {
        let steps = resolvedStorySteps(for: board)
        let safeIdx = min(max(0, storyStepIndex), steps.count - 1)
        let step = steps[safeIdx]

        return HStack(spacing: 12) {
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
            .frame(minWidth: 220, maxWidth: 400, alignment: .leading)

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
    }

    // MARK: - Canvas Drawing (Grid & Curved Arrows with Arrowheads)

    private func drawGrid(context: inout GraphicsContext, size: CGSize) {
        let spacing: CGFloat = max(18, CGFloat(gridStep) * zoomScale)
        let ox = (panOffset.width + size.width / 2).truncatingRemainder(dividingBy: spacing)
        let oy = (panOffset.height + size.height / 2).truncatingRemainder(dividingBy: spacing)
        let dot = isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.075)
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
        let strokeColor = AegisDS.accent.opacity(0.84)

        for conn in board.connections {
            guard let fromCard = cardsByID[conn.fromCardID],
                  let toCard = cardsByID[conn.toCardID] else { continue }
            let p1 = cardScreenCenter(fromCard, in: size)
            let p2 = cardScreenCenter(toCard, in: size)

            // Attach arrow cleanly to target card edge instead of burying arrowhead under card center
            let targetEnd = edgePoint(from: p1, toCard: toCard, cardCenter: p2)
            let ctrl = CGPoint(x: (p1.x + targetEnd.x) / 2, y: min(p1.y, targetEnd.y) - 34 * zoomScale)

            var path = Path()
            path.move(to: p1)
            path.addQuadCurve(to: targetEnd, control: ctrl)

            let style = conn.isDashed
                ? StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [6, 5])
                : StrokeStyle(lineWidth: 2.2, lineCap: .round)
            context.stroke(path, with: .color(strokeColor), style: style)

            // Draw crisp arrowhead pointing into target card edge
            let angle = atan2(targetEnd.y - ctrl.y, targetEnd.x - ctrl.x)
            let headLen: CGFloat = 10 * max(0.7, zoomScale)
            let spread: CGFloat = .pi / 6.5
            let leftWing = CGPoint(
                x: targetEnd.x - headLen * cos(angle - spread),
                y: targetEnd.y - headLen * sin(angle - spread)
            )
            let rightWing = CGPoint(
                x: targetEnd.x - headLen * cos(angle + spread),
                y: targetEnd.y - headLen * sin(angle + spread)
            )
            var arrow = Path()
            arrow.move(to: targetEnd)
            arrow.addLine(to: leftWing)
            arrow.addLine(to: rightWing)
            arrow.closeSubpath()
            context.fill(arrow, with: .color(strokeColor))
        }
    }

    private func edgePoint(from start: CGPoint, toCard: CanvasCard, cardCenter: CGPoint) -> CGPoint {
        let dx = start.x - cardCenter.x
        let dy = start.y - cardCenter.y
        guard abs(dx) > 0.1 || abs(dy) > 0.1 else { return cardCenter }
        let hw = (CGFloat(toCard.width) * zoomScale) / 2 + 3
        let hh = (CGFloat(toCard.height) * zoomScale) / 2 + 3
        let tx = abs(dx) > 0.001 ? hw / abs(dx) : .greatestFiniteMagnitude
        let ty = abs(dy) > 0.001 ? hh / abs(dy) : .greatestFiniteMagnitude
        let t = min(tx, ty)
        return CGPoint(x: cardCenter.x + dx * t, y: cardCenter.y + dy * t)
    }

    private func connectionMidpoint(_ conn: CanvasConnection, board: SpatialCanvasBoard, in size: CGSize) -> CGPoint? {
        guard let fromCard = board.cards.first(where: { $0.id == conn.fromCardID }),
              let toCard = board.cards.first(where: { $0.id == conn.toCardID }) else { return nil }
        let p1 = cardScreenCenter(fromCard, in: size)
        let p2 = cardScreenCenter(toCard, in: size)
        let targetEnd = edgePoint(from: p1, toCard: toCard, cardCenter: p2)
        let ctrl = CGPoint(x: (p1.x + targetEnd.x) / 2, y: min(p1.y, targetEnd.y) - 34 * zoomScale)
        return CGPoint(
            x: 0.25 * p1.x + 0.5 * ctrl.x + 0.25 * targetEnd.x,
            y: 0.25 * p1.y + 0.5 * ctrl.y + 0.25 * targetEnd.y
        )
    }

    // MARK: - Helpers

    private func snap(_ value: Double) -> Double {
        guard snapToGrid else { return value }
        return (value / gridStep).rounded() * gridStep
    }

    private func cardScreenCenter(_ card: CanvasCard, in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width / 2 + panOffset.width + CGFloat(card.x) * zoomScale,
            y: size.height / 2 + panOffset.height + CGFloat(card.y) * zoomScale
        )
    }

    private func screenToWorld(_ pt: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: (pt.x - size.width / 2 - panOffset.width) / zoomScale,
            y: (pt.y - size.height / 2 - panOffset.height) / zoomScale
        )
    }

    private func viewportCenterWorld() -> CGPoint {
        let jitter = CGFloat((store.canvasBoard.cards.count % 5) * 18 - 36)
        return CGPoint(
            x: -panOffset.width / zoomScale + jitter,
            y: -panOffset.height / zoomScale + jitter
        )
    }

    private func addCard(kind: CanvasCardKind, at worldPt: CGPoint) {
        let idx = store.canvasBoard.cards.count
        let card: CanvasCard
        switch kind {
        case .note:
            card = CanvasCard(
                title: "Card \(idx + 1)",
                bodyText: "",
                x: snap(Double(worldPt.x)),
                y: snap(Double(worldPt.y)),
                width: 240,
                height: 132,
                colorIndex: idx % 6,
                kind: .note
            )
        case .sticky:
            card = CanvasCard(
                title: "Idea / Note",
                bodyText: "",
                x: snap(Double(worldPt.x)),
                y: snap(Double(worldPt.y)),
                width: 200,
                height: 150,
                colorIndex: 3, // warm amber default
                kind: .sticky
            )
        case .group:
            card = CanvasCard(
                title: "Zone \(idx + 1)",
                bodyText: "",
                x: snap(Double(worldPt.x)),
                y: snap(Double(worldPt.y)),
                width: 440,
                height: 300,
                colorIndex: idx % 6,
                kind: .group
            )
        case .image:
            return
        }
        store.addCanvasCard(card)
        selectedCardID = card.id
        editingCardID = card.id
    }

    private func fitAllToView(board: SpatialCanvasBoard) {
        guard !board.cards.isEmpty else { return }
        let minX = board.cards.map { CGFloat($0.x - $0.width / 2) }.min() ?? 0
        let maxX = board.cards.map { CGFloat($0.x + $0.width / 2) }.max() ?? 0
        let minY = board.cards.map { CGFloat($0.y - $0.height / 2) }.min() ?? 0
        let maxY = board.cards.map { CGFloat($0.y + $0.height / 2) }.max() ?? 0

        let contentW = max(200, maxX - minX + 140)
        let contentH = max(200, maxY - minY + 180)
        let scaleX = canvasViewportSize.width / contentW
        let scaleY = canvasViewportSize.height / contentH
        let fitZoom = max(0.35, min(1.3, min(scaleX, scaleY)))
        let midX = (minX + maxX) / 2
        let midY = (minY + maxY) / 2

        withAnimation(.easeInOut(duration: 0.25)) {
            zoomScale = fitZoom
            panOffset = CGSize(width: -midX * fitZoom, height: -midY * fitZoom)
            dragStartPan = panOffset
        }
    }

    private func resetSelectionState() {
        selectedCardID = nil
        connectingFromCardID = nil
        editingCardID = nil
        editingConnectionID = nil
    }

    private func resolvedStorySteps(for board: SpatialCanvasBoard) -> [CanvasStoryStep] {
        if !board.storySteps.isEmpty { return board.storySteps }
        return board.cards.filter { $0.kind != .group }.enumerated().map { idx, card in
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
                            let pt = viewportCenterWorld()
                            let idx = store.canvasBoard.cards.count
                            let card = CanvasCard(
                                title: node.title,
                                bodyText: node.subtitle,
                                linkedNodeID: node.id,
                                x: snap(Double(pt.x)),
                                y: snap(Double(pt.y)),
                                width: 250,
                                height: 136,
                                colorIndex: idx % 6,
                                kind: .note
                            )
                            store.addCanvasCard(card)
                            selectedCardID = card.id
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
