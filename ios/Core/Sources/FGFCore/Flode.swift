import Foundation
import Observation

/// Hela appens gång från skärm till skärm. Ingen skärm har någon egen logik.
@MainActor @Observable
public final class Flode {
    public enum Lyssnar: Equatable, Sendable { case svar, nytt, namn, fras }
    public enum Plats: Equatable, Sendable {
        case hamtar, hem, mejl, helaMejlet, lyssnar(Lyssnar), funderar, granska, skickat, slut
        case vem, valjPerson, skriver, svarPaFraga, hittat, osaker, garInteSvara, meddelande(String, String)
        case fel(Fel)
        case ovText, ovFarg, ovHort, ovLart, ovProv
    }

    // MARK: Det vyn läser

    public private(set) var plats = Plats.hamtar
    /// Stycket som läses upp just nu.
    public private(set) var laser: Int?
    /// Biten av stycket, när texten är jättestor.
    public private(set) var bit = 0
    public private(set) var hort = ""
    public private(set) var skrivet = ""
    public private(set) var ovar = false
    public var inst: Installningar { didSet { if inst != oldValue { lager.spara(inst, "installningar") } } }

    // MARK: Det som går att byta ut

    private let lager: any Lager
    private let rost: any Rost
    private let oron: any Oron
    private let utkorg: Utkorg
    private var brevlada: (any Brevlada)?
    private var hjarna: (any Hjarna)?
    /// Telefonens kontakter, hämtade av appen.
    public var kontakter: [Person] = []
    /// Ringer hjälparen.
    public var ring: (String) -> Void = { _ in }
    /// Sant när VoiceOver läser. Då är appens egen röst tyst.
    public var tystRost: () -> Bool = { false }
    /// Körs när skärmen har bytts.
    public var bytt: () -> Void = {}

    // MARK: Minne

    private var ko: [Mejl] = []
    private var nr = 0
    private var nyaMejl: [Mejl] = []
    private var sammanfattningar: [String: Sammanfattning]
    private var hamtas: [String: Task<Sammanfattning, any Error>] = [:]
    private var personer: [Person]
    private var traffar: [Person] = []
    private var till: Person?
    private var utkast: (text: String, avslut: String)?
    private var skrevs = false
    private var skickar: Utgaende?
    private var svar: [String] = []
    private var fragade = ""
    private var igen: () -> Void = {}
    private var fras = 0
    private var larde: (hort: String, menat: String)?
    private var vantar = 0
    private var gang = 0
    /// Byts när allt glöms, så att svar till ett utloggat konto inte sparas.
    private var konto = 0

    public init(lager: any Lager, rost: any Rost, oron: any Oron) {
        self.lager = lager
        self.rost = rost
        self.oron = oron
        utkorg = Utkorg(lager: lager)
        inst = lager.hamta(Installningar.self, "installningar") ?? .init()
        sammanfattningar = lager.hamta([String: Sammanfattning].self, "sammanfattningar") ?? [:]
        personer = lager.hamta([Person].self, "personer") ?? []
    }

    /// Kopplar in mejlen och AI:n och går till första skärmen.
    public func starta(brevlada: any Brevlada, hjarna: any Hjarna, nu: Date = .now) {
        self.brevlada = brevlada
        self.hjarna = hjarna
        // Första gången räknas bara de senaste tre dagarnas mejl som nya, hur många olästa som än ligger där.
        if inst.startpunkt == nil { inst.startpunkt = nu.addingTimeInterval(-3 * 86_400) }
        if inst.klarMedKomIgang { hem() } else { ga(.ovText) }
    }

    /// Glömmer kontot och allt som är sparat om det, även mejl som väntar på att skickas.
    public func glom() async {
        tysta()
        oron.avbryt()
        konto += 1
        brevlada = nil
        hjarna = nil
        hamtas.values.forEach { $0.cancel() }
        hamtas = [:]
        (ko, nyaMejl, nr, lasta, vantar) = ([], [], 0, [], 0)
        (sammanfattningar, personer, traffar, kontakter, hamtadePersoner) = ([:], [], [], [], false)
        (till, utkast, skickar, sparat, larde) = (nil, nil, nil, nil, nil)
        (skrivet, hort, fragade, svar, ovar, nytt) = ("", "", "", [], false, false)
        igen = {}
        await utkorg.glom()
        inst = Installningar()
        ["installningar", "sammanfattningar", "personer", "utkorg"].forEach { lager.skriv($0, nil) }
    }

    // MARK: Skärmen

    private var mejl: Mejl? { ko.indices.contains(nr) ? ko[nr] : nil }
    private var lada: (any Brevlada)? { ovar ? Ovningslada() : brevlada }

    public var skarm: Skarm {
        let vem = mejl?.fran.visning ?? ""
        let mejlnr = (ovar ? "Övning, mejl " : "Mejl ") + "\(nr + 1) av \(ko.count)"
        let prata = Knapp(.prata, "Prata", "mic", .bla), nasta = Knapp(.nasta, "Nästa", "arrow.right", .gul)
        var s: Skarm
        func S(_ over: String, _ rubrik: String, _ stycken: [String], _ knappar: [Knapp]) -> Skarm {
            Skarm(over: over, rubrik: rubrik, stycken: stycken, knappar: knappar, remsa: [])
        }
        let klar = Knapp(.klar, "Klar", "checkmark", .bla, .hog)
        switch plats {
        case .hamtar: s = S("Mejl", "Hej!", ["Jag hämtar dina mejl."], [])
        case .hem:
            var t = nyaMejl.isEmpty ? ["Du har inga nya mejl."] : [nyaMejl.count == 1 ? "Du har 1 nytt mejl." : "Du har \(nyaMejl.count) nya mejl.", avsandare()]
            if vantar > 0 { t.append(vantar == 1 ? "Ett mejl väntar på att skickas." : "\(vantar) mejl väntar på att skickas.") }
            s = S("Mejl", "Hej!", t, [nyaMejl.isEmpty ? Knapp(.lasGamla, "Läs gamla", "play", .gul, .hog) : Knapp(.lyssna, "Lyssna", "play", .gul, .hog), Knapp(.nyttMejl, "Nytt mejl", "pencil", .tom, .bred)])
        case .mejl:
            let sam = mejl.flatMap(summering)
            s = S(mejlnr, vem, sam ?? ["Ett ögonblick, jag läser mejlet."], [prata, nasta])
            s.lasHela = sam != nil
        case .helaMejlet: s = S(mejlnr + ", hela mejlet", vem, (mejl?.stycken ?? []) + (mejl?.bilagerad.map { [$0] } ?? []), [prata, nasta])
        case .lyssnar(let v):
            switch v {
            case .svar: s = S("Jag lyssnar", "Prata nu", hort.isEmpty ? [] : [hort], [klar])
            case .nytt: s = S(till.map { "Till " + $0.visning } ?? "", "Prata nu", hort.isEmpty ? [] : [hort], [klar])
            case .namn: s = S("Jag lyssnar", "Säg ett namn", hort.isEmpty ? [] : [hort], [klar])
            case .fras: s = S("Kom igång, 3 av 4", "Säg det här", [fraser[fras]], [klar])
            }
        case .funderar: s = S(till.map { "Till " + $0.visning } ?? vem, "Ett ögonblick", ["Jag tänker."], [])
        case .granska:
            s = S(tillLista ? "Till alla på listan" : svarPa == nil ? "Ditt mejl till" : "Ditt svar till", till?.visning ?? "", brevet.components(separatedBy: "\n\n"),
                  [Knapp(.skicka, "Skicka", "paperplane", .gron, .bred), skrevs ? Knapp(.andra, "Ändra", "keyboard", .bla, .bred) : Knapp(.prataOm, "Prata om", "mic", .bla, .bred)])
        case .skickat:
            let over = (svarPa == nil ? "Mejl till " : "Svar till ") + (till?.visning ?? "")
            if ovar { s = S(over, "Klart!", ["Bra! Det här var en övning. Inget skickades."], [Knapp(.ovaMer, "Öva mer", "play", .gul, .bred)]) }
            else {
                let fler = svarPa != nil ? [nasta] : []
                s = skickar == nil
                    ? S(over, "Skickat", [(svarPa == nil ? "Mejlet" : "Svaret") + " är skickat."], fler)
                    : S(over, "Klart!", [(svarPa == nil ? "Mejlet" : "Svaret") + " skickas till \(till?.visning ?? "") när du går vidare.", "Tryck Ångra om du vill ändra något."], [Knapp(.angra, "Ångra", "arrow.uturn.backward", .vit)] + fler)
            }
        case .slut: s = S("Mejl", "Nu är det slut", ["Du har inga fler mejl."], [Knapp(.franBorjan, "Från början", "play", .gul, .bred)])
        case .vem:
            s = S("Nytt mejl", "Till vem?", [allaPersoner.isEmpty ? "Säg ett namn." : "Tryck på ett namn, eller säg det."],
                  allaPersoner.prefix(3).enumerated().map { Knapp(.person($0.offset), $0.element.visning, "person", .tom, .bred) } + [Knapp(.sagNamn, "Säg ett namn", "mic", .bla, .bred)])
        case .valjPerson:
            s = S("Du sa " + fragade, traffar.count == 1 ? "Menar du" : "Jag hittade \(traffar.count == 2 ? "två" : "tre")", traffar.map { Personer.beskriv($0) },
                  traffar.enumerated().map { Knapp(.person($0.offset), $0.element.visning, "person", .tom, .bred) } + [Knapp(.ingen, "Ingen", "xmark", .vit, .bred)])
        case .skriver:
            s = S("", "Till " + (till?.visning ?? vem), [skrivet], [])
            s.skriver = true
        case .svarPaFraga: s = S("Du frågade", vem, svar, [prata, nasta])
        case .hittat:
            s = S("Du frågade om " + fragade, ko.count == 1 ? "Ja, ett mejl" : "Ja, \(ko.count) mejl", ["Det senaste är från \(vem)" + (mejl?.amne.isEmpty == false ? " och heter \(mejl!.amne)." : "."), "Ska jag läsa det?"],
                  [Knapp(.nej, "Nej", "xmark", .vit), Knapp(.ja, "Ja", "checkmark", .gul)])
        case .osaker:
            s = S("Jag är osäker", "Är det ett svar?", ["Jag hörde: " + hort, "Ska jag skriva det till \(vem)?"], [Knapp(.nej, "Nej", "xmark", .vit), Knapp(.ja, "Ja", "checkmark", .gul)])
        case .garInteSvara: s = S("Svar till " + vem, "Det går inte", ["\(vem) tar inte emot svar på det här mejlet."], [nasta])
        case .meddelande(let rubrik, let text): s = S("", rubrik, [text], [Knapp(.forsok, "Försök igen", "arrow.clockwise", .gul, .bred)])
        case .fel(let f):
            s = S("Något gick fel", Self.rubrik(f), [Self.text(f)], [Knapp(.forsok, "Försök igen", "arrow.clockwise", .gul, .bred)])
            if !inst.hjalpNummer.isEmpty { s.knappar.append(Knapp(.ring, "Ring " + (inst.hjalpNamn.isEmpty ? "hjälp" : inst.hjalpNamn), "phone", .vit, .bred)) }
        case .ovText:
            s = S("Kom igång, 1 av 4", "Ser du texten?", ["Vårmötet är på lördag."],
                  [Knapp(.mindre, "Mindre", "minus", .vit), inst.steg > 2 ? Knapp(.lyssnaBara, "Lyssna bara", "play", .vit) : Knapp(.storre, "Större", "plus", .vit), Knapp(.braSa, "Bra så", "checkmark", .gul, .bred)])
        case .ovFarg:
            s = S("Kom igång, 2 av 4", "Vad är lättast?", ["Vårmötet är på lördag."],
                  [Knapp(.mork, "Mörk", "moon", .tom), Knapp(.ljus, "Ljus", "sun.max", .vit), Knapp(.braSa, "Bra så", "checkmark", .gul, .bred)])
        case .ovHort: s = S("Kom igång, 3 av 4", "Hörde jag rätt?", [hort], [Knapp(.nej, "Nej", "xmark", .vit), Knapp(.ja, "Ja", "checkmark", .gul)])
        case .ovLart:
            s = S("Kom igång, 3 av 4", larde == nil ? "Tack!" : "Nu kan jag det", [larde.map { "Jag hörde \($0.hort), men nu vet jag att du säger \($0.menat)." } ?? "Jag hörde fel, men det gör inget. Du får alltid höra texten innan något skickas."], [Knapp(.nasta, "Nästa", "arrow.right", .gul, .hog)])
        case .ovProv: s = S("Kom igång, 4 av 4", "Öva på ett mejl", ["Nu övar vi på ett påhittat mejl. Inget skickas på riktigt."], [Knapp(.ova, "Öva", "play", .gul, .hog)])
        }
        if s.skriver { return s }
        switch plats {
        case .hem, .slut, .hamtar: break
        default: s.remsa.append(Knapp(.hem, "Hem", "house"))
        }
        switch plats {
        case .lyssnar(.svar), .lyssnar(.nytt): if inst.lage != .lyssna { s.remsa.append(Knapp(.skriv, "Skriv", "keyboard")) }
        case .lyssnar, .hamtar, .funderar, .hem: break
        default: s.remsa.append(laser == nil ? Knapp(.spela, "Lyssna", "play") : Knapp(.pausa, "Pausa", "pause"))
        }
        return s
    }

    /// Texten som ska synas nu. I jättestor text är det bara några ord i taget medan rösten läser.
    public var synligt: [(text: String, nu: Bool)] {
        let st = skarm.stycken
        if inst.lage == .stort, let laser, st.indices.contains(laser) {
            let b = Textbitar.dela(st[laser])
            return [(b[min(bit, b.count - 1)].text, false)]
        }
        return st.enumerated().map { ($0.element, $0.offset == laser) }
    }

    private func avsandare() -> String {
        var namn: [String] = []
        for m in nyaMejl where !namn.contains(m.fran.visning) { namn.append(m.fran.visning) }
        if nyaMejl.count == 1 { return "Det är från \(namn[0])." }
        if namn.count > 4 { return "De är från \(namn.prefix(3).joined(separator: ", ")) och \(namn.count - 3) till." }
        return "De är från " + (namn.count == 1 ? namn[0] : namn.dropLast().joined(separator: ", ") + " och " + namn.last!) + "."
    }

    private func summering(_ m: Mejl) -> [String]? {
        guard let s = ovar ? Ovningslada.sammanfattningar[m.id] : sammanfattningar[m.id] else { return nil }
        return (s.varning ? ["Var försiktig. Det här mejlet kan vara en bluff. Fråga någon innan du betalar eller svarar."] : []) + s.stycken + (m.bilagerad.map { [$0] } ?? [])
    }

    static func rubrik(_ f: Fel) -> String {
        switch f {
        case .ingetNat: "Inget internet"
        case .utloggad: "Utloggad"
        case .mikrofon: "Jag hör inget"
        case .ai: "Hjälpen svarar inte"
        case .finnsInte, .gmailAvstangt, .gmailNekat, .annat: "Det fungerar inte"
        }
    }

    static func text(_ f: Fel) -> String {
        switch f {
        case .ingetNat: "Telefonen når inte internet just nu. Vänta en stund och försök igen."
        case .utloggad: "Appen behöver loggas in igen. Det behöver du hjälp med."
        case .mikrofon: "Jag kommer inte åt mikrofonen eller taligenkänningen. Du kan skriva i stället, eller be om hjälp."
        case .ai: "Jag kan inte tolka det du säger just nu. Försök igen om en stund."
        case .finnsInte, .gmailAvstangt, .gmailNekat, .annat: "Det är inte ditt fel. Försök igen om en stund."
        }
    }

    // MARK: Knapparna

    public func tryck(_ id: Knapp.ID) {
        switch id {
        case .hem, .franBorjan: hem()
        case .lyssna: ko = nyaMejl; oppna(0)
        case .lasGamla: gamla()
        case .nasta: if case .ovLart = plats { nastaFras() } else { nasta() }
        case .lasHela: ga(.helaMejlet)
        case .spela: lasUpp(fran: pausad ?? 0)
        case .pausa: pausad = laser; tysta()
        case .prata, .prataOm: lyssnaPaBrev()
        case .klar: Task { await klar() }
        case .skriv:
            skrivet = ""
            if case .garInte = svarPa?.svarsvag { ga(.garInteSvara) } else { ga(.skriver) }
        case .andra: ga(.skriver)
        case .skicka: skicka()
        case .angra: Task { await angra() }
        case .nyttMejl: nyttMejl()
        case .sagNamn: lyssna(.namn)
        case .ingen: ga(.vem)
        case .person(let i):
            let val = plats == .vem ? Array(allaPersoner.prefix(3)) : traffar
            if val.indices.contains(i) { skrivTill(val[i]) }
        case .forsok: igen()
        case .ring: ring(inst.hjalpNummer)
        case .ja:
            switch plats {
            case .ovHort: nastaFras()
            case .osaker: Task { await renskriv(hort) }
            default: oppna(0)
            }
        case .nej:
            switch plats {
            case .ovHort: lar()
            case .osaker: ga(.mejl)
            default: hem()
            }
        case .mindre: andraSteg(-1)
        case .storre: andraSteg(1)
        case .lyssnaBara: inst.lage = .lyssna; lyssna(.fras)
        case .mork: inst.ljus = false
        case .ljus: inst.ljus = true
        case .braSa: if plats == .ovText { ga(.ovFarg) } else { fras = 0; lyssna(.fras) }
        case .ova: inst.klarMedKomIgang = true; ovar = true; ko = Ovningslada.mejl; oppna(0)
        case .ovaMer: ko = Ovningslada.mejl; oppna(0)
        }
    }

    private func andraSteg(_ d: Int) {
        tysta()
        inst.steg = min(3, max(0, inst.steg + d))
        inst.lage = inst.steg > 1 ? .stort : .vanlig
    }

    // MARK: Byta skärm och läsa upp

    private var pausad: Int?

    private func ga(_ p: Plats, las: Bool = true) {
        tysta()
        oron.avbryt()
        pausad = nil
        plats = p
        bytt()
        if las { lasUpp(fran: 0) }
    }

    private func tysta() {
        gang += 1
        laser = nil
        bit = 0
        rost.tysta()
    }

    private func lasUpp(fran: Int) {
        tysta()
        pausad = nil
        guard !tystRost(), !skarm.skriver else { return }
        let g = gang, text = skarm.stycken + (inst.lage == .lyssna ? [tips].compactMap { $0 } : []), har = plats
        Task {
            for k in text.indices.dropFirst(fran) {
                guard g == gang else { return }
                laser = k
                bit = 0
                let bitar = Textbitar.dela(text[k])
                await rost.las(text[k], takt: inst.takt) { [weak self] p in
                    guard let self, g == self.gang else { return }
                    let n = Textbitar.nummer(bitar, plats: p)
                    if n != self.bit { self.bit = n }
                }
            }
            guard g == gang else { return }
            laser = nil
            if har == .mejl || har == .helaMejlet, let m = mejl { last(m) }
        }
    }

    /// Säger var knapparna finns, för den som bara lyssnar.
    private var tips: String? {
        let s = skarm
        var delar: [String] = []
        let rad = s.knappar.filter { $0.form == .halv }
        for k in s.knappar where k.form != .halv { delar.append(k.text) }
        if rad.count == 2 { delar.insert("\(rad[0].text) till vänster och \(rad[1].text) till höger", at: 0) } else { delar.insert(contentsOf: rad.map(\.text), at: 0) }
        guard !delar.isEmpty else { return nil }
        return "Uppifrån och ner finns: " + delar.joined(separator: ", ") + "."
    }

    private func fel(_ error: any Error, igen: @escaping () -> Void) {
        if error is CancellationError { return }
        self.igen = igen
        ga(.fel(Fel(error)))
    }

    // MARK: Hem

    private func hem() {
        slapp()
        ovar = false
        till = nil
        utkast = nil
        skrivet = ""
        Task { await hamta() }
    }

    /// Hämtar nya mejl. Körs när han kommer hem och när appen öppnas igen.
    public func hamta() async {
        guard let brevlada, let start = inst.startpunkt else { return }
        ga(nyaMejl.isEmpty ? .hamtar : .hem, las: false)
        let g = gang
        await utkorg.skicka(med: brevlada)
        vantar = await utkorg.antal
        do {
            let m = try await brevlada.nya(efter: start)
            guard g == gang else { return }
            nyaMejl = m.filter { !lasta.contains($0.id) }
            ga(.hem)
            nyaMejl.prefix(2).forEach { _ = forbered($0) }
            await hamtaPersoner()
        } catch {
            guard g == gang else { return }
            fel(error) { [weak self] in self?.hem() }
        }
    }

    /// Appen syns igen efter att ha varit i bakgrunden.
    public func tillbaka() {
        if plats == .hem || plats == .slut || plats == .hamtar { hem() }
        if case .fel = plats { igen() }
    }

    /// Appen försvinner från skärmen. Ett godkänt mejl skickas då.
    public func bort() async {
        tysta()
        guard plats == .skickat, skickar != nil, let brevlada else {
            if case .lyssnar(let v) = plats {
                // Mikrofonen stängs, och han börjar om där han var.
                oron.avbryt()
                ga(v == .fras ? .ovFarg : v == .namn ? .vem : svarPa == nil ? .vem : .mejl, las: false)
            }
            return
        }
        skickar = nil
        await utkorg.skicka(med: brevlada)
        vantar = await utkorg.antal
    }

    private var hamtadePersoner = false

    private func hamtaPersoner() async {
        guard !hamtadePersoner, let brevlada else { return }
        hamtadePersoner = true
        let k = konto
        let p = try? await brevlada.personer()
        guard k == konto else { return }
        guard let p else { hamtadePersoner = false; return }
        personer = p
        lager.spara(p, "personer")
    }

    private var allaPersoner: [Person] {
        ovar ? Ovningslada.personer : Personer.ihop(personer, kontakter)
    }

    // MARK: Läsa mejl

    private var lasta: Set<String> = []

    private func last(_ m: Mejl) {
        guard !ovar, !lasta.contains(m.id), let brevlada else { return }
        lasta.insert(m.id)
        nyaMejl.removeAll { $0.id == m.id }
        Task { do { try await brevlada.markeraLast(m.id) } catch { lasta.remove(m.id) } }
    }

    private func oppna(_ i: Int) {
        slapp()
        till = nil
        utkast = nil
        skrivet = ""
        nr = i
        guard let m = mejl else { ga(.slut); return }
        let klar = summering(m) != nil
        ga(.mejl, las: klar)
        if !klar {
            let g = gang, arbete = forbered(m)
            Task {
                do { _ = try await arbete.value } catch {
                    guard g == gang else { return }
                    // Utan sammanfattning läses hela mejlet, så att han alltid kommer åt sin post.
                    if Fel(error) == .ingetNat { fel(error) { [weak self] in self?.oppna(i) } } else { ga(.helaMejlet) }
                    return
                }
                guard g == gang else { return }
                ga(.mejl)
            }
        }
        if ko.indices.contains(i + 1) { _ = forbered(ko[i + 1]) }
    }

    private func forbered(_ m: Mejl) -> Task<Sammanfattning, any Error> {
        if let s = ovar ? Ovningslada.sammanfattningar[m.id] : sammanfattningar[m.id] { return Task { s } }
        if let t = hamtas[m.id] { return t }
        let hjarna = hjarna, k = konto
        let t = Task { [weak self] in
            defer { if self?.konto == k { self?.hamtas[m.id] = nil } }
            guard let hjarna else { throw Fel.ai }
            let s = try await hjarna.sammanfatta(m)
            if self?.konto == k { self?.minns(s, m.id) }
            return s
        }
        hamtas[m.id] = t
        return t
    }

    private func minns(_ s: Sammanfattning, _ id: String) {
        // Bara de senaste sparas, resten går att göra om.
        if sammanfattningar.count > 200 { sammanfattningar = [:] }
        sammanfattningar[id] = s
        lager.spara(sammanfattningar, "sammanfattningar")
    }

    private func nasta() {
        if let m = mejl { last(m) }
        oppna(nr + 1)
    }

    private func gamla() {
        guard let brevlada else { return }
        ga(.hamtar, las: false)
        let g = gang
        Task {
            do {
                let m = try await brevlada.gamla()
                guard g == gang else { return }
                ko = m
                oppna(0)
            } catch { if g == gang { fel(error) { [weak self] in self?.gamla() } } }
        }
    }

    // MARK: Prata

    private var svarPa: Mejl? { nytt ? nil : mejl }
    private var nytt = false
    private var tillLista: Bool { if let m = svarPa, case .lista = m.svarsvag { true } else { false } }

    private func lyssnaPaBrev() {
        if plats != .granska { nytt = false; utkast = nil; till = nil }
        lyssna(nytt ? .nytt : .svar)
    }

    private var kandaOrd: [String] {
        var ut: [String] = []
        for o in Array(inst.larda.values) + allaPersoner.prefix(60).flatMap({ [$0.visning, $0.fornamn] }) + [mejl?.fran.visning ?? ""] where !o.isEmpty && !o.contains("@") && !ut.contains(o) { ut.append(o) }
        return Array(ut.prefix(100))
    }

    private func lyssna(_ v: Lyssnar) {
        hort = ""
        ga(.lyssnar(v), las: v == .fras)
        let g = gang
        Task {
            // Meningen han ska säga läses först, så att mikrofonen inte hör appen.
            while v == .fras, laser != nil, g == gang { try? await Task.sleep(for: .milliseconds(50)) }
            guard plats == .lyssnar(v), g == gang else { return }
            do {
                try await oron.borja(ord: kandaOrd) { [weak self] t in
                    guard let self, case .lyssnar = self.plats else { return }
                    self.hort = v == .fras ? t : Larande.ratta(t, med: self.inst.larda)
                }
                if plats != .lyssnar(v) { oron.avbryt() }
            } catch {
                guard plats == .lyssnar(v) else { return }
                fel(error) { [weak self] in self?.lyssna(v) }
            }
        }
    }

    private func klar() async {
        if plats == .skriver { skrivKlart(); return }
        guard case .lyssnar(let v) = plats else { return }
        let ra = await oron.sluta().trimmingCharacters(in: .whitespacesAndNewlines)
        guard plats == .lyssnar(v) else { return }
        hort = v == .fras ? ra : Larande.ratta(ra, med: inst.larda)
        if hort.isEmpty {
            igen = { [weak self] in self?.lyssna(v) }
            ga(.meddelande("Jag hörde inget", "Håll telefonen nära och prata lugnt. Tryck Klar när du är färdig."))
            return
        }
        switch v {
        case .fras: ga(.ovHort)
        case .namn: valjNamn(hort)
        case .nytt: await renskriv(hort)
        case .svar: if utkast != nil { await renskriv(hort) } else { await tolka(hort) }
        }
    }

    private func tolka(_ sagt: String) async {
        if let snabbt = Snabbkommando.tolka(sagt) { utfor(.init(handling: snabbt)); return }
        guard let hjarna else { return }
        ga(.funderar, las: false)
        let g = gang
        do {
            let t = try await hjarna.tolka(sagt, om: mejl)
            guard g == gang else { return }
            utfor(t)
        } catch {
            guard g == gang else { return }
            fel(error) { [weak self] in Task { await self?.tolka(sagt) } }
        }
    }

    private func utfor(_ t: Tolkning) {
        switch t.handling {
        case .svara: if t.text.isEmpty { ga(.osaker) } else { svara(t.text, t.avslut) }
        case .fraga: svar = t.svar.isEmpty ? ["Det står inte i mejlet."] : t.svar; ga(.svarPaFraga)
        case .nasta: nasta()
        case .lasIgen: ga(.mejl)
        case .lasAllt: ga(.helaMejlet)
        case .sok: sok(t)
        case .nyttMejl: nyttMejl(); nyttTill(t)
        case .hem: hem()
        case .storre, .mindre: andraSteg(t.handling == .storre ? 1 : -1); ga(.mejl)
        case .ova: ga(.ovText)
        case .oklart: ga(.osaker)
        }
    }

    private func svara(_ text: String, _ avslut: String) {
        guard let m = mejl else { return }
        switch m.svarsvag {
        case .person(let p), .lista(let p): till = p
        case .garInte: ga(.garInteSvara); return
        }
        nytt = false
        skrevs = false
        utkast = (text, avslut)
        ga(.granska)
    }

    private func renskriv(_ sagt: String) async {
        guard let hjarna else { return }
        if svarPa != nil, till == nil {
            if case .garInte = mejl!.svarsvag { ga(.garInteSvara); return }
        }
        ga(.funderar, las: false)
        let g = gang
        do {
            let r = try await hjarna.renskriv(sagt, svarPa: svarPa)
            guard g == gang else { return }
            if nytt { skrevs = false; utkast = (r.text, r.avslut); ga(.granska) } else { svara(r.text, r.avslut) }
        } catch {
            guard g == gang else { return }
            fel(error) { [weak self] in Task { await self?.renskriv(sagt) } }
        }
    }

    private func sok(_ t: Tolkning) {
        guard let lada else { return }
        fragade = [t.person, t.text].filter { !$0.isEmpty }.joined(separator: ", ")
        ga(.funderar, las: false)
        let g = gang
        Task {
            do {
                let m = try await lada.sok(person: t.person, ord: t.text)
                guard g == gang else { return }
                if m.isEmpty {
                    igen = { [weak self] in self?.lyssna(.svar) }
                    ga(.meddelande("Jag hittar inget", "Jag hittar inget mejl om \(fragade)."))
                } else { ko = m; nr = 0; ga(.hittat) }
            } catch { if g == gang { fel(error) { [weak self] in self?.sok(t) } } }
        }
    }

    // MARK: Nytt mejl

    private func nyttMejl() {
        nytt = true
        till = nil
        utkast = nil
        skrivet = ""
        ga(.vem)
    }

    /// Han sa både vem och vad på en gång.
    private func nyttTill(_ t: Tolkning) {
        guard !t.person.isEmpty else { return }
        let p = Personer.hitta(t.person, bland: allaPersoner)
        fragade = t.person
        if p.count == 1, !t.text.isEmpty {
            till = p[0]
            skrevs = false
            utkast = (t.text, t.avslut)
            ga(.granska)
        } else {
            sparat = t.text.isEmpty ? nil : (t.text, t.avslut)
            valjNamn(t.person)
        }
    }

    private var sparat: (String, String)?

    private func valjNamn(_ sagt: String) {
        fragade = sagt
        traffar = Array(Personer.hitta(sagt, bland: allaPersoner).prefix(3))
        if traffar.isEmpty {
            igen = { [weak self] in self?.lyssna(.namn) }
            ga(.meddelande("Jag hittar ingen", "Jag hörde \(sagt), men hittar ingen som heter så."))
        } else { ga(.valjPerson) }
    }

    private func skrivTill(_ p: Person) {
        nytt = true
        till = p
        if let sparat {
            self.sparat = nil
            skrevs = false
            utkast = sparat
            ga(.granska)
        } else { lyssna(.nytt) }
    }

    // MARK: Skriva på tangentbordet

    public func tangent(_ t: String) {
        skrivet += skrivet.isEmpty || skrivet.range(of: #"[.!?] $"#, options: .regularExpression) != nil ? t.uppercased() : t.lowercased()
        // Hela ordet läses när det är klart, annars bokstaven.
        sag(t == " " ? skrivet.split(separator: " ").last.map(String.init) ?? "" : t.lowercased())
    }

    public func sudda() {
        guard !skrivet.isEmpty else { return }
        skrivet.removeLast()
        sag("suddat")
    }

    private func sag(_ t: String) {
        guard !tystRost(), !t.isEmpty else { return }
        rost.tysta()
        Task { await rost.las(t, takt: inst.takt) { _ in } }
    }

    private func skrivKlart() {
        let t = Epost.snygga(skrivet)
        guard !t.isEmpty else { return }
        if nytt { utkast = (t, "") } else { svara(t, "") }
        guard utkast != nil else { return }
        skrevs = true
        ga(.granska)
    }

    // MARK: Skicka

    private var brevet: String {
        guard let till, let utkast else { return "" }
        return Epost.brev(till: tillLista ? Person(namn: "", adress: till.adress) : till, text: utkast.text, avslut: utkast.avslut, namn: inst.mittNamn)
    }

    private func skicka() {
        guard plats == .granska, let till, let utkast else { return }
        if ovar { ga(.skickat); return }
        let m = svarPa
        let ut = Utgaende(till: till, amne: m.map { Epost.svarsamne($0.amne) } ?? Epost.amne(utkast.text), text: brevet, trad: m?.trad ?? "", svarPa: m?.meddelandeID ?? "", referenser: m?.referenser ?? "")
        skickar = ut
        Task {
            await utkorg.lagg(ut)
            ga(.skickat)
        }
    }

    private func angra() async {
        guard let ut = skickar else { return }
        skickar = nil
        if await utkorg.angra(ut.id) { ga(.granska) } else { ga(.skickat) }
    }

    /// Han går vidare, och det godkända mejlet skickas. Går det inte ligger det kvar och skickas nästa gång.
    private func slapp() {
        guard skickar != nil, let brevlada else { return }
        skickar = nil
        Task {
            await utkorg.skicka(med: brevlada)
            vantar = await utkorg.antal
        }
    }

    // MARK: Kom igång

    /// Meningarna har namn på dem han brukar mejla, för det är namnen som är svåra att höra.
    private var fraser: [String] {
        let n = Personer.ihop(personer, kontakter).map(\.fornamn).filter { $0.count > 2 && $0.allSatisfy(\.isLetter) }
        let a = n.first ?? "Bosse", b = n.dropFirst().first { $0 != a } ?? "Anna"
        return ["\(a) följer med och fiskar.", "Jag kommer gärna på söndag.", "Hälsa \(b) från mig."]
    }

    private func nastaFras() {
        if fras + 1 < fraser.count { fras += 1; lyssna(.fras) } else { ga(.ovProv) }
    }

    private func lar() {
        let par = Larande.jamfor(sagt: fraser[fras], hort: hort)
        inst.larda.merge(par) { $1 }
        larde = par.first.map { (hort: $0.key.prefix(1).uppercased() + $0.key.dropFirst(), menat: $0.value) }
        ga(.ovLart)
    }

    /// Öppnar Kom igång igen, från inställningarna.
    public func komIgang() { ga(.ovText) }
}
