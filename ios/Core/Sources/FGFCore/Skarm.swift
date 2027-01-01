import Foundation

/// Det en skärm visar. Alla skärmar ritas av samma vy, så att allt alltid ligger på samma plats.
public struct Skarm: Equatable, Sendable {
    public var over: String
    public var rubrik: String
    public var stycken: [String]
    public var knappar: [Knapp]
    /// Raden längst ner: Hem, Skriv och Lyssna eller Pausa.
    public var remsa: [Knapp]
    public var lasHela = false
    /// Det egna tangentbordet visas i stället för knapparna.
    public var skriver = false
}

public struct Knapp: Equatable, Sendable, Identifiable {
    public enum Stil: Sendable { case gul, bla, gron, vit, tom }
    /// Hög tar den plats som finns, bred är en hel rad, halv delar rad med en annan.
    public enum Form: Sendable { case hog, bred, halv }
    public enum ID: Hashable, Sendable {
        case lyssna, nyttMejl, lasGamla, prata, klar, nasta, hem, spela, pausa, skriv, skicka, prataOm, andra, angra
        case person(Int), sagNamn, ingen, ja, nej, forsok, ring, franBorjan, lasHela
        case mindre, storre, lyssnaBara, mork, ljus, braSa, ova, ovaMer
    }
    public var id: ID
    public var text: String
    /// Namnet på en symbol i SF Symbols.
    public var ikon: String
    public var stil: Stil
    public var form: Form

    init(_ id: ID, _ text: String, _ ikon: String, _ stil: Stil = .tom, _ form: Form = .halv) {
        self.id = id
        self.text = text
        self.ikon = ikon
        self.stil = stil
        self.form = form
    }
}
