import Foundation

/// Mejl som han har godkänt men som inte är skickade än. De ligger på disken, så att inget försvinner
/// om appen stängs eller nätet är borta.
public actor Utkorg {
    struct Post: Codable {
        var mejl: Utgaende
        /// Finns när mejlet ligger som utkast i Gmail. Ett utkast går bara att skicka en gång.
        var utkast: String?
        var forsokt = false
    }

    private let lager: any Lager
    private var poster: [Post]
    private var pagar: Task<Fel?, Never>?

    public init(lager: any Lager) {
        self.lager = lager
        poster = lager.hamta([Post].self, "utkorg") ?? []
    }

    public var antal: Int { poster.count }

    private func spara() { lager.spara(poster, "utkorg") }

    public func lagg(_ m: Utgaende) {
        poster.append(Post(mejl: m))
        spara()
    }

    /// Tar tillbaka ett mejl. Ger false om det redan är på väg.
    public func angra(_ id: UUID) -> Bool {
        guard pagar == nil, let i = poster.firstIndex(where: { $0.mejl.id == id && !$0.forsokt }) else { return false }
        poster.remove(at: i)
        spara()
        return true
    }

    /// Kastar allt som väntar. Körs när kontot loggas ut, så att inget skickas från nästa konto.
    public func glom() {
        poster = []
        lager.skriv("utkorg", nil)
    }

    /// Skickar allt som väntar. Ger felet om något blev kvar.
    @discardableResult
    public func skicka(med brevlada: any Brevlada) async -> Fel? {
        // En i taget, annars kan samma mejl skickas två gånger.
        while let pagar { _ = await pagar.value }
        let jobb = Task {
            let fel = await self.tom(brevlada)
            self.pagar = nil
            return fel
        }
        pagar = jobb
        return await jobb.value
    }

    private func tom(_ brevlada: any Brevlada) async -> Fel? {
        var kvar: Fel?
        for id in poster.map(\.mejl.id) {
            guard let i = poster.firstIndex(where: { $0.mejl.id == id }) else { continue }
            var p = poster[i]
            do {
                if p.utkast == nil { p.utkast = try await brevlada.skapaUtkast(p.mejl); andra(p) }
                let forsokt = p.forsokt
                p.forsokt = true
                andra(p)
                do { try await brevlada.skickaUtkast(p.utkast!) }
                // Utkastet är borta efter ett tidigare försök: då kom det fram, men svaret nådde inte hit.
                catch Fel.finnsInte where forsokt {}
                poster.removeAll { $0.mejl.id == id }
                spara()
            } catch { kvar = Fel(error) }
        }
        return kvar
    }

    private func andra(_ p: Post) {
        guard let i = poster.firstIndex(where: { $0.mejl.id == p.mejl.id }) else { return }
        poster[i] = p
        spara()
    }
}
