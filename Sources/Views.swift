import SwiftUI
import UniformTypeIdentifiers

func asset(_ name:String) -> URL {
    Bundle.main.url(forResource:"opt_"+name,withExtension:"jpg") ?? URL(fileURLWithPath:"Resources/opt_\(name).jpg")
}
func picture(_ name:String) -> Image {
    Image(nsImage:NSImage(contentsOf:asset(name)) ?? NSImage()).resizable()
}
struct Sample: Identifiable {
    let id: String, title: String, date: String
    static let all = [
        Sample(id:"chess",title:"Dust storm",date:"Elkhart, Kansas · 1937"),
        Sample(id:"grandma",title:"Migrant Mother",date:"Nipomo, California · 1936"),
        Sample(id:"family",title:"Mother and child",date:"Tulare County · 1939"),
        Sample(id:"store",title:"Workers’ housing",date:"Belle Glade, Florida · 1941")]
}

struct Welcome: View {
    @ObservedObject var session: Session
    @Environment(\.colorScheme) var scheme
    @State private var selected: Sample?
    @State private var split = 0.5
    @State private var zoom = 0.0
    private static let before = try? Photo.read(asset("chess_before"))
    private static let after = try? Photo.read(asset("chess_after"))
    @State private var showingCredits = false
    private var theme: RestoreTheme { RestoreTheme(scheme) }
    var body: some View {
        GeometryReader { size in
            let compact = size.size.height < 690
            VStack(spacing:0) {
                ZStack {
                    GeometryReader { proxy in
                        picture(scheme == .dark ? "hero_night" : "hero_day").scaledToFill()
                            .frame(width:proxy.size.width,height:proxy.size.height).clipped()
                    }
                    LinearGradient(colors:[Color(red:0.09,green:0.08,blue:0.07).opacity(0.98),
                        RestoreTheme.charcoal.opacity(0.75),RestoreTheme.charcoal.opacity(0.24)],
                        startPoint:.leading,endPoint:.trailing)
                    RadialGradient(colors:[RestoreTheme.amber.opacity(0.23),.clear],
                        center:UnitPoint(x:0.81,y:0.46),startRadius:50,endRadius:380)
                    HStack(spacing:20) {
                        introduction.layoutPriority(1)
                        Spacer(minLength:0)
                        comparison.frame(maxWidth:min(425,size.size.width * 0.4))
                    }.foregroundStyle(Color.white).padding(.horizontal,36).padding(.vertical,18)
                }.frame(maxHeight:.infinity)
                VStack(spacing:compact ? 12 : 16) {
                    HStack {
                        Text("Try a sample photo").font(RestoreTheme.heading)
                        Spacer()
                        Text("Choose a comparison or open the featured portrait.").foregroundStyle(theme.detail)
                    }
                    HStack(spacing:12) {
                        ForEach(Array(Sample.all.enumerated()),id:\.element.id) { index, sample in
                            tile(sample,index,compact)
                        }
                        tile(Sample(id:"immigrant",title:"Young mother",date:"1939 · Open portrait"),4,compact)
                    }
                    HStack {
                        Label("Your photos stay on this Mac.",systemImage:"lock.fill")
                        Spacer()
                        Button("Credits") { showingCredits = true }.buttonStyle(.link).tint(theme.link)
                    }.foregroundStyle(theme.detail)
                }.padding(.horizontal,34).padding(.vertical,compact ? 16 : 22)
            }.foregroundStyle(theme.ink).background(theme.canvas)
        }
        .sheet(item:$selected) { sample in SampleSheet(sample:sample,session:session) }
        .sheet(isPresented:$showingCredits) { CreditsSheet() }
    }

    private var introduction: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:9) {
                Image(systemName:"camera.aperture").font(.system(size:21)).foregroundStyle(RestoreTheme.amber)
                Text("RESTORE").font(.system(size:12,weight:.semibold)).tracking(2.5)
            }
            Text("Restore your photos.").font(.system(size:42,weight:.regular,design:.serif))
                .tracking(-1).lineLimit(1).minimumScaleFactor(0.85)
            Text("Clean up a scan, add a hint of color or enlarge a photo up to 2×.")
                .font(.title3).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:12) {
                Button { session.choose() } label: { Label("Choose Image…",systemImage:"folder") }
                    .buttonStyle(PaperButton(primary:true))
                Button { session.paste() } label: { Label("Paste",systemImage:"doc.on.clipboard") }
                    .buttonStyle(PaperButton(onHero:true)).help("Paste an image (⌘V)")
                Text("or drop a photo here").font(.callout)
            }.padding(.top,7)
            Text("JPEG, PNG, WebP, TIFF or HEIC  ·  Up to 24 MP and 128 MiB")
                .font(.callout).foregroundStyle(RestoreTheme.bone).monospacedDigit()
        }
    }

    @ViewBuilder private var comparison: some View {
        if let before = Self.before, let after = Self.after {
            VStack(spacing:6) {
                CompareView(original:before.image,result:after.image,mode:.split,split:$split,zoom:$zoom)
                    .aspectRatio(4/3,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:10))
                HStack {
                    Text("Before")
                    Slider(value:$split).tint(RestoreTheme.amber).accessibilityLabel("Sample comparison")
                    Text("After")
                }.font(.callout).padding(.horizontal,4)
                Text("Supplied example · Dust storm").font(.caption).foregroundStyle(RestoreTheme.bone)
            }.padding(11).background(RestoreTheme.charcoal.opacity(0.9),in:RoundedRectangle(cornerRadius:20))
                .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.white.opacity(0.24)))
        }
    }

    private func tile(_ sample: Sample,_ index: Int,_ compact: Bool) -> some View {
        let featured = sample.id == "immigrant"
        return Button {
            if featured { session.open(asset(sample.id)) } else { selected = sample }
        } label: {
            VStack(alignment:.leading,spacing:6) {
                GeometryReader { proxy in
                    let crop = sample.id == "grandma" ? 0.25 : (featured ? 0.34 : 0)
                    picture(sample.id + (featured ? "" : "_before")).scaledToFill()
                        .offset(y:max(0,proxy.size.width*4/3-proxy.size.height)*crop)
                        .frame(width:proxy.size.width,height:proxy.size.height)
                        .clipShape(RoundedRectangle(cornerRadius:9))
                }.frame(height:compact ? 100 : 124)
                Text(sample.title).font(.system(size:17,design:.serif))
                    .lineLimit(1).minimumScaleFactor(0.77)
                HStack(spacing:6) {
                    Text(["i.","ii.","iii.","iv.","v."][index]).font(.system(size:14,design:.serif).italic())
                        .accessibilityHidden(true)
                    Text(sample.date).font(.callout).monospacedDigit()
                }.foregroundStyle(featured ? theme.link : theme.detail)
            }.padding(9).background(theme.card,in:RoundedRectangle(cornerRadius:14))
                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(theme.edge))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct CreditsSheet: View {
    @Environment(\.colorScheme) private var scheme
    private var theme: RestoreTheme { RestoreTheme(scheme) }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment:.leading, spacing:16) {
            Text("Credits").font(RestoreTheme.heading)
            Text("Sample photographs are from the Library of Congress FSA/OWI Black-and-White Negatives collection. Gallery comparisons show color estimates made with Restore. Restore runs DnCNN and DDColor Tiny locally. Estimated colors may differ from the original scene.")
            VStack(alignment:.leading, spacing:4) {
                Text("[Sponsored by TVC.Net](https://tvcnet.com/)")
                Text("Developed by Jim Walker, @hackrepair")
                Text("Never for sale. But your [donation](https://hackrepair.com/donations/buy-jim-a-coffee) is appreciated")
                Text("[Learn more...](https://tvcnet.github.io/image-restore/)")
                    .padding(.top, 8)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(PaperButton(primary:true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width:460).background(theme.canvas).foregroundStyle(theme.ink).tint(theme.link)
    }
}

struct SampleSheet: View {
    @Environment(\.colorScheme) private var scheme
    private var theme: RestoreTheme { RestoreTheme(scheme) }
    let sample: Sample
    @ObservedObject var session: Session
    @Environment(\.dismiss) var dismiss
    @State private var split = 0.5
    @State private var zoom = 0.0
    var body: some View {
        VStack(spacing:14) {
            Text(sample.title).font(RestoreTheme.heading)
            Text("Supplied comparison · Open the original to try Restore’s filters.").foregroundStyle(theme.detail)
            if let a = try? Photo.read(asset(sample.id+"_before")), let b = try? Photo.read(asset(sample.id+"_after")) {
                CompareView(original:a.image,result:b.image,mode:.split,split:$split,zoom:$zoom)
                    .frame(width:640,height:355)
            }
            HStack {
                Text("Before")
                Slider(value:$split).accessibilityLabel("Comparison divider")
                Text("After")
                Button(zoom == 0 ? "Close-up" : "Fit") { zoom = zoom == 0 ? 3 : 0 }
            }
            HStack {
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Open Original") { dismiss(); session.open(asset(sample.id+"_before")) }.buttonStyle(PaperButton(primary:true)).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:690).background(theme.canvas).foregroundStyle(theme.ink).tint(RestoreTheme.amber)
    }
}

struct Editor: View {
    @Environment(\.colorScheme) private var scheme
    private var theme: RestoreTheme { RestoreTheme(scheme) }
    @ObservedObject var s: Session
    let photo: Photo
    var body: some View {
        HStack(spacing:0) {
            VStack(spacing:12) {
                HStack {
                    if s.result != nil {
                        Picker("View",selection:$s.display) {
                            ForEach(DisplayMode.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                        }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    } else { Text("Original").font(.headline) }
                    Spacer()
                    ControlGroup {
                        Button { s.zoomBy(0.8) } label: { Image(systemName:"minus.magnifyingglass") }.help("Zoom out")
                        Button("Fit") { s.zoom = 0 }
                        Button("100%") { s.zoom = 1 }
                        Button("200%") { s.zoom = 2 }
                        Button { s.zoomBy(1.25) } label: { Image(systemName:"plus.magnifyingglass") }.help("Zoom in")
                    }.fixedSize()
                    Button { s.expanded.toggle() } label: {
                        Image(systemName:s.expanded ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right")
                    }.help("Toggle inspector")
                }
                .padding(9)
                .background(theme.card.opacity(0.82),in:RoundedRectangle(cornerRadius:14))
                .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:14))
                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(theme.edge))
                CompareView(original:photo.image,result:s.result,mode:s.display,split:$s.split,zoom:$s.zoom,session:s)
                    .clipped()
                    .padding(1).background(theme.well)
                    .overlay(Rectangle().strokeBorder(theme.edge).allowsHitTesting(false))
                if s.display == .split && s.result != nil {
                    HStack { Text("Original"); Slider(value:$s.split).accessibilityLabel("Comparison divider"); Text("Result") }
                }
                HStack {
                    Text(photo.size + (s.result.map { " → \($0.width) × \($0.height)" } ?? "") + " px")
                    Spacer()
                    if s.result != nil {
                        HStack(spacing:4) {
                            Text("Hold")
                            Keycap(label:"Space")
                            Text("or")
                            Keycap(label:"\\")
                            Text("for original")
                        }.font(.callout).fixedSize()
                        Spacer()
                    }
                    ViewThatFits(in:.horizontal) {
                        Text(s.zoom == 0 ? "Double-click to zoom  ·  Fit" : "Drag to pan  ·  \(Int(s.zoom*100))%")
                        Text(s.zoom == 0 ? "Fit" : "\(Int(s.zoom*100))%")
                    }
                }.foregroundStyle(theme.detail).monospacedDigit()
            }.padding(18)
            if !s.expanded {
                theme.edge.frame(width:1)
                ScrollView {
                    VStack(alignment:.leading,spacing:18) {
                        HStack {
                            Text(photo.name).font(.headline).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button("Change…") { s.choose() }
                        }
                        Divider()
                        if let layers = s.layers { adjustments(layers) } else { options }
                        if !s.notice.isEmpty { Label(s.notice,systemImage:"checkmark.circle.fill").foregroundStyle(.green) }
                    }.padding(20).disabled(s.busy)
                }.frame(width:300).background(theme.canvas)
            }
        }.background(theme.canvas).foregroundStyle(theme.ink).tint(RestoreTheme.amber).onExitCommand { s.expanded = false }
    }
    var options: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Processing").font(RestoreTheme.heading)
            ForEach(Mode.allCases,id:\.self) { mode in
                Button { s.recipe.mode = mode } label: {
                    HStack {
                        Image(systemName:mode.symbol).frame(width:24)
                        VStack(alignment:.leading,spacing:3) {
                            Text(mode.rawValue).font(.headline)
                            Text(mode.explanation).font(.callout).foregroundStyle(theme.detail)
                        }
                        Spacer()
                        Image(systemName:s.recipe.mode == mode ? "checkmark.circle.fill" : "circle")
                    }.padding(9).background(s.recipe.mode == mode ? RestoreTheme.amber.opacity(0.12) : theme.card,in:RoundedRectangle(cornerRadius:12))
                    .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(s.recipe.mode == mode ? RestoreTheme.amber : theme.edge,lineWidth:s.recipe.mode == mode ? 1.5 : 1))
                }.buttonStyle(.plain).foregroundStyle(theme.ink)
            }
            if s.effective.mode != .enlarge {
                Toggle("Use on-device AI",isOn:$s.recipe.useAI)
                if s.recipe.useAI {
                    Text(s.effective.mode == .restore ? "DnCNN removes image noise." :
                        (s.recipe.cleanup ? "DnCNN cleans the scan. DDColor estimates colors." : "DDColor estimates colors from the scene."))
                        .font(.callout).foregroundStyle(theme.detail)
                }
            }
            if s.recipe.mode == .enlarge {
                Picker("Scale",selection:$s.recipe.scale) {
                    ForEach(11...20,id:\.self) { step in Text(String(format:"%.1f×",Double(step)/10)).tag(Double(step)/10) }
                }
            }
            if s.recipe.mode == .color {
                Picker("Cleanup", selection:$s.recipe.cleanup) {
                    Text("Color only").tag(false); Text("Restore + color").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if !s.recipe.useAI {
                    Text("Adds estimated warm and cool tones.").foregroundStyle(theme.detail)
                }
            }
            let size = s.effective.dimensions(photo.image)
            Text("Output  ·  \(size.0) × \(size.1) px").monospacedDigit().foregroundStyle(theme.detail)
            Button { s.process() } label: {
                Text(s.effective.mode == .enlarge ? String(format:"Enlarge %.1f×",s.effective.scale) : s.effective.mode.rawValue).frame(maxWidth:.infinity)
            }.buttonStyle(PaperButton(primary:true)).keyboardShortcut(.defaultAction)
        }
    }
    func adjustments(_ layers:Layers) -> some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Adjust result").font(RestoreTheme.heading)
            Text(s.rendering ? "Updating adjustments…" : s.processingSummary)
                .font(.callout).foregroundStyle(theme.detail).monospacedDigit()
            if layers.recipe.mode != .color || layers.recipe.cleanup {
                control(layers.recipe.mode == .color ? "Cleanup strength" : "Strength",$s.strength)
            }
            if layers.recipe.mode == .color { control("Color strength",$s.color) }
            Divider()
            if !photo.metadata.isEmpty {
                Toggle("Keep photo details",isOn:$s.keepMetadata)
                Text("JPEG and TIFF can include dates, camera details, descriptions and credits. GPS stays private.")
                    .font(.callout).foregroundStyle(theme.detail)
            }
            ForEach(ExportFormat.allCases,id:\.self) { format in
                VStack(alignment:.leading,spacing:4) {
                    exportButton(format).buttonStyle(PaperButton(primary:format == .png))
                    Text(format.details).font(.callout).foregroundStyle(theme.detail)
                }
            }
            Button("Process Again") { if s.mayDiscard() { s.reset() } }.buttonStyle(.link).tint(theme.link)
        }
    }
    func exportButton(_ format: ExportFormat) -> some View {
        Button { s.export(format) } label: {
            Text("Export \(format.rawValue)…").frame(maxWidth:.infinity)
        }.controlSize(.large).disabled(!s.canExport)
    }
    func control(_ name:String,_ amount:Binding<Double>) -> some View {
        VStack {
            HStack { Text(name); Spacer(); Text("\(Int(amount.wrappedValue))%").monospacedDigit() }
            Slider(value:Binding(get:{amount.wrappedValue},set:{ amount.wrappedValue = $0.rounded(); s.adjust() }),in:0...100)
                .accessibilityLabel(name)
                .padding(.horizontal,7).padding(.vertical,3).background(theme.well,in:Capsule())
        }
    }
}
