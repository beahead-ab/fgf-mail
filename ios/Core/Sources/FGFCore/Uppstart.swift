import Foundation

/// Vägen från en nyinstallerad app till det första mejlet, en sak i taget.
public enum Uppstart: Int, CaseIterable, Sendable {
    case mejl, hjalpen, ring, lov

    /// Det första som saknas. `ring` går att hoppa över.
    public static func nasta(mejl: Bool, hjalpen: Bool, ring: Bool) -> Uppstart {
        if !mejl { return .mejl }
        if !hjalpen { return .hjalpen }
        return ring ? .lov : .ring
    }
}

/// Det som kan förberedas på en dator och föras över genom att rikta kameran mot en ruta.
/// Sidan som gör rutan är `verktyg/forbered.html`.
public struct Forberedelse: Equatable, Sendable {
    public var google: String?
    public var openAI: String?
    public var hjalpNamn: String?
    public var hjalpNummer: String?

    /// Ger nil om adressen inte är en ruta från sidan, eller om något i den ser fel ut.
    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == "fgfmail", url.host == "forbered", let k = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        func v(_ n: String) -> String? {
            let s = k.queryItems?.first { $0.name == n }?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return s.isEmpty || s.count > 400 ? nil : s
        }
        google = v("google")
        openAI = v("openai")
        hjalpNamn = v("namn")
        hjalpNummer = v("nummer")
        if let google, !google.hasSuffix(".apps.googleusercontent.com") { return nil }
        if let openAI, !openAI.hasPrefix("sk-") { return nil }
        if let hjalpNummer, !hjalpNummer.allSatisfy({ $0.isNumber || "+- ()".contains($0) }) { return nil }
        if google == nil, openAI == nil, hjalpNummer == nil { return nil }
    }
}
