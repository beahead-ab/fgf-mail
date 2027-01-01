import FGFCore
import SwiftUI

/// Ritar alla skärmar som användaren ser. Rubrik och text överst, knapparna alltid på samma plats.
struct SkarmVy: View {
    let app: AppLage
    let flode: Flode

    private var ljus: Bool { flode.inst.ljus }
    private var fram: Color { ljus ? .svart : .white }
    private var bak: Color { ljus ? .white : .natt }

    var body: some View {
        let skarm = flode.skarm
        GeometryReader { g in
            let matt = Matt(g.size)
            let sida = matt.liggande && !skarm.skriver && flode.inst.lage != .lyssna
            let layout = sida ? AnyLayout(HStackLayout(alignment: .top, spacing: 40)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    topp(skarm, matt)
                    if flode.inst.lage != .lyssna || skarm.skriver {
                        Textyta(flode: flode, skarm: skarm, matt: matt, fram: fram, bak: bak)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                if skarm.skriver {
                    Tangentbord(flode: flode, stor: matt.stor, liggande: matt.liggande, ljus: ljus)
                } else if sida {
                    spalt(skarm, matt).frame(width: 300)
                } else if flode.inst.lage == .lyssna {
                    fylld(skarm, matt)
                } else {
                    rader(skarm, matt)
                }
            }
            .padding(matt.kant)
        }
        .background(bak.ignoresSafeArea())
        .foregroundStyle(fram)
        .onChange(of: vaken, initial: true) { _, v in UIApplication.shared.isIdleTimerDisabled = v }
    }

    /// Skärmen släcks inte medan appen läser eller lyssnar.
    private var vaken: Bool {
        if case .lyssnar = flode.plats { return true }
        return flode.laser != nil
    }

    @ViewBuilder private func topp(_ s: Skarm, _ m: Matt) -> some View {
        if !s.over.isEmpty {
            Text(s.over).atkinson(m.over).foregroundStyle(ljus ? Color(hex: 0x3A424C) : Color(hex: 0xC9D2DC)).lineLimit(1).minimumScaleFactor(0.6)
        }
        Text(s.rubrik)
            .atkinson(s.skriver && !m.stor ? 34 : m.rubrik(hem: flode.plats == .hem), fet: true)
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("rubrik")
            // Hjälparen håller in rubriken på första skärmen i tre sekunder.
            .onLongPressGesture(minimumDuration: 3) { oppnaInstallningar() }
            .accessibilityAction(named: "Inställningar för hjälparen") { oppnaInstallningar() }
    }

    private func oppnaInstallningar() {
        if flode.plats == .hem || flode.plats == .hamtar || flode.skarm.over == "Något gick fel" {
            Task {
                await flode.bort()
                app.stallerIn = true
            }
        }
    }

    private func knapp(_ k: Knapp, _ m: Matt, _ hojd: CGFloat?, remsa: Bool = false, staende: Bool, text: CGFloat? = nil) -> some View {
        Storknapp(knapp: k, ljus: ljus, fram: fram, bak: bak, staende: staende, text: text ?? m.knapptext(k.form, remsa: remsa), ikon: text.map { $0 * 1.5 } ?? m.ikon) { flode.tryck(k.id) }
            .frame(maxWidth: .infinity, maxHeight: hojd ?? .infinity)
            .frame(height: hojd)
    }

    private func par(_ k: [Knapp]) -> [[Knapp]] {
        var ut: [[Knapp]] = []
        for x in k {
            if x.form == .halv, let sista = ut.last, sista.count == 1, sista[0].form == .halv { ut[ut.count - 1].append(x) } else { ut.append([x]) }
        }
        return ut
    }

    private func rader(_ s: Skarm, _ m: Matt) -> some View {
        VStack(spacing: m.luft) {
            ForEach(par(s.knappar), id: \.first!.id) { rad in
                HStack(spacing: m.luft) {
                    ForEach(rad) { knapp($0, m, m.hojd($0.form, antal: s.knappar.count), staende: $0.form == .halv) }
                }
            }
            if !s.remsa.isEmpty { HStack(spacing: m.luft) { ForEach(s.remsa) { knapp($0, m, m.remsa, remsa: true, staende: false) } } }
        }
    }

    private func spalt(_ s: Skarm, _ m: Matt) -> some View {
        VStack(spacing: m.luft) { ForEach(s.knappar + s.remsa) { knapp($0, m, nil, staende: true) } }
    }

    /// Knapparna fyller hela skärmen, för den som bara lyssnar.
    private func fylld(_ s: Skarm, _ m: Matt) -> some View {
        VStack(spacing: m.luft) {
            ForEach(par(s.knappar) + par(s.remsa), id: \.first!.id) { rad in
                HStack(spacing: m.luft) { ForEach(rad) { knapp($0, m, nil, staende: true, text: m.stor ? 68 : 38) } }
            }
        }
    }
}

struct Storknapp: View {
    let knapp: Knapp
    let ljus: Bool
    let fram: Color
    let bak: Color
    let staende: Bool
    let text: CGFloat
    let ikon: CGFloat
    let tryck: () -> Void

    private var farger: (bak: Color, fram: Color, kant: Color) {
        let kant: Color = ljus ? .svart : .white
        return switch knapp.stil {
        case .gul: (.gul, .svart, ljus ? .svart : .gul)
        case .bla: (.bla, .white, kant)
        case .gron: (.gron, .white, kant)
        case .vit: (.white, .svart, kant)
        case .tom: knapp.id == .mork ? (.natt, .white, kant) : (bak, fram, kant)
        }
    }

    var body: some View {
        let layout = staende ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: text * 0.35))
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            tryck()
        } label: {
            layout {
                Image(systemName: knapp.ikon).font(.system(size: ikon * 0.9, weight: .bold)).accessibilityHidden(true)
                Text(knapp.text).atkinson(text, fet: true).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(farger.fram)
            .background(farger.bak, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(farger.kant, lineWidth: 4) }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(TryckStil())
        .accessibilityLabel(knapp.text)
        .accessibilityIdentifier("\(knapp.id)")
        .hoverEffect(.highlight)
    }
}

struct TryckStil: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { c.label.opacity(c.isPressed ? 0.7 : 1) }
}

private struct Rutor: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { $1 } }
}

/// Texten. Stycket som läses lyser gult, och bara hela rader syns längst ner.
struct Textyta: View {
    let flode: Flode
    let skarm: Skarm
    let matt: Matt
    let fram: Color
    let bak: Color
    @State private var rutor: [Int: CGRect] = [:]
    @State private var hojd: CGFloat = 0
    /// Platsen för slutet av texten bland rutorna.
    private let slut = -1
    private let knapp = -2

    private var storlek: CGFloat { skarm.skriver ? max(matt.stor ? 64 : 44, matt.text(flode.inst.steg)) : matt.text(flode.inst.steg) }
    private var radhojd: CGFloat { UIFont(name: "AtkinsonHyperlegible-Regular", size: storlek)?.lineHeight ?? storlek * 1.3 }
    /// Radavståndet är en och en halv gång textens storlek.
    private var mellan: CGFloat { max(0, storlek * 1.5 - radhojd) }

    var body: some View {
        ScrollViewReader { rulle in
            VStack(spacing: 8) {
                yta(rulle)
                if merFinns { merText(rulle) }
            }
        }
        .padding(.horizontal, -10)
    }

    private var merFinns: Bool { !skarm.skriver && hojd > 0 && (rutor[slut]?.minY ?? 0) > hojd + 4 }

    /// Går en skärm ner, för den som har svårt att dra med fingret.
    private func merText(_ rulle: ScrollViewProxy) -> some View {
        Button { bladdra(rulle) } label: {
            HStack(spacing: 14) {
                Text("Mer text").atkinson(matt.stor ? 40 : 27, fet: true)
                Image(systemName: "arrow.down").font(.system(size: matt.stor ? 36 : 25, weight: .bold)).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: matt.stor ? 76 : 56)
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(fram, lineWidth: 4) }
            .contentShape(.rect)
        }
        .buttonStyle(TryckStil()).padding(.horizontal, 10).accessibilityIdentifier("merText")
    }

    private func bladdra(_ rulle: ScrollViewProxy) {
        // Det första stycket som inte syns helt hamnar överst.
        guard let (k, r) = rutor.filter({ $0.key >= 0 && $0.value.maxY > hojd + 1 }).min(by: { $0.key < $1.key }) else { rulle.scrollTo("slut", anchor: .bottom); return }
        if r.minY > 8 || r.height <= hojd { rulle.scrollTo(k, anchor: .top); return }
        // Ett stycke som är längre än skärmen bläddras ett antal hela rader i taget.
        let rad = radhojd + mellan
        let steg = max(1, ((hojd - mellan) / rad).rounded(.down)) * rad
        rulle.scrollTo(k, anchor: UnitPoint(x: 0, y: min(1, (steg - r.minY) / (r.height - hojd))))
    }

    private func yta(_ rulle: ScrollViewProxy) -> some View {
            ScrollView {
                VStack(alignment: .leading, spacing: storlek * 0.5) {
                    ForEach(Array(flode.synligt.enumerated()), id: \.offset) { i, rad in
                        Text(rad.text + (skarm.skriver ? "|" : ""))
                            .atkinson(storlek)
                            .kerning(flode.inst.lage == .stort ? storlek * 0.02 : 0)
                            .lineSpacing(mellan)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(rad.nu ? .svart : fram)
                            .padding(.horizontal, 10).padding(.vertical, mellan / 2)
                            .background(rad.nu ? Color.gul : .clear, in: .rect(cornerRadius: 6))
                            .background(GeometryReader { g in Color.clear.preference(key: Rutor.self, value: [i: g.frame(in: .named("text"))]) })
                            .id(i)
                            .accessibilityIdentifier("stycke\(i)")
                    }
                    if skarm.lasHela, flode.laser == nil || flode.inst.lage != .stort {
                        Button { flode.tryck(.lasHela) } label: {
                            Text("Läs hela mejlet").atkinson(matt.stor ? 44 : 32, fet: true).lineLimit(1).minimumScaleFactor(0.5)
                                .frame(maxWidth: .infinity, minHeight: matt.stor ? 110 : 88)
                                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(fram, lineWidth: 4) }
                                .contentShape(.rect)
                        }
                        .buttonStyle(TryckStil()).padding(.horizontal, 10).accessibilityIdentifier("lasHela")
                        .background(GeometryReader { g in Color.clear.preference(key: Rutor.self, value: [knapp: g.frame(in: .named("text"))]) })
                    }
                    Color.clear.frame(height: 1).id("slut")
                        .background(GeometryReader { g in Color.clear.preference(key: Rutor.self, value: [slut: g.frame(in: .named("text"))]) })
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.visible)
            .coordinateSpace(name: "text")
            .onPreferenceChange(Rutor.self) { r in Task { @MainActor in rutor = r } }
            .background(GeometryReader { g in Color.clear.onChange(of: g.size.height, initial: true) { _, h in hojd = h } })
            .mask(alignment: .top) {
                GeometryReader { g in
                    let s = synligt(g.size.height)
                    Rectangle().frame(height: max(0, s.till - s.fran)).offset(y: s.fran)
                }
            }
            .onChange(of: flode.laser) { _, k in if let k, flode.inst.lage != .stort { rulle.scrollTo(k, anchor: .top) } }
            .onChange(of: flode.plats) { _, _ in rulle.scrollTo(0, anchor: .top) }
            .onChange(of: flode.skrivet) { _, _ in rulle.scrollTo("slut", anchor: .bottom) }
            .onChange(of: flode.hort) { _, _ in rulle.scrollTo("slut", anchor: .bottom) }
    }

    /// Klipper bort halva rader och knappar överst och längst ner, så att inga avhuggna bokstäver syns.
    private func synligt(_ hojd: CGFloat) -> (fran: CGFloat, till: CGFloat) {
        var fran: CGFloat = 0, till = hojd
        let rad = radhojd + mellan
        for (k, r) in rutor where k != slut {
            if r.minY < hojd, r.maxY > hojd + 1 {
                let rader = ((hojd - r.minY - mellan / 4) / rad).rounded(.down)
                till = min(till, k == knapp ? r.minY : max(0, r.minY + rader * rad + mellan / 4))
            }
            if k != knapp, r.minY < -mellan / 2, r.maxY > 0 {
                fran = min(r.maxY, r.minY + ((-r.minY - mellan / 2) / rad).rounded(.up) * rad)
            }
        }
        return (max(0, fran), till)
    }
}
