import Foundation

/// Läser och skriver mejl så som Gmail vill ha dem.
public enum Epost {
    // MARK: Adresser

    public static func adresser(_ rad: String) -> [Person] {
        var delar: [String] = [], cur = "", citat = false, vinkel = false
        for c in rad {
            if c == "\"" { citat.toggle() }
            if !citat { if c == "<" { vinkel = true } else if c == ">" { vinkel = false } }
            if c == ",", !citat, !vinkel { delar.append(cur); cur = "" } else { cur.append(c) }
        }
        delar.append(cur)
        return delar.compactMap { del in
            let d = del.trimmingCharacters(in: .whitespacesAndNewlines)
            if let a = d.lastIndex(of: "<"), let b = d.lastIndex(of: ">"), a < b {
                let adress = String(d[d.index(after: a)..<b]).trimmingCharacters(in: .whitespaces)
                guard adress.contains("@") else { return nil }
                let namn = avkoda(d[..<a].trimmingCharacters(in: CharacterSet(charactersIn: " \"'\t")))
                return Person(namn: vandNamn(namn), adress: adress)
            }
            return d.contains("@") && !d.contains(" ") ? Person(namn: "", adress: d) : nil
        }
    }

    /// "Berg, Anders" blir "Anders Berg".
    static func vandNamn(_ namn: String) -> String {
        let d = namn.components(separatedBy: ", ")
        return d.count == 2 && !d[0].contains(" ") && !d[1].contains(" ") ? "\(d[1]) \(d[0])" : namn
    }

    /// Avkodar namn och ämnen på formen =?utf-8?B?...?=.
    static func avkoda(_ s: String) -> String {
        guard s.contains("=?") else { return s }
        var ut = "", kvar = s[...], forraKodat = false
        while let m = kvar.range(of: #"=\?[^?]+\?[BbQq]\?[^?]*\?="#, options: .regularExpression) {
            let fore = kvar[..<m.lowerBound]
            if !(forraKodat && fore.allSatisfy(\.isWhitespace)) { ut += fore }
            let d = kvar[m].dropFirst(2).dropLast(2).split(separator: "?", omittingEmptySubsequences: false).map(String.init)
            var data = Data()
            if d[1].uppercased() == "B" { data = Data(base64Encoded: d[2]) ?? Data() } else {
                let b = Array(d[2].utf8)
                var i = 0
                while i < b.count {
                    if b[i] == 61, i + 2 < b.count, let v = UInt8(String(decoding: b[i + 1...i + 2], as: UTF8.self), radix: 16) { data.append(v); i += 3 } else { data.append(b[i] == 95 ? 32 : b[i]); i += 1 }
                }
            }
            ut += text(data)
            forraKodat = true
            kvar = kvar[m.upperBound...]
        }
        return ut + kvar
    }

    static func text(_ data: Data) -> String {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    // MARK: Text

    /// Ett vidarebefordrat mejl behåller det citerade, för det är själva innehållet.
    public static func avHTML(_ html: String, vidarebefordrat: Bool = false) -> String {
        var t = html
        func byt(_ m: String, _ till: String) { t = t.replacingOccurrences(of: m, with: till, options: [.regularExpression, .caseInsensitive]) }
        byt(#"<!--[\s\S]*?-->"#, "")
        byt(#"<(style|script|head|title)\b[\s\S]*?</\1\s*>"#, "")
        // Dolda förhandstexter som nyhetsbrev lägger överst.
        byt(#"<(div|span|p)\b[^>]*display\s*:\s*none[^>]*>[^<]*</\1\s*>"#, "")
        if !vidarebefordrat {
            byt(#"<blockquote\b[^>]*type="?cite[\s\S]*</blockquote\s*>"#, "")
            byt(#"<div\b[^>]*class="[^"]*gmail_quote[\s\S]*$"#, "")
        }
        byt(#"\s+"#, " ")
        byt(#"<(br|/p|/div|/li|/tr|/h[1-6]|/table)\b[^>]*>"#, "\n")
        byt(#"</t[dh]\s*>"#, " ")
        byt(#"<[^>]+>"#, "")
        return stada(entiteter(t), vidarebefordrat: vidarebefordrat)
    }

    static func entiteter(_ s: String) -> String {
        let namn = ["nbsp": " ", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "aring": "å", "auml": "ä", "ouml": "ö", "Aring": "Å", "Auml": "Ä", "Ouml": "Ö", "eacute": "é", "ndash": "–", "mdash": "–", "hellip": "…", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "bull": "•", "euro": "€", "zwnj": "", "zwj": "", "shy": "", "copy": "©"]
        var ut = "", kvar = s[...]
        while let m = kvar.range(of: #"&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[A-Za-z]{2,8});"#, options: .regularExpression) {
            ut += kvar[..<m.lowerBound]
            let k = kvar[m].dropFirst().dropLast()
            if k.hasPrefix("#") {
                let hex = k.dropFirst().first.map { "xX".contains($0) } ?? false
                let v = UInt32(k.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10)
                if let u = v.flatMap(Unicode.Scalar.init) { ut.unicodeScalars.append(u) }
            } else { ut += namn[String(k)] ?? String(kvar[m]) }
            kvar = kvar[m.upperBound...]
        }
        return ut + kvar
    }

    /// Tar bort osynliga tecken, långa länkar och citerade äldre mejl.
    public static func stada(_ text: String, vidarebefordrat: Bool = false) -> String {
        let osynliga: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0x2060, 0xFEFF, 0x00AD, 0x034F]
        var s = String(String.UnicodeScalarView(text.unicodeScalars.filter { !osynliga.contains($0.value) }))
        s = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{00A0}", with: " ")
        s = s.replacingOccurrences(of: #"[<(\[]?https?://[^\s>)\]]+[>)\]]?"#, with: "", options: .regularExpression)
        var rader: [String] = []
        for r in s.components(separatedBy: "\n") {
            let rad = r.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if !vidarebefordrat, arCitatstart(rad), !rader.allSatisfy(\.isEmpty) { break }
            if !vidarebefordrat, rad.hasPrefix(">") { continue }
            // Långa streck och liknande är utsmyckning.
            if !rad.isEmpty, !rad.contains(where: { $0.isLetter || $0.isNumber }) { continue }
            if rad.isEmpty, rader.last?.isEmpty ?? true { continue }
            rader.append(rad)
        }
        while rader.last?.isEmpty == true { rader.removeLast() }
        return rader.joined(separator: "\n")
    }

    static func arCitatstart(_ rad: String) -> Bool {
        rad.range(of: #"^(Den .{5,120} skrev( .{0,80})?:|On .{5,120} wrote:|-{2,} ?(Ursprungligt meddelande|Original Message) ?-{2,}|Från: .+@.+)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Slår ihop rader som bara är brutna för att vara korta, så att uppläsningen inte hackar.
    static func flytande(_ text: String) -> String {
        text.components(separatedBy: "\n\n").map { stycke in
            let rader = stycke.components(separatedBy: "\n")
            guard rader.count > 1, rader.dropLast().allSatisfy({ $0.count > 55 }) else { return stycke }
            return rader.joined(separator: " ")
        }.joined(separator: "\n")
    }

    // MARK: Svar

    public static func svarsvag(fran: Person, svaraTill: String, listID: String, listPost: String) -> Svarsvag {
        let mal = adresser(svaraTill).first ?? fran
        let person = Person(namn: mal.namn.isEmpty ? fran.namn : mal.namn, adress: mal.adress, senast: fran.senast)
        if mal.adress.range(of: #"(no|not|ingen|inget|ej)[-_.]?(reply|svar|svara)"#, options: [.regularExpression, .caseInsensitive]) != nil { return .garInte }
        if !listID.isEmpty, listPost.lowercased().contains(mal.adress.lowercased()) { return .lista(person) }
        return .person(person)
    }

    /// Mejlet i det format som Gmail skickar. Radbrytningar i rubriker tas bort, så att inget extra kan smyga in.
    public static func ra(_ m: Utgaende) -> String {
        func ren(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value >= 32 && $0.value != 127 })) }
        var rader = ["To: " + (m.till.namn.isEmpty ? ren(m.till.adress) : "\(kodat(ren(m.till.namn))) <\(ren(m.till.adress))>"), "Subject: " + kodat(ren(m.amne))]
        if !m.svarPa.isEmpty {
            rader.append("In-Reply-To: " + ren(m.svarPa))
            rader.append("References: " + ren([m.referenser, m.svarPa].filter { !$0.isEmpty }.joined(separator: " ")))
        }
        rader += ["MIME-Version: 1.0", "Content-Type: text/plain; charset=utf-8", "Content-Transfer-Encoding: base64", ""]
        let b = Data(m.text.utf8).base64EncodedString()
        rader += stride(from: 0, to: b.count, by: 76).map { String(b.dropFirst($0).prefix(76)) }
        return rader.joined(separator: "\r\n") + "\r\n"
    }

    static func kodat(_ s: String) -> String {
        if s.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == " ") }) { return s }
        var delar: [String] = [], cur = ""
        for c in s {
            if (cur + String(c)).utf8.count > 42 { delar.append(cur); cur = "" }
            cur.append(c)
        }
        delar.append(cur)
        return delar.map { "=?UTF-8?B?\(Data($0.utf8).base64EncodedString())?=" }.joined(separator: "\r\n ")
    }

    /// Ämnet till ett nytt mejl: början av det han skrev.
    public static func amne(_ text: String) -> String {
        let forsta = text.split(whereSeparator: { ".!?\n".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        guard forsta.count > 50 else { return forsta.isEmpty ? "Hej" : forsta }
        var ut = ""
        for ord in forsta.split(separator: " ") where ut.count + ord.count < 48 { ut += (ut.isEmpty ? "" : " ") + ord }
        return ut + " …"
    }

    public static func svarsamne(_ a: String) -> String {
        a.range(of: #"^(re|sv):"#, options: [.regularExpression, .caseInsensitive]) != nil ? a : "Sv: " + a
    }

    /// Sätter ihop hälsning, text och namn. Appen gör det själv, så att AI:n aldrig hittar på ett namn.
    public static func brev(till: Person, text: String, avslut: String, namn: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hej = till.namn.isEmpty ? "Hej!" : "Hej \(till.fornamn)!"
        let slut = avslut.isEmpty ? "Hälsningar" : avslut.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!\n"))
        return [hej, t, namn.isEmpty ? slut : "\(slut), \(namn)"].joined(separator: "\n\n")
    }

    /// Stor bokstav i början och punkt på slutet, för det han har skrivit på tangentbordet.
    public static func snygga(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let f = t.first, let l = t.last else { return "" }
        return f.uppercased() + t.dropFirst() + (".!?".contains(l) ? "" : ".")
    }
}
