import CoreImage.CIFilterBuiltins
import SwiftUI

/// Your friend code (and its QR code), and your friends. No chat: friends are for walking together,
/// visiting dens and trading. Friends connect for real once the game is online.
struct FriendsView: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var entry = ""
    @State private var message: String?
    @State private var showTrade = false
    @State private var tradeMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    AccountCard()

                    if !store.tradeInvites.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Trades").heading(.title3)
                            ForEach(store.tradeInvites) { t in
                                HStack {
                                    FriendAvatar(name: t.partnerName, symbol: "arrow.left.arrow.right")
                                    Text(t.startedByMe ? "Trade with \(t.partnerName)" : "\(t.partnerName) wants to trade")
                                        .font(.nunito(.headline, .bold))
                                    Spacer()
                                    Button("Open") { Task { await store.joinOnlineTrade(t.tradeID); showTrade = true } }
                                        .buttonStyle(InkButtonStyle(compact: true))
                                }
                            }
                        }
                        .padding().paperCard()
                    }
                    if let tradeMessage { Text(tradeMessage).font(.nunito(.footnote)).foregroundStyle(.red) }

                    VStack(spacing: 10) {
                        Text("Your friend code").heading(.title3)
                        Text(store.myFriendCode)
                            .font(.custom(Theme.frauncesBlack, size: 34)).tracking(3).textSelection(.enabled)
                            .foregroundStyle(theme.isAtlas ? Theme.Palette.goldLight : Theme.Palette.ink)
                            .padding(.horizontal, 22).padding(.vertical, 8)
                            .background {
                                // A ticket: candy fill, dashed inner edge.
                                RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0xFFC93C).opacity(theme.isAtlas ? 0.18 : 0.45))
                                RoundedRectangle(cornerRadius: 12).strokeBorder(theme.isAtlas ? Theme.Palette.gold.opacity(0.6) : Theme.Palette.ink.opacity(0.5),
                                                                                style: StrokeStyle(lineWidth: 2, dash: [6, 5])).padding(5)
                            }
                        if let qr = Self.qr(FriendCode.link(store.myFriendCode).absoluteString) {
                            Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                                .frame(width: 180, height: 180)
                                .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 12))
                        }
                        Text("A friend can scan this with their phone's camera, or type your code.")
                            .font(.nunito(.footnote)).foregroundStyle(theme.muted).multilineTextAlignment(.center)
                        ShareLink(item: FriendCode.link(store.myFriendCode)) { Label("Share my code", systemImage: "square.and.arrow.up") }
                            .buttonStyle(OutlineButtonStyle())
                    }
                    .frame(maxWidth: .infinity).padding().paperCard()

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add a friend").heading(.title3)
                        HStack {
                            TextField("WK7Q-4MZP", text: $entry)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                                .font(.nunito(.title3, .bold))
                                .padding(10).background(theme.tile, in: RoundedRectangle(cornerRadius: 10))
                            Button("Add") { Task { message = await store.addFriendAnywhere(entry); if message == nil { entry = "" } } }
                                .buttonStyle(InkButtonStyle(compact: true))
                                .disabled(entry.isEmpty)
                        }
                        if let message { Text(message).font(.nunito(.footnote)).foregroundStyle(.red) }
                    }
                    .padding().paperCard()

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Friends (\(store.state.friends?.count ?? 0))").heading(.title3)
                        if (store.state.friends ?? []).isEmpty {
                            Text("No friends yet. Walking together earns a bonus.").font(.nunito(.subheadline)).foregroundStyle(theme.muted)
                        }
                        ForEach(store.state.friends ?? []) { f in
                            HStack {
                                FriendAvatar(name: f.name)
                                VStack(alignment: .leading) {
                                    Text(f.name).font(.nunito(.headline, .bold))
                                    Text(f.uid != nil ? "\(f.code) · friends online" : "\(f.code) · connects when you sign in").font(.nunito(.caption)).foregroundStyle(theme.muted)
                                }
                                Spacer()
                                Menu {
                                    if let uid = f.uid, store.isSignedIn {
                                        Button("Trade", systemImage: "arrow.left.arrow.right") {
                                            Task {
                                                tradeMessage = await store.startOnlineTrade(with: uid)
                                                if tradeMessage == nil { showTrade = true }
                                            }
                                        }
                                    }
                                    Button("Remove friend", role: .destructive) { store.removeFriendAnywhere(f) }
                                } label: { RoundIcon(systemName: "ellipsis") }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding().paperCard()
                }
                .padding()
            }
            .themedPage()
            .navigationTitle("Friends")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { store.ensureFriendCode() }
            .task { await store.syncWithServer(force: true) }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $showTrade) { TradeView() }
        }
    }

    static func qr(_ text: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A round candy avatar with the friend's initial (each name gets its own colour).
struct FriendAvatar: View {
    let name: String
    var symbol: String? = nil
    private static let colors: [Color] = [Color(hex: 0xFFC93C), Color(hex: 0x5BD16E), Color(hex: 0xFF7EB6), Color(hex: 0x8F7CFF), Color(hex: 0x3DA5FF)]
    var body: some View {
        let color = Self.colors[abs(name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % Self.colors.count]
        Group {
            if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .black)) }
            else { Text(String(name.prefix(1)).uppercased()).font(.custom(Theme.frauncesBlack, size: 20)) }
        }
        .foregroundStyle(.white)
        .frame(width: 42, height: 42)
        .background {
            Circle().fill(Theme.Palette.ink).offset(y: 3)
            Circle().fill(color)
            Circle().strokeBorder(Theme.Palette.ink, lineWidth: 2.5)
        }
    }
}
