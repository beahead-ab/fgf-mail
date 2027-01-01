import Foundation
import Testing
@testable import FGFCore

@Suite struct TextTester {
    @Test func bitarTackerHelaTexten() {
        let t = "Vårmötet är lördag 13 mars klockan 11 i Folkets hus. Du behöver anmäla dig före 1 mars."
        let b = Textbitar.dela(t)
        #expect(b.map(\.text).joined(separator: " ") == t)
        #expect(b.allSatisfy { $0.text.count <= 34 })
        for x in b { #expect(String(t.utf16.dropFirst(x.start).prefix(x.text.utf16.count)) == x.text) }
        #expect(Textbitar.nummer(b, plats: 0) == 0)
        #expect(Textbitar.nummer(b, plats: b[1].start + 2) == 1)
        #expect(Textbitar.dela("").count == 1)
    }

    @Test func siffrorSomInteStarIMejlet() {
        #expect(Siffror.okanda(i: "Mötet är den 13 klockan 11.", kalla: "13/3 kl. 11.00").isEmpty)
        #expect(Siffror.okanda(i: "Det kostar 1500 kronor.", kalla: "Pris: 1 500 kr").isEmpty)
        #expect(Siffror.okanda(i: "Mötet är klockan 7.", kalla: "Mötet är 07:00").isEmpty)
        #expect(Siffror.okanda(i: "Söndag klockan 5.", kalla: "På söndag klockan fem.").isEmpty)
        #expect(Siffror.okanda(i: "Betala 190 kronor.", kalla: "Betala 19 kr") == ["190"])
    }

    @Test func larBaraNamn() {
        #expect(Larande.jamfor(sagt: "Bosse följer med och fiskar.", hort: "Basse följer med och fiskar") == ["basse": "Bosse"])
        #expect(Larande.jamfor(sagt: "Bosse följer med och fiskar.", hort: "Bosse följer med å fiskar").isEmpty)
        #expect(Larande.jamfor(sagt: "Bosse följer med och fiskar.", hort: "nu är det kväll här").isEmpty)
        #expect(Larande.ratta("hej basse, Basses båt", med: ["basse": "Bosse"]) == "hej Bosse, Basses båt")
    }

    @Test func hittarPersoner() {
        let nu = Date.now
        let alla = [Person(namn: "Anders Lund", adress: "l@x.se"), Person(namn: "Anders Berg", adress: "b@x.se", senast: nu), Person(namn: "Eva Ek", adress: "e@x.se"), Person(namn: "Kristina Ek", adress: "k@x.se")]
        #expect(Personer.hitta("till Anders", bland: alla).map(\.namn) == ["Anders Berg", "Anders Lund"])
        #expect(Personer.hitta("jag vill skriva till anders lund", bland: alla).map(\.namn) == ["Anders Lund"])
        #expect(Personer.hitta("Christina", bland: alla).isEmpty)
        #expect(Personer.hitta("Kristine", bland: alla).map(\.namn) == ["Kristina Ek"])
        #expect(Personer.hitta("öh till", bland: alla).isEmpty)
        #expect(Personer.ihop([Person(namn: "", adress: "B@x.se", senast: nu)], alla).count == 4)
    }

    @Test func talsamlarenTapparInget() {
        var t = Talsamlare()
        t.hittills("jag kommer gärna på söndag")
        // Efter en paus börjar telefonen ibland om från början.
        t.hittills("och du")
        t.hittills("och du får gärna hämta mig")
        #expect(t.text == "jag kommer gärna på söndag och du får gärna hämta mig")
        t.nyttStycke()
        t.hittills("kram")
        #expect(t.text == "jag kommer gärna på söndag och du får gärna hämta mig kram")
        var u = Talsamlare()
        u.hittills("jag kommer gärna på sön")
        u.hittills("jag kommer")
        #expect(u.text == "jag kommer")
    }

    @Test func snabbaKommandon() {
        #expect(Snabbkommando.tolka("Nästa.") == .nasta)
        #expect(Snabbkommando.tolka("Läs hela mejlet!") == .lasAllt)
        #expect(Snabbkommando.tolka("nästa söndag passar bra") == nil)
    }
}

@Suite struct EpostTester {
    @Test func adresser() {
        let a = Epost.adresser(#""Berg, Anders" <berg@x.se>, eva@x.se, =?UTF-8?Q?=C3=85sa_Ek?= <asa@x.se>, trasig"#)
        #expect(a.map(\.namn) == ["Anders Berg", "", "Åsa Ek"])
        #expect(a.map(\.adress) == ["berg@x.se", "eva@x.se", "asa@x.se"])
        #expect(Epost.avkoda("=?iso-8859-1?B?5eT2?= och =?utf-8?B?w6U=?=") == "åäö och å")
    }

    @Test func textUrHTML() {
        let t = Epost.avHTML("<html><head><style>p{}</style></head><body><div style=\"display:none\">Dold</div><h1>V&aring;rm&ouml;te</h1><p>Kl&nbsp;11 &amp; kaffe.<br>V&#228;lkommen <a href=\"https://x.se/lang\">https://x.se/lang</a></p><div class=\"gmail_quote\">Den 1 mars skrev jag</div></body></html>")
        #expect(t == "Vårmöte\nKl 11 & kaffe.\nVälkommen")
    }

    @Test func citatTasBortMenInteVidarebefordrat() {
        let t = "Ja, gärna!\n\nDen tors 3 mars 2027 kl 10:12 skrev Anna <a@x.se>:\n> Kommer du?"
        #expect(Epost.stada(t) == "Ja, gärna!")
        #expect(Epost.stada(t, vidarebefordrat: true).contains("Kommer du?"))
        #expect(Epost.stada("> bara citat\nSvar under") == "Svar under")
    }

    @Test func svarsvag() {
        let f = Person(namn: "Klubben", adress: "info@klubb.se")
        #expect(Epost.svarsvag(fran: f, svaraTill: "", listID: "", listPost: "") == .person(f))
        #expect(Epost.svarsvag(fran: .init(namn: "X", adress: "no-reply@x.se"), svaraTill: "", listID: "", listPost: "") == .garInte)
        #expect(Epost.svarsvag(fran: f, svaraTill: "lista@klubb.se", listID: "<lista>", listPost: "<mailto:lista@klubb.se>") == .lista(.init(namn: "Klubben", adress: "lista@klubb.se")))
    }

    @Test func rattMejl() throws {
        let ut = Utgaende(till: .init(namn: "Åsa Ek\r\nBcc: ond@x.se", adress: "asa@x.se"), amne: "Sv: Middag på söndag hos oss i det stora huset vid sjön", text: "Hej Åsa!\n\nJag kommer.", svarPa: "<1@x>", referenser: "<0@x>")
        let r = Epost.ra(ut)
        #expect(!r.contains("\r\nBcc:"))
        #expect(r.contains("In-Reply-To: <1@x>\r\nReferences: <0@x> <1@x>\r\n"))
        #expect(r.components(separatedBy: "\r\n").allSatisfy { $0.count <= 78 && $0.utf8.allSatisfy { $0 < 128 } })
        let kropp = try #require(r.components(separatedBy: "\r\n\r\n").last).replacingOccurrences(of: "\r\n", with: "")
        #expect(String(decoding: try #require(Data(base64Encoded: kropp)), as: UTF8.self) == ut.text)
        let amne = try #require(r.range(of: "Subject: ")).upperBound
        #expect(Epost.avkoda(String(r[amne...].components(separatedBy: "\r\nIn-Reply")[0])) == ut.amne)
    }

    @Test func brevet() {
        #expect(Epost.brev(till: .init(namn: "Anna Ek", adress: "a@x.se"), text: "Jag kommer.", avslut: "Kram,", namn: "Sven") == "Hej Anna!\n\nJag kommer.\n\nKram, Sven")
        #expect(Epost.brev(till: .init(namn: "", adress: "a@x.se"), text: "Ja.", avslut: "", namn: "") == "Hej!\n\nJa.\n\nHälsningar")
        #expect(Epost.snygga("vill du komma ") == "Vill du komma.")
        #expect(Epost.amne("Vill du komma på kaffe på onsdag? Jag bjuder.") == "Vill du komma på kaffe på onsdag")
        #expect(Epost.svarsamne("RE: Fiske") == "RE: Fiske")
    }
}
