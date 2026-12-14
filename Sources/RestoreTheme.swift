import SwiftUI

// Interface colors only. No appearance settings are used by the image engine.
struct RestoreTheme {
    let dark: Bool
    init(_ scheme: ColorScheme) { dark = scheme == .dark }

    static func rgb(_ hex: Int) -> Color {
        Color(.sRGB, red:Double(hex >> 16)/255,
              green:Double((hex >> 8) & 255)/255, blue:Double(hex & 255)/255)
    }
    static let amber = rgb(0xF7951F)
    static let charcoal = rgb(0x1C1B19)
    static let bone = rgb(0xE8E4DA)
    var canvas: Color { Self.rgb(dark ? 0x1B1A19 : 0xF4F1EA) }
    var well: Color { Self.rgb(dark ? 0x151413 : 0xECE8E0) }
    var card: Color { Self.rgb(dark ? 0x242220 : 0xFAF8F4) }
    var edge: Color { Self.rgb(dark ? 0x3C3A36 : 0xD5D1C8) }
    var ink: Color { dark ? Self.bone : Self.charcoal }
    var detail: Color { Self.rgb(dark ? 0xB9B4AA : 0x625E57) }
    var link: Color { dark ? Self.amber : Self.rgb(0x884305) }
    static let heading = Font.system(size:22,weight:.regular,design:.serif)
}

struct PaperButton: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    var primary = false
    var onHero = false
    func makeBody(configuration:Configuration) -> some View {
        let theme = RestoreTheme(onHero ? .dark : scheme)
        let shape = RoundedRectangle(cornerRadius:12)
        let fill = primary ? RestoreTheme.amber : theme.card
        return configuration.label
            .textCase(primary ? .uppercase : nil)
            .font(.system(size:12,weight:.semibold)).tracking(primary ? 0.9 : 0.2)
            .foregroundStyle(primary ? RestoreTheme.charcoal : theme.ink)
            .padding(.horizontal,16).frame(height:40)
            .background(configuration.isPressed ? (primary ? RestoreTheme.rgb(0xFBB03B) : theme.well) : fill,in:shape)
            .overlay(shape.strokeBorder(primary ? Color.white.opacity(0.3) : (onHero ? theme.detail : theme.edge)))
            .contentShape(shape).opacity(enabled ? 1 : 0.5)
    }
}

struct Keycap: View {
    let label: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let theme = RestoreTheme(scheme)
        Text(label).font(.system(size:11,weight:.medium)).foregroundStyle(theme.ink)
            .padding(.horizontal,6).padding(.vertical,2)
            .background(theme.card,in:RoundedRectangle(cornerRadius:4))
            .overlay(RoundedRectangle(cornerRadius:4).strokeBorder(theme.edge))
    }
}
