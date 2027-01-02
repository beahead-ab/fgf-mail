import Foundation

/// En person eller adress som går att mejla.
public struct Person: Codable, Hashable, Sendable {
    public var namn: String
    public var adress: String
    /// När vi senast mejlade varandra. Saknas för den som bara finns i telefonens kontakter.
    public var senast: Date?

    public init(namn: String, adress: String, senast: Date? = nil) {
        self.namn = namn
        self.adress = adress
        self.senast = senast
    }

    /// Namnet, eller adressen när inget namn finns.
    public var visning: String { namn.isEmpty ? adress : namn }
    public var fornamn: String { visning.split(separator: " ").first.map(String.init) ?? visning }
}

/// Vart ett svar på mejlet går.
public enum Svarsvag: Codable, Hashable, Sendable {
    case person(Person)
    /// Svaret går till alla på en mejlinglista.
    case lista(Person)
    /// Avsändaren tar inte emot svar.
    case garInte
}

public struct Mejl: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var trad: String
    public var fran: Person
    public var amne: String
    public var datum: Date
    /// Mejlets egen text, utan citerade äldre mejl.
    public var text: String
    public var svarsvag: Svarsvag
    public var meddelandeID: String
    public var referenser: String
    public var bilder: Int
    public var bilagor: Int

    public init(id: String, trad: String = "", fran: Person, amne: String = "", datum: Date = .now, text: String,
                svarsvag: Svarsvag? = nil, meddelandeID: String = "", referenser: String = "", bilder: Int = 0, bilagor: Int = 0) {
        self.id = id
        self.trad = trad
        self.fran = fran
        self.amne = amne
        self.datum = datum
        self.text = text
        self.svarsvag = svarsvag ?? .person(fran)
        self.meddelandeID = meddelandeID
        self.referenser = referenser
        self.bilder = bilder
        self.bilagor = bilagor
    }

    /// Hela mejlet, delat i stycken som går att läsa upp ett i taget.
    public var stycken: [String] {
        let delar = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return delar.isEmpty ? ["Mejlet har ingen text."] : delar
    }

    /// Säger till om sådant som appen inte kan visa.
    public var bilagerad: String? {
        func antal(_ n: Int, _ en: String, _ flera: String) -> String { n == 1 ? en : "\(n) \(flera)" }
        var delar: [String] = []
        if bilder > 0 { delar.append(antal(bilder, "en bild", "bilder")) }
        if bilagor > 0 { delar.append(antal(bilagor, "en bifogad fil", "bifogade filer")) }
        return delar.isEmpty ? nil : "Mejlet har också \(delar.joined(separator: " och ")), som inte går att visa här."
    }
}

public struct Sammanfattning: Codable, Hashable, Sendable {
    public var stycken: [String]
    /// Mejlet liknar ett bedrägeri.
    public var varning: Bool
    public init(stycken: [String], varning: Bool = false) {
        self.stycken = stycken
        self.varning = varning
    }
}

/// Ett mejl som han har godkänt med Skicka.
public struct Utgaende: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var till: Person
    public var amne: String
    public var text: String
    public var trad: String
    public var svarPa: String
    public var referenser: String

    public init(id: UUID = UUID(), till: Person, amne: String, text: String, trad: String = "", svarPa: String = "", referenser: String = "") {
        self.id = id
        self.till = till
        self.amne = amne
        self.text = text
        self.trad = trad
        self.svarPa = svarPa
        self.referenser = referenser
    }
}

/// Det som kan gå fel, så som han behöver förstå det.
public enum Fel: Error, Equatable, Sendable {
    case ingetNat
    case utloggad
    /// Gmail är inte påslaget för appen hos Google.
    case gmailAvstangt
    /// Den som loggade in lät inte appen läsa mejlen.
    case gmailNekat
    case ai
    case mikrofon
    case finnsInte
    case annat(String)

    public init(_ error: any Error) {
        if let fel = error as? Fel { self = fel; return }
        let n = error as NSError
        self = n.domain == "NSURLErrorDomain" ? .ingetNat : .annat("\(n.domain) \(n.code)")
    }
}

public struct Installningar: Codable, Equatable, Sendable {
    public enum Lage: String, Codable, Sendable { case vanlig, stort, lyssna }
    /// Textens storlek i fyra steg, 0 till 3.
    public var steg = 0
    public var lage = Lage.vanlig
    public var ljus = false
    /// Uppläsningens fart, 0 är lugnast.
    public var takt = 1
    /// Ord som taligenkänningen hör fel, och vad han menar.
    public var larda: [String: String] = [:]
    public var mittNamn = ""
    public var hjalpNamn = ""
    public var hjalpNummer = ""
    /// Mejl som är äldre än så här räknas aldrig som nya.
    public var startpunkt: Date?
    public var klarMedKomIgang = false
    public init() {}
}
