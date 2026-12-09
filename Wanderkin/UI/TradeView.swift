import SwiftUI

/// The trade window: both sides in full, preset messages only, both confirm, and any change resets
/// both confirmations. Online (signed in) the other side is a real friend and the server does the swap;
/// otherwise it's a practice partner.
struct TradeView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [UUID] = []
    @State private var error: String?
    @State private var celebrateAt = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                if let s = store.trade {
                    VStack(alignment: .leading, spacing: 16) {
                        if !store.lastTradeArrivals.isEmpty || (store.isOnlineTrade && s.isComplete) { done } else { window(s) }
                    }
                    .padding()
                }
            }
            .themedPage()
            .navigationTitle(store.trade.map { "Trade with \($0.partnerName)" } ?? "Trade")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { store.closeTrade(); dismiss() } } }
        }
        .onAppear {
            if store.trade == nil && !store.isOnlineTrade { store.startPracticeTrade() }
            if let s = store.trade { picked = s.mine.map(\.id) }
        }
        .task {
            // Online: keep the window in step with the server (and the friend on the other side).
            while !Task.isCancelled, store.isOnlineTrade {
                await store.pollOnlineTrade()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    @ViewBuilder private func window(_ s: TradeSession) -> some View {
        Text(store.isOnlineTrade ? "Trading live with your friend. The server checks both sides before anything moves."
             : "Practice partner: sign in with Apple and add a friend to trade for real.")
            .font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
        if let p = store.tradeProblem { Text(p).font(.nunito(.footnote)).foregroundStyle(.red) }

        side(title: "\(s.partnerName) offers", kin: s.theirs, confirmed: s.hasConfirmed(.them))
        side(title: "You offer", kin: s.mine, confirmed: s.hasConfirmed(.me))

        VStack(alignment: .leading, spacing: 10) {
            Text("Pick what to offer").heading(.title3)
            let mine = store.state.kin.filter { !store.untradeable.contains($0.id) }
            if mine.isEmpty {
                Text("Your walking buddy, First Kin and busy animals can't be traded.").font(.nunito(.subheadline))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                ForEach(mine) { k in
                    let on = picked.contains(k.id)
                    Button {
                        if on { picked.removeAll { $0 == k.id } }
                        else if picked.count < TradeSession.maxPerSide { picked.append(k.id) }
                        store.setMyOffer(picked)
                    } label: {
                        VStack(spacing: 2) {
                            CreatureThumbnail(species: k.species, morph: k.morph, coat: k.coat).frame(height: 60)
                            Text(k.name ?? CreatureLibrary.displayName(for: k.species)).font(.nunito(.caption2, .bold)).lineLimit(1)
                        }
                        .padding(6).frame(maxWidth: .infinity)
                        .background(rarityColor(k).opacity(on ? 0.3 : 0.12), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(on ? rarityColor(k) : rarityColor(k).opacity(0.35), lineWidth: on ? 3.5 : 2))
                        .scaleEffect(on ? 1.04 : 1)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: on)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding().paperCard()

        // Preset messages only.
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(s.messages.suffix(4).enumerated()), id: \.offset) { _, m in
                Text("\(m.side == .me ? "You" : s.partnerName): \(m.preset.text)")
                    .font(.nunito(.subheadline, m.side == .me ? .regular : .bold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(TradeMessage.Preset.allCases, id: \.self) { p in
                        Button(p.text) { store.say(p) }.buttonStyle(OutlineButtonStyle())
                    }
                }
            }
        }
        .padding().paperCard()

        if let error { Text(error).foregroundStyle(.red).font(.nunito(.footnote)) }
        Text("Both of you confirm. If either side changes anything, both confirmations reset.")
            .font(.nunito(.caption)).foregroundStyle(theme.muted)
        Button(s.hasConfirmed(.me) ? "Waiting for \(s.partnerName)…" : "Confirm trade") { error = store.confirmTrade() }
            .buttonStyle(InkButtonStyle())
            .disabled(s.hasConfirmed(.me) || (s.mine.isEmpty && s.theirs.isEmpty))
            .frame(maxWidth: .infinity)
        if store.isOnlineTrade {
            Button("Cancel this trade", role: .destructive) { store.cancelOnlineTrade(); dismiss() }
                .font(.nunito(.footnote)).frame(maxWidth: .infinity)
        }
    }

    private func side(title: String, kin: [Wanderkin], confirmed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).heading(.title3)
                Spacer()
                if confirmed {
                    StickerChip(text: "Confirmed", systemImage: "checkmark.seal.fill", fill: Rarity.uncommon.color, foreground: .white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            if kin.isEmpty { Text("Nothing yet").font(.nunito(.subheadline)).foregroundStyle(theme.muted) }
            ForEach(kin) { k in
                HStack(spacing: 12) {
                    CreatureThumbnail(species: k.species, morph: k.morph, coat: k.coat).frame(width: 70, height: 60)
                        .padding(4)
                        .background(rarityColor(k).opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(rarityColor(k), lineWidth: 2))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(k.name ?? CreatureLibrary.displayName(for: k.species)).font(.nunito(.headline, .black))
                            RarityChip(rarity: CreatureLibrary.catalog.info(k.species)?.rarity ?? .common)
                        }
                        Text("\(CreatureLibrary.title(for: k)) · \(k.stage(store.engine.balance).title)")
                            .font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
                        MorphTags(kin: k)
                        Text("\(k.stepsTogether.formatted()) steps walked · traded \(k.tradeCount ?? 0)×")
                            .font(.nunito(.caption2)).foregroundStyle(theme.muted)
                    }
                }
            }
        }
        .padding().paperCard()
    }

    private func rarityColor(_ k: Wanderkin) -> Color { (CreatureLibrary.catalog.info(k.species)?.rarity ?? .common).color }

    private var done: some View {
        VStack(spacing: 14) {
            Text("Trade complete!").heading(.largeTitle)
            ForEach(store.lastTradeArrivals) { k in
                CreatureView(kin: k, animation: .happy).frame(height: 200)
                Text("\(CreatureLibrary.title(for: k)) joined you").font(.nunito(.headline, .bold))
            }
            Button("Done") { store.closeTrade(); dismiss() }.buttonStyle(InkButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .background { SunRays(color: Theme.Palette.gold).frame(width: 700, height: 700).opacity(0.5).allowsHitTesting(false) }
        .overlay { ConfettiBurst(start: celebrateAt, colors: [Theme.Palette.gold, Rarity.rare.color, Color(hex: 0xFF7EB6), Rarity.uncommon.color],
                                 count: 50, originY: 0.25).allowsHitTesting(false).frame(height: 700) }
        .onAppear { celebrateAt = Date(); UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
}
