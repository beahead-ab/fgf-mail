import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Det som sparas om ett ChatGPT-konto som appen får använda. Ligger i nyckelringen.
public struct ChatGPTKonto: Codable, Equatable, Sendable {
    /// Id:t som OpenAI gav just den här appen på just den här enheten.
    public var klient: String
    public var enhet: String
    /// Byts varje gång den används.
    public var fornya: String
}

/// Inloggningen med ChatGPT. Mejlen sammanfattas då med användarens eget abonnemang, utan nyckel.
/// Beskrivs på https://developers.openai.com/siwc/token-sharing-open-source
public struct ChatGPTInloggning: Sendable {
    static let omrade = ["openid", "profile", "email", "offline_access", "resource.invoke", "chatgpt.tokens.use.direct"]
    static let resurs = "https://api.openai.com/v1"
    public static let vag = "/auth/callback"
    public let verifierare: String
    let tillstand: String
    let engang: String
    let enhet: String
    let retur: String

    /// `port` är den som appen lyssnar på i den egna enheten medan inloggningen pågår.
    public init(port: UInt16, enhet: String, slump: () -> Data) {
        verifierare = slump().base64url
        tillstand = slump().base64url
        engang = slump().base64url
        self.enhet = enhet
        retur = "http://127.0.0.1:\(port)" + Self.vag
    }

    public func adress(utmaning: String) -> URL {
        var k = URLComponents(string: "https://auth.openai.com/api/accounts/authorize")!
        k.queryItems = [
            .init(name: "client_id", value: "dynamic_agent_client"), .init(name: "agent_name_hint", value: "FGF Mail"), .init(name: "ext_agent_host_id", value: enhet),
            .init(name: "response_type", value: "code"), .init(name: "redirect_uri", value: retur), .init(name: "scope", value: Self.omrade.joined(separator: " ")),
            .init(name: "resource", value: Self.resurs), .init(name: "state", value: tillstand), .init(name: "nonce", value: engang),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "code_challenge", value: utmaning),
        ]
        return k.url!
    }

    struct Token: Decodable {
        var access_token: String
        var expires_in: Double?
        var refresh_token: String?
        var scope: String?
        var id_token: String?
    }

    public func konto(ur svar: URL, transport: Transport = Nat.riktigt) async throws -> ChatGPTKonto {
        let delar = URLComponents(url: svar, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func v(_ n: String) -> String? { delar.first { $0.name == n }?.value }
        guard v("state") == tillstand, let kod = v("code"), let klient = v("client_id"), klient != "dynamic_agent_client" else { throw Fel.utloggad }
        let t = try await Self.token(["grant_type": "authorization_code", "client_id": klient, "code": kod, "code_verifier": verifierare, "redirect_uri": retur, "resource": Self.resurs], transport)
        guard let fornya = t.refresh_token, let id = t.id_token, galler(id, klient: klient) else { throw Fel.utloggad }
        // Inloggad, men utan lov att använda abonnemanget.
        guard (t.scope ?? v("scope") ?? "").split(whereSeparator: { $0 == " " || $0 == "+" }).contains("chatgpt.tokens.use.direct") else { throw Fel.ai }
        return ChatGPTKonto(klient: klient, enhet: enhet, fornya: fornya)
    }

    /// Identiteten används inte till något. Den kommer direkt från OpenAI över TLS, så det räcker att se att den hör till den här inloggningen.
    private func galler(_ token: String, klient: String) -> Bool {
        let d = token.split(separator: ".")
        guard d.count == 3, let data = Data(base64url: String(d[1])), let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        let mottagare = (j["aud"] as? [String]) ?? [(j["aud"] as? String) ?? ""]
        return j["nonce"] as? String == engang && mottagare.contains(klient) && (j["exp"] as? Double ?? 0) > Date.now.timeIntervalSince1970
    }

    static func token(_ falt: [String: String], _ transport: Transport) async throws -> Token {
        let (data, kod) = try await transport(.formular("https://auth.openai.com/api/accounts/oauth/token", falt))
        if kod == 400 || kod == 401 { throw Fel.utloggad }
        guard kod == 200, let t = try? JSONDecoder().decode(Token.self, from: data) else { throw Fel.ai }
        return t
    }
}

/// Håller inloggningen med ChatGPT vid liv.
public actor ChatGPTNyckel {
    private var konto: ChatGPTKonto
    private let spara: @Sendable (ChatGPTKonto) -> Void
    private let transport: Transport
    private var token: (varde: String, till: Date)?
    private var pagar: Task<String, any Error>?
    private var modell: String?

    /// `spara` kallas varje gång OpenAI byter ut det som förnyar inloggningen.
    public init(_ konto: ChatGPTKonto, transport: @escaping Transport = Nat.riktigt, spara: @escaping @Sendable (ChatGPTKonto) -> Void) {
        self.konto = konto
        self.spara = spara
        self.transport = transport
    }

    func aktuell(tvinga: Bool = false) async throws -> String {
        if !tvinga, let t = token, t.till > .now { return t.varde }
        // Två förnyelser samtidigt skulle göra den ena ogiltig.
        if let pagar { return try await pagar.value }
        let jobb = Task { try await fornya() }
        pagar = jobb
        defer { pagar = nil }
        return try await jobb.value
    }

    private func fornya() async throws -> String {
        let t = try await ChatGPTInloggning.token(["grant_type": "refresh_token", "client_id": konto.klient, "refresh_token": konto.fornya, "resource": ChatGPTInloggning.resurs], transport)
        if let ny = t.refresh_token {
            konto.fornya = ny
            spara(konto)
        }
        token = (t.access_token, Date.now.addingTimeInterval((t.expires_in ?? 3600) - 120))
        return t.access_token
    }

    private struct Modeller: Decodable { struct Rad: Decodable { var slug: String; var visibility: String? }; var models: [Rad] }

    /// Abonnemanget har en egen lista med modeller. Den minsta räcker gott.
    func valdModell() async throws -> String {
        if let modell { return modell }
        var f = URLRequest(url: URL(string: "https://api.openai.com/v1/models")!, timeoutInterval: 30)
        f.setValue("Bearer " + (try await aktuell()), forHTTPHeaderField: "Authorization")
        let (data, kod) = try await transport(f)
        let namn = kod == 200 ? ((try? JSONDecoder().decode(Modeller.self, from: data).models) ?? []).filter { $0.visibility == "list" }.map(\.slug) : []
        guard let vald = namn.first(where: { $0 == OpenAI.modell }) ?? namn.first(where: { $0.contains("luna") }) ?? namn.first(where: { $0.contains("mini") }) ?? namn.last else { return OpenAI.modell }
        modell = vald
        return vald
    }
}

extension URLRequest {
    static func formular(_ adress: String, _ falt: [String: String]) -> URLRequest {
        var f = URLRequest(url: URL(string: adress)!, timeoutInterval: 30)
        f.httpMethod = "POST"
        f.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var ok = CharacterSet.alphanumerics
        ok.insert(charactersIn: "-._~")
        f.httpBody = Data(falt.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: ok) ?? "")" }.joined(separator: "&").utf8)
        return f
    }
}
