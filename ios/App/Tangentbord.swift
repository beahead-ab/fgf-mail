import FGFCore
import SwiftUI

/// Appens eget tangentbord, för att telefonens inte går att göra större. I bokstavsordning på iPhone, som på en dator på iPad.
struct Tangentbord: View {
    let flode: Flode
    let stor: Bool
    let liggande: Bool
    let ljus: Bool
    @State private var siffror = false

    private static let abc = ["ABCDE", "FGHIJ", "KLMNO", "PQRST", "UVWXY", "ZÅÄÖ."]
    private static let qwerty = ["QWERTYUIOPÅ", "ASDFGHJKLÖÄ", "ZXCVBNM,.?!"]
    private static let tal = ["12345", "67890", "?!,.:", "-@()/"]
    private static let talBred = ["1234567890", "?!,.:-@()/"]
    private static let namn: [Character: String] = [".": "punkt", ",": "komma", "?": "frågetecken", "!": "utropstecken", ":": "kolon", "-": "bindestreck", "@": "snabel-a", "(": "parentes", ")": "slutparentes", "/": "snedstreck"]

    var body: some View {
        let rader = siffror ? (stor ? Self.talBred : Self.tal) : stor ? Self.qwerty : Self.abc
        let luft: CGFloat = stor ? 10 : 6
        VStack(spacing: luft) {
            ForEach(rader, id: \.self) { rad in
                HStack(spacing: luft) { ForEach(Array(rad), id: \.self) { c in tangent(String(c), namn: Self.namn[c]) { flode.tangent(String(c)) } } }
            }
            if stor {
                // Mellanslag får den plats som blir över.
                let b: CGFloat = liggande ? 1.5 : 1
                HStack(spacing: luft) { hem.frame(width: 100 * b); byt.frame(width: 84 * b); mellanslag; sudda.frame(width: 118 * b); klar.frame(width: 104 * b) }
            } else {
                HStack(spacing: luft) { byt.frame(width: 72); mellanslag; sudda.frame(width: 104) }
                HStack(spacing: luft) { hem.frame(width: 120); klar }
            }
        }
    }

    private var hem: some View { tangent("Hem", liten: true) { flode.tryck(.hem) } }
    private var byt: some View { tangent(siffror ? "ABC" : "123", namn: siffror ? "Bokstäver" : "Siffror", liten: true) { siffror.toggle() } }
    private var mellanslag: some View { tangent("Mellanslag", liten: true) { flode.tangent(" ") } }
    private var sudda: some View { tangent("Sudda", liten: true) { flode.sudda() } }
    private var klar: some View { tangent("Klar", liten: true, gul: true) { flode.tryck(.klar) } }

    private func tangent(_ t: String, namn: String? = nil, liten: Bool = false, gul: Bool = false, _ tryck: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            tryck()
        } label: {
            Text(t).atkinson(liten ? (stor ? 34 : 24) : stor ? 52 : 38, fet: true).lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: stor ? (liggande ? 80 : 104) : 52)
                .foregroundStyle(gul || ljus ? .svart : .white)
                .background(gul ? Color.gul : ljus ? .white : Color(hex: 0x1B2530), in: .rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(gul && !ljus ? Color.gul : ljus ? .svart : .white, lineWidth: 2) }
                .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(TryckStil())
        .accessibilityLabel(namn ?? t)
        .accessibilityIdentifier("tangent-" + t)
    }
}
