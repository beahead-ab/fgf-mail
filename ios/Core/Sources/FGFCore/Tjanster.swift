import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Skickar en fråga över nätet och ger svaret och statuskoden. Byts ut i proven.
public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

public enum Nat {
    public static let riktigt: Transport = { fraga in
        let (data, svar) = try await URLSession.shared.data(for: fraga)
        return (data, (svar as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// Mejlen. Gmail på riktigt, och påhittade mejl när han övar.
public protocol Brevlada: Sendable {
    func nya(efter: Date) async throws -> [Mejl]
    func gamla() async throws -> [Mejl]
    func sok(person: String, ord: String) async throws -> [Mejl]
    func markeraLast(_ id: String) async throws
    func personer() async throws -> [Person]
    /// Lägger mejlet som utkast och ger utkastets id.
    func skapaUtkast(_ mejl: Utgaende) async throws -> String
    /// Skickar utkastet. Ger `Fel.finnsInte` om det redan är skickat.
    func skickaUtkast(_ id: String) async throws
}

public struct Tolkning: Codable, Equatable, Sendable {
    public enum Handling: String, Codable, CaseIterable, Sendable {
        case svara, fraga, nasta, lasIgen = "las_igen", lasAllt = "las_allt", sok, nyttMejl = "nytt_mejl", hem, storre, mindre, ova, oklart
    }
    public var handling: Handling
    public var person = ""
    /// Den rena mejltexten, eller orden att söka efter.
    public var text = ""
    public var avslut = ""
    /// Svaret på en fråga om mejlet.
    public var svar: [String] = []
    public init(handling: Handling, person: String = "", text: String = "", avslut: String = "", svar: [String] = []) {
        self.handling = handling
        self.person = person
        self.text = text
        self.avslut = avslut
        self.svar = svar
    }
}

public struct Renskrivet: Codable, Equatable, Sendable {
    public var text: String
    public var avslut: String
    public init(text: String, avslut: String = "") {
        self.text = text
        self.avslut = avslut
    }
}

/// AI:n. Den läser och skriver text, men kan aldrig skicka något.
public protocol Hjarna: Sendable {
    func sammanfatta(_ mejl: Mejl) async throws -> Sammanfattning
    func tolka(_ sagt: String, om mejl: Mejl?) async throws -> Tolkning
    func renskriv(_ sagt: String, svarPa mejl: Mejl?) async throws -> Renskrivet
}

/// Uppläsningen.
@MainActor public protocol Rost: AnyObject {
    /// Läser texten och väntar tills den är klar. `plats` säger hur långt den har kommit.
    func las(_ text: String, takt: Int, plats: @escaping @MainActor (Int) -> Void) async
    func tysta()
}

/// Taligenkänningen.
@MainActor public protocol Oron: AnyObject {
    func borja(ord: [String], hittills: @escaping @MainActor (String) -> Void) async throws
    func sluta() async -> String
    func avbryt()
}

/// Sparar små filer på telefonen.
public protocol Lager: Sendable {
    func las(_ namn: String) -> Data?
    func skriv(_ namn: String, _ data: Data?)
}

public extension Lager {
    func hamta<T: Decodable>(_ typ: T.Type, _ namn: String) -> T? { las(namn).flatMap { try? JSONDecoder().decode(typ, from: $0) } }
    func spara<T: Encodable>(_ v: T, _ namn: String) { if let d = try? JSONEncoder().encode(v) { skriv(namn, d) } }
}

public struct FilLager: Lager {
    let mapp: URL
    public init(mapp: URL) {
        self.mapp = mapp
        try? FileManager.default.createDirectory(at: mapp, withIntermediateDirectories: true)
        #if os(iOS)
        // Mejlens innehåll ska inte följa med i säkerhetskopian.
        var m = mapp, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? m.setResourceValues(v)
        #endif
    }
    public func las(_ namn: String) -> Data? { try? Data(contentsOf: mapp.appendingPathComponent(namn + ".json")) }
    public func skriv(_ namn: String, _ data: Data?) {
        let fil = mapp.appendingPathComponent(namn + ".json")
        guard let data else { try? FileManager.default.removeItem(at: fil); return }
        #if os(iOS)
        try? data.write(to: fil, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: fil, options: .atomic)
        #endif
    }
}

/// Glömmer allt när appen stängs. Används i övningen och i proven.
public final class MinnesLager: Lager, @unchecked Sendable {
    private let las = NSLock()
    private var allt: [String: Data] = [:]
    public init() {}
    public func las(_ namn: String) -> Data? { las.withLock { allt[namn] } }
    public func skriv(_ namn: String, _ data: Data?) { las.withLock { allt[namn] = data } }
}
