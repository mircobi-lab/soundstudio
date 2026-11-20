import SwiftUI
import CoreText

/// Stile hardware MBStudio91: telaio nero opaco, serigrafia bianca, LED come unica fonte di colore,
/// tasti in gomma e vani incassati. Font Bebas Neue (titoli, tasti) e Antonio (etichette, testo), SIL OFL 1.1.
enum MB {
    // MARK: colori
    static let chassisTop = Color(hex: 0x151617)
    static let chassisBottom = Color(hex: 0x0A0A0B)
    static let recess = Color(hex: 0x050506)
    static let recessEdge = Color(hex: 0x26282B)
    static let key = Color(hex: 0x121314)
    static let keyTop = Color(hex: 0x1E1F21)
    static let keyEdge = Color(hex: 0x34363A)
    static let engrave = Color(hex: 0x1F2023)
    static let print = Color(hex: 0xF3F3F1)
    static let printDim = Color(hex: 0x9B9DA2)
    static let tick = Color(hex: 0xB9BBBF)
    static let chip = Color(hex: 0xF3F3F1)
    static let chipText = Color(hex: 0x0B0B0C)
    static let ledBlue = Color(hex: 0x3D8BFF)
    static let ledGreen = Color(hex: 0x3EE05C)
    static let ledAmber = Color(hex: 0xFFB020)
    static let ledRed = Color(hex: 0xFF3B30)
    static let ledOff = Color(hex: 0x1B1D1F)

    static var chassis: LinearGradient {
        LinearGradient(colors: [chassisTop, chassisBottom], startPoint: .top, endPoint: .bottom)
    }

    // MARK: font
    static func display(_ size: CGFloat) -> Font { .custom("BebasNeue-Regular", size: size) }
    static func label(_ size: CGFloat) -> Font { .custom("Antonio-Light", size: size) }
    static func bold(_ size: CGFloat) -> Font { .custom("Antonio-Bold", size: size) }
    static func thin(_ size: CGFloat) -> Font { .custom("Antonio-Thin", size: size) }

    /// Registra i font inclusi nell'app (una volta, all'avvio).
    static func registerFonts() {
        for name in ["BebasNeue-Regular", "Antonio-Light", "Antonio-Bold", "Antonio-Thin"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

// MARK: - Elementi

/// LED tondo con alone.
struct MBLed: View {
    var color: Color = MB.ledGreen
    var on: Bool = true
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(on ? color : MB.ledOff)
            .frame(width: size, height: size)
            .shadow(color: on ? color.opacity(0.9) : .clear, radius: size * 0.75)
            .overlay(Circle().stroke(Color.black.opacity(on ? 0 : 0.8), lineWidth: 1))
    }
}

/// Targhetta bianca con testo nero (titoli di sezione, tonalità).
struct MBChip: View {
    let text: String
    var size: CGFloat = 15

    var body: some View {
        Text(text.uppercased())
            .font(MB.display(size))
            .tracking(size * 0.08)
            .foregroundStyle(MB.chipText)
            .padding(.horizontal, 7)
            .padding(.top, 3)
            .padding(.bottom, 1)
            .background(MB.chip, in: RoundedRectangle(cornerRadius: 2))
    }
}

/// Etichetta "serigrafata" su fondo incassato (BPM, capo, ...).
struct MBTag: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(MB.label(12))
            .tracking(1.2)
            .foregroundStyle(MB.printDim)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .mbRecess(cornerRadius: 2)
    }
}

/// Logo MBSTUDIO91™ stampato + badge con il nome del prodotto.
struct MBBrand: View {
    var product: String = "SoundStudio"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image("MBStudioLogo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: 20)
                .foregroundStyle(MB.print.opacity(0.96))
                .accessibilityLabel("MBStudio91")
            Text(product.uppercased())
                .font(MB.display(18))
                .tracking(2)
                .foregroundStyle(MB.print)
                .padding(.horizontal, 7)
                .padding(.top, 4)
                .padding(.bottom, 2)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(MB.print, lineWidth: 1.5))
        }
    }
}

/// Logo impresso nella plastica (in basso, molto discreto).
struct MBDeboss: View {
    var body: some View {
        Image("MBStudioLogo")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: 16)
            .foregroundStyle(Color(hex: 0x0C0C0D))
            .shadow(color: .white.opacity(0.13), radius: 0, x: 0, y: 1)
            .shadow(color: .black.opacity(0.9), radius: 0, x: 0, y: -1)
            .accessibilityHidden(true)
    }
}

/// Linea incisa (scura + chiara).
struct MBEngraved: View {
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.black).frame(height: 1)
            Rectangle().fill(MB.engrave).frame(height: 1)
        }
    }
}

extension View {
    /// Vano incassato: fondo quasi nero, bordo inferiore chiaro, ombra interna.
    func mbRecess(cornerRadius: CGFloat = 3) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        return self
            .background(MB.recess, in: shape)
            .overlay(
                shape.stroke(LinearGradient(colors: [.black, MB.recessEdge], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .overlay(
                shape.fill(LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.12)))
                    .allowsHitTesting(false)
            )
    }

    /// Fondo del telaio per le schermate.
    func mbChassis() -> some View {
        self.background(MB.chassis.ignoresSafeArea())
    }
}

/// Tasto in gomma rialzato, con LED opzionale a sinistra.
struct MBKeyStyle: ButtonStyle {
    var led: Color? = nil
    var ledOn: Bool = true
    var fontSize: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            if let led { MBLed(color: led, on: ledOn, size: 7) }
            configuration.label
        }
        .font(MB.display(fontSize))
        .tracking(fontSize * 0.08)
        .textCase(.uppercase)
        .foregroundStyle(MB.print)
        .padding(.horizontal, 13)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [MB.keyTop, MB.key], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(LinearGradient(colors: [MB.keyEdge, .black], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black, radius: 0, x: 0, y: configuration.isPressed ? 1 : 2)
        .offset(y: configuration.isPressed ? 1 : 0)
        .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == MBKeyStyle {
    static var mbKey: MBKeyStyle { MBKeyStyle() }
    static func mbKey(led: Color?, on: Bool = true, size: CGFloat = 16) -> MBKeyStyle {
        MBKeyStyle(led: led, ledOn: on, fontSize: size)
    }
}
