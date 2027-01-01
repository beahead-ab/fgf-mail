import AuthenticationServices
import Contacts
import CryptoKit
import FGFCore
import Security
import UIKit

/// Nycklarna ligger i telefonens nyckelring, aldrig i en fil.
enum Nyckelring {
    enum Namn: String, CaseIterable { case openAI, google, googleKlient }

    private static func fraga(_ n: Namn) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "fgf-mail", kSecAttrAccount as String: n.rawValue]
    }

    static func las(_ n: Namn) -> String? {
        var ut: CFTypeRef?
        let f = fraga(n).merging([kSecReturnData as String: true]) { $1 }
        guard SecItemCopyMatching(f as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data, !d.isEmpty else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    static func spara(_ v: String?, _ n: Namn) {
        SecItemDelete(fraga(n) as CFDictionary)
        guard let v, !v.isEmpty else { return }
        let f = fraga(n).merging([kSecValueData as String: Data(v.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        SecItemAdd(f as CFDictionary, nil)
    }
}

/// Öppnar Googles inloggning i en säker webbläsare.
@MainActor
final class GoogleWebb: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func loggaIn(klientID: String) async throws -> String {
        func slump(_ n: Int) -> Data { Data((0..<n).map { _ in UInt8.random(in: .min ... .max) }) }
        guard let g = GoogleInloggning(klientID: klientID, slump: slump(48), tillstand: slump(16)) else { throw Fel.annat("Klient-id:t ska sluta på .apps.googleusercontent.com") }
        let utmaning = Data(SHA256.hash(data: Data(g.verifierare.utf8))).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let svar: URL = try await withCheckedThrowingContinuation { c in
            let s = ASWebAuthenticationSession(url: g.adress(utmaning: utmaning), callbackURLScheme: g.schema) { url, fel in
                if let url { c.resume(returning: url) } else { c.resume(throwing: fel ?? Fel.utloggad) }
            }
            s.presentationContextProvider = self
            session = s
            s.start()
        }
        session = nil
        return try await g.nyckel(ur: svar)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
}

/// Telefonens kontakter som har en mejladress.
enum Kontakter {
    static func fragaOmLov() async { _ = try? await CNContactStore().requestAccess(for: .contacts) }

    static func hamta() async -> [Person] {
        let lov = CNContactStore.authorizationStatus(for: .contacts)
        guard lov != .notDetermined, lov != .denied, lov != .restricted else { return [] }
        return await Task.detached {
            var ut: [Person] = []
            let f = CNContactFetchRequest(keysToFetch: [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactEmailAddressesKey] as [CNKeyDescriptor])
            try? CNContactStore().enumerateContacts(with: f) { k, _ in
                let namn = [k.givenName, k.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                if let a = k.emailAddresses.first, !namn.isEmpty { ut.append(Person(namn: namn, adress: a.value as String)) }
            }
            return ut
        }.value
    }
}
