import FGFCore
import SwiftUI

@main
struct FGFMailApp: App {
    @State private var app = AppLage()
    @Environment(\.scenePhase) private var fas

    var body: some Scene {
        WindowGroup {
            Group {
                if app.stallerIn { InstallningVy(app: app) } else { SkarmVy(app: app, flode: app.flode) }
            }
            .preferredColorScheme(app.stallerIn || !app.flode.inst.ljus ? .dark : .light)
            // Rutan från datorn tas bara emot medan appen ställs in.
            .onOpenURL { url in if app.stallerIn, let f = Forberedelse(url) { app.forberett = f } }
            .onChange(of: fas) { gammal, ny in
                if ny == .background { app.bort() }
                if ny == .active, gammal != .active, app.varBorta { app.tillbaka() }
            }
        }
    }
}

/// Kopplar ihop telefonens delar med appens flöde.
@MainActor @Observable
final class AppLage {
    let flode: Flode
    var stallerIn = false
    /// Det som kom från datorn och väntar på ett ja.
    var forberett: Forberedelse?
    /// Påhittade konton, för proven och skärmbilderna.
    var pahitt: Bool { pahittStart != nil }
    @ObservationIgnored var pahittKlart = false
    @ObservationIgnored private var pahittStart: (() -> Void)?
    private(set) var varBorta = false
    private let lager: any Lager
    @ObservationIgnored private lazy var provrost = Upplasare()

    init() {
        #if DEBUG
        if let demo = Demo.fran(CommandLine.arguments) {
            lager = MinnesLager()
            let f = Flode(lager: lager, rost: demo, oron: demo)
            flode = f
            demo.satt(f)
            pahittStart = { f.starta(brevlada: Ovningslada(), hjarna: demo) }
            if CommandLine.arguments.contains("-stallin") { stallerIn = true } else { starta() }
            return
        }
        #endif
        let mapp = URL.applicationSupportDirectory.appending(path: "fgf")
        lager = FilLager(mapp: mapp)
        let rosten = Upplasare()
        flode = Flode(lager: lager, rost: rosten, oron: Taligenkannare())
        flode.tystRost = { UIAccessibility.isVoiceOverRunning }
        flode.bytt = {
            // VoiceOver börjar om från rubriken på varje ny skärm.
            if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        }
        flode.ring = { nummer in
            let rent = nummer.filter { $0.isNumber || $0 == "+" }
            if let url = URL(string: "tel:" + rent) { UIApplication.shared.open(url) }
        }
        starta()
    }

    /// Kallas när inställningarna är klara och varje gång appen startas.
    func starta() {
        if let pahittStart {
            stallerIn = false
            pahittKlart = true
            pahittStart()
            return
        }
        guard let google = Nyckelring.las(.google), let klient = Uppgifter.googleKlient, let hjarna = Uppgifter.hjarna() else { stallerIn = true; return }
        stallerIn = false
        flode.starta(brevlada: Gmail(klientID: klient, nyckel: google), hjarna: hjarna)
        Task { flode.kontakter = await Kontakter.hamta() }
    }

    func bort() {
        varBorta = true
        guard !stallerIn else { return }
        // Telefonen ger några sekunder till, så att ett godkänt mejl hinner iväg.
        var id = UIBackgroundTaskIdentifier.invalid
        func slut() {
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
        id = UIApplication.shared.beginBackgroundTask { slut() }
        Task {
            await flode.bort()
            slut()
        }
    }

    func tillbaka() {
        varBorta = false
        if !stallerIn { flode.tillbaka() }
    }
}

extension AppLage {
    func prova(takt: Int) async { await provrost.las("Så här låter det när jag läser dina mejl.", takt: takt) { _ in } }

    /// Glömmer allt som appen har sparat i enheten.
    func rensa() {
        ["installningar", "sammanfattningar", "personer"].forEach { lager.skriv($0, nil) }
        flode.inst = Installningar()
    }
}
