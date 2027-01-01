import FGFCore
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let natt = Color(hex: 0x0D1218)
    static let svart = Color(hex: 0x111111)
    static let gul = Color(hex: 0xFFCD1F)
    static let bla = Color(hex: 0x0B4AA2)
    static let gron = Color(hex: 0x005C31)
}

/// Alla mått, efter skärmens storlek. Måtten är ritade för 390 × 844 och 1180 × 820 punkter.
struct Matt {
    let stor: Bool
    /// Knapparna står i en spalt till höger, som på en liggande iPad.
    let liggande: Bool
    private let skala: CGFloat

    init(_ s: CGSize) {
        stor = min(s.width, s.height) >= 600
        liggande = stor && s.width > s.height
        let hojd: CGFloat = liggande ? 820 : stor ? 1180 : 844
        skala = min(1.1, max(0.72, s.height / hojd))
    }

    var kant: EdgeInsets { stor ? .init(top: 24, leading: 48, bottom: 24, trailing: 48) : .init(top: 10, leading: 20, bottom: 8, trailing: 20) }
    var luft: CGFloat { stor ? 18 : 12 }
    var over: CGFloat { stor ? 34 : 24 }
    var ikon: CGFloat { stor ? 54 : 34 }

    func rubrik(hem: Bool) -> CGFloat { (stor ? 76 : hem ? 64 : 44) * min(1, skala + 0.1) }
    func text(_ steg: Int) -> CGFloat { (stor ? [64, 84, 104, 128] : [36, 44, 56, 64])[min(3, max(0, steg))] }
    func hojd(_ f: Knapp.Form, antal: Int) -> CGFloat {
        let h: CGFloat = switch f {
        case .hog: 200
        case .bred: antal > 3 ? 88 : 104
        case .halv: 108
        }
        return h * skala * (stor ? 1.35 : 1)
    }
    var remsa: CGFloat { max(64, (stor ? 110 : 84) * skala) }
    func knapptext(_ f: Knapp.Form, remsa: Bool) -> CGFloat {
        if liggande { return 42 }
        if stor { return remsa ? 44 : 52 }
        return remsa ? 27 : f == .halv ? 30 : 40
    }
}

struct Atkinson: ViewModifier {
    @Environment(\.legibilityWeight) private var tyngd
    let storlek: CGFloat
    var fet = false
    func body(content: Content) -> some View {
        content.font(.custom(fet || tyngd == .bold ? "AtkinsonHyperlegible-Bold" : "AtkinsonHyperlegible-Regular", fixedSize: storlek))
    }
}

extension View {
    func atkinson(_ storlek: CGFloat, fet: Bool = false) -> some View { modifier(Atkinson(storlek: storlek, fet: fet)) }
}
