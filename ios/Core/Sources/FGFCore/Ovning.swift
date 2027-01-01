import Foundation

/// Påhittade mejl att öva på. Inget lämnar telefonen som mejl.
public struct Ovningslada: Brevlada {
    public init() {}

    public static let mejl: [Mejl] = [
        Mejl(id: "ovning-1", fran: Person(namn: "Anna", adress: "anna@example.com"), amne: "Middag på söndag",
             text: "Hej!\nVi tänkte bjuda på middag på söndag klockan fem. Barnen har frågat efter dig hela veckan.\nJag kan hämta dig om du vill. Säg bara till.\nKram, Anna"),
        Mejl(id: "ovning-2", fran: Person(namn: "Bilklubben", adress: "info@example.com"), amne: "Nyhetsbrev",
             text: "Hej alla medlemmar!\nSnart är det vår och dags att ta fram bilarna. Vi börjar med vårmötet lördag 13 mars klockan 11 i Folkets hus. Anmäl dig före 1 mars.\nKlubbens verkstad är öppen varje tisdag. Ta med din bil, så hjälps vi åt med förgasare och el.\nMånadens bil är en Volvo Duett från 1967. Den har varit i samma familj i 60 år.\nVäl mött! Styrelsen"),
        Mejl(id: "ovning-3", fran: Person(namn: "Bosse", adress: "bosse@example.com"), amne: "Fiske",
             text: "Tjena!\nSka vi ta en fisketur på lördag? Jag har kaffe med mig.\nHälsningar, Bosse"),
    ]

    public static let sammanfattningar: [String: Sammanfattning] = [
        "ovning-1": .init(stycken: ["Anna bjuder på middag på söndag klockan fem.", "Barnen vill gärna träffa dig. Hon kan hämta dig om du vill.", "Hon vill veta om du kommer."]),
        "ovning-2": .init(stycken: ["Klubbens nyhetsbrev handlar mest om vårens träffar.", "Vårmötet är lördag 13 mars klockan 11 i Folkets hus. Du behöver anmäla dig före 1 mars.", "Verkstaden är öppen på tisdagar. Där får du hjälp med förgasare och el.", "Det finns också en berättelse om en Volvo Duett som har rullat i 60 år."]),
        "ovning-3": .init(stycken: ["Bosse frågar om du vill följa med och fiska på lördag.", "Han tar med kaffe."]),
    ]

    public func nya(efter: Date) async throws -> [Mejl] { Self.mejl }
    public func gamla() async throws -> [Mejl] { Self.mejl }
    public func sok(person: String, ord: String) async throws -> [Mejl] {
        Self.mejl.filter { !person.isEmpty && $0.fran.namn.lowercased().hasPrefix(person.lowercased()) }
    }
    public func markeraLast(_ id: String) async throws {}
    public func personer() async throws -> [Person] { Self.personer }
    static var personer: [Person] {
        let nu = Date.now
        return [Person(namn: "Anna", adress: "anna@example.com", senast: nu), Person(namn: "Bosse", adress: "bosse@example.com", senast: nu.addingTimeInterval(-90_000)),
                Person(namn: "Eva", adress: "eva@example.com", senast: nu.addingTimeInterval(-300_000)),
                Person(namn: "Anders Berg", adress: "berg@example.com", senast: nu.addingTimeInterval(-800_000)), Person(namn: "Anders Lund", adress: "lund@example.com")]
    }
    public func skapaUtkast(_ mejl: Utgaende) async throws -> String { "ovning" }
    public func skickaUtkast(_ id: String) async throws {}
}
