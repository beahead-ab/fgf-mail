import XCTest

/// Trycker sig igenom appen med påhittade mejl och sparar en bild av varje skärm.
final class FGFMailUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    @MainActor private func starta(_ val: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-demo"] + val
        app.launch()
    }

    @MainActor private func rubrik(_ t: String, _ rad: UInt = #line) {
        let r = app.staticTexts["rubrik"]
        let p = expectation(for: NSPredicate(format: "label == %@", t), evaluatedWith: r)
        XCTAssertEqual(XCTWaiter.wait(for: [p], timeout: 10), .completed, "Väntade på \(t), fick \(r.exists ? r.label : "inget")", line: rad)
    }

    @MainActor private func tryck(_ id: String, _ rad: UInt = #line) {
        let k = app.buttons[id].firstMatch
        XCTAssertTrue(k.waitForExistence(timeout: 10), "Knappen \(id) saknas", line: rad)
        XCTAssertTrue(k.isHittable, "Knappen \(id) går inte att trycka på", line: rad)
        k.tap()
    }

    @MainActor private func bild(_ namn: String) {
        guard let mapp = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        Thread.sleep(forTimeInterval: 0.5)
        let typ = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: mapp).appendingPathComponent("\(typ)-\(namn).png"))
    }

    @MainActor func testSvara() {
        starta()
        rubrik("Hej!")
        bild("01-hem")
        tryck("lyssna")
        rubrik("Anna")
        bild("02-mejl")
        for _ in 0..<6 where app.buttons["merText"].exists { tryck("merText") }
        bild("02b-mer")
        tryck("lasHela")
        XCTAssertTrue(app.staticTexts["stycke3"].waitForExistence(timeout: 5))
        tryck("prata")
        rubrik("Prata nu")
        bild("03-prata")
        tryck("klar")
        rubrik("Anna")
        XCTAssertTrue(app.buttons["skicka"].waitForExistence(timeout: 5))
        bild("04-granska")
        tryck("skicka")
        rubrik("Klart!")
        bild("05-klart")
        tryck("angra")
        XCTAssertTrue(app.buttons["skicka"].waitForExistence(timeout: 5))
        tryck("skicka")
        rubrik("Klart!")
        tryck("nasta")
        rubrik("Bilklubben")
        tryck("nasta")
        rubrik("Bosse")
        tryck("nasta")
        rubrik("Nu är det slut")
    }

    @MainActor func testSkrivaNytt() {
        starta()
        tryck("nyttMejl")
        rubrik("Till vem?")
        bild("06-vem")
        tryck("sagNamn")
        rubrik("Säg ett namn")
        tryck("klar")
        rubrik("Jag hittade två")
        bild("07-valj")
        tryck("person(0)")
        rubrik("Prata nu")
        tryck("skriv")
        rubrik("Till Anders Berg")
        for t in ["tangent-V", "tangent-I", "tangent-L", "tangent-L", "tangent-Mellanslag", "tangent-D", "tangent-U", "tangent-K", "tangent-Sudda"] { tryck(t) }
        bild("08-skriver")
        tryck("tangent-Klar")
        rubrik("Anders Berg")
        XCTAssertEqual(app.staticTexts["stycke1"].label, "Vill du.")
        bild("09-skrivet")
    }

    @MainActor func testKomIgang() {
        starta("-komigang")
        rubrik("Ser du texten?")
        bild("10-text")
        for _ in 0..<3 { tryck("storre") }
        bild("11-storst")
        tryck("mindre")
        tryck("mindre")
        tryck("braSa")
        tryck("ljus")
        bild("12-ljus")
        tryck("mork")
        tryck("braSa")
        rubrik("Säg det här")
        tryck("klar")
        rubrik("Hörde jag rätt?")
        tryck("nej")
        bild("13-lart")
        tryck("nasta")
        for _ in 0..<2 {
            rubrik("Säg det här")
            tryck("klar")
            rubrik("Hörde jag rätt?")
            tryck("ja")
        }
        rubrik("Öva på ett mejl")
        tryck("ova")
        rubrik("Anna")
    }

    @MainActor func testLagen() {
        starta("-laser")
        tryck("lyssna")
        tryck("nasta")
        rubrik("Bilklubben")
        bild("14-laser")
        starta("-laser", "-steg", "2")
        tryck("lyssna")
        tryck("nasta")
        rubrik("Bilklubben")
        bild("15-jattestor")
        starta("-lyssna")
        rubrik("Hej!")
        bild("16-lyssna-hem")
        tryck("lyssna")
        bild("17-lyssna-mejl")
        starta("-ljus")
        tryck("lyssna")
        bild("18-ljus-mejl")
    }

    @MainActor func testPaBredden() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        starta("-laser")
        bild("19-bred-hem")
        tryck("lyssna")
        tryck("nasta")
        bild("20-bred-laser")
        tryck("prata")
        tryck("skriv")
        for t in ["tangent-H", "tangent-E", "tangent-J"] { tryck(t) }
        bild("21-bred-skriver")
        starta("-komigang")
        bild("22-bred-text")
    }

    /// Den som hjälper till ställer in appen, en sak per skärm, och ändrar sedan en sak.
    @MainActor func testStallIn() throws {
        starta("-stallin")
        rubrik("Mejlen")
        bild("23-mejlen")
        try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait])
        tryck("google")
        rubrik("Hjälpen")
        bild("24-hjalpen")
        tryck("egenNyckel")
        rubrik("Egen nyckel")
        bild("25-nyckel")
        tryck("klar")
        XCTAssertTrue(app.staticTexts["besked"].waitForExistence(timeout: 5))
        tryck("tillbaka")
        tryck("chatgpt")
        rubrik("Vem hjälper till?")
        bild("26-ring")
        tryck("kontakter")
        XCTAssertTrue(app.buttons["fortsatt"].waitForExistence(timeout: 5))
        bild("27-ring-vald")
        tryck("fortsatt")
        rubrik("Nästan klart")
        bild("28-lov")
        tryck("fortsatt")
        rubrik("Hej!")
        app.staticTexts["rubrik"].press(forDuration: 3.5)
        rubrik("Inställningar")
        bild("29-installningar")
        tryck("radRing")
        rubrik("Vem hjälper till?")
        tryck("fortsatt")
        rubrik("Inställningar")
        tryck("klar")
        rubrik("Hej!")
    }

    /// Xcodes egen granskning av kontrast, tryckytor och beskrivningar för VoiceOver.
    @MainActor func testTillganglighet() throws {
        starta()
        rubrik("Hej!")
        let prov: XCUIAccessibilityAuditType = [.contrast, .hitRegion, .sufficientElementDescription, .trait]
        try app.performAccessibilityAudit(for: prov)
        tryck("lyssna")
        rubrik("Anna")
        tryck("prata")
        tryck("klar")
        XCTAssertTrue(app.buttons["skicka"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: prov)
    }
}
