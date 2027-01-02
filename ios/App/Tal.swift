import AVFoundation
import FGFCore
import Speech

/// Läser upp med telefonens bästa svenska röst.
@MainActor
final class Upplasare: NSObject, Rost, AVSpeechSynthesizerDelegate {
    private let synt = AVSpeechSynthesizer()
    private var vantar: [ObjectIdentifier: CheckedContinuation<Void, Never>] = [:]
    private var plats: [ObjectIdentifier: @MainActor (Int) -> Void] = [:]

    override init() {
        super.init()
        synt.delegate = self
    }

    /// Att fråga efter rösterna kan ta flera sekunder, så det får aldrig göras medan en skärm ritas.
    nonisolated static func harBaraEnkelRost() -> Bool { rost?.quality == .default }

    nonisolated static var rost: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "sv-SE" }.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "sv-SE")
    }

    func las(_ text: String, takt: Int, plats: @escaping @MainActor (Int) -> Void) async {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? s.setActive(true)
        let y = AVSpeechUtterance(string: text)
        y.voice = Self.rost
        y.rate = [0.38, 0.45, 0.52][min(2, max(0, takt))]
        y.postUtteranceDelay = 0.25
        let id = ObjectIdentifier(y)
        self.plats[id] = plats
        await withCheckedContinuation { c in
            vantar[id] = c
            synt.speak(y)
        }
        self.plats[id] = nil
    }

    func tysta() {
        if synt.isSpeaking { synt.stopSpeaking(at: .immediate) }
        // Alla som väntar släpps, även om telefonen aldrig säger att den slutade.
        for c in vantar.values { c.resume() }
        vantar = [:]
    }

    private func klar(_ id: ObjectIdentifier) { vantar.removeValue(forKey: id)?.resume() }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in self.klar(id) }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in self.klar(id) }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u), p = r.location
        Task { @MainActor in self.plats[id]?(p) }
    }
}

/// Håller den pågående taligenkänningen, så att mikrofonens egen tråd alltid skriver till rätt ställe.
private final class Mottagare: @unchecked Sendable {
    private let las = NSLock()
    private var fraga: SFSpeechAudioBufferRecognitionRequest?
    func satt(_ f: SFSpeechAudioBufferRecognitionRequest?) { las.withLock { fraga = f } }
    func lagg(_ b: AVAudioPCMBuffer) { las.withLock { fraga }?.append(b) }

    /// Skapas utanför huvudtråden, för ljudet kommer på en egen tråd.
    nonisolated func tappa(_ nod: AVAudioInputNode) {
        nod.installTap(onBus: 0, bufferSize: 2048, format: nod.outputFormat(forBus: 0)) { b, _ in self.lagg(b) }
    }
}

/// Lyssnar tills han trycker Klar, hur länge han än tänker.
@MainActor
final class Taligenkannare: Oron {
    private let motor = AVAudioEngine()
    private let mottagare = Mottagare()
    private let kannare = SFSpeechRecognizer(locale: Locale(identifier: "sv-SE"))
    private var uppgift: SFSpeechRecognitionTask?
    private var fraga: SFSpeechAudioBufferRecognitionRequest?
    private var samlat = Talsamlare()
    private var ord: [String] = []
    private var hittills: (@MainActor (String) -> Void)?
    private var lyssnar = false
    private var omgang = 0
    private var fel = 0
    private var slut: CheckedContinuation<Void, Never>?

    nonisolated static func fragaOmLov() async -> Bool {
        let tal = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
        let mikrofon = await AVAudioApplication.requestRecordPermission()
        return tal && mikrofon
    }

    func borja(ord: [String], hittills: @escaping @MainActor (String) -> Void) async throws {
        avbryt()
        let min = omgang
        guard await Self.fragaOmLov(), let kannare, kannare.isAvailable else { throw Fel.mikrofon }
        guard min == omgang else { throw CancellationError() }
        self.ord = ord
        self.hittills = hittills
        samlat = Talsamlare()
        fel = 0
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try s.setActive(true)
            guard motor.inputNode.outputFormat(forBus: 0).sampleRate > 0 else { throw Fel.mikrofon }
            mottagare.tappa(motor.inputNode)
            motor.prepare()
            try motor.start()
        } catch {
            avbryt()
            throw Fel.mikrofon
        }
        lyssnar = true
        nyttStycke()
    }

    private func nyttStycke() {
        guard let kannare else { return }
        let f = SFSpeechAudioBufferRecognitionRequest()
        f.shouldReportPartialResults = true
        f.addsPunctuation = true
        f.contextualStrings = ord
        f.taskHint = .dictation
        // Går det att tolka talet i telefonen lämnar det den aldrig.
        f.requiresOnDeviceRecognition = kannare.supportsOnDeviceRecognition
        fraga = f
        mottagare.satt(f)
        omgang += 1
        let o = omgang
        uppgift = Self.starta(kannare, f) { [weak self] text, klar, gickFel in self?.resultat(o, text, klar, gickFel) }
    }

    nonisolated private static func starta(_ k: SFSpeechRecognizer, _ f: SFSpeechAudioBufferRecognitionRequest, _ svar: @escaping @MainActor (String?, Bool, Bool) -> Void) -> SFSpeechRecognitionTask {
        k.recognitionTask(with: f) { r, e in
            let text = r?.bestTranscription.formattedString, klar = r?.isFinal ?? false, gickFel = e != nil
            Task { @MainActor in svar(text, klar, gickFel) }
        }
    }

    private func resultat(_ o: Int, _ text: String?, _ klar: Bool, _ gickFel: Bool) {
        guard o == omgang else { return }
        if let text, !text.isEmpty {
            samlat.hittills(text)
            fel = 0
            hittills?(samlat.text)
        }
        guard klar || gickFel else { return }
        if let slut {
            self.slut = nil
            slut.resume()
        } else if lyssnar {
            // Telefonen slutar själv efter en tyst stund eller en minut. Han är inte klar, så vi börjar ett nytt stycke.
            samlat.nyttStycke()
            fel += gickFel ? 1 : 0
            if fel < 20 {
                Task {
                    if gickFel { try? await Task.sleep(for: .milliseconds(300)) }
                    if o == omgang, lyssnar { nyttStycke() }
                }
            }
        }
    }

    func sluta() async -> String {
        guard lyssnar else { return samlat.text }
        lyssnar = false
        motor.inputNode.removeTap(onBus: 0)
        motor.stop()
        fraga?.endAudio()
        let o = omgang
        // De sista orden hinner komma, men han väntar aldrig längre än två sekunder.
        Task {
            try? await Task.sleep(for: .seconds(2))
            if o == omgang, let slut {
                self.slut = nil
                slut.resume()
            }
        }
        await withCheckedContinuation { slut = $0 }
        let text = samlat.text
        stada()
        return text
    }

    func avbryt() {
        omgang += 1
        if lyssnar {
            motor.inputNode.removeTap(onBus: 0)
            motor.stop()
        }
        lyssnar = false
        if let slut {
            self.slut = nil
            slut.resume()
        }
        stada()
    }

    private func stada() {
        omgang += 1
        uppgift?.cancel()
        uppgift = nil
        fraga = nil
        mottagare.satt(nil)
        hittills = nil
    }
}
