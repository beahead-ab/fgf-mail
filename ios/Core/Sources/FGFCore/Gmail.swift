import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension Data {
    var base64url: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    init?(base64url s: String) {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/").replacingOccurrences(of: "=", with: "")
        t += String(repeating: "=", count: (4 - t.count % 4) % 4)
        self.init(base64Encoded: t)
    }
}

/// Inloggningen hos Google, utan server och utan hemlighet (OAuth med PKCE).
public struct GoogleInloggning: Sendable {
    public static let behorighet = "https://www.googleapis.com/auth/gmail.modify"
    public let klientID: String
    public let verifierare: String
    public let tillstand: String

    /// Ger nil om klient-id:t inte ser ut som ett id för en iOS-app.
    public init?(klientID: String, slump: Data, tillstand: Data) {
        let id = klientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.hasSuffix(".apps.googleusercontent.com"), slump.count >= 32 else { return nil }
        self.klientID = id
        verifierare = slump.base64url
        self.tillstand = tillstand.base64url
    }

    /// Adressen som Google skickar tillbaka till, samma id baklänges.
    public var schema: String { klientID.split(separator: ".").reversed().joined(separator: ".") }
    var retur: String { schema + ":/inloggad" }

    public func adress(utmaning: String) -> URL {
        var k = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        k.queryItems = [
            .init(name: "client_id", value: klientID), .init(name: "redirect_uri", value: retur), .init(name: "response_type", value: "code"),
            .init(name: "scope", value: Self.behorighet), .init(name: "code_challenge", value: utmaning), .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: tillstand), .init(name: "prompt", value: "consent"), .init(name: "access_type", value: "offline"), .init(name: "hl", value: "sv"),
        ]
        return k.url!
    }

    /// Byter svaret från Google mot en nyckel som appen kan spara.
    public func nyckel(ur svar: URL, transport: Transport = Nat.riktigt) async throws -> String {
        let delar = URLComponents(url: svar, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func v(_ n: String) -> String? { delar.first { $0.name == n }?.value }
        guard v("state") == tillstand, let kod = v("code") else { throw Fel.utloggad }
        let t = try await Self.token(["client_id": klientID, "code": kod, "code_verifier": verifierare, "grant_type": "authorization_code", "redirect_uri": retur], transport)
        guard let nyckel = t.refresh_token else { throw Fel.utloggad }
        return nyckel
    }

    struct Token: Decodable {
        var access_token: String
        var expires_in: Double?
        var refresh_token: String?
    }

    static func token(_ falt: [String: String], _ transport: Transport) async throws -> Token {
        let (data, kod) = try await transport(.formular("https://oauth2.googleapis.com/token", falt))
        if kod == 400 || kod == 401 { throw Fel.utloggad }
        guard kod == 200 else { throw Fel.annat("Google \(kod)") }
        return try JSONDecoder().decode(Token.self, from: data)
    }
}

/// Mejlen i Gmail, direkt från telefonen.
public actor Gmail: Brevlada {
    let klientID: String
    let nyckel: String
    let transport: Transport
    private var token: (varde: String, till: Date)?

    public init(klientID: String, nyckel: String, transport: @escaping Transport = Nat.riktigt) {
        self.klientID = klientID
        self.nyckel = nyckel
        self.transport = transport
    }

    private func aktuellToken(tvinga: Bool = false) async throws -> String {
        if !tvinga, let t = token, t.till > .now { return t.varde }
        let t = try await GoogleInloggning.token(["client_id": klientID, "refresh_token": nyckel, "grant_type": "refresh_token"], transport)
        token = (t.access_token, Date.now.addingTimeInterval((t.expires_in ?? 3600) - 120))
        return t.access_token
    }

    private func anropa(_ vag: String, _ fraga: [(String, String)] = [], skicka: [String: Any]? = nil) async throws -> Data {
        var k = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/" + vag)!
        if !fraga.isEmpty { k.queryItems = fraga.map { URLQueryItem(name: $0.0, value: $0.1) } }
        // Plustecken i en adress betyder annars mellanslag.
        k.percentEncodedQuery = k.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var f = URLRequest(url: k.url!, timeoutInterval: 30)
        if let skicka {
            f.httpMethod = "POST"
            f.setValue("application/json", forHTTPHeaderField: "Content-Type")
            f.httpBody = try JSONSerialization.data(withJSONObject: skicka)
        }
        var forsok = 0
        while true {
            f.setValue("Bearer " + (try await aktuellToken(tvinga: false)), forHTTPHeaderField: "Authorization")
            let (data, kod) = try await transport(f)
            switch kod {
            case 200..<300: return data
            case 401 where forsok == 0: _ = try await aktuellToken(tvinga: true)
            case 401: throw Fel.utloggad
            case 403 where ["accessNotConfigured", "SERVICE_DISABLED"].contains(where: String(decoding: data, as: UTF8.self).contains): throw Fel.gmailAvstangt
            case 403 where ["insufficientPermissions", "ACCESS_TOKEN_SCOPE_INSUFFICIENT"].contains(where: String(decoding: data, as: UTF8.self).contains): throw Fel.gmailNekat
            case 404: throw Fel.finnsInte
            // Ett utskick provas aldrig om här. Det gör utkorgen, som vet vad som redan är skickat.
            case 429 where forsok < 2 && skicka == nil, 500..<600 where forsok < 2 && skicka == nil:
                try await Task.sleep(for: .milliseconds(600 * (forsok + 1)))
            default: throw Fel.annat("Gmail \(kod)")
            }
            forsok += 1
        }
    }

    /// Förnamnet som står som avsändare i Gmail, så att ingen behöver skriva in det.
    public func fornamn() async -> String {
        struct Avsandare: Decodable { struct Rad: Decodable { var displayName: String?; var isPrimary: Bool? }; var sendAs: [Rad] }
        guard let d = try? await anropa("settings/sendAs"), let s = try? JSONDecoder().decode(Avsandare.self, from: d) else { return "" }
        let namn = s.sendAs.first { $0.isPrimary == true }?.displayName ?? ""
        return namn.contains("@") ? "" : String(namn.split(separator: " ").first ?? "")
    }

    // MARK: Hämta

    private struct Lista: Decodable { struct Rad: Decodable { var id: String }; var messages: [Rad]? }

    private func idn(_ fraga: [(String, String)]) async throws -> [String] {
        (try JSONDecoder().decode(Lista.self, from: await anropa("messages", fraga)).messages ?? []).map(\.id)
    }

    private func hamta(_ idn: [String]) async throws -> [Mejl] {
        var ut: [Int: Mejl] = [:]
        // Fem i taget, så att Google inte säger ifrån.
        for start in stride(from: 0, to: idn.count, by: 5) {
            try await withThrowingTaskGroup(of: (Int, Mejl?).self) { g in
                for i in start..<min(start + 5, idn.count) {
                    g.addTask {
                        do { return (i, GmailSvar.mejl(try await self.anropa("messages/\(idn[i])", [("format", "full")]))) }
                        catch Fel.finnsInte { return (i, nil) }
                    }
                }
                for try await (i, m) in g { ut[i] = m }
            }
        }
        return ut.sorted { $0.key < $1.key }.map(\.value)
    }

    public func nya(efter: Date) async throws -> [Mejl] {
        try await hamta(idn([("labelIds", "INBOX"), ("labelIds", "UNREAD"), ("q", "after:\(Int(efter.timeIntervalSince1970))"), ("maxResults", "20")]))
    }

    public func gamla() async throws -> [Mejl] {
        try await hamta(idn([("labelIds", "INBOX"), ("maxResults", "10")]))
    }

    public func sok(person: String, ord: String) async throws -> [Mejl] {
        func ren(_ s: String) -> String { Larande.ord(s).joined(separator: " ") }
        let p = ren(person), o = ren(ord)
        var q = "in:inbox"
        if !p.isEmpty { q += " from:(\(p))" }
        guard !p.isEmpty || !o.isEmpty else { return [] }
        let traffar = o.isEmpty ? [] : try await idn([("q", q + " " + o), ("maxResults", "5")])
        // Hittas inget på orden räcker det att personen stämmer.
        return try await hamta(traffar.isEmpty && !p.isEmpty ? idn([("q", q), ("maxResults", "5")]) : traffar)
    }

    public func markeraLast(_ id: String) async throws {
        _ = try await anropa("messages/\(id)/modify", skicka: ["removeLabelIds": ["UNREAD"]])
    }

    public func personer() async throws -> [Person] {
        let skickade = try await idn([("labelIds", "SENT"), ("maxResults", "50")])
        var ut: [Person] = []
        for start in stride(from: 0, to: skickade.count, by: 5) {
            try await withThrowingTaskGroup(of: [Person].self) { g in
                for id in skickade[start..<min(start + 5, skickade.count)] {
                    g.addTask {
                        do { return GmailSvar.mottagare(try await self.anropa("messages/\(id)", [("format", "metadata"), ("metadataHeaders", "To")])) }
                        catch Fel.finnsInte { return [] }
                    }
                }
                for try await p in g { ut += p }
            }
        }
        return Personer.ihop(ut)
    }

    // MARK: Skicka

    public func skapaUtkast(_ mejl: Utgaende) async throws -> String {
        var m: [String: Any] = ["raw": Data(Epost.ra(mejl).utf8).base64url]
        if !mejl.trad.isEmpty { m["threadId"] = mejl.trad }
        struct Utkast: Decodable { var id: String }
        return try JSONDecoder().decode(Utkast.self, from: await anropa("drafts", skicka: ["message": m])).id
    }

    public func skickaUtkast(_ id: String) async throws {
        _ = try await anropa("drafts/send", skicka: ["id": id])
    }
}

/// Gmails svar, översatta till appens egna mejl.
enum GmailSvar {
    struct Rubrik: Decodable { var name: String; var value: String }
    struct Kropp: Decodable { var data: String?; var size: Int? }
    struct Del: Decodable {
        var mimeType: String?
        var filename: String?
        var headers: [Rubrik]?
        var body: Kropp?
        var parts: [Del]?
    }
    struct Meddelande: Decodable { var id: String; var threadId: String?; var internalDate: String?; var payload: Del? }

    static func rubrik(_ d: Del?, _ namn: String) -> String {
        d?.headers?.first { $0.name.lowercased() == namn.lowercased() }?.value ?? ""
    }

    static func datum(_ m: Meddelande) -> Date { Date(timeIntervalSince1970: (Double(m.internalDate ?? "") ?? 0) / 1000) }

    static func mottagare(_ data: Data) -> [Person] {
        guard let m = try? JSONDecoder().decode(Meddelande.self, from: data) else { return [] }
        return Epost.adresser(rubrik(m.payload, "To")).map { Person(namn: $0.namn, adress: $0.adress, senast: datum(m)) }
    }

    static func mejl(_ data: Data) -> Mejl? {
        guard let m = try? JSONDecoder().decode(Meddelande.self, from: data), let p = m.payload else { return nil }
        var ren: [String] = [], html: [String] = [], bilder = 0, bilagor = 0
        func ga(_ d: Del) {
            if let delar = d.parts, !delar.isEmpty { delar.forEach(ga); return }
            let typ = d.mimeType ?? "text/plain", fil = d.filename ?? ""
            let lage = rubrik(d, "Content-Disposition").lowercased()
            if typ.hasPrefix("image/") {
                // Små inbäddade bilder är loggor och ikoner.
                if !lage.hasPrefix("inline") || (d.body?.size ?? 0) > 40_000 { bilder += 1 }
            } else if !fil.isEmpty { if !typ.contains("calendar"), !typ.contains("signature") { bilagor += 1 } }
            else if let t = d.body?.data.flatMap(Data.init(base64url:)) {
                if typ == "text/html" { html.append(Epost.text(t)) } else if typ == "text/plain" { ren.append(Epost.text(t)) }
            }
        }
        ga(p)
        let amne = Epost.avkoda(rubrik(p, "Subject"))
        let vidare = amne.range(of: #"^(fwd?|vb|vidare):"#, options: [.regularExpression, .caseInsensitive]) != nil
        var text = Epost.flytande(Epost.stada(ren.joined(separator: "\n"), vidarebefordrat: vidare))
        let avHTML = html.map { Epost.avHTML($0, vidarebefordrat: vidare) }.joined(separator: "\n")
        // Nyhetsbrev har ofta en textdel som bara säger att mejlet ska läsas i en webbläsare.
        if text.isEmpty || avHTML.count > text.count * 3 { text = avHTML.isEmpty ? text : avHTML }
        var fran = Epost.adresser(rubrik(p, "From")).first ?? Person(namn: "Okänd avsändare", adress: "")
        fran.senast = datum(m)
        return Mejl(id: m.id, trad: m.threadId ?? "", fran: fran, amne: amne, datum: datum(m), text: text,
                    svarsvag: fran.adress.isEmpty ? .garInte : Epost.svarsvag(fran: fran, svaraTill: rubrik(p, "Reply-To"), listID: rubrik(p, "List-ID"), listPost: rubrik(p, "List-Post")),
                    meddelandeID: rubrik(p, "Message-ID"), referenser: rubrik(p, "References"), bilder: bilder, bilagor: bilagor)
    }
}
