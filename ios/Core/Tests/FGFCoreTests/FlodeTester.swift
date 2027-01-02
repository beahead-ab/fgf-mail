import Foundation
import Testing
@testable import FGFCore

@MainActor final class SkenRost: Rost {
    var last: [String] = []
    /// Håller uppläsningen kvar tills den tystas.
    var hang = false
    private var stopp = 0
    func las(_ text: String, takt: Int, plats: @escaping @MainActor (Int) -> Void) async {
        last.append(text)
        let s = stopp
        while hang, s == stopp { try? await Task.sleep(for: .milliseconds(2)) }
    }
    func tysta() { stopp += 1 }
}

@MainActor final class SkenOron: Oron {
    var sager = ""
    var ord: [String] = []
    var trasig = false
    func borja(ord: [String], hittills: @escaping @MainActor (String) -> Void) async throws {
        if trasig { throw Fel.mikrofon }
        self.ord = ord
        hittills(sager)
    }
    func sluta() async -> String { sager }
    func avbryt() {}
}

actor SkenLada: Brevlada {
    var mejl: [Mejl]
    var fel: Fel?
    var felVidUtskick: Fel?
    private(set) var skickade: [String] = []
    private(set) var utkast: [String: Utgaende] = [:]
    private(set) var lasta: [String] = []
    init(_ mejl: [Mejl]) { self.mejl = mejl }
    func satt(fel: Fel?) { self.fel = fel }
    func satt(felVidUtskick: Fel?) { self.felVidUtskick = felVidUtskick }
    func nya(efter: Date) async throws -> [Mejl] { if let fel { throw fel }; return mejl.filter { $0.datum > efter && !lasta.contains($0.id) } }
    func gamla() async throws -> [Mejl] { if let fel { throw fel }; return mejl }
    func sok(person: String, ord: String) async throws -> [Mejl] { mejl.filter { $0.fran.namn == person } }
    func markeraLast(_ id: String) async throws { lasta.append(id) }
    func personer() async throws -> [Person] { mejl.map(\.fran) }
    func skapaUtkast(_ m: Utgaende) async throws -> String { if let fel { throw fel }; utkast["\(utkast.count)"] = m; return "\(utkast.count - 1)" }
    /// Felet kommer efter att mejlet har gått iväg, som när nätet dör mitt i.
    func skickaUtkast(_ id: String) async throws {
        if skickade.contains(id) { throw Fel.finnsInte }
        skickade.append(id)
        if let f = felVidUtskick { felVidUtskick = nil; throw f }
    }
}

struct SkenHjarna: Hjarna {
    var fel: Fel?
    func sammanfatta(_ m: Mejl) async throws -> Sammanfattning { if let fel { throw fel }; return .init(stycken: ["Kort om \(m.id)."], varning: m.id == "bluff") }
    func tolka(_ s: String, om: Mejl?) async throws -> Tolkning {
        if let fel { throw fel }
        switch s {
        case "sök": return .init(handling: .sok, person: "Bosse")
        case "fråga": return .init(handling: .fraga, svar: ["Klockan 11."])
        case "nytt": return .init(handling: .nyttMejl, person: "Bosse", text: "Har du båten kvar?")
        case "oklart": return .init(handling: .oklart)
        default: return .init(handling: .svara, text: "Jag kommer.", avslut: "Kram")
        }
    }
    func renskriv(_ s: String, svarPa: Mejl?) async throws -> Renskrivet { if let fel { throw fel }; return .init(text: "Rent: " + s) }
}

@MainActor @Suite struct FlodeTester {
    let rost = SkenRost(), oron = SkenOron(), lager = MinnesLager()

    static func m(_ id: String, _ namn: String, dagar: Double = 0.1, svar: Svarsvag? = nil) -> Mejl {
        Mejl(id: id, trad: "t" + id, fran: .init(namn: namn, adress: namn.lowercased() + "@x.se"), amne: "Om " + id, datum: .now.addingTimeInterval(-dagar * 86_400), text: "Hela \(id).", svarsvag: svar, meddelandeID: "<\(id)>")
    }

    func starta(_ lada: SkenLada, hjarna: SkenHjarna = .init(), ovat: Bool = true) -> Flode {
        let f = Flode(lager: lager, rost: rost, oron: oron)
        f.inst.klarMedKomIgang = ovat
        f.inst.mittNamn = "Sven"
        f.starta(brevlada: lada, hjarna: hjarna)
        return f
    }

    func vanta(_ vad: String = "", _ villkor: () async -> Bool) async {
        for _ in 0..<500 { if await villkor() { return }; try? await Task.sleep(for: .milliseconds(2)) }
        Issue.record("Hände aldrig: \(vad)")
    }

    func finns(_ f: Flode, _ id: Knapp.ID) -> Bool { (f.skarm.knappar + f.skarm.remsa).contains { $0.id == id } }

    @Test func gamlaOlastaRaknasInteSomNya() async {
        let lada = SkenLada([Self.m("1", "Anna"), Self.m("2", "Bosse", dagar: 2)] + (0..<300).map { Self.m("g\($0)", "Gammal", dagar: 400) })
        let f = starta(lada)
        await vanta("hem") { f.plats == .hem }
        #expect(f.skarm.stycken == ["Du har 2 nya mejl.", "De är från Anna och Bosse."])
    }

    @Test func laserOchMarkerarSomLast() async {
        let lada = SkenLada([Self.m("1", "Anna"), Self.m("bluff", "Bank")])
        let f = starta(lada)
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        await vanta("läst") { await lada.lasta == ["1"] && f.laser == nil }
        #expect(f.skarm.stycken == ["Kort om 1."])
        #expect(f.skarm.over == "Mejl 1 av 2")
        #expect(rost.last.contains("Kort om 1."))
        f.tryck(.nasta)
        await vanta("varning") { f.skarm.stycken.count == 2 }
        #expect(f.skarm.stycken[0].hasPrefix("Var försiktig"))
        f.tryck(.nasta)
        #expect(f.plats == .slut)
        f.tryck(.franBorjan)
        await vanta("tomt") { f.skarm.stycken == ["Du har inga nya mejl."] }
        #expect(finns(f, .lasGamla))
    }

    @Test func svararAngrarOchSkickarEnGang() async {
        let lada = SkenLada([Self.m("1", "Anna"), Self.m("2", "Bosse")])
        let f = starta(lada)
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        await vanta("mejl") { f.skarm.stycken == ["Kort om 1."] }
        oron.sager = "jag kommer kram"
        f.tryck(.prata)
        await vanta("hör") { f.hort == "jag kommer kram" }
        f.tryck(.klar)
        await vanta("granska") { f.plats == .granska }
        #expect(f.skarm.stycken == ["Hej Anna!", "Jag kommer.", "Kram, Sven"])
        f.tryck(.skicka)
        await vanta("skickat") { f.plats == .skickat }
        #expect(await lada.skickade.isEmpty)
        f.tryck(.angra)
        await vanta("tillbaka") { f.plats == .granska }
        f.tryck(.skicka)
        await vanta("skickat igen") { f.plats == .skickat }
        // Nätet dör precis när mejlet har gått iväg.
        await lada.satt(felVidUtskick: .ingetNat)
        f.tryck(.nasta)
        await vanta("iväg") { await lada.skickade.count == 1 }
        #expect(f.skarm.rubrik == "Bosse")
        f.tryck(.hem)
        await vanta("hem") { f.plats == .hem }
        #expect(await lada.skickade.count == 1)
        #expect(await lada.utkast.count == 1)
        #expect(!f.skarm.stycken.contains { $0.contains("väntar") })
        let ut = await lada.utkast["0"]
        #expect(ut?.amne == "Sv: Om 1" && ut?.trad == "t1" && ut?.svarPa == "<1>")
    }

    @Test func utkorgenOverleverAttAppenStangs() async {
        let lada = SkenLada([Self.m("1", "Anna")])
        let ut = Utgaende(till: .init(namn: "Anna", adress: "a@x.se"), amne: "Hej", text: "Hej")
        await Utkorg(lager: lager).lagg(ut)
        let f = starta(lada)
        await vanta("skickat vid start") { await lada.skickade.count == 1 }
        await vanta("hem") { f.plats == .hem }
        #expect(await Utkorg(lager: lager).antal == 0)
    }

    /// Nästa konto får varken se eller skicka något från det förra.
    @Test func utloggningGlommerAllt() async {
        let gammal = SkenLada([Self.m("1", "Anna")])
        await gammal.satt(felVidUtskick: .ingetNat)
        await Utkorg(lager: lager).lagg(Utgaende(till: .init(namn: "Anna", adress: "a@x.se"), amne: "Hej", text: "Hemligt"))
        let f = starta(gammal)
        await vanta("hem") { f.plats == .hem }
        await vanta("sparat") { lager.las("sammanfattningar") != nil && lager.las("personer") != nil && lager.las("utkorg") != nil }
        await f.glom()
        for namn in ["installningar", "sammanfattningar", "personer", "utkorg"] { #expect(lager.las(namn) == nil, "\(namn)") }
        #expect(f.inst == Installningar())
        let ny = SkenLada([])
        f.inst.klarMedKomIgang = true
        f.starta(brevlada: ny, hjarna: SkenHjarna())
        await vanta("hem igen") { f.plats == .hem }
        #expect(await ny.skickade.isEmpty)
        #expect(await ny.utkast.isEmpty)
        #expect(!f.skarm.stycken.joined().contains("Anna"))
    }

    @Test func mejletLiggerKvarUtanNat() async {
        let lada = SkenLada([])
        await lada.satt(fel: .ingetNat)
        let korg = Utkorg(lager: lager)
        await korg.lagg(Utgaende(till: .init(namn: "A", adress: "a@x.se"), amne: "", text: "x"))
        #expect(await korg.skicka(med: lada) == .ingetNat)
        #expect(await korg.antal == 1)
        await lada.satt(fel: nil)
        async let a = korg.skicka(med: lada)
        async let b = korg.skicka(med: lada)
        async let c = korg.skicka(med: lada)
        _ = await (a, b, c)
        #expect(await lada.utkast.count == 1)
        #expect(await lada.skickade.count == 1)
    }

    @Test func felskarmMedRingknapp() async {
        let lada = SkenLada([Self.m("1", "Anna")])
        await lada.satt(fel: .utloggad)
        let f = starta(lada)
        f.inst.hjalpNamn = "Kim"
        f.inst.hjalpNummer = "070"
        var ringt = ""
        f.ring = { ringt = $0 }
        await vanta("fel") { f.plats == .fel(.utloggad) }
        #expect(f.skarm.knappar.last?.text == "Ring Kim")
        f.tryck(.ring)
        #expect(ringt == "070")
        await lada.satt(fel: nil)
        f.tryck(.forsok)
        await vanta("hem") { f.plats == .hem }
    }

    @Test func utanAIKanHanAndaLasa() async {
        let f = starta(SkenLada([Self.m("1", "Anna")]), hjarna: .init(fel: .ai))
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        await vanta("hela") { f.plats == .helaMejlet }
        #expect(f.skarm.stycken == ["Hela 1."])
    }

    @Test func fragorSokOchOklart() async {
        let f = starta(SkenLada([Self.m("1", "Anna"), Self.m("2", "Bosse")]))
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        await vanta("mejl") { f.skarm.stycken == ["Kort om 1."] }
        func sag(_ s: String) async { oron.sager = s; f.tryck(.prata); await vanta("hör") { f.hort == s }; f.tryck(.klar) }
        await sag("fråga")
        await vanta("svar") { f.plats == .svarPaFraga }
        #expect(f.skarm.stycken == ["Klockan 11."])
        await sag("oklart")
        await vanta("osäker") { f.plats == .osaker }
        f.tryck(.ja)
        await vanta("granska") { f.plats == .granska }
        #expect(f.skarm.stycken[1] == "Rent: oklart")
        f.tryck(.hem)
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        await sag("sök")
        await vanta("hittat") { f.plats == .hittat }
        f.tryck(.ja)
        await vanta("Bosse") { f.skarm.rubrik == "Bosse" }
        await sag("läs hela mejlet")
        await vanta("hela") { f.plats == .helaMejlet }
        await sag("")
        await vanta("tyst") { f.skarm.rubrik == "Jag hörde inget" }
    }

    @Test func garInteAttSvara() async {
        let f = starta(SkenLada([Self.m("1", "Banken", svar: .garInte)]))
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        oron.sager = "hej"
        f.tryck(.prata)
        await vanta("hör") { f.hort == "hej" }
        f.tryck(.klar)
        await vanta("nej") { f.plats == .garInteSvara }
        f.tryck(.hem)
        await vanta("hem") { f.plats == .hem || f.plats == .hamtar }
    }

    @Test func skriverSvarPaTangenterna() async {
        let f = starta(SkenLada([Self.m("1", "Anna"), Self.m("2", "Banken", svar: .garInte)]))
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        f.tryck(.prata)
        f.tryck(.skriv)
        #expect(f.skarm.rubrik == "Till Anna")
        f.tangent("J"); f.tangent("A")
        f.tryck(.klar)
        await vanta("granska") { f.plats == .granska }
        #expect(f.skarm.stycken[1] == "Ja.")
        f.tryck(.hem)
        await vanta("hem") { f.plats == .hem }
        f.tryck(.lyssna)
        while f.skarm.rubrik == "Anna" { f.tryck(.nasta) }
        f.tryck(.prata)
        f.tryck(.skriv)
        #expect(f.plats == .garInteSvara)
    }

    @Test func nyttMejlMedRostOchTangenter() async {
        let lada = SkenLada([Self.m("1", "Anna"), Self.m("2", "Bosse")])
        let f = starta(lada)
        f.kontakter = [.init(namn: "Anders Berg", adress: "b@x.se"), .init(namn: "Anders Lund", adress: "l@x.se")]
        await vanta("hem") { f.plats == .hem }
        f.tryck(.nyttMejl)
        #expect(f.plats == .vem)
        oron.sager = "till Anders"
        f.tryck(.sagNamn)
        await vanta("hör") { f.hort == "till Anders" }
        f.tryck(.klar)
        await vanta("välj") { f.plats == .valjPerson }
        #expect(f.skarm.rubrik == "Jag hittade två")
        #expect(oron.ord.contains("Anders"))
        f.tryck(.person(1))
        #expect(f.plats == .lyssnar(.nytt))
        f.tryck(.skriv)
        for c in "HEJ DU. KOM" { f.tangent(String(c)) }
        f.sudda()
        #expect(f.skrivet == "Hej du. Ko")
        f.tryck(.klar)
        await vanta("granska") { f.plats == .granska }
        #expect(f.skarm.stycken == ["Hej Anders!", "Hej du. Ko.", "Hälsningar, Sven"])
        #expect(finns(f, .andra))
        f.tryck(.skicka)
        await vanta("skickat") { f.plats == .skickat }
        await f.bort()
        #expect(await lada.skickade.count == 1)
        #expect(!finns(f, .angra))
        #expect(await lada.utkast["0"]?.till.adress == "l@x.se")
    }

    @Test func komIgangLarSigNamnOchOvar() async {
        let lada = SkenLada([Self.m("1", "Bosse")])
        let f = starta(lada, ovat: false)
        #expect(f.plats == .ovText)
        f.tryck(.storre); f.tryck(.storre)
        #expect(f.inst.steg == 2 && f.inst.lage == .stort)
        f.tryck(.storre)
        #expect(finns(f, .lyssnaBara))
        f.tryck(.braSa)
        f.tryck(.ljus)
        #expect(f.inst.ljus)
        oron.sager = "basse följer med och fiskar"
        f.tryck(.braSa)
        await vanta("hör") { f.hort == oron.sager }
        f.tryck(.klar)
        await vanta("rätt?") { f.plats == .ovHort }
        f.tryck(.nej)
        #expect(f.inst.larda == ["basse": "Bosse"])
        #expect(f.skarm.stycken == ["Jag hörde Basse, men nu vet jag att du säger Bosse."])
        f.tryck(.nasta)
        for _ in 0..<2 {
            await vanta("hör") { f.hort != "" }
            f.tryck(.klar)
            await vanta("rätt?") { f.plats == .ovHort }
            f.tryck(.ja)
        }
        #expect(f.plats == .ovProv)
        f.tryck(.ova)
        #expect(f.skarm.over == "Övning, mejl 1 av 3")
        oron.sager = "jag kommer"
        f.tryck(.prata)
        await vanta("hör") { f.hort == "jag kommer" }
        f.tryck(.klar)
        await vanta("granska") { f.plats == .granska }
        f.tryck(.skicka)
        #expect(f.skarm.stycken == ["Bra! Det här var en övning. Inget skickades."])
        f.tryck(.hem)
        await vanta("hem") { f.plats == .hem }
        #expect(await lada.utkast.isEmpty)
        #expect(Flode(lager: lager, rost: rost, oron: oron).inst.klarMedKomIgang)
    }

    @Test func pausaOchJattestort() async {
        rost.hang = true
        let f = starta(SkenLada([Self.m("1", "Anna")]))
        f.inst.lage = .stort
        await vanta("läser") { f.plats == .hem && f.laser == 0 }
        #expect(f.synligt.map(\.text) == ["Du har 1 nytt mejl."])
        f.tryck(.lyssna)
        await vanta("läser") { f.laser == 0 && f.skarm.stycken == ["Kort om 1."] }
        #expect(finns(f, .pausa))
        f.tryck(.pausa)
        #expect(f.laser == nil && finns(f, .spela))
        f.tryck(.spela)
        await vanta("läser igen") { f.laser == 0 }
        rost.hang = false
    }

    @Test func mikrofonenSaknas() async {
        let f = starta(SkenLada([Self.m("1", "Anna")]))
        await vanta("hem") { f.plats == .hem }
        oron.trasig = true
        f.tryck(.lyssna)
        f.tryck(.prata)
        await vanta("fel") { f.plats == .fel(.mikrofon) }
    }
}
