import AppKit
import SwiftUI

/// Paleta de la app (la misma que la versión web de los ajustes).
enum Theme {
    private static func dyn(_ light: UInt32, _ dark: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            let isDark = ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                           blue: CGFloat(hex & 0xff) / 255, alpha: isDark ? da : la)
        })
    }

    static let bg = dyn(0xf5f5f7, 0x1c1b20)
    static let side = dyn(0xebebee, 0x232228)
    static let card = dyn(0xffffff, 0x2a2930)
    static let line = dyn(0x000000, 0xffffff, 0.08, 0.08)
    static let text = dyn(0x1d1d1f, 0xf2f2f5)
    static let muted = dyn(0x6e6e73, 0xa0a0a8)
    static let faint = dyn(0xa1a1a6, 0x6c6c74)
    static let input = dyn(0xf2f2f4, 0x333239)
    static let hover = dyn(0x000000, 0xffffff, 0.045, 0.05)
    static let accent = Color(red: 1, green: 106 / 255, blue: 77 / 255)
    static let accent2 = Color(red: 1, green: 178 / 255, blue: 64 / 255)
    static let accentSoft = accent.opacity(0.13)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing)
    static let green = Color(red: 52 / 255, green: 199 / 255, blue: 89 / 255)
    static let red = Color(red: 1, green: 59 / 255, blue: 48 / 255)
}

// MARK: - Piezas reutilizables

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line))
    }
}

struct Row<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    var divider = true
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(title)).foregroundStyle(Theme.text)
                    if let detail { Text(L(detail)).font(.system(size: 11)).foregroundStyle(Theme.muted) }
                }
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .frame(minHeight: 36)
            if divider { Rectangle().fill(Theme.line).frame(height: 1) }
        }
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(L(text).uppercased())
            .font(.system(size: 11, weight: .semibold)).tracking(0.6)
            .foregroundStyle(Theme.muted)
            .padding(.leading, 4).padding(.top, 14).padding(.bottom, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L(title)).font(.system(size: 19, weight: .bold)).tracking(-0.3)
            Text(L(subtitle)).font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
    }
}

struct AccentToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        RoundedRectangle(cornerRadius: 11)
            .fill(configuration.isOn ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.faint.opacity(0.55)))
            .frame(width: 32, height: 19)
            .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 15, height: 15).padding(2)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            }
            .animation(.easeOut(duration: 0.18), value: configuration.isOn)
            .onTapGesture { configuration.isOn.toggle() }
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(configuration.isOn ? L("activado") : L("desactivado"))
    }
}

struct PillButtonStyle: ButtonStyle {
    var primary = false
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(primary ? AnyShapeStyle(.white) : danger ? AnyShapeStyle(Theme.red) : AnyShapeStyle(Theme.text))
            .background {
                if primary { RoundedRectangle(cornerRadius: 7).fill(Theme.gradient) }
                else { RoundedRectangle(cornerRadius: 7).fill(Theme.input) }
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(Theme.input))
    }
}

extension View {
    func field() -> some View { modifier(FieldStyle()) }
}

/// `@State` es una macro en la SDK de macOS 26 y su plugin solo viene con Xcode.
/// Este alias usa directamente el property wrapper, así compila también con las
/// Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>
