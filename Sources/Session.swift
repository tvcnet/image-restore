import SwiftUI
import UniformTypeIdentifiers

enum DisplayMode: String, CaseIterable { case split = "Split", result = "Result", original = "Original" }

@MainActor final class Session: ObservableObject {
    static let shared = Session()
    @Published var photo: Photo?
    @Published private(set) var recentFiles = NSDocumentController.shared.recentDocumentURLs
    @Published var processingSummary = ""

    func clearRecentFiles() {
        NSDocumentController.shared.clearRecentDocuments(nil)
        recentFiles = []
    }

    private func remember(_ url: URL) {
        guard !url.path.hasPrefix(Bundle.main.bundlePath + "/") else { return }
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        recentFiles = NSDocumentController.shared.recentDocumentURLs
    }

    @Published var recipe = Recipe()
    @Published var layers: Layers?
    @Published var preview: CGImage?
    @Published var keepMetadata = false
    weak var canvas: CanvasView?
    func zoomBy(_ factor: Double) {
        let current = zoom == 0 ? (canvas?.fit ?? 1) : zoom
        zoom = min(20,max(0.05,current * factor))
    }
    private var previewInputs: Layers?
    private var previewTask: Task<Void,Never>?
    private var committed = (strength:60.0, color:100.0)
    @Published var result: CGImage?
    @Published var display = DisplayMode.split
    @Published var split = 0.5
    @Published var zoom = 0.0
    @Published var strength = 60.0
    @Published var color = 100.0
    @Published var status = ""
    @Published var notice = ""
    @Published var expanded = false
    @Published var dirty = false
    @Published var rendering = false
    private var task: Task<Void,Never>?
    private var adjustment: Task<Void,Never>?
    private var revision = UUID()
    private var processingID: UUID?
    var busy: Bool { !status.isEmpty }
    var canExport: Bool { result != nil && !busy && !rendering }
    var effective: Recipe { photo.map { recipe.resolved($0.image) } ?? recipe }

    func alert(_ text: String) {
        let a = NSAlert()
        a.messageText = "Restore"
        a.informativeText = text
        a.runModal()
    }
    func choose() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Photo.types
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }
    func paste() {
        let board = NSPasteboard.general
        if let url = (board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL])?.first, url.isFileURL { open(url); return }
        if let bytes = board.data(forType:.png) ?? board.data(forType:.tiff) { open(nil,data:bytes) }
        else { alert("Copy a photo or a file in Finder first.") }
    }
    func mayDiscard() -> Bool {
        if busy { return false }
        guard dirty else { return true }
        let a = NSAlert()
        a.messageText = "Export your changes to \(photo?.name ?? "this photo")?"
        a.informativeText = "Discarding removes this edit. Your original stays intact."
        a.addButton(withTitle:"Export PNG…")
        a.addButton(withTitle:"Discard")
        a.addButton(withTitle:"Cancel").keyEquivalent = "\u{1b}"
        switch a.runModal() {
        case .alertFirstButtonReturn: return saveBeforeLeaving()
        case .alertSecondButtonReturn: return true
        default: return false
        }
    }
    func open(_ url: URL?, data: Data? = nil) {
        guard !busy else { alert("Finish or cancel the current operation before opening another photo."); return }
        status = "Opening image…"
        task = Task {
            let work = Task.detached(priority:.userInitiated) { try Photo.read(url,data:data) }
            defer { status = ""; task = nil }
            do {
                let next = try await work.value
                try Task.checkCancellation()
                status = ""
                guard mayDiscard() else { return }
                reset()
                photo = next
                if let url { remember(url) }
                recipe = Recipe()
            } catch is CancellationError {} catch { alert(error.localizedDescription) }
        }
    }
    func reset() {
        adjustment?.cancel()
        previewTask?.cancel()
        previewTask = nil; previewInputs = nil; preview = nil
        keepMetadata = false
        revision = UUID()
        processingSummary = ""
        result = nil; layers = nil; dirty = false; rendering = false
        display = .split; split = 0.5; zoom = 0; notice = ""; expanded = false
    }
    func home() {
        guard mayDiscard() else { return }
        reset(); photo = nil
    }
    func process() {
        guard let photo, !busy else { return }
        var r = effective
        let defaults = UserDefaults.standard
        r.protect = defaults.bool(forKey:"protect")
        let amount = defaults.double(forKey:r.mode == .enlarge ? "enlargeStrength" : "restoreStrength")
        notice = ""
        let id = UUID()
        processingID = id
        let started = ContinuousClock.now
        let operation = r.mode == .color && r.cleanup ? "Restore + color" : r.mode.rawValue
        switch r.mode {
        case .enlarge: status = "Enlarging and sharpening…"
        case .color where !r.cleanup: status = "Preparing color tones…"
        default: status = r.useAI ? "Preparing DnCNN…" : "Reducing noise and adjusting contrast…"
        }
        task = Task {
            defer { status = ""; task = nil; processingID = nil }
            do {
                let work = Task.detached(priority:.userInitiated) { [weak self] in
                    try Engine.prepare(photo,r) { update in
                        Task { @MainActor in
                            guard let self, self.processingID == id else { return }
                            self.status = update
                        }
                    }
                }
                let prepared = try await withTaskCancellationHandler(operation:{try await work.value},onCancel:{work.cancel()})
                try Task.checkCancellation()
                processingID = nil
                status = r.mode == .color ? "Applying estimated colors…" : "Blending result…"
                let render = Task.detached(priority:.userInitiated) { try Engine.blend(prepared,strength:amount,color:100) }
                let output = try await withTaskCancellationHandler(operation:{try await render.value},onCancel:{render.cancel()})
                try Task.checkCancellation()
                let duration = started.duration(to: .now).components
                let seconds = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
                processingSummary = operation + " · " + prepared.method + " · " + String(format:"%.2f s",seconds)
                layers = prepared; strength = amount; color = 100
                committed = (amount,100)
                if max(output.width,output.height) > 1600 {
                    previewTask = Task {
                        let work = Task.detached { try Engine.previewLayers(prepared) }
                        let inputs = try? await withTaskCancellationHandler(operation:{try await work.value},onCancel:{work.cancel()})
                        if !Task.isCancelled { previewInputs = inputs }
                    }
                } else { previewInputs = prepared }
                result = output; display = .split; split = 0.5; dirty = true; zoom = 0
            } catch is CancellationError {} catch { alert(error.localizedDescription) }
        }
    }
    func cancel() { processingID = nil; task?.cancel(); status = "Cancelling…" }
    func adjust() {
        guard let layers else { return }
        adjustment?.cancel()
        let id = UUID(), amount = strength, tint = color
        revision = id; rendering = true; dirty = true; notice = ""
        adjustment = Task {
            defer { if revision == id { rendering = false } }
            do {
                func blend(_ inputs:Layers) async throws -> CGImage {
                    try Task.checkCancellation()
                    let render = Task.detached(priority:.userInitiated) {
                        try Engine.blend(inputs,strength:amount,color:tint)
                    }
                    return try await withTaskCancellationHandler(operation:{try await render.value},onCancel:{render.cancel()})
                }
                if let inputs = previewInputs, inputs.original !== layers.original,
                   let frame = try? await blend(inputs), revision == id {
                    preview = frame
                }
                if max(layers.original.width,layers.original.height) > 1600 {
                    try await Task.sleep(nanoseconds:120_000_000)
                }
                let output = try await blend(layers)
                if revision == id {
                    preview = nil; result = output
                    committed = (amount,tint)
                }
            } catch is CancellationError {} catch {
                if revision == id {
                    preview = nil; strength = committed.strength; color = committed.color
                    alert(error.localizedDescription)
                }
            }
        }
    }
    private func destination(for format: ExportFormat) -> URL? {
        guard let photo else { return nil }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.type]
        let stem = photo.source?.deletingPathExtension().lastPathComponent ?? "pasted-image"
        panel.nameFieldStringValue = stem + "-restored." + format.fileExtension
        panel.message = format.details + " · 8-bit sRGB"
        return panel.runModal() == .OK ? panel.url : nil
    }

    // The window and termination delegates require a decision before returning.
    private func saveBeforeLeaving() -> Bool {
        guard canExport, let result, let photo else {
            if rendering { alert("Please wait for the photo adjustment to finish.") }
            return false
        }
        guard let url = destination(for:.png) else { return false }
        do {
            try Engine.save(result,to:url,source:photo.source,format:.png)
            dirty = false
            return true
        } catch {
            alert(error.localizedDescription)
            return false
        }
    }

    func export(_ format: ExportFormat) {
        guard canExport, let result, let photo, let url = destination(for:format) else { return }
        let metadata = keepMetadata ? photo.metadata : [:]
        status = "Saving " + format.rawValue + "…"
        notice = ""
        task = Task {
            defer { status = ""; task = nil }
            let work = Task.detached(priority:.userInitiated) {
                try Engine.save(result,to:url,source:photo.source,format:format,metadata:metadata)
            }
            do {
                try await withTaskCancellationHandler(operation:{ try await work.value },onCancel:{ work.cancel() })
                dirty = false
                notice = "Saved " + url.lastPathComponent
            } catch is CancellationError {
                notice = ""
            } catch {
                alert(error.localizedDescription)
            }
        }
    }
}
