import FGFCore
import SwiftUI

/// Görs en gång av den som hjälper till, med en sak per skärm.
/// Öppnas igen genom att hålla in rubriken på första skärmen i tre sekunder.
struct InstallningVy: View {
    enum Sida: Equatable { case oversikt, mejl, kod, hjalpen, nyckel, ring, lov }

    private struct Besked: Error { let text: String }

    let app: AppLage
    @State private var inst: Installningar
    @State private var sida: Sida
    /// Sant när allt redan är inställt och något bara ska ändras.
    @State private var andrar: Bool
    @State private var mejl: Bool
    @State private var hjalpen: Bool
    @State private var ringSedd: Bool
    @State private var skriverSjalv = false
    @State private var falt = ""
    @State private var arbetar = false
    @State private var besked = ""
    @State private var fragarOmRensning = false
    @State private var visarForberett = false
    @State private var enkelRost = false
    @State private var google = GoogleWebb()
    @State private var chatgpt = ChatGPTWebb()
    @State private var kontakter = Kontaktvaljare()

    init(app: AppLage) {
        self.app = app
        let i = app.flode.inst
        let m = app.pahitt ? app.pahittKlart : Nyckelring.las(.google) != nil && Uppgifter.googleKlient != nil
        let h = app.pahitt ? app.pahittKlart : Uppgifter.harHjarna
        let klar = m && h && i.klarMedKomIgang
        _inst = State(initialValue: i)
        _mejl = State(initialValue: m)
        _hjalpen = State(initialValue: h)
        _ringSedd = State(initialValue: !i.hjalpNummer.isEmpty)
        _andrar = State(initialValue: klar)
        _sida = State(initialValue: klar ? .oversikt : Self.sida(Uppstart.nasta(mejl: m, hjalpen: h, ring: !i.hjalpNummer.isEmpty)))
    }

    private static func sida(_ u: Uppstart) -> Sida {
        switch u {
        case .mejl: .mejl
        case .hjalpen: .hjalpen
        case .ring: .ring
        case .lov: .lov
        }
    }

    var body: some View {
        GeometryReader { g in
            let stor = min(g.size.width, g.size.height) >= 600
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: stor ? 22 : 14) {
                        if sida == .oversikt { oversikt(stor) } else { forklaring(stor) }
                        if !besked.isEmpty {
                            Text(besked).atkinson(stor ? 30 : 22, fet: true).foregroundStyle(Color.gul).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("besked")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                VStack(spacing: 12) { knappar(stor) }.padding(.top, 12).disabled(arbetar).opacity(arbetar ? 0.5 : 1)
            }
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
            .padding(stor ? 40 : 20)
        }
        .background(Color.natt.ignoresSafeArea())
        .foregroundStyle(.white)
        .task {
            guard !app.pahitt else { return }
            enkelRost = await Task.detached { Upplasare.harBaraEnkelRost() }.value
        }
        .onChange(of: app.forberett, initial: true) { _, f in visarForberett = f != nil }
        .alert("Lägga in det som förbereddes på datorn?", isPresented: $visarForberett, presenting: app.forberett) { f in
            Button("Lägg in") { taEmot(f) }
            Button("Avbryt", role: .cancel) { app.forberett = nil }
        } message: { f in
            Text([f.google != nil ? "Koden från Google" : nil, f.openAI != nil ? "Nyckeln från OpenAI" : nil, f.hjalpNummer != nil ? "Numret att ringa" : nil].compactMap { $0 }.joined(separator: ", "))
        }
        .alert("Logga ut och rensa?", isPresented: $fragarOmRensning) {
            Button("Logga ut och rensa", role: .destructive) { rensa() }
            Button("Avbryt", role: .cancel) {}
        } message: { Text("Inloggningarna tas bort från den här enheten. Mejlen i Gmail påverkas inte.") }
    }

    // MARK: En sak per skärm

    private var texter: (over: String, rubrik: String, text: String) {
        let steg = { (n: Int) in andrar ? "Ändra" : "Steg \(n) av 4" }
        return switch sida {
        case .mejl: (steg(1), "Mejlen", "Appen läser och skickar mejl med Gmail. Logga in med det Gmail-konto som appen ska läsa.")
        case .kod: (steg(1), "En kod saknas", "Google kräver en kod som görs en gång på en dator. Öppna sidan Förbered på datorn och rikta kameran mot rutan. Du kan också klistra in koden här.")
        case .hjalpen: (steg(2), "Hjälpen", "ChatGPT kortar ner mejlen och skriver rent det som pratas in. Mejlens text skickas dit. Kontot behöver ChatGPT Plus eller Pro.")
        case .nyckel: (steg(2), "Egen nyckel", "Har du en nyckel från OpenAI i stället? Öppna sidan Förbered på datorn och rikta kameran mot rutan. Du kan också klistra in nyckeln här.")
        case .ring where !inst.hjalpNummer.isEmpty && !skriverSjalv: (steg(3), "Vem hjälper till?", "\(inst.hjalpNamn.isEmpty ? "Hjälpen" : inst.hjalpNamn) har nummer \(inst.hjalpNummer). Går något fel visas en knapp som ringer dit.")
        case .ring: (steg(3), "Vem hjälper till?", "Går något fel visas en knapp som ringer dig. Välj dig själv i kontakterna.")
        case .lov: (steg(4), "Nästan klart", "Nu frågar telefonen om mikrofonen, taligenkänningen och kontakterna. Svara ja på alla tre.")
        case .oversikt: ("", "Inställningar", "")
        }
    }

    @ViewBuilder private func forklaring(_ stor: Bool) -> some View {
        let t = texter
        Text(t.over).atkinson(stor ? 30 : 22).foregroundStyle(Color(hex: 0xC9D2DC))
        rubrik(t.rubrik, stor)
        Text(t.text).atkinson(stor ? 36 : 26).lineSpacing(stor ? 10 : 7).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("forklaring")
        switch sida {
        case .kod: ruta("Koden från Google", $falt, stor, "kod")
        case .nyckel: ruta("Nyckeln från OpenAI", $falt, stor, "nyckel", hemlig: true)
        case .ring where skriverSjalv:
            ruta("Ditt namn", $inst.hjalpNamn, stor, "hjalpNamn", stora: true)
            ruta("Ditt telefonnummer", $inst.hjalpNummer, stor, "hjalpNummer", siffror: true)
        default: EmptyView()
        }
    }

    private func rubrik(_ text: String, _ stor: Bool) -> some View {
        Text(text).atkinson(stor ? 68 : 44, fet: true).lineLimit(2).minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader).accessibilityIdentifier("rubrik")
    }

    private func ruta(_ namn: String, _ text: Binding<String>, _ stor: Bool, _ id: String, hemlig: Bool = false, stora: Bool = false, siffror: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(namn).atkinson(stor ? 26 : 20, fet: true).accessibilityHidden(true)
            Group {
                if hemlig { SecureField("", text: text) } else { TextField("", text: text) }
            }
            .font(.system(size: stor ? 30 : 22))
            .keyboardType(siffror ? .phonePad : stora ? .default : .asciiCapable)
            .textInputAutocapitalization(stora ? .words : .never)
            .autocorrectionDisabled()
            .padding(14)
            .frame(minHeight: 60)
            .foregroundStyle(Color.svart)
            .tint(Color.bla)
            .background(Color.white, in: .rect(cornerRadius: 12))
            .environment(\.colorScheme, .light)
            .accessibilityLabel(namn)
            .accessibilityIdentifier(id)
        }
    }

    @ViewBuilder private func knappar(_ stor: Bool) -> some View {
        switch sida {
        case .mejl:
            Valknapp("Logga in med Google", "envelope.fill", "google", stor, gul: true) { loggaInGoogle() }
            if andrar { tillbaka(stor, till: .oversikt) }
        case .kod:
            Valknapp("Klar", "checkmark", "klar", stor, gul: true) { sparaKod() }
            tillbaka(stor, till: .mejl)
        case .hjalpen:
            Valknapp("Logga in med ChatGPT", "sparkles", "chatgpt", stor, gul: true) { loggaInChatGPT() }
            Valknapp("Jag har en nyckel", "key.fill", "egenNyckel", stor) { byt(.nyckel) }
            if andrar { tillbaka(stor, till: .oversikt) }
        case .nyckel:
            Valknapp("Klar", "checkmark", "klar", stor, gul: true) { sparaNyckel() }
            tillbaka(stor, till: .hjalpen)
        case .ring where skriverSjalv:
            Valknapp("Klar", "checkmark", "klar", stor, gul: true) { sparaNummer() }
            Valknapp("Tillbaka", "arrow.left", "tillbaka", stor) { skriverSjalv = false; besked = "" }
        case .ring where !inst.hjalpNummer.isEmpty:
            Valknapp("Fortsätt", "arrow.right", "fortsatt", stor, gul: true) { ringSedd = true; vidare() }
            Valknapp("Välj någon annan", "person.fill", "kontakter", stor) { valjKontakt() }
        case .ring:
            Valknapp("Välj i kontakterna", "person.fill", "kontakter", stor, gul: true) { valjKontakt() }
            Valknapp("Skriv själv", "keyboard", "skrivSjalv", stor) { skriverSjalv = true }
            Valknapp("Hoppa över", "arrow.right", "hoppaOver", stor) { ringSedd = true; vidare() }
        case .lov:
            Valknapp(arbetar ? "Provar kopplingarna" : "Fortsätt", "arrow.right", "fortsatt", stor, gul: true) { avsluta() }
        case .oversikt:
            Valknapp(arbetar ? "Provar kopplingarna" : "Klar", "checkmark", "klar", stor, gul: true) { avsluta() }
        }
    }

    private func tillbaka(_ stor: Bool, till: Sida) -> some View {
        Valknapp("Tillbaka", "arrow.left", "tillbaka", stor) { byt(till) }
    }

    private func byt(_ s: Sida) {
        besked = ""
        falt = ""
        skriverSjalv = false
        sida = s
    }

    private func vidare() {
        app.flode.inst = inst
        byt(andrar ? .oversikt : Self.sida(Uppstart.nasta(mejl: mejl, hjalpen: hjalpen, ring: ringSedd)))
    }

    // MARK: När allt redan är inställt

    @ViewBuilder private func oversikt(_ stor: Bool) -> some View {
        rubrik("Inställningar", stor)
        rad("Mejlen", mejl ? "Inloggad" : "Inte inloggad", "radMejl", stor) { byt(.mejl) }
        rad("Hjälpen", !hjalpen ? "Inte inloggad" : Uppgifter.konto != nil || app.pahitt ? "ChatGPT" : "Egen nyckel", "radHjalpen", stor) { byt(.hjalpen) }
        rad("Ring vid fel", inst.hjalpNummer.isEmpty ? "Ingen" : inst.hjalpNamn.isEmpty ? inst.hjalpNummer : inst.hjalpNamn, "radRing", stor) { byt(.ring) }
        ruta("Namnet sist i mejlen", $inst.mittNamn, stor, "mittNamn", stora: true)
        VStack(alignment: .leading, spacing: 8) {
            Text("Uppläsningens fart").atkinson(stor ? 26 : 20, fet: true)
            Picker("Uppläsningens fart", selection: $inst.takt) {
                Text("Lugn").tag(0)
                Text("Vanlig").tag(1)
                Text("Snabb").tag(2)
            }
            .pickerStyle(.segmented)
            .onChange(of: inst.takt) { _, takt in Task { await app.prova(takt: takt) } }
            if enkelRost {
                Text("Rösten blir bättre om du hämtar en förbättrad svensk röst under Inställningar, Hjälpmedel, Talat innehåll, Röster.").atkinson(stor ? 22 : 18).fixedSize(horizontal: false, vertical: true)
            }
        }
        if !inst.larda.isEmpty {
            Text("Det appen har lärt sig").atkinson(stor ? 26 : 20, fet: true)
            ForEach(inst.larda.keys.sorted(), id: \.self) { ord in
                rad("Hör \(ord)", "menar \(inst.larda[ord] ?? ""). Ta bort", "lart-\(ord)", stor) { inst.larda[ord] = nil }
            }
        }
        rad("Gör om Kom igång", "", "komIgang", stor) { inst.klarMedKomIgang = false; avsluta() }
        rad("Logga ut och rensa", "", "rensa", stor) { fragarOmRensning = true }
    }

    private func rad(_ namn: String, _ varde: String, _ id: String, _ stor: Bool, _ tryck: @escaping () -> Void) -> some View {
        Button(action: tryck) {
            HStack(spacing: 12) {
                Text(namn).atkinson(stor ? 30 : 22, fet: true)
                Spacer(minLength: 8)
                Text(varde).atkinson(stor ? 26 : 20).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.system(size: stor ? 24 : 18, weight: .bold)).accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: stor ? 76 : 60)
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white, lineWidth: 2) }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(TryckStil())
        .accessibilityIdentifier(id)
    }

    // MARK: Det som görs

    private func gor(_ annars: String, _ jobb: @escaping @MainActor () async throws -> Void) {
        arbetar = true
        besked = ""
        Task {
            defer { arbetar = false }
            do { try await jobb() } catch let b as Besked { besked = b.text } catch { besked = Fel(error) == .ingetNat ? "Telefonen når inte internet. Försök igen." : annars }
        }
    }

    private func loggaInGoogle() {
        if app.pahitt { mejl = true; vidare(); return }
        guard let klient = Uppgifter.googleKlient else { byt(.kod); return }
        gor("Inloggningen hos Google blev inte klar. Kontrollera att det är rätt Gmail-konto och försök igen.") {
            Nyckelring.spara(try await google.loggaIn(klientID: klient), .google)
            mejl = true
            vidare()
        }
    }

    private func sparaKod() {
        let kod = falt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard kod.hasSuffix(".apps.googleusercontent.com") else { besked = "Koden från Google slutar på .apps.googleusercontent.com"; return }
        Nyckelring.spara(kod, .googleKlient)
        byt(.mejl)
        loggaInGoogle()
    }

    private func loggaInChatGPT() {
        if app.pahitt { hjalpen = true; vidare(); return }
        gor("Inloggningen hos ChatGPT blev inte klar. Försök igen, eller använd en egen nyckel.") {
            do { Uppgifter.spara(try await chatgpt.loggaIn()) } catch Fel.ai {
                throw Besked(text: "Kontot får inte användas av appen. Det behöver ChatGPT Plus eller Pro. Du kan använda en egen nyckel i stället.")
            }
            Nyckelring.spara(nil, .openAI)
            hjalpen = true
            vidare()
        }
    }

    private func sparaNyckel() {
        let nyckel = falt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard nyckel.hasPrefix("sk-") else { besked = "En nyckel från OpenAI börjar med sk-"; return }
        if app.pahitt { hjalpen = true; vidare(); return }
        gor("OpenAI tar inte emot nyckeln. Kontrollera nyckeln och att kontot har pengar.") {
            _ = try await OpenAI(nyckel: nyckel).renskriv("hej hej", svarPa: nil)
            Nyckelring.spara(nyckel, .openAI)
            Nyckelring.spara(nil, .chatGPT)
            hjalpen = true
            vidare()
        }
    }

    private func valjKontakt() {
        if app.pahitt { valde(namn: "Eva", nummer: "070-123 45 67"); return }
        Task { if let k = await kontakter.valj() { valde(namn: k.namn, nummer: k.nummer) } }
    }

    private func valde(namn: String, nummer: String) {
        inst.hjalpNamn = namn
        inst.hjalpNummer = nummer
        besked = ""
    }

    private func sparaNummer() {
        inst.hjalpNamn = inst.hjalpNamn.trimmingCharacters(in: .whitespaces)
        inst.hjalpNummer = inst.hjalpNummer.trimmingCharacters(in: .whitespaces)
        guard inst.hjalpNummer.filter(\.isNumber).count >= 5 else { besked = "Skriv ett telefonnummer."; return }
        skriverSjalv = false
        besked = ""
    }

    /// Det som kom från datorn läggs in, och sedan fortsätter stegen där något saknas.
    private func taEmot(_ f: Forberedelse) {
        app.forberett = nil
        if let kod = f.google, kod != Nyckelring.las(.googleKlient) {
            Nyckelring.spara(kod, .googleKlient)
            // En inloggning hör ihop med sin kod.
            Nyckelring.spara(nil, .google)
            mejl = false
        }
        if let nyckel = f.openAI {
            Nyckelring.spara(nyckel, .openAI)
            Nyckelring.spara(nil, .chatGPT)
            hjalpen = true
        }
        if let nummer = f.hjalpNummer {
            inst.hjalpNummer = nummer
            inst.hjalpNamn = f.hjalpNamn ?? ""
            ringSedd = true
        }
        if sida == .kod || sida == .nyckel || !andrar { vidare() }
    }

    /// Provar båda kopplingarna, så att felet syns för den som kan rätta det, och släpper sedan in i appen.
    private func avsluta() {
        if app.pahitt { app.flode.inst = inst; app.starta(); return }
        guard mejl, let klient = Uppgifter.googleKlient, let nyckel = Nyckelring.las(.google) else { mejl = false; byt(.mejl); return }
        guard let hjarna = Uppgifter.hjarna() else { hjalpen = false; byt(.hjalpen); return }
        gor("Det gick inte. Försök igen.") {
            let gmail = Gmail(klientID: klient, nyckel: nyckel)
            do { _ = try await gmail.sok(person: "", ord: "hej") } catch {
                guard Fel(error) != .ingetNat else { throw error }
                mejl = false
                byt(.mejl)
                throw Besked(text: Fel(error) == .utloggad ? "Gmail behöver loggas in igen." : "Gmail svarar inte. Kontrollera att Gmail API är påslaget för koden, och logga in igen.")
            }
            do { _ = try await hjarna.renskriv("hej hej", svarPa: nil) } catch {
                guard Fel(error) != .ingetNat else { throw error }
                hjalpen = false
                byt(.hjalpen)
                throw Besked(text: "Hjälpen svarar inte. Logga in igen, eller kontrollera nyckeln och att kontot har pengar.")
            }
            guard await Taligenkannare.fragaOmLov() else { throw Besked(text: "Appen behöver mikrofonen och taligenkänningen. Slå på dem under Inställningar, FGF Mail.") }
            await Kontakter.fragaOmLov()
            if inst.mittNamn.isEmpty { inst.mittNamn = await gmail.fornamn() }
            app.flode.inst = inst
            app.starta()
        }
    }

    private func rensa() {
        Nyckelring.Namn.allCases.forEach { Nyckelring.spara(nil, $0) }
        app.rensa()
        app.pahittKlart = false
        inst = app.flode.inst
        mejl = false
        hjalpen = false
        ringSedd = false
        andrar = false
        byt(.mejl)
    }
}

/// En stor knapp med samma utseende som i resten av appen.
struct Valknapp: View {
    let text: String
    let ikon: String
    let id: String
    let stor: Bool
    var gul = false
    let tryck: () -> Void

    init(_ text: String, _ ikon: String, _ id: String, _ stor: Bool, gul: Bool = false, tryck: @escaping () -> Void) {
        self.text = text
        self.ikon = ikon
        self.id = id
        self.stor = stor
        self.gul = gul
        self.tryck = tryck
    }

    var body: some View {
        Button(action: tryck) {
            HStack(spacing: 14) {
                Image(systemName: ikon).font(.system(size: stor ? 36 : 26, weight: .bold)).accessibilityHidden(true)
                Text(text).atkinson(stor ? 38 : 27, fet: true).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: stor ? 100 : 76)
            .foregroundStyle(gul ? Color.svart : Color.white)
            .background(gul ? Color.gul : Color.natt, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(gul ? Color.gul : Color.white, lineWidth: 4) }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(TryckStil())
        .accessibilityIdentifier(id)
    }
}
