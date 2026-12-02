import Foundation

public struct DrawingDocument: Sendable {
    public private(set) var shapes: [DrawingShape] = []
    public private(set) var selectedID: UUID?
    private var edit: Edit?
    private var beforeEdit: Snapshot?
    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private static let historyLimit = 100

    private struct Snapshot: Sendable {
        var shapes: [DrawingShape]
        var selectedID: UUID?
    }

    private enum Edit: Sendable {
        case creating(UUID)
        case moving(DrawingShape, Point)
        case resizing(DrawingShape, Int)
    }

    public init() {}
    public var selection: DrawingShape? { shapes.first { $0.id == selectedID } }
    public var canUndo: Bool { beforeEdit != nil || !undoStack.isEmpty }
    public var canRedo: Bool { beforeEdit == nil && !redoStack.isEmpty }
    private var snapshot: Snapshot { Snapshot(shapes: shapes, selectedID: selectedID) }

    public mutating func begin(at p: Point, tool: BrushTool, color: BrushColor, lineWidth: Double) {
        begin(at: p, kind: ShapeKind(rawValue: tool.rawValue)!, color: color, lineWidth: lineWidth)
    }

    public mutating func begin(at p: Point, kind: ShapeKind, color: BrushColor, lineWidth: Double) {
        finish()
        beforeEdit = snapshot
        if let shape = selection, let handle = shape.handles.firstIndex(where: { $0.distance(to: p) <= 8 }) {
            edit = .resizing(shape, handle)
            return
        }
        if let hit = shapes.last(where: { $0.kind != .image && $0.hitTest(p) }) {
            selectedID = hit.id
            edit = .moving(hit, p)
        } else {
            let shape = DrawingShape(kind: kind, points: [p, p], color: color, lineWidth: lineWidth)
            shapes.append(shape)
            selectedID = shape.id
            edit = .creating(shape.id)
        }
    }

    public mutating func drag(to p: Point, constrainEllipse: Bool = false, within bounds: Bounds? = nil) {
        guard let edit else { return }
        switch edit {
        case .creating(let id):
            guard let index = shapes.firstIndex(where: { $0.id == id }) else { return }
            if shapes[index].kind == .pen {
                if (shapes[index].points.last?.distance(to: p) ?? 0) >= 0.5 { shapes[index].points.append(p) }
            } else {
                if constrainEllipse, shapes[index].kind == .ellipse {
                    shapes[index].points[1] = Geometry.squareEndpoint(from: shapes[index].points[0], to: p, within: bounds)
                } else { shapes[index].points[1] = p }
            }
        case .moving(let original, let start):
            replace(original.translated(by: p - start))
        case .resizing(let original, let handle):
            replace(original.resized(handle: handle, to: p))
        }
    }

    public mutating func finish(at point: Point? = nil, constrainEllipse: Bool = false, within bounds: Bounds? = nil) {
        if let point { drag(to: point, constrainEllipse: constrainEllipse, within: bounds) }
        shapes.removeAll { !$0.isVisible }
        if !shapes.contains(where: { $0.id == selectedID }) { selectedID = nil }
        edit = nil
        if let previous = beforeEdit {
            beforeEdit = nil
            commit(previous)
        }
    }

    public mutating func insert(_ shape: DrawingShape) {
        finish()
        guard shape.isVisible else { return }
        let previous = snapshot
        if shape.kind == .image {
            // Pasted images are background content, so drawing over them remains possible.
            let index = shapes.firstIndex { $0.kind != .image } ?? shapes.endIndex
            shapes.insert(shape, at: index)
            selectedID = nil
        } else {
            shapes.append(shape)
            selectedID = shape.id
        }
        commit(previous)
    }

    public mutating func deleteSelection() {
        finish()
        let previous = snapshot
        shapes.removeAll { $0.id == selectedID }
        selectedID = nil
        edit = nil
        commit(previous)
    }

    public mutating func deselect() { finish(); selectedID = nil }

    public mutating func clear() {
        finish()
        let previous = snapshot
        shapes.removeAll()
        selectedID = nil
        commit(previous)
    }

    /// A completed gesture is one history entry, independent of how many drag events it received.
    public mutating func undo() {
        if let previous = beforeEdit {
            // Cancel an in-flight stroke/edit without undoing the preceding completed operation.
            restore(previous)
        } else if let previous = undoStack.popLast() {
            redoStack.append(snapshot)
            restore(previous)
        }
    }

    public mutating func redo() {
        guard beforeEdit == nil, let next = redoStack.popLast() else { return }
        undoStack.append(snapshot)
        restore(next)
    }

    /// Session boundaries discard both content and history; Clear remains undoable within a session.
    public mutating func reset() {
        shapes.removeAll()
        selectedID = nil
        edit = nil
        beforeEdit = nil
        undoStack.removeAll()
        redoStack.removeAll()
    }

    /// Rebase each shape once using its original display, even if display coordinates overlap after a move.
    public mutating func relocateDisplays(_ moves: [(from: Bounds, to: Bounds)]) {
        finish()
        func relocate(_ contents: [DrawingShape]) -> [DrawingShape] {
            contents.map { shape in
                guard let move = moves.first(where: { $0.from.contains(shape.bounds.center) }) else { return shape }
                return shape.translated(by: move.to.min - move.from.min)
            }
        }
        shapes = relocate(shapes)
        undoStack = undoStack.map { Snapshot(shapes: relocate($0.shapes), selectedID: $0.selectedID) }
        redoStack = redoStack.map { Snapshot(shapes: relocate($0.shapes), selectedID: $0.selectedID) }
    }

    private mutating func commit(_ previous: Snapshot) {
        guard previous.shapes != shapes else { return }
        undoStack.append(previous)
        if undoStack.count > Self.historyLimit { undoStack.removeFirst(undoStack.count - Self.historyLimit) }
        redoStack.removeAll()
    }

    private mutating func restore(_ value: Snapshot) {
        shapes = value.shapes
        selectedID = value.selectedID
        edit = nil
        beforeEdit = nil
    }

    private mutating func replace(_ shape: DrawingShape) {
        if let index = shapes.firstIndex(where: { $0.id == shape.id }) { shapes[index] = shape }
    }
}
