import AuthenticationServices
import Contacts
import ContactsUI
import CryptoKit
import FGFCore
import SafariServices
import Security
import UIKit

/// Nycklarna ligger i telefonens nyckelring, aldrig i en fil.
enum Nyckelring {
    enum Namn: String, CaseIterable { case openAI, google, googleKlient, chatGPT, enhet }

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
        guard let g = GoogleInloggning(klientID: klientID, slump: Fonster.slump(48), tillstand: Fonster.slump(16)) else { throw Fel.annat("Koden ska sluta på .apps.googleusercontent.com") }
        let utmaning = Fonster.utmaning(g.verifierare)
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

@MainActor
enum Fonster {
    /// Det som ligger överst på skärmen, att visa nästa sak ovanpå.
    static var overst: UIViewController? {
        var v = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let n = v?.presentedViewController { v = n }
        return v
    }

    nonisolated static func slump(_ n: Int) -> Data { Data((0..<n).map { _ in UInt8.random(in: .min ... .max) }) }

    nonisolated static func utmaning(_ verifierare: String) -> String {
        Data(SHA256.hash(data: Data(verifierare.utf8))).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

/// Inloggningen med ChatGPT. Svaret kommer till en adress i den egna enheten, och den når bara webbläsaren inne i appen.
@MainActor
final class ChatGPTWebb: NSObject, SFSafariViewControllerDelegate {
    private var avbryt: (() -> Void)?

    func loggaIn() async throws -> ChatGPTKonto {
        guard let overst = Fonster.overst else { throw Fel.utloggad }
        let slinga = try Slinga()
        let port = try await slinga.starta()
        var enhet = Nyckelring.las(.enhet) ?? ""
        if enhet.isEmpty {
            enhet = "urn:uuid:" + UUID().uuidString.lowercased()
            Nyckelring.spara(enhet, .enhet)
        }
        let i = ChatGPTInloggning(port: port, enhet: enhet) { Fonster.slump(32) }
        let safari = SFSafariViewController(url: i.adress(utmaning: Fonster.utmaning(i.verifierare)))
        safari.delegate = self
        avbryt = { slinga.stoppa() }
        overst.present(safari, animated: true)
        defer {
            avbryt = nil
            safari.dismiss(animated: true)
        }
        let svar: URL
        do { svar = try await slinga.svar() } catch { throw Fel.utloggad }
        return try await i.konto(ur: svar)
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) { avbryt?() }
}

/// Det som appen behöver för att nå Gmail och ChatGPT.
enum Uppgifter {
    /// Koden från Google. Den som kom från datorn går före den som följde med bygget.
    static var googleKlient: String? {
        if let egen = Nyckelring.las(.googleKlient) { return egen }
        let med = (Bundle.main.object(forInfoDictionaryKey: "GoogleKlientID") as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return med.hasSuffix(".apps.googleusercontent.com") ? med : nil
    }

    static var konto: ChatGPTKonto? {
        Nyckelring.las(.chatGPT).flatMap { try? JSONDecoder().decode(ChatGPTKonto.self, from: Data($0.utf8)) }
    }

    static var harHjarna: Bool { konto != nil || Nyckelring.las(.openAI) != nil }

    static func hjarna() -> OpenAI? {
        if let konto { return OpenAI(konto: ChatGPTNyckel(konto) { spara($0) }) }
        return Nyckelring.las(.openAI).map { OpenAI(nyckel: $0) }
    }

    static func spara(_ k: ChatGPTKonto) {
        if let d = try? JSONEncoder().encode(k) { Nyckelring.spara(String(decoding: d, as: UTF8.self), .chatGPT) }
    }
}

/// Väljer en person med telefonnummer i kontakterna. Kräver inget lov, för appen får bara veta det som väljs.
@MainActor
final class Kontaktvaljare: NSObject, CNContactPickerDelegate {
    private var vantar: CheckedContinuation<(namn: String, nummer: String)?, Never>?

    func valj() async -> (namn: String, nummer: String)? {
        guard let overst = Fonster.overst, vantar == nil else { return nil }
        let v = CNContactPickerViewController()
        v.delegate = self
        v.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        v.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        v.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        return await withCheckedContinuation { c in
            vantar = c
            overst.present(v, animated: true)
        }
    }

    private func svara(_ k: CNContact, _ nummer: CNPhoneNumber?) {
        let namn = k.givenName.isEmpty ? k.familyName : k.givenName
        vantar?.resume(returning: nummer.map { (namn: namn, nummer: $0.stringValue) })
        vantar = nil
    }

    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { svara(contact, contact.phoneNumbers.first?.value) }
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) { svara(contactProperty.contact, contactProperty.value as? CNPhoneNumber) }
    func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        vantar?.resume(returning: nil)
        vantar = nil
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
