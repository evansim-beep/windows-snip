// Snip v10 - a tiny Windows "Snipping Tool"-style screenshot app for macOS.
//
// Flow: Command+Shift+S -> drag -> copied to clipboard + toast; click the toast to open the editor
// with the pen ready -> draw or add text -> click Copy -> paste anywhere.
//
// Keys in the editor:  Cmd+C copy & close   Cmd+Z undo   Esc close without copying
//                      1 red  2 blue  3 green  4 yellow  5 black  6 white (or click the dots)
//                      P pen (default: always draws, even over text)   T / Aa text mode:
//                        double-click empty space = new text box (always default size)
//                        Enter = new line   Esc / click away = finish   Ctrl+A or Cmd+A = select all text
//                        Text works like a Canva text element (Aa mode only):
//                        click = select, drag = move, double-click (or Return) = edit, Delete = remove
//                        corner dots = resize text + box, side pills = change width (text re-wraps)
//                        arrow keys nudge (Shift = 10pt); Cmd +/- = bigger/smaller text
//
// Build & install:  ./install.sh   (see README.md)
// Run:    ./Snip        (a pencil icon appears in the menu bar; use it to Quit)

import Cocoa
import Carbon

// MARK: - Drawing canvas

struct Stroke {
    var points: [NSPoint]
    var color: NSColor
}

struct TextNote {
    var text: String
    var origin: NSPoint      // top-left corner of the text (y counts up from the bottom of the canvas)
    var color: NSColor
    var size: CGFloat        // font size
    var width: CGFloat       // wrap width: the text wraps inside this
}

enum Annotation {
    case stroke(Stroke)
    case text(TextNote)
}

enum Tool { case pen, text }

/// The 4 corners scale the whole text element (font + box), like Canva.
/// The 2 side handles change the box width, and the text re-wraps.
enum HandleKind: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight, left, right
    var isCorner: Bool { self != .left && self != .right }
}

final class CanvasView: NSView, NSTextViewDelegate {
    let image: NSImage
    var items: [Annotation] = []          // strokes and text boxes, in the order you made them
    var history: [[Annotation]] = []      // snapshots for Cmd+Z
    var current: Stroke?
    var color: NSColor = .systemRed
    let lineWidth: CGFloat = 3
    static func font(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .bold) }
    static let defaultTextSize: CGFloat = 20   // every new text box starts at this size

    var tool: Tool = .pen
    var penButton: ToolButton?
    var textButton: ToolButton?

    // Typing state
    var editing: NSTextView? { didSet { updateHandles() } }
    var editingSize: CGFloat = 20
    var editingWidth: CGFloat?            // nil = box grows as you type
    var editingTop: CGFloat = 0           // top edge of the box being edited; it stays put as the box grows down
    var editingIndex: Int?                // where an existing note sat in `items`, when re-editing it

    // Selecting / moving / resizing state
    var selectedIndex: Int? { didSet { updateHandles(); needsDisplay = true } }
    var dragOffset = NSPoint.zero
    var movingText = false
    var movedSinceDown = false
    var handles: [ResizeHandle] = []
    var resizeKind: HandleKind = .right
    var resizeStartPoint = NSPoint.zero
    var resizeStartNote: TextNote?

    init(image: NSImage, size: NSSize) {
        self.image = image
        super.init(frame: NSRect(origin: .zero, size: size))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: tool == .text ? .iBeam : .crosshair)
    }

    func checkpoint() {
        history.append(items)
        if history.count > 200 { history.removeFirst() }
    }

    // MARK: Text measuring

    static func lineHeight(_ size: CGFloat) -> CGFloat {
        let f = font(size)
        return ceil(f.ascender - f.descender + f.leading)
    }

    /// Size of `text` when wrapped at `limit` points wide.
    static func measure(_ text: String, _ size: CGFloat, limit: CGFloat) -> NSSize {
        var probe = text
        if probe.isEmpty || probe.hasSuffix("\n") { probe += " " }      // so an empty last line still counts
        let r = NSAttributedString(string: probe, attributes: [.font: font(size)])
            .boundingRect(with: NSSize(width: max(limit, 10), height: 100000),
                          options: [.usesLineFragmentOrigin], context: nil)
        return NSSize(width: ceil(r.width), height: max(ceil(r.height), lineHeight(size)))
    }

    func rect(of t: TextNote) -> NSRect {
        let h = CanvasView.measure(t.text, t.size, limit: t.width).height
        return NSRect(x: t.origin.x, y: t.origin.y - h, width: t.width, height: h)
    }

    /// The selection outline around a note (handles sit on it).
    func frame(of t: TextNote) -> NSRect { rect(of: t).insetBy(dx: -6, dy: -4) }

    /// How wide a box may get before it wraps, so typing never runs off the screenshot.
    func wrapLimit(from left: CGFloat) -> CGFloat { max(bounds.maxX - left - 14, 80) }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        image.draw(in: bounds)
        drawAnnotations()
        if editing == nil, let i = selectedIndex, i < items.count, case .text(let t) = items[i] {
            let path = NSBezierPath(rect: frame(of: t))
            path.lineWidth = 1.5
            NSColor.systemBlue.setStroke()
            path.stroke()                                                 // selection outline (never copied)
        }
    }

    private func drawAnnotations() {
        for item in items {
            switch item {
            case .stroke(let s): stroke(s)
            case .text(let t): drawText(t)
            }
        }
        if let c = current { stroke(c) }
    }

    private func stroke(_ s: Stroke) {
        guard let first = s.points.first else { return }
        let p = NSBezierPath()
        p.lineWidth = lineWidth
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        p.move(to: first)
        if s.points.count == 1 {
            p.line(to: NSPoint(x: first.x + 0.1, y: first.y))   // a dot
        } else {
            for pt in s.points.dropFirst() { p.line(to: pt) }
        }
        s.color.setStroke()
        p.stroke()
    }

    private func drawText(_ t: TextNote) {
        NSAttributedString(string: t.text, attributes: [
            .font: CanvasView.font(t.size), .foregroundColor: t.color])
            .draw(with: rect(of: t), options: [.usesLineFragmentOrigin], context: nil)
    }

    // MARK: Tools

    func setTool(_ t: Tool) {
        commitText()
        selectedIndex = nil
        tool = t
        penButton?.isActive = (t == .pen)
        textButton?.isActive = (t == .text)
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    @objc func penClicked(_ sender: Any?) { setTool(.pen) }
    @objc func textClicked(_ sender: Any?) { setTool(tool == .text ? .pen : .text) }

    // MARK: Mouse

    /// Index of the text note under a point (topmost first), if any.
    func textNote(at p: NSPoint) -> Int? {
        for i in items.indices.reversed() {
            if case .text(let t) = items[i], frame(of: t).contains(p) { return i }
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)

        if editing != nil {                                 // clicking away finishes typing
            commitText()
            if let i = selectedIndex, textNote(at: p) != i { selectedIndex = nil }
            if event.clickCount < 2 { return }              // (a double-click still goes on below)
        }
        window?.makeFirstResponder(self)                    // so Delete / arrows / Return reach the canvas

        // Pen mode: always draw, even over text
        if tool == .pen {
            selectedIndex = nil
            current = Stroke(points: [p], color: color)
            needsDisplay = true
            return
        }

        // Aa mode
        if event.clickCount >= 2 {                          // double-click: edit a box, or make a new one
            if let i = textNote(at: p) { editExisting(i) } else { selectedIndex = nil; beginText(at: p) }
            return
        }
        if let i = textNote(at: p), case .text(let t) = items[i] {
            selectedIndex = i                               // one click = select; drag = move
            dragOffset = NSPoint(x: p.x - t.origin.x, y: p.y - t.origin.y)
            movingText = true
            movedSinceDown = false
            return
        }
        selectedIndex = nil                                 // one click on empty space = deselect
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if movingText {
            if let i = selectedIndex, i < items.count, case .text(var t) = items[i] {
                if !movedSinceDown { checkpoint(); movedSinceDown = true }
                t.origin = NSPoint(x: min(max(p.x - dragOffset.x, -t.width + 20), bounds.width - 20),
                                   y: min(max(p.y - dragOffset.y, 20), bounds.height + rect(of: t).height - 20))
                items[i] = .text(t)
                updateHandles()
                needsDisplay = true
            }
            return
        }
        guard current != nil else { return }
        current?.points.append(p)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        movingText = false
        if let c = current {
            checkpoint()
            items.append(.stroke(c))
        }
        current = nil
        needsDisplay = true
    }

    // MARK: Text boxes (typing)

    /// New text box centred vertically on the click.
    func beginText(at p: NSPoint) {
        let size = CanvasView.defaultTextSize
        let lh = CanvasView.lineHeight(size)
        openField(text: "", size: size, color: color, width: nil,
                  left: p.x - 2, top: p.y + lh / 2 + 1)
    }

    /// Re-open an existing note for editing (double-click).
    func editExisting(_ i: Int) {
        guard i < items.count, case .text(let t) = items[i] else { return }
        checkpoint()
        selectedIndex = nil
        items.remove(at: i)
        editingIndex = i
        openField(text: t.text, size: t.size, color: t.color, width: t.width,
                  left: t.origin.x - 2, top: t.origin.y + 1)
        editing?.selectAll(nil)
        needsDisplay = true
    }

    private func openField(text: String, size: CGFloat, color c: NSColor, width: CGFloat?,
                           left: CGFloat, top: CGFloat) {
        let tv = NSTextView(frame: NSRect(x: left, y: top - 24, width: 80, height: 24))
        tv.isRichText = false
        tv.drawsBackground = false
        tv.isEditable = true
        tv.isSelectable = true
        tv.allowsUndo = false                               // Cmd+Z is handled by the editor
        tv.isHorizontallyResizable = false
        tv.isVerticallyResizable = false
        tv.textContainerInset = NSSize(width: 2, height: 1)
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = false
        tv.textContainer?.heightTracksTextView = false
        tv.string = text
        tv.font = CanvasView.font(size)
        tv.textColor = c
        tv.insertionPointColor = c
        tv.typingAttributes = [.font: CanvasView.font(size), .foregroundColor: c]
        tv.delegate = self
        tv.wantsLayer = true
        tv.layer?.borderWidth = 1                           // blue outline while typing
        tv.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.7).cgColor
        addSubview(tv)

        selectedIndex = nil
        editingSize = size
        editingWidth = width
        editingTop = top
        editing = tv
        layoutEditing()
        window?.makeFirstResponder(tv)
    }

    /// Fit the box to its text. The top-left corner stays put; Enter or wrapping grows it downward.
    func layoutEditing() {
        guard let tv = editing else { return }
        let limit = editingWidth ?? wrapLimit(from: tv.frame.minX)
        let m = CanvasView.measure(tv.string, editingSize, limit: limit)
        let textW = editingWidth ?? max(76, m.width + 12)
        let h = m.height + 2
        tv.textContainer?.containerSize = NSSize(width: limit, height: 100000)
        tv.frame = NSRect(x: tv.frame.minX, y: editingTop - h, width: textW + 4, height: h)
    }

    /// Turns the text box into a finished annotation (empty boxes are dropped) and leaves it selected.
    func commitText() {
        guard let tv = editing else { return }
        let limit = editingWidth ?? wrapLimit(from: tv.frame.minX)
        var s = tv.string
        while s.hasSuffix("\n") || s.hasSuffix(" ") { s.removeLast() }
        let m = CanvasView.measure(s, editingSize, limit: limit)
        let note = TextNote(text: s,
                            origin: NSPoint(x: tv.frame.minX + 2, y: editingTop - 1),
                            color: tv.textColor ?? color,
                            size: editingSize,
                            width: editingWidth ?? min(m.width + 2, limit))
        let idx = editingIndex
        editingIndex = nil
        editing = nil
        window?.makeFirstResponder(self)                    // ends editing
        tv.removeFromSuperview()
        if !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let i = idx {                                // re-edited note (snapshot was taken on double-click)
                let at = min(i, items.count)
                items.insert(.text(note), at: at)
                selectedIndex = at
            } else {                                        // brand-new note
                checkpoint()
                items.append(.text(note))
                selectedIndex = items.count - 1
            }
        } else {
            selectedIndex = nil
        }
        needsDisplay = true
    }

    func textDidChange(_ notification: Notification) { layoutEditing() }

    func textDidEndEditing(_ notification: Notification) { commitText() }

    func textView(_ textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) {
            commitText()                                    // Esc finishes the box
            return true
        }
        return false                                        // Enter is NOT handled here: it adds a new line
    }

    // MARK: Handles (4 corners + left/right sides of the selected box)

    func updateHandles() {
        guard editing == nil, let i = selectedIndex, i < items.count, case .text(let t) = items[i] else {
            handles.forEach { $0.removeFromSuperview() }
            handles = []
            return
        }
        if handles.isEmpty {
            for k in HandleKind.allCases {
                let h = ResizeHandle(kind: k)
                h.canvas = self
                addSubview(h)
                handles.append(h)
            }
        }
        let f = frame(of: t)
        for h in handles {
            let c: NSPoint
            switch h.kind {
            case .topLeft:     c = NSPoint(x: f.minX, y: f.maxY)
            case .topRight:    c = NSPoint(x: f.maxX, y: f.maxY)
            case .bottomLeft:  c = NSPoint(x: f.minX, y: f.minY)
            case .bottomRight: c = NSPoint(x: f.maxX, y: f.minY)
            case .left:        c = NSPoint(x: f.minX, y: f.midY)
            case .right:       c = NSPoint(x: f.maxX, y: f.midY)
            }
            let s = h.kind.isCorner ? NSSize(width: 14, height: 14) : NSSize(width: 8, height: 22)
            h.frame = NSRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height)
            h.isHidden = !h.kind.isCorner && f.height < 26  // tiny boxes: keep it clean, corners only
        }
    }

    func beginResize(_ kind: HandleKind, at p: NSPoint) {
        guard let i = selectedIndex, i < items.count, case .text(let t) = items[i] else { return }
        checkpoint()
        resizeKind = kind
        resizeStartPoint = p
        resizeStartNote = t
    }

    func resizeDrag(to p: NSPoint) {
        guard let s0 = resizeStartNote, let i = selectedIndex, i < items.count,
              case .text(var t) = items[i] else { return }
        let r0 = rect(of: s0)
        let dx = p.x - resizeStartPoint.x
        let dy = p.y - resizeStartPoint.y

        switch resizeKind {
        case .right:                                        // width only; left edge stays
            t.width = min(max(s0.width + dx, 30), max(bounds.maxX - s0.origin.x, 30))
        case .left:                                         // width only; right edge stays
            let w = min(max(s0.width - dx, 30), max(r0.maxX, 30))
            t.width = w
            t.origin.x = r0.maxX - w
        default:                                            // corner: scale text + box together
            let right = resizeKind == .topRight || resizeKind == .bottomRight
            let top = resizeKind == .topLeft || resizeKind == .topRight
            let sx = (s0.width + (right ? dx : -dx)) / s0.width
            let sy = (r0.height + (top ? dy : -dy)) / r0.height
            var k = abs(sx - 1) > abs(sy - 1) ? sx : sy
            k = min(max(k, 8 / s0.size), 200 / s0.size)
            t.size = s0.size * k
            t.width = s0.width * k
            t.origin.x = right ? s0.origin.x : r0.maxX - t.width           // opposite corner stays fixed
            let h = CanvasView.measure(t.text, t.size, limit: t.width).height
            t.origin.y = top ? r0.minY + h : s0.origin.y
        }
        items[i] = .text(t)
        updateHandles()
        needsDisplay = true
    }

    /// Cmd+ / Cmd- : make the text bigger or smaller.
    func bumpTextSize(_ delta: CGFloat) {
        if let tv = editing {
            editingSize = min(max(editingSize + delta, 8), 200)
            tv.font = CanvasView.font(editingSize)
            tv.typingAttributes = [.font: CanvasView.font(editingSize),
                                   .foregroundColor: tv.textColor ?? color]
            layoutEditing()
        } else if let i = selectedIndex, i < items.count, case .text(var t) = items[i] {
            checkpoint()
            let old = t.size
            t.size = min(max(t.size + delta, 8), 200)
            t.width *= t.size / old                         // keep the same wrapping
            items[i] = .text(t)
            updateHandles()
            needsDisplay = true
        }
    }

    // MARK: Undo / colours / keys

    func undo() {
        if editing != nil {                                 // undo while typing = finish this box first
            commitText()
            return
        }
        guard let last = history.popLast() else { return }
        selectedIndex = nil
        items = last
        needsDisplay = true
    }

    static let palette: [NSColor] = [.systemRed, .systemBlue, .systemGreen, .systemYellow, .black, .white]
    var swatches: [SwatchButton] = []

    func select(_ c: NSColor) {
        color = c
        for s in swatches { s.isSelectedSwatch = (s.swatchColor == c) }
        if let tv = editing {                               // recolour the box you're typing in
            tv.textColor = c
            tv.insertionPointColor = c
            tv.typingAttributes = [.font: CanvasView.font(editingSize), .foregroundColor: c]
        } else if let i = selectedIndex, i < items.count, case .text(var t) = items[i] {
            checkpoint()
            t.color = c                                     // ...or the box you have selected
            items[i] = .text(t)
            needsDisplay = true
        }
    }

    @objc func swatchClicked(_ sender: SwatchButton) { select(sender.swatchColor) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {                            // Esc: deselect first, then close
            if selectedIndex != nil { selectedIndex = nil } else { window?.close() }
            return
        }
        if let i = selectedIndex, i < items.count, case .text(var t) = items[i] {
            if event.keyCode == 51 || event.keyCode == 117 {        // Delete removes the selected box
                checkpoint()
                items.remove(at: i)
                selectedIndex = nil
                return
            }
            if event.keyCode == 36 { editExisting(i); return }       // Return = edit, like Canva
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            var d = NSPoint.zero
            switch event.keyCode {                                  // arrow keys nudge the box
            case 123: d.x = -step
            case 124: d.x = step
            case 125: d.y = -step
            case 126: d.y = step
            default: break
            }
            if d != .zero {
                checkpoint()
                t.origin.x += d.x
                t.origin.y += d.y
                items[i] = .text(t)
                updateHandles()
                needsDisplay = true
                return
            }
        }
        let ch = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if let n = Int(ch), n >= 1, n <= CanvasView.palette.count {
            select(CanvasView.palette[n - 1])               // 1-6 pick colour
        } else if ch == "t" {
            setTool(.text)
        } else if ch == "p" {
            setTool(.pen)
        } else {
            super.keyDown(with: event)
        }
    }

    /// Renders the screenshot + annotations at the screenshot's full pixel resolution.
    func renderedPNG() -> Data? {
        commitText()
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: cg.width, pixelsHigh: cg.height,
                                         bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let gc = NSGraphicsContext(bitmapImageRep: rep)
        else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        let ctx = gc.cgContext
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        ctx.scaleBy(x: CGFloat(cg.width) / bounds.width,
                    y: CGFloat(cg.height) / bounds.height)
        drawAnnotations()
        NSGraphicsContext.restoreGraphicsState()

        return rep.representation(using: .png, properties: [:])
    }
}

// MARK: - Text box handles (Canva-style: corners scale, sides change width)

final class ResizeHandle: NSView {
    let kind: HandleKind
    weak var canvas: CanvasView?

    init(kind: HandleKind) {
        self.kind = kind
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: kind.isCorner ? .crosshair : .resizeLeftRight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = kind.isCorner
            ? NSBezierPath(ovalIn: r)                                         // round corner dots
            : NSBezierPath(roundedRect: r, xRadius: r.width / 2, yRadius: r.width / 2)   // side pills
        NSColor.white.setFill(); path.fill()
        NSColor.systemBlue.setStroke(); path.lineWidth = 1.5; path.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        guard let c = canvas else { return }
        c.beginResize(kind, at: c.convert(event.locationInWindow, from: nil))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let c = canvas else { return }
        c.resizeDrag(to: c.convert(event.locationInWindow, from: nil))
    }
}

// MARK: - Pen / Text tool button

final class ToolButton: NSButton {
    var isActive = false {
        didSet { layer?.backgroundColor = (isActive ? NSColor.systemBlue
                                                    : NSColor(white: 1, alpha: 0.10)).cgColor }
    }
}

// MARK: - Colour swatch button

final class SwatchButton: NSButton {
    var swatchColor: NSColor = .systemRed
    var isSelectedSwatch = false { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let inset: CGFloat = isSelectedSwatch ? 3 : 6
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
        swatchColor.setFill()
        circle.fill()
        NSColor.black.withAlphaComponent(0.25).setStroke()
        circle.lineWidth = 1
        circle.stroke()
        if isSelectedSwatch {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 2
            NSColor.black.withAlphaComponent(0.7).setStroke()
            ring.stroke()
        }
    }
}

// MARK: - Toast

final class ToastPanel: NSPanel {
    override var canBecomeKey: Bool { false }     // never steals focus from what you're doing
}

final class ToastView: NSView {
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

// MARK: - Editor window

final class EditorWindow: NSWindow {
    var canvas: CanvasView!

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Select all text inside the box you're typing in: Ctrl+A or Cmd+A
        if key == "a", flags == .command || flags == .control, let tv = canvas.editing {
            tv.selectAll(nil)
            return true
        }
        guard flags.contains(.command) else { return super.performKeyEquivalent(with: event) }
        switch key {
        case "c": copyAndClose(); return true
        case "z": canvas.undo(); return true
        case "=", "+": canvas.bumpTextSize(2); return true
        case "-": canvas.bumpTextSize(-2); return true
        case "w": close(); return true
        case "v":                                           // paste / cut text while typing
            if let tv = canvas.editing { tv.paste(nil); return true }
            return super.performKeyEquivalent(with: event)
        case "x":
            if let tv = canvas.editing { tv.cut(nil); return true }
            return super.performKeyEquivalent(with: event)
        default: return super.performKeyEquivalent(with: event)
        }
    }

    @objc func copyAndClose() {
        guard let png = canvas.renderedPNG() else { NSSound.beep(); return }
        copyPNGToClipboard(png)
        NSSound(named: "Pop")?.play()
        close()
    }
}

/// Puts a PNG on the clipboard (with a TIFF copy for apps that prefer it).
func copyPNGToClipboard(_ png: Data) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.declareTypes([.png, .tiff], owner: nil)
    pb.setData(png, forType: .png)
    if let tiff = NSImage(data: png)?.tiffRepresentation {
        pb.setData(tiff, forType: .tiff)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static var shared: AppDelegate?
    var statusItem: NSStatusItem!
    var windows: [NSWindow] = []
    var hotKeyRef: EventHotKeyRef?
    var capturing = false

    func applicationDidFinishLaunching(_ note: Notification) {
        AppDelegate.shared = self

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "✏️"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "New Snip  (⌘⇧S)", action: #selector(startCapture), keyEquivalent: ""))
        menu.addItem(.separator())
        let ver = NSMenuItem(title: "Snip v10", action: nil, keyEquivalent: ""); ver.isEnabled = false; menu.addItem(ver)
        menu.addItem(NSMenuItem(title: "Quit Snip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for item in menu.items where item.action == #selector(startCapture) { item.target = self }
        statusItem.menu = menu

        registerHotKey()
        print("Snip is running. Press Command+Shift+S to take a snip. Quit from the ✏️ menu bar icon.")
    }

    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
            DispatchQueue.main.async { AppDelegate.shared?.startCapture() }
            return noErr
        }, 1, &spec, nil, nil)

        let id = EventHotKeyID(signature: OSType(0x534E4950), id: 1)   // 'SNIP'
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_S),
                                         UInt32(cmdKey | shiftKey),
                                         id, GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr {
            print("Could not register Command+Shift+S (another app may be using it).")
        }
    }

    @objc func startCapture() {
        guard !capturing else { return }
        capturing = true
        let path = NSTemporaryDirectory() + "snip-\(UUID().uuidString).png"

        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            task.arguments = ["-i", "-x", path]   // -i: drag to select (Space = window), -x: no sound
            try? task.run()
            task.waitUntilExit()

            DispatchQueue.main.async {
                self.capturing = false
                guard let data = FileManager.default.contents(atPath: path),
                      let img = NSImage(data: data) else { return }   // user pressed Esc
                try? FileManager.default.removeItem(atPath: path)
                copyPNGToClipboard(data)          // plain screenshot is on the clipboard straight away
                self.showToast(with: img)         // click the toast to annotate, or ignore it
            }
        }
    }

    // MARK: Toast (like Windows' "Snip copied to clipboard" notification)

    var toast: NSPanel?
    var toastTimer: Timer?
    let toastSeconds: TimeInterval = 6

    func showToast(with img: NSImage) {
        dismissToast(animated: false)

        let w: CGFloat = 360, h: CGFloat = 100, margin: CGFloat = 16
        let screen = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let finalFrame = NSRect(x: screen.maxX - w - margin, y: screen.minY + margin, width: w, height: h)

        let panel = ToastPanel(contentRect: finalFrame.offsetBy(dx: 24, dy: 0),
                               styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.alphaValue = 0

        let bg = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 12
        bg.layer?.masksToBounds = true

        let view = ToastView(frame: bg.bounds)
        let thumb = NSImageView(frame: NSRect(x: 12, y: 12, width: 110, height: h - 24))
        thumb.image = img
        thumb.imageScaling = .scaleProportionallyUpOrDown
        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = 6
        thumb.layer?.masksToBounds = true
        view.addSubview(thumb)

        func label(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, y: CGFloat) {
            let l = NSTextField(labelWithString: s)
            l.font = .systemFont(ofSize: size, weight: weight)
            l.textColor = color
            l.frame = NSRect(x: 136, y: y, width: w - 148, height: 18)
            view.addSubview(l)
        }
        label("✏️ Snip", 11, .regular, .secondaryLabelColor, y: 70)
        label("Snip copied to clipboard", 13, .semibold, .labelColor, y: 46)
        label("Click here to mark up", 12, .regular, .secondaryLabelColor, y: 26)

        view.onClick = { [weak self] in
            self?.dismissToast(animated: false)
            self?.openEditor(with: img)
        }
        view.onHover = { [weak self] inside in
            if inside { self?.toastTimer?.invalidate() }      // stay while the mouse is over it
            else { self?.startToastTimer() }
        }

        bg.addSubview(view)
        panel.contentView = bg
        toast = panel
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in       // slide + fade in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
            panel.animator().setFrame(finalFrame, display: true)
        }
        startToastTimer()
    }

    func startToastTimer() {
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: toastSeconds, repeats: false) { [weak self] _ in
            self?.dismissToast(animated: true)
        }
    }

    func dismissToast(animated: Bool) {
        toastTimer?.invalidate()
        guard let panel = toast else { return }
        toast = nil
        if !animated { panel.orderOut(nil); return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
    }

    func openEditor(with img: NSImage) {
        let barH: CGFloat = 48                       // toolbar strip above the screenshot
        let minW: CGFloat = 400                      // so the toolbar always fits
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let scale = min(1, visible.width * 0.9 / img.size.width,
                        (visible.height * 0.9 - barH) / img.size.height)
        let size = NSSize(width: img.size.width * scale, height: img.size.height * scale)
        let winW = max(size.width, minW)

        // Container: screenshot at the bottom, toolbar strip on top (no overlap)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: winW, height: size.height + barH))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(white: 0.14, alpha: 1).cgColor

        let canvas = CanvasView(image: img, size: size)
        canvas.frame.origin = NSPoint(x: (winW - size.width) / 2, y: 0)
        container.addSubview(canvas)

        let toolbar = NSView(frame: NSRect(x: 0, y: size.height, width: winW, height: barH))
        toolbar.wantsLayer = true
        toolbar.layer?.backgroundColor = NSColor(white: 0.20, alpha: 1).cgColor
        let line = NSView(frame: NSRect(x: 0, y: 0, width: winW, height: 1))   // divider
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor(white: 0.32, alpha: 1).cgColor
        toolbar.addSubview(line)
        container.addSubview(toolbar)

        let win = EditorWindow(contentRect: container.frame,
                               styleMask: [.titled, .closable],
                               backing: .buffered, defer: false)
        win.canvas = canvas
        win.title = "Aa mode: double-click to add/edit text  ·  click to select & drag  ·  corners resize"
        win.contentView = container

        // Colour dots on the left of the toolbar
        let sw: CGFloat = 28
        for (i, c) in CanvasView.palette.enumerated() {
            let b = SwatchButton(frame: NSRect(x: 10 + CGFloat(i) * sw, y: (barH - sw) / 2,
                                               width: sw, height: sw))
            b.title = ""
            b.isBordered = false
            b.refusesFirstResponder = true
            b.swatchColor = c
            b.toolTip = "Colour \(i + 1)"
            b.target = canvas
            b.action = #selector(CanvasView.swatchClicked(_:))
            toolbar.addSubview(b)
            canvas.swatches.append(b)
        }
        canvas.select(canvas.color)

        // Pen and Text tool buttons, right after the colour dots (pen is the default)
        func toolButton(_ symbol: String, _ tip: String, x: CGFloat, action: Selector) -> ToolButton {
            let b = ToolButton(frame: NSRect(x: x, y: (barH - 32) / 2, width: 32, height: 32))
            b.isBordered = false
            b.refusesFirstResponder = true
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
            b.imagePosition = .imageOnly
            b.contentTintColor = .white
            b.wantsLayer = true
            b.layer?.cornerRadius = 7
            b.toolTip = tip
            b.target = canvas
            b.action = action
            toolbar.addSubview(b)
            return b
        }
        let toolsX = 10 + CGFloat(CanvasView.palette.count) * sw + 12
        canvas.penButton = toolButton("pencil", "Pen (P)", x: toolsX,
                                      action: #selector(CanvasView.penClicked(_:)))
        canvas.textButton = toolButton("textformat", "Text (T)", x: toolsX + 36,
                                       action: #selector(CanvasView.textClicked(_:)))
        canvas.setTool(.pen)

        // Big blue Copy button on the right of the toolbar
        let btnW: CGFloat = 92, btnH: CGFloat = 32
        let copyBtn = NSButton(frame: NSRect(x: winW - btnW - 10, y: (barH - btnH) / 2,
                                             width: btnW, height: btnH))
        copyBtn.isBordered = false
        copyBtn.refusesFirstResponder = true
        copyBtn.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copy")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
        copyBtn.imagePosition = .imageLeading
        copyBtn.attributedTitle = NSAttributedString(string: " Copy", attributes: [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold)])
        copyBtn.contentTintColor = .white
        copyBtn.wantsLayer = true
        copyBtn.layer?.backgroundColor = NSColor.systemBlue.cgColor
        copyBtn.layer?.cornerRadius = 8
        copyBtn.toolTip = "Copy with drawings (⌘C)"
        copyBtn.target = win
        copyBtn.action = #selector(EditorWindow.copyAndClose)
        toolbar.addSubview(copyBtn)
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.delegate = self
        win.center()
        windows.append(win)

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(canvas)
    }

    func windowWillClose(_ note: Notification) {
        if let w = note.object as? NSWindow { windows.removeAll { $0 === w } }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
