import Foundation

/// En kort bit av ett stycke, för jättestor text.
public struct Bit: Equatable, Sendable {
    public var text: String
    /// Var biten börjar i stycket, räknat i UTF-16 som uppläsningen gör.
    public var start: Int
}

public enum Textbitar {
    /// Delar ett stycke i bitar på några få ord, helst vid skiljetecken.
    public static func dela(_ text: String) -> [Bit] {
        var ut: [Bit] = []
        var del: [(String, Int)] = []
        var at = 0
        func tom() {
            let langd = del.map(\.0.count).reduce(0, +) + max(0, del.count - 1)
            guard langd > 0 else { return }
            let antal = Int((Double(langd) / 26).rounded(.up))
            let tak = langd / antal + 4
            var cur = "", start = 0
            for (j, (ord, plats)) in del.enumerated() {
                let sistaKorta = j == del.count - 1 && ord.count < 5
                if !cur.isEmpty, !sistaKorta, cur.count + 1 + ord.count > tak {
                    ut.append(Bit(text: cur, start: start))
                    cur = ""
                }
                if cur.isEmpty { start = plats; cur = ord } else { cur += " " + ord }
            }
            ut.append(Bit(text: cur, start: start))
            del = []
        }
        for ord in text.split(separator: " ", omittingEmptySubsequences: false) {
            if !ord.isEmpty {
                del.append((String(ord), at))
                if let sista = ord.last, ".!?,".contains(sista) { tom() }
            }
            at += ord.utf16.count + 1
        }
        tom()
        return ut.isEmpty ? [Bit(text: text, start: 0)] : ut
    }

    /// Vilken bit som läses när uppläsningen har kommit till `plats`.
    public static func nummer(_ bitar: [Bit], plats: Int) -> Int {
        bitar.lastIndex { $0.start <= plats } ?? 0
    }
}

public enum Siffror {
    static func tal(_ text: String) -> Set<String> {
        Set(text.split { !($0.isASCII && $0.isNumber) }.map { s in
            let utanNollor = s.drop { $0 == "0" }
            return utanNollor.isEmpty ? "0" : String(utanNollor)
        })
    }

    /// Tal som mejlet kan ha med bokstäver. Platsen i listan är talet.
    private static let taord = ["noll", "ett", "två", "tre", "fyra", "fem", "sex", "sju", "åtta", "nio", "tio", "elva", "tolv", "tretton", "fjorton", "femton", "sexton", "sjutton", "arton", "nitton", "tjugo"]

    /// Tal som står i sammanfattningen men inte i mejlet. De är fel, eller åtminstone osäkra.
    public static func okanda(i text: String, kalla: String) -> [String] {
        // Ett tal med mellanrum, som 1 500, kan skrivas ihop.
        let ihop = kalla.replacingOccurrences(of: #"(?<=\d)[ \u00A0\u202F.](?=\d{3}(?!\d))"#, with: "", options: .regularExpression)
        var kanda = tal(kalla).union(tal(ihop))
        for ord in Larande.ord(kalla.lowercased()) { if let n = taord.firstIndex(of: ord) { kanda.insert(String(n)) } }
        return tal(text).subtracting(kanda).sorted()
    }
}

/// Det han säger så ofta att ingen AI behövs för att förstå det.
public enum Snabbkommando {
    public static func tolka(_ text: String) -> Tolkning.Handling? {
        let t = Larande.ord(text.lowercased()).joined(separator: " ")
        switch t {
        case "nästa", "nästa mejl", "vidare", "gå vidare": return .nasta
        case "hem", "gå hem", "start": return .hem
        case "läs igen", "en gång till", "igen", "om igen": return .lasIgen
        case "läs allt", "läs hela", "hela mejlet", "läs hela mejlet": return .lasAllt
        case "större", "större text", "större bokstäver": return .storre
        case "mindre", "mindre text", "mindre bokstäver": return .mindre
        case "öva", "jag vill öva", "kom igång": return .ova
        default: return nil
        }
    }
}

public enum Larande {
    static func ord(_ text: String) -> [String] {
        text.split { !($0.isLetter || $0.isNumber || $0 == "-") }.map(String.init)
    }

    /// Jämför det han skulle säga med det som hördes. Bara namn lärs in, så att vanliga ord aldrig byts ut.
    public static func jamfor(sagt: String, hort: String) -> [String: String] {
        let a = ord(sagt), b = ord(hort)
        guard a.count == b.count else { return [:] }
        let skiljer = zip(a, b).filter { $0.lowercased() != $1.lowercased() }
        // Skiljer det mesta hörde den något helt annat, och då finns inget att lära.
        guard skiljer.count * 2 <= a.count else { return [:] }
        var ut: [String: String] = [:]
        for (ratt, fel) in skiljer where ratt.first?.isUppercase == true && fel.count > 2 { ut[fel.lowercased()] = ratt }
        return ut
    }

    public static func ratta(_ text: String, med larda: [String: String]) -> String {
        guard !larda.isEmpty else { return text }
        var ut = "", ordet = ""
        func lagg() {
            ut += larda[ordet.lowercased()] ?? ordet
            ordet = ""
        }
        for c in text {
            if c.isLetter || c.isNumber || c == "-" { ordet.append(c) } else { lagg(); ut.append(c) }
        }
        lagg()
        return ut
    }
}

public enum Personer {
    static func enkel(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "é", with: "e").replacingOccurrences(of: "w", with: "v")
            .replacingOccurrences(of: "ck", with: "k").replacingOccurrences(of: "ph", with: "f").replacingOccurrences(of: "th", with: "t")
    }

    static func avstand(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
        var rad = Array(0...b.count)
        for i in 1...a.count {
            var forra = rad[0]
            rad[0] = i
            for j in 1...b.count {
                let kvar = rad[j]
                rad[j] = min(rad[j] + 1, rad[j - 1] + 1, forra + (a[i - 1] == b[j - 1] ? 0 : 1))
                forra = kvar
            }
        }
        return rad[b.count]
    }

    /// Hittar personer i det han sa, till exempel "till Anders". De han har mejlat senast kommer först.
    public static func hitta(_ sagt: String, bland alla: [Person]) -> [Person] {
        let fyll: Set<String> = ["till", "jag", "vill", "skriva", "mejla", "mejl", "ett", "en", "åt", "det", "är", "den", "nytt", "hej", "öh", "eh", "och", "ska", "skicka", "min", "ja"]
        let sokt = Larande.ord(sagt).map(enkel).filter { !fyll.contains($0) }
        guard !sokt.isEmpty else { return [] }
        let poang: [(Person, Int)] = alla.compactMap { p in
            let delar = Larande.ord(p.visning).map(enkel)
            var summa = 0
            for s in sokt {
                if delar.contains(s) { summa += 3 }
                else if delar.contains(where: { s == $0 + "s" }) { summa += 3 }
                else if s.count > 3, delar.contains(where: { $0.count > 3 && avstand($0, s) == 1 }) { summa += 1 }
            }
            return summa > 0 ? (p, summa) : nil
        }
        guard let bast = poang.map(\.1).max() else { return [] }
        return poang.filter { $0.1 == bast }.map(\.0).sorted(by: ordning)
    }

    static func ordning(_ a: Person, _ b: Person) -> Bool {
        switch (a.senast, b.senast) {
        case let (x?, y?) where x != y: return x > y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a.visning < b.visning
        }
    }

    /// Slår ihop mejlhistoriken med telefonens kontakter. Samma adress blir en person.
    public static func ihop(_ listor: [Person]...) -> [Person] {
        var ut: [String: Person] = [:]
        for p in listor.joined() {
            let nyckel = p.adress.lowercased()
            guard var gammal = ut[nyckel] else { ut[nyckel] = p; continue }
            if gammal.namn.isEmpty || gammal.namn.contains("@") { gammal.namn = p.namn }
            gammal.senast = [gammal.senast, p.senast].compactMap { $0 }.max()
            ut[nyckel] = gammal
        }
        return ut.values.sorted(by: ordning)
    }

    /// En mening som skiljer personen från andra med samma namn.
    public static func beskriv(_ p: Person, nu: Date = .now) -> String {
        guard let d = p.senast else { return "\(p.visning) finns bland dina kontakter." }
        let dagar = Int(nu.timeIntervalSince(d) / 86_400)
        let nar = dagar < 1 ? "nyligen" : dagar < 7 ? "den här veckan" : dagar < 14 ? "förra veckan" : dagar < 60 ? "för några veckor sedan" : "för länge sedan"
        return "\(p.visning) hade du kontakt med \(nar)."
    }
}

/// Samlar det som hörs. Taligenkänningen börjar ibland om efter en paus, och då får det tidigare inte försvinna.
public struct Talsamlare: Sendable {
    private var klart: [String] = []
    private var nu = ""
    public init() {}

    public mutating func hittills(_ t: String) {
        let forra = Larande.ord(nu.lowercased()), ny = Larande.ord(t.lowercased())
        if forra.count >= 3, ny.count * 2 <= forra.count, ny.first != forra.first { nyttStycke() }
        nu = t
    }

    public mutating func nyttStycke() {
        if !nu.isEmpty { klart.append(nu) }
        nu = ""
    }

    public var text: String { (klart + [nu]).filter { !$0.isEmpty }.joined(separator: " ") }
}
