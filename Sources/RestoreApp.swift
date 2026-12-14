import SwiftUI
import UniformTypeIdentifiers

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        Session.shared.mayDiscard() ? .terminateNow : .terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}
struct Preferences: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage("protect") var protect = true
    @AppStorage("restoreStrength") var restore = 60.0
    @AppStorage("enlargeStrength") var enlarge = 60.0
    @AppStorage("appearance") var appearance = 0
    var body: some View {
        Form {
            Picker("Appearance",selection:$appearance) {
                Text("System").tag(0); Text("Light").tag(1); Text("Dark").tag(2)
            }
            Toggle("Protect detail",isOn:$protect)
            Slider(value:$restore,in:35...100,step:5) { Text("Restore  \(Int(restore))%") }
            Slider(value:$enlarge,in:50...100,step:5) { Text("Enlarge  \(Int(enlarge))%") }
            Text("Settings apply to the next processing run. All filters run locally on this Mac.").foregroundStyle(.secondary)
        }.padding(24).frame(width:450)
            .background(RestoreTheme(scheme).canvas).tint(RestoreTheme.amber)
            .preferredColorScheme(appearance == 0 ? nil : (appearance == 1 ? .light : .dark))
    }
}

struct CloseGuard: NSViewRepresentable {
    final class Hook: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let close = window?.standardWindowButton(.closeButton) else { return }
            close.target = self
            close.action = #selector(requestClose)
        }
        @objc func requestClose() {
            guard Session.shared.mayDiscard() else { return }
            Session.shared.reset()
            window?.close()
        }
    }
    func makeNSView(context: Context) -> Hook { Hook() }
    func updateNSView(_ view: Hook, context: Context) {}
}

struct Root: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var s:Session
    @State private var dropping = false
    @AppStorage("appearance") var appearance = 0
    var body: some View {
        ZStack {
            Group {
                if let photo = s.photo { Editor(s:s,photo:photo) }
                else { Welcome(session:s) }
            }.disabled(s.busy)
            if s.busy {
                Color.black.opacity(0.2)
                VStack(spacing:14) {
                    ProgressView()
                    Text(s.status).font(.headline)
                    Button("Cancel") { s.cancel() }.keyboardShortcut(.cancelAction)
                }.padding(30).background(RestoreTheme(scheme).card,in:RoundedRectangle(cornerRadius:18))
            }
        }
        .frame(minWidth:900,minHeight:610)
        .background(CloseGuard())
        .overlay { if dropping { RoundedRectangle(cornerRadius:12).stroke(RestoreTheme.amber,lineWidth:5) } }
        .dropDestination(for:URL.self) { urls,_ in
            if urls.count > 1 { s.alert("Drop one photo at a time."); return false }
            guard let url = urls.first, url.isFileURL else { return false }
            s.open(url); return true
        } isTargeted: { dropping = $0 }
        .onOpenURL { if $0.isFileURL { s.open($0) } }
        .toolbar {
            if s.photo != nil {
                ToolbarItem(placement:.navigation) {
                    Button { s.home() } label: { Label("Home",systemImage:"house") }.disabled(s.busy)
                }
            }
        }
        .navigationTitle(s.photo?.name ?? "Restore")
        .preferredColorScheme(appearance == 0 ? nil : (appearance == 1 ? .light : .dark))
    }
}

@main struct RestoreApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @StateObject var session = Session.shared
    init() {
        UserDefaults.standard.register(defaults:["protect":true,"restoreStrength":60.0,"enlargeStrength":60.0])
    }
    var body: some Scene {
        Window("Restore",id:"main") { Root(s:session) }
            .defaultSize(width:1120,height:745)
            .commands {
                CommandGroup(replacing:.newItem) {
                    Button("Open Image…") { session.choose() }.keyboardShortcut("o").disabled(session.busy)
                    Menu("Open Recent") {
                        if session.recentFiles.isEmpty {
                            Text("No Recent Photos")
                        } else {
                            ForEach(session.recentFiles, id: \.self) { url in
                                Button(url.lastPathComponent) { session.open(url) }.help(url.path)
                            }
                            Divider()
                            Button("Clear Menu") { session.clearRecentFiles() }
                        }
                    }.disabled(session.busy)
                    Button("Close Photo") { session.home() }.keyboardShortcut("w").disabled(session.photo == nil || session.busy)
                }
                CommandGroup(replacing:.saveItem) {
                    Button("Export TIFF…") { session.export(.tiff) }
                        .keyboardShortcut("s",modifiers:[.command,.option]).disabled(!session.canExport)
                    Button("Export PNG…") { session.export(.png) }.keyboardShortcut("s").disabled(!session.canExport)
                    Button("Export JPEG…") { session.export(.jpeg) }.keyboardShortcut("s",modifiers:[.command,.shift]).disabled(!session.canExport)
                }
                CommandGroup(replacing:.pasteboard) {
                    Button("Paste Image") { session.paste() }.keyboardShortcut("v").disabled(session.busy)
                }
                CommandGroup(after:.toolbar) {
                    Button("Fit") { session.zoom = 0 }.keyboardShortcut("0")
                    Button("Actual Size") { session.zoom = 1 }.keyboardShortcut("1")
                    Button("200%") { session.zoom = 2 }.keyboardShortcut("2")
                    Button("Zoom In") { session.zoomBy(1.25) }.keyboardShortcut("=")
                    Button("Zoom Out") { session.zoomBy(0.8) }.keyboardShortcut("-")
                    ForEach(Array(DisplayMode.allCases.enumerated()),id:\.offset) { index,mode in
                        Button(mode.rawValue) { session.display = mode }
                            .keyboardShortcut(KeyEquivalent(Character(String(index+1))),modifiers:[]).disabled(session.result == nil)
                    }
                }
            }
        Settings { Preferences() }
    }
}
