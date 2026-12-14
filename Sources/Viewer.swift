import SwiftUI

struct CompareView: NSViewRepresentable {
    let original: CGImage
    let result: CGImage?
    let mode: DisplayMode
    @Binding var split: Double
    @Binding var zoom: Double
    var session: Session? = nil
    func makeNSView(context: Context) -> CanvasView { CanvasView() }
    func updateNSView(_ v: CanvasView, context: Context) {
        if v.original !== original || zoom == 0 { v.offset = .zero }
        session?.canvas = v
        v.enablePeek(session != nil && result != nil && session?.busy == false)
        v.preview = session?.preview
        v.original = original; v.result = result; v.mode = mode
        v.split = split; v.zoom = zoom
        v.onSplit = { split = $0 }; v.onZoom = { zoom = $0 }
        v.needsDisplay = true
    }
}

final class CanvasView: NSView {
    var original: CGImage?, result: CGImage?
    var preview: CGImage?
    private var monitor: Any?
    private var held = Set<UInt16>() {
        didSet { needsDisplay = true }
    }
    override func viewWillMove(toWindow next: NSWindow?) {
        if next == nil { enablePeek(false) }
        super.viewWillMove(toWindow:next)
    }
    @objc private func stopPeek() { held.removeAll() }
    func enablePeek(_ enabled: Bool) {
        if !enabled {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            NotificationCenter.default.removeObserver(self,name:NSWindow.didResignKeyNotification,object:nil)
            stopPeek()
            return
        }
        guard monitor == nil else { return }
        NotificationCenter.default.addObserver(self,selector:#selector(stopPeek),
            name:NSWindow.didResignKeyNotification,object:nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp]) { [weak self] event in
            guard let self, let window = self.window, window.isKeyWindow, event.window === window,
                  window.attachedSheet == nil, !(window.firstResponder is NSTextView) else { return event }
            if event.type == .keyUp {
                return self.held.remove(event.keyCode) == nil ? event : nil
            }
            guard event.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty,
                  [" ","\\"].contains(event.charactersIgnoringModifiers ?? "") else { return event }
            self.held.insert(event.keyCode)
            return nil
        }
    }
    var mode = DisplayMode.split
    var split = 0.5, zoom = 0.0
    var onSplit: ((Double)->Void)?, onZoom: ((Double)->Void)?
    var offset = CGPoint.zero
    private var dividing = false { didSet { needsDisplay = true } }
    private var previous = CGPoint.zero
    override var acceptsFirstResponder: Bool { true }
    var showingSplit: Bool { result != nil && mode == .split }
    var backing: Double { Double(window?.backingScaleFactor ?? 1) }
    var fit: Double {
        guard let image = result ?? original else { return 1 }
        return min(bounds.width / Double(image.width), bounds.height / Double(image.height)) * backing
    }
    var frameRect: CGRect {
        guard let image = result ?? original else { return .zero }
        let factor = (zoom == 0 ? fit : zoom) / backing
        let w = CGFloat(image.width)*factor, h = CGFloat(image.height)*factor
        let limitX = max(0,(w-bounds.width)/2), limitY = max(0,(h-bounds.height)/2)
        offset.x = min(limitX,max(-limitX,offset.x)); offset.y = min(limitY,max(-limitY,offset.y))
        return CGRect(x:bounds.midX-w/2+offset.x,y:bounds.midY-h/2+offset.y,width:w,height:h)
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let original, let ctx = NSGraphicsContext.current?.cgContext else { return }
        // A zoomed image extends outside the viewport. Keep all drawing inside
        // the canvas, including Original, Result, and the temporary peek view.
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: bounds)

        let rect = frameRect, visible = rect.intersection(bounds)
        ctx.interpolationQuality = .high
        if !held.isEmpty { ctx.draw(original,in:rect); return }
        let result = preview ?? self.result
        if mode == .result, let result { ctx.draw(result,in:rect); return }
        if !showingSplit { ctx.draw(original,in:rect); return }
        let line = visible.minX + visible.width*split
        ctx.saveGState()
        ctx.clip(to:CGRect(x:visible.minX,y:visible.minY,width:line-visible.minX,height:visible.height))
        ctx.draw(original,in:rect)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.clip(to:CGRect(x:line,y:visible.minY,width:visible.maxX-line,height:visible.height))
        if let result { ctx.draw(result,in:rect) }
        ctx.restoreGState()
        ctx.setShadow(offset:.zero,blur:4,color:NSColor.black.cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x:line-1,y:visible.minY,width:2,height:visible.height))
        let knob = CGRect(x:line-15,y:visible.midY-15,width:30,height:30)
        ctx.setFillColor(NSColor(RestoreTheme.charcoal).cgColor)
        ctx.fillEllipse(in:knob)
        ctx.setShadow(offset:.zero,blur:0,color:nil)
        ctx.setStrokeColor(NSColor(dividing ? RestoreTheme.amber : RestoreTheme.bone).cgColor)
        ctx.setLineWidth(dividing ? 2 : 1.2)
        ctx.strokeEllipse(in:knob)
        ctx.setStrokeColor(NSColor(RestoreTheme.bone).cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        for direction:CGFloat in [-1,1] {
            ctx.move(to:CGPoint(x:line+direction*4,y:visible.midY-4))
            ctx.addLine(to:CGPoint(x:line+direction*8,y:visible.midY))
            ctx.addLine(to:CGPoint(x:line+direction*4,y:visible.midY+4))
            ctx.strokePath()
        }
    }
    override func mouseUp(with e: NSEvent) { dividing = false }
    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        previous = convert(e.locationInWindow,from:nil)
        let visible = frameRect.intersection(bounds)
        dividing = showingSplit && abs(previous.x-visible.minX-visible.width*split) < 20
        if e.clickCount == 2 { onZoom?(zoom == 0 ? (fit > 1.8 ? fit*2 : 2) : 0) }
    }
    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow,from:nil)
        if dividing {
            let visible = frameRect.intersection(bounds)
            onSplit?(min(1,max(0,(p.x-visible.minX)/max(1,visible.width))))
        } else {
            offset.x += p.x-previous.x; offset.y += p.y-previous.y; needsDisplay = true
        }
        previous = p
    }
    override func keyDown(with e: NSEvent) {
        if showingSplit && [123,124].contains(e.keyCode) {
            onSplit?(min(1,max(0,split + (e.keyCode == 123 ? -0.025 : 0.025))))
        } else { super.keyDown(with:e) }
    }
    override func magnify(with e: NSEvent) {
        let current = zoom == 0 ? fit : zoom
        let next = min(20,max(0.05,current*(1+e.magnification)))
        let p = convert(e.locationInWindow,from:nil)
        offset.x += (p.x-bounds.midX-offset.x)*(1-next/current)
        offset.y += (p.y-bounds.midY-offset.y)*(1-next/current)
        onZoom?(next)
    }
    override func scrollWheel(with e:NSEvent) {
        offset.x += e.scrollingDeltaX; offset.y -= e.scrollingDeltaY; needsDisplay = true
    }
}
