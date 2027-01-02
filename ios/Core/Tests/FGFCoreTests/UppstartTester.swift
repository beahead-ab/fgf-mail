import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import FGFCore

@Suite struct UppstartTester {
    @Test func enSakITaget() {
        #expect(Uppstart.nasta(mejl: false, hjalpen: true, ring: true) == .mejl)
        #expect(Uppstart.nasta(mejl: true, hjalpen: false, ring: true) == .hjalpen)
        #expect(Uppstart.nasta(mejl: true, hjalpen: true, ring: false) == .ring)
        #expect(Uppstart.nasta(mejl: true, hjalpen: true, ring: true) == .lov)
    }

    @Test func gmailSagerNej() async {
        for (svar, fel) in [
            (#"{"error":{"errors":[{"reason":"accessNotConfigured"}]}}"#, Fel.gmailAvstangt),
            (#"{"error":{"errors":[{"reason":"insufficientPermissions"}]}}"#, .gmailNekat),
            (#"{"error":{"status":"PERMISSION_DENIED"}}"#, .annat("Gmail 403")),
        ] {
            let nat = Skenat { f, _ in f.url!.host == "oauth2.googleapis.com" ? (#"{"access_token":"a","expires_in":3600}"#, 200) : (svar, 403) }
            await #expect(throws: fel) { try await Gmail(klientID: "k", nyckel: "n", transport: nat.transport).sok(person: "", ord: "hej") }
        }
    }

    @Test func rutanFranDatorn() throws {
        let f = try #require(Forberedelse(URL(string: "fgfmail://forbered?openai=sk-prov&namn=Eva%20Ek&nummer=%2B46%2070-123")!))
        #expect(f.openAI == "sk-prov" && f.hjalpNamn == "Eva Ek" && f.hjalpNummer == "+46 70-123")
        for fel in ["fgfmail://forbered", "fgfmail://annat?openai=sk-1", "https://forbered?openai=sk-1", "fgfmail://forbered?openai=hej", "fgfmail://forbered?nummer=070;x"] {
            #expect(Forberedelse(URL(string: fel)!) == nil, "\(fel)")
        }
    }
}

@Suite struct ChatGPTTester {
    static let inloggning = ChatGPTInloggning(port: 1455, enhet: "urn:uuid:1", slump: { Data(repeating: 7, count: 32) })
    static func idToken(_ engang: String) -> String {
        "x." + Data(#"{"aud":"oaiapp_1","nonce":"\#(engang)","exp":4000000000}"#.utf8).base64url + ".y"
    }

    @Test func inloggningen() async throws {
        let i = Self.inloggning
        let a = i.adress(utmaning: "u").absoluteString
        #expect(a.contains("client_id=dynamic_agent_client") && a.contains("redirect_uri=http://127.0.0.1:1455/auth/callback") && a.contains("code_challenge=u"))
        func svar(_ s: String) -> URL { URL(string: "http://127.0.0.1/auth/callback?code=k&client_id=oaiapp_1&state=\(s)")! }
        await #expect(throws: Fel.utloggad) { try await i.konto(ur: svar("annan")) }
        func med(_ omrade: String, _ engang: String) -> Transport {
            { f in
                let b = String(decoding: f.httpBody!, as: UTF8.self)
                #expect(b.contains("client_id=oaiapp_1") && b.contains("redirect_uri=http%3A%2F%2F127.0.0.1%3A1455%2Fauth%2Fcallback"))
                return (Data(#"{"access_token":"a","refresh_token":"r","expires_in":3600,"scope":"\#(omrade)","id_token":"\#(Self.idToken(engang))"}"#.utf8), 200)
            }
        }
        let k = try await i.konto(ur: svar(i.tillstand), transport: med("openid chatgpt.tokens.use.direct", i.engang))
        #expect(k == ChatGPTKonto(klient: "oaiapp_1", enhet: "urn:uuid:1", fornya: "r"))
        await #expect(throws: Fel.ai) { try await i.konto(ur: svar(i.tillstand), transport: med("openid", i.engang)) }
        await #expect(throws: Fel.utloggad) { try await i.konto(ur: svar(i.tillstand), transport: med("chatgpt.tokens.use.direct", "annan")) }
    }

    @Test func nyckelnFornyasEnGangOchSparas() async throws {
        let nat = Skenat { f, n in
            switch f.url!.path {
            case "/api/accounts/oauth/token": (#"{"access_token":"a\#(n)","refresh_token":"r\#(n)","expires_in":3600}"#, 200)
            case "/v1/models": (#"{"models":[{"slug":"stor","visibility":"list"},{"slug":"gpt-7-luna","visibility":"list"},{"slug":"gpt-6-luna","visibility":"hide"}]}"#, 200)
            default: (OpenAITester.svar(#"{"text":"Hej.","avslut":""}"#), 200)
            }
        }
        let sparat = MinnesLager()
        let konto = ChatGPTNyckel(.init(klient: "oaiapp_1", enhet: "e", fornya: "r0"), transport: nat.transport) { sparat.spara($0, "konto") }
        let ai = OpenAI(konto: konto, transport: nat.transport)
        async let ett = ai.renskriv("hej", svarPa: nil)
        async let tva = ai.renskriv("hej", svarPa: nil)
        _ = try await (ett, tva)
        #expect(nat.fragor.filter { $0.url!.path.hasSuffix("/token") }.count == 1)
        #expect(sparat.hamta(ChatGPTKonto.self, "konto")?.fornya == "r1")
        let f = try #require(nat.fragor.last { $0.url!.path == "/v1/responses" })
        #expect(f.value(forHTTPHeaderField: "Authorization") == "Bearer a1")
        #expect(String(decoding: f.httpBody!, as: UTF8.self).contains("gpt-7-luna"))
    }

    @Test func avbrutetSvarBlirFel() {
        #expect(OpenAI.text(ur: Data(#"data: {"type":"response.output_text.done","text":"{}"}"#.utf8)) == nil)
    }

    @Test func utloggadSagsTill() async {
        let nat = Skenat { _, _ in (#"{"error":"invalid_grant"}"#, 400) }
        let ai = OpenAI(konto: ChatGPTNyckel(.init(klient: "k", enhet: "e", fornya: "r"), transport: nat.transport) { _ in }, transport: nat.transport)
        await #expect(throws: Fel.utloggad) { try await ai.renskriv("hej", svarPa: nil) }
    }

    #if canImport(Network)
    /// Körs på Mac, där samma nätverksdel finns som i telefonen.
    @Test func slinganTarEmotSvaret() async throws {
        let s = try Slinga()
        let port = try await s.starta()
        let (_, annat) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/favicon.ico")!)
        #expect((annat as? HTTPURLResponse)?.statusCode == 404)
        async let svar = s.svar()
        let (sida, _) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/auth/callback?code=k&state=t%2B")!)
        #expect(String(decoding: sida, as: UTF8.self).contains("Klart"))
        #expect(try await svar.query(percentEncoded: true) == "code=k&state=t%2B")
    }
    #endif
}
