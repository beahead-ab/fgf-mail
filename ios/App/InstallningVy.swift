import FGFCore
import SwiftUI

/// Görs en gång av den som hjälper till. Öppnas igen genom att hålla in rubriken på första skärmen i tre sekunder.
struct InstallningVy: View {
    let app: AppLage
    @State private var inst: Installningar
    @State private var openAI = Nyckelring.las(.openAI) ?? ""
    @State private var klient = Nyckelring.las(.googleKlient) ?? ""
    @State private var inloggad = Nyckelring.las(.google) != nil
    @State private var arbetar = false
    @State private var besked = ""
    @State private var fragarOmRensning = false
    @State private var webb = GoogleWebb()

    init(app: AppLage) {
        self.app = app
        _inst = State(initialValue: app.flode.inst)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Namn", text: $inst.mittNamn).textContentType(.givenName)
                } header: { Text("Den som ska använda appen") } footer: { Text("Namnet skrivs sist i mejlen.") }
                Section {
                    TextField("Ditt namn", text: $inst.hjalpNamn)
                    TextField("Telefonnummer", text: $inst.hjalpNummer).keyboardType(.phonePad)
                } header: { Text("Du som hjälper till") } footer: { Text("När något går fel visas en knapp som ringer dig.") }
                Section {
                    TextField("Googles klient-id", text: $klient, axis: .vertical).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(inloggad ? "Inloggad. Logga in igen" : "Logga in hos Google") { loggaIn() }.disabled(klient.isEmpty || arbetar)
                } header: { Text("Gmail") } footer: { Text("Klient-id:t slutar på .apps.googleusercontent.com. Hur du skaffar det står i repots README.") }
                Section {
                    SecureField("API-nyckel", text: $openAI).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("OpenAI") } footer: { Text("Mejlens text skickas till OpenAI för att sammanfattas. Nyckeln sparas bara i den här enheten.") }
                Section {
                    Picker("Fart", selection: $inst.takt) {
                        Text("Lugn").tag(0)
                        Text("Vanlig").tag(1)
                        Text("Snabb").tag(2)
                    }.pickerStyle(.segmented)
                    Button("Lyssna på rösten") { Task { await app.prova(takt: inst.takt) } }
                } header: { Text("Uppläsningen") } footer: {
                    Text(Upplasare.rost?.quality == .default ? "Rösten blir bättre om du hämtar en förbättrad svensk röst under Inställningar, Hjälpmedel, Talat innehåll, Röster." : "")
                }
                if !inst.larda.isEmpty {
                    Section("Det appen har lärt sig") {
                        ForEach(inst.larda.sorted { $0.key < $1.key }, id: \.key) { k, v in LabeledContent("Hör \(k)", value: "menar \(v)") }
                            .onDelete { rader in
                                let n = inst.larda.keys.sorted()
                                rader.forEach { inst.larda[n[$0]] = nil }
                            }
                    }
                }
                Section {
                    if !besked.isEmpty { Text(besked).foregroundStyle(.red) }
                    Button { klart(komIgang: false) } label: { Text(arbetar ? "Provar kopplingarna" : "Klart").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 52) }
                        .disabled(arbetar || !inloggad || openAI.isEmpty).accessibilityIdentifier("klart")
                    if inst.klarMedKomIgang { Button("Gör om Kom igång") { klart(komIgang: true) }.disabled(arbetar || !inloggad || openAI.isEmpty) }
                }
                Section { Button("Logga ut och rensa", role: .destructive) { fragarOmRensning = true } }
            }
            .navigationTitle("Ställ in appen")
            .confirmationDialog("Nycklarna och inloggningen tas bort från den här enheten. Mejlen i Gmail påverkas inte.", isPresented: $fragarOmRensning, titleVisibility: .visible) {
                Button("Logga ut och rensa", role: .destructive) {
                    Nyckelring.Namn.allCases.forEach { Nyckelring.spara(nil, $0) }
                    app.rensa()
                    inst = app.flode.inst
                    openAI = ""
                    klient = ""
                    inloggad = false
                }
            }
        }
    }

    private func loggaIn() {
        arbetar = true
        besked = ""
        Task {
            defer { arbetar = false }
            do {
                let id = klient.trimmingCharacters(in: .whitespacesAndNewlines)
                let nyckel = try await webb.loggaIn(klientID: id)
                Nyckelring.spara(id, .googleKlient)
                Nyckelring.spara(nyckel, .google)
                inloggad = true
            } catch {
                if case .annat(let t) = Fel(error) { besked = "Inloggningen blev inte klar. \(t)" } else { besked = "Inloggningen blev inte klar. Försök igen." }
            }
        }
    }

    private func klart(komIgang: Bool) {
        arbetar = true
        besked = ""
        Nyckelring.spara(openAI.trimmingCharacters(in: .whitespacesAndNewlines), .openAI)
        Task {
            defer { arbetar = false }
            // Båda provas här, så att felet syns för den som kan rätta det.
            do { _ = try await OpenAI(nyckel: openAI).renskriv("hej hej", svarPa: nil) } catch { besked = "OpenAI svarar inte. Kontrollera nyckeln och att kontot har pengar."; return }
            do { _ = try await Gmail(klientID: Nyckelring.las(.googleKlient) ?? "", nyckel: Nyckelring.las(.google) ?? "").sok(person: "", ord: "hej") } catch { besked = "Gmail svarar inte. Logga in igen och kontrollera att Gmail API är påslaget."; return }
            guard await Taligenkannare.fragaOmLov() else { besked = "Appen behöver mikrofonen och taligenkänningen. Slå på dem under Inställningar, FGF Mail."; return }
            await Kontakter.fragaOmLov()
            if komIgang { inst.klarMedKomIgang = false }
            app.flode.inst = inst
            app.starta()
        }
    }
}
