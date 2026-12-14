import SwiftUI

/// The Kin Web (behind the `kinWeb` flag): your collection as a night sky you can pinch, pan, tap and share.
struct KinWebView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    @State private var picked: KinWeb.Star?
    @State private var shareImage: Image?

    static let web = KinWeb(catalog: CreatureLibrary.catalog)
    private var web: KinWeb { Self.web }

    var body: some View {
        let progress = web.progress(store.state)
        let z = min(8, max(1, zoom * pinch))
        let offset = CGSize(width: pan.width + drag.width, height: pan.height + drag.height)
        ZStack {
            Theme.Palette.indigoDeep.ignoresSafeArea()
            StarField(count: 140).ignoresSafeArea()
            GeometryReader { geo in
                KinWebCanvas(web: web, progress: progress, zoom: z, offset: offset)
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        picked = hit(tap.location, size: geo.size, zoom: z, offset: offset)
                    })
                    .gesture(MagnifyGesture()
                        .updating($pinch) { v, s, _ in s = v.magnification }
                        .onEnded { v in zoom = min(8, max(1, zoom * v.magnification)); if zoom == 1 { withAnimation { pan = .zero } } }
                        .simultaneously(with: DragGesture(minimumDistance: 4)
                            .updating($drag) { v, s, _ in s = v.translation }
                            .onEnded { v in pan.width += v.translation.width; pan.height += v.translation.height }))
            }
            VStack {
                HStack {
                    Button { dismiss() } label: { RoundIcon(systemName: "xmark") }.accessibilityLabel("Close")
                    Spacer()
                    VStack(spacing: 0) {
                        Text("\(progress.found) of \(progress.total)").font(.nunito(.title2, .black))
                        Text("stars found").font(.nunito(.caption, .bold)).opacity(0.7)
                    }
                    Spacer()
                    if let shareImage {
                        ShareLink(item: shareImage, preview: SharePreview("My Wanderkin sky", image: shareImage)) {
                            RoundIcon(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share my sky")
                    } else {
                        RoundIcon(systemName: "square.and.arrow.up").opacity(0.4)
                    }
                }
                .padding(.horizontal, 18)
                Spacer()
                Text("Pinch to zoom, tap a star").font(.nunito(.footnote, .bold)).opacity(0.6).padding(.bottom, 8)
            }
            .foregroundStyle(Theme.Palette.starlight)
        }
        .sheet(item: $picked) { star in
            StarDetail(star: star, progress: progress, firsts: store.isOn("firsts") ? store.worldFirsts : [:])
                .presentationDetents([.medium])
        }
        .task {
            shareImage = renderShare(progress)
            await store.refreshCommunity()
        }
    }

    private func hit(_ p: CGPoint, size: CGSize, zoom: CGFloat, offset: CGSize) -> KinWeb.Star? {
        let r = KinWebCanvas.radius(size) * zoom
        let ux = (p.x - size.width / 2 - offset.width) / r
        let uy = (p.y - size.height / 2 - offset.height) / r
        return web.nearest(x: ux, y: uy, radius: Double(22 / r))
    }

    /// The zoomed-out sky with the count, as a 1080x1350 picture.
    @MainActor private func renderShare(_ progress: KinWeb.Progress) -> Image? {
        let card = ZStack {
            Theme.Palette.indigoDeep
            StarField(count: 220)
            KinWebCanvas(web: web, progress: progress, zoom: 1, offset: .zero).padding(.top, 40)
            VStack {
                Text("My Wanderkin sky").font(.nunito(.title, .black))
                Text("\(progress.found) of \(progress.total) found").font(.nunito(.title3, .bold)).opacity(0.8)
                Spacer()
                Wordmark(size: 36).padding(.bottom, 24)
            }
            .padding(.top, 40)
            .foregroundStyle(Theme.Palette.starlight)
        }
        .frame(width: 540, height: 675)
        let r = ImageRenderer(content: card)
        r.scale = 2
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

/// Draws the sky. Unit coordinates (ring radius 1) map to `radius(size) * zoom` points around the centre.
struct KinWebCanvas: View {
    let web: KinWeb
    let progress: KinWeb.Progress
    var zoom: CGFloat
    var offset: CGSize

    static func radius(_ size: CGSize) -> CGFloat { min(size.width, size.height) * 0.42 }

    var body: some View {
        Canvas { ctx, size in
            let r = Self.radius(size) * zoom
            let c = CGPoint(x: size.width / 2 + offset.width, y: size.height / 2 + offset.height)
            func pt(_ s: KinWeb.Star) -> CGPoint { CGPoint(x: c.x + s.x * r, y: c.y + s.y * r) }
            let found = progress.discovered
            // Pairs that glow: any hybrid of that pair found.
            var lit = Set<String>()
            for s in web.stars where s.kind == .hybrid && found.contains(s.id) { lit.insert(s.parents.sorted().joined(separator: "|")) }
            var dim = Path(), glow = Path(), recipe = Path()
            for l in web.lines {
                guard let a = web.star(l.a), let b = web.star(l.b) else { continue }
                switch l.kind {
                case .pair:
                    if lit.contains([l.a, l.b].sorted().joined(separator: "|")) {
                        glow.move(to: pt(a)); glow.addLine(to: pt(b))
                    } else {
                        dim.move(to: pt(a)); dim.addLine(to: pt(b))
                    }
                case .recipe:
                    // An unfound mythic stays unconnected.
                    if found.contains(l.b) { recipe.move(to: pt(a)); recipe.addLine(to: pt(b)) }
                }
            }
            ctx.stroke(dim, with: .color(Theme.Palette.starlight.opacity(0.07)), lineWidth: 0.6)
            ctx.stroke(glow, with: .color(Theme.Palette.gold.opacity(0.35)), lineWidth: 1)
            ctx.stroke(recipe, with: .color(Rarity.mythic.color.opacity(0.9)), lineWidth: 1.6)

            let grow = min(2.2, sqrt(zoom))
            for s in web.stars {
                let p = pt(s)
                guard p.x > -20, p.y > -20, p.x < size.width + 20, p.y < size.height + 20 else { continue }
                let isFound = found.contains(s.id)
                let base: CGFloat = s.kind == .base ? 5 : s.kind == .mythic ? 4.5 : 2.2
                let rad = base * grow
                let dot = Path(ellipseIn: CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2))
                if isFound {
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - rad * 2.4, y: p.y - rad * 2.4, width: rad * 4.8, height: rad * 4.8)),
                             with: .color(s.rarity.color.opacity(0.18)))
                    ctx.fill(dot, with: .color(s.kind == .base ? Theme.Palette.starlight : s.rarity.color))
                } else {
                    ctx.fill(dot, with: .color(Theme.Palette.starlight.opacity(s.kind == .mythic ? 0.18 : 0.28)))
                }
                // Halos for morphs you've found: dark Shadow, white Cloud, gold Starlit.
                var ring = rad + 2.5
                for m in [Morph.shadow, .cloud, .starlit] where progress.morphs[s.id]?.contains(m) == true {
                    let color: Color = m == .shadow ? Color(hex: 0x0B0B1E) : m == .cloud ? .white : Theme.Palette.gold
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - ring, y: p.y - ring, width: ring * 2, height: ring * 2)),
                               with: .color(color), lineWidth: 1.5)
                    ring += 2.5
                }
                if let n = progress.owned[s.id], n > 0, zoom >= 2 {
                    ctx.draw(Text("\(n)").font(.system(size: 8, weight: .black)).foregroundColor(Theme.Palette.indigoDeep),
                             at: p)
                }
                // Names come in as you zoom: base animals first, then everything you've found.
                let showName = isFound && (s.kind == .base ? zoom >= 1.4 : s.kind == .mythic ? zoom >= 1.8 : zoom >= 3)
                if showName {
                    ctx.draw(Text(s.name).font(.nunito(.caption2, .bold)).foregroundColor(Theme.Palette.starlight),
                             at: CGPoint(x: p.x, y: p.y + rad + 8))
                }
            }
        }
        .allowsHitTesting(true)
        .accessibilityLabel("Star map of your Wanderkin: \(progress.found) of \(progress.total) found")
    }
}

private struct StarDetail: View {
    @Environment(\.theme) private var theme
    let star: KinWeb.Star
    let progress: KinWeb.Progress
    var firsts: [String: WorldFirst] = [:]

    private var discoverers: [String] {
        let versions: [Morph?] = [nil, .shadow, .cloud, .starlit]
        return versions.compactMap { m in
            guard let f = firsts[WorldFirst.key(species: star.id, morph: m)] else { return nil }
            return m.map { "First \($0.title) found by \(f.name)" } ?? "First found by \(f.name)"
        }
    }

    var body: some View {
        let found = progress.discovered.contains(star.id)
        VStack(spacing: 12) {
            if found {
                CreatureThumbnail(species: star.id).frame(height: 120)
                Text(star.name).heading(.title2)
            } else {
                Image(systemName: "sparkle").font(.system(size: 54)).foregroundStyle(theme.muted).frame(height: 120)
                Text("Not found yet").heading(.title2)
            }
            RarityChip(rarity: star.rarity)
            if star.kind == .hybrid, star.parents.count == 2 {
                Text("\(CreatureLibrary.displayName(for: star.parents[0])) features on a \(CreatureLibrary.displayName(for: star.parents[1])) body")
                    .font(.nunito(.subheadline)).foregroundStyle(theme.muted)
            }
            if star.kind == .mythic && !found {
                Text("A secret recipe. Pair the right two hybrids.").font(.nunito(.subheadline)).foregroundStyle(theme.muted)
            }
            if let n = progress.owned[star.id], n > 0 {
                Text(n == 1 ? "You have 1" : "You have \(n)").font(.nunito(.headline, .black))
            }
            if let morphs = progress.morphs[star.id], !morphs.isEmpty {
                Text("Found: " + morphs.map(\.title).sorted().joined(separator: ", ")).font(.nunito(.subheadline, .bold))
            }
            // First Discoverers, normal version first.
            ForEach(discoverers, id: \.self) { line in
                Label(line, systemImage: "globe.americas.fill")
                    .font(.nunito(.caption, .bold)).foregroundStyle(Theme.Palette.gold)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themedPage()
    }
}
