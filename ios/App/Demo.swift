#if DEBUG
import FGFCore
import Foundation

/// Påhittad röst, hörsel och AI för tryckproven och skärmbilderna. Följer inte med i den riktiga appen.
@MainActor
final class Demo: Rost, Oron, Hjarna {
    private let inst: Installningar
    private let lasare: Bool
    private weak var flode: Flode?
    private var omgang = 0

    /// Till exempel `-demo -steg 2 -ljus -lyssna -laser -komigang`.
    static func fran(_ a: [String]) -> Demo? {
        guard a.contains("-demo") else { return nil }
        var i = Installningar()
        i.klarMedKomIgang = !a.contains("-komigang")
        i.mittNamn = "Sven"
        i.ljus = a.contains("-ljus")
        if let n = a.firstIndex(of: "-steg"), a.indices.contains(n + 1) { i.steg = Int(a[n + 1]) ?? 0 }
        i.lage = a.contains("-lyssna") ? .lyssna : i.steg > 1 ? .stort : .vanlig
        return Demo(i, lasare: a.contains("-laser"))
    }

    private init(_ i: Installningar, lasare: Bool) {
        inst = i
        self.lasare = lasare
    }

    func satt(_ f: Flode) {
        flode = f
        f.inst = inst
    }

    /// Med -laser stannar uppläsningen på det andra stycket, så att det syns på bilden.
    func las(_ text: String, takt: Int, plats: @escaping @MainActor (Int) -> Void) async {
        guard lasare else { return }
        let o = omgang
        if flode?.laser == 0 { return }
        while o == omgang { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func tysta() { omgang += 1 }

    private var sagt: String {
        switch flode?.plats {
        case .lyssnar(.namn): "till Anders"
        case .lyssnar(.fras): "Basse följer med och fiskar."
        case .lyssnar(.nytt): "hej, jo jag undrar om du vill komma på kaffe på onsdag"
        default: "ja hej Anna, öh, jo tack, jag kommer gärna på söndag klockan fem, och du får gärna hämta mig"
        }
    }

    func borja(ord: [String], hittills: @escaping @MainActor (String) -> Void) async throws { hittills(sagt) }
    func sluta() async -> String { sagt }
    func avbryt() {}

    nonisolated func sammanfatta(_ m: Mejl) async throws -> Sammanfattning { Ovningslada.sammanfattningar[m.id] ?? .init(stycken: m.stycken) }
    nonisolated func tolka(_ s: String, om: Mejl?) async throws -> Tolkning { .init(handling: .svara, text: "Tack, jag kommer gärna på söndag klockan fem. Du får gärna hämta mig.", avslut: "Kram") }
    nonisolated func renskriv(_ s: String, svarPa: Mejl?) async throws -> Renskrivet { .init(text: "Vill du komma på kaffe på onsdag?") }
}
#endif
