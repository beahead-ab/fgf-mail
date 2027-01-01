#if canImport(Network)
import Foundation
@preconcurrency import Network

/// Tar emot svaret från inloggningen med ChatGPT. OpenAI skickar det till en adress som bara finns i den egna enheten.
public final class Slinga: @unchecked Sendable {
    private let ko = DispatchQueue(label: "slinga")
    private let lyssnare: NWListener
    private var vantar: CheckedContinuation<URL, any Error>?
    private var tidigt: Result<URL, any Error>?
    private var startar: CheckedContinuation<UInt16, any Error>?

    public init() throws {
        let p = NWParameters.tcp
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        lyssnare = try NWListener(using: p)
    }

    /// Börjar lyssna och ger porten.
    public func starta() async throws -> UInt16 {
        lyssnare.newConnectionHandler = { [weak self] k in
            guard let self else { return }
            k.start(queue: self.ko)
            self.las(k, Data())
        }
        lyssnare.stateUpdateHandler = { [weak self] lage in
            guard let self, let c = self.startar else { return }
            switch lage {
            case .ready: c.resume(returning: self.lyssnare.port?.rawValue ?? 0)
            case .failed(let fel), .waiting(let fel): c.resume(throwing: fel)
            case .cancelled: c.resume(throwing: CancellationError())
            default: return
            }
            self.startar = nil
        }
        return try await withCheckedThrowingContinuation { c in
            ko.async {
                self.startar = c
                self.lyssnare.start(queue: self.ko)
            }
        }
    }

    public func svar() async throws -> URL {
        try await withCheckedThrowingContinuation { c in
            ko.async {
                if let t = self.tidigt { c.resume(with: t) } else { self.vantar = c }
            }
        }
    }

    public func stoppa() {
        ko.async { self.klar(.failure(CancellationError())) }
    }

    private func klar(_ r: Result<URL, any Error>) {
        lyssnare.cancel()
        guard tidigt == nil else { return }
        tidigt = r
        vantar?.resume(with: r)
        vantar = nil
    }

    private func las(_ k: NWConnection, _ hittills: Data) {
        k.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, slut, fel in
            let allt = hittills + (data ?? Data())
            guard let rad = String(decoding: allt, as: UTF8.self).components(separatedBy: "\r\n").first, allt.contains(0x0A) else {
                if slut || fel != nil || allt.count > 65_536 { k.cancel() } else { self.las(k, allt) }
                return
            }
            let delar = rad.split(separator: " ")
            let url = delar.count > 1 && delar[0] == "GET" ? URL(string: "http://127.0.0.1" + String(delar[1])) : nil
            let ratt = url?.path == ChatGPTInloggning.vag
            let sida = "<!doctype html><html lang=sv><meta charset=utf-8><meta name=viewport content='width=device-width'><title>Klart</title><body style='font:bold 28px system-ui;padding:2em'>Klart. Nu öppnas FGF Mail igen."
            let svar = ratt ? "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(sida.utf8.count)\r\nConnection: close\r\n\r\n" + sida
                : "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            k.send(content: Data(svar.utf8), completion: .contentProcessed { _ in
                k.cancel()
                if ratt, let url { self.klar(.success(url)) }
            })
        }
    }
}
#endif
