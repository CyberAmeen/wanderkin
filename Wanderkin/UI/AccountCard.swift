import AuthenticationServices
import SwiftUI

/// Sign in with Apple. Signing in backs your Wanderkin up on the server, which owns each one from then on
/// (no copies, no double claims) and is what trades and friends will run through.
/// The hosted pages (Firebase Hosting, backend/site). App Review wants the privacy policy reachable in the app.
enum SiteLinks {
    static let privacy = URL(string: "https://wanderkin-7496c.firebaseapp.com/privacy")!
    static let support = URL(string: "https://wanderkin-7496c.firebaseapp.com/support")!
}

struct AccountCard: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(GameStore.self) private var store
    @State private var nonce = ""
    @State private var problem: String?
    @State private var working = false
    @State private var pickingName = false
    @State private var askDelete = false
    @State private var deleting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Wanderer account").heading(.title3)
            if !Backend.isConfigured {
                Text("Online play isn't set up in this build.").font(.nunito(.subheadline)).foregroundStyle(theme.muted)
            } else if store.isSignedIn, let sync = store.state.server {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sync.name ?? "Wanderer").font(.nunito(.title3, .extraBold))
                        Label("Signed in with Apple", systemImage: "checkmark.seal.fill")
                            .font(.nunito(.caption, .bold)).foregroundStyle(.tint)
                    }
                    Spacer()
                    Button(WandererName.parts(sync.name ?? "") == nil ? "Pick a name" : "Change name") { pickingName = true }
                        .buttonStyle(OutlineButtonStyle())
                }
                Text("\(sync.registered.count) of \(store.state.kin.count) Wanderkin safe on the server · \(sync.syncedSteps.formatted()) steps synced")
                    .font(.nunito(.subheadline)).foregroundStyle(theme.muted)
                if let refused = sync.refused, !refused.isEmpty {
                    Text("\(refused.count) couldn't be registered (already claimed or over the limit).")
                        .font(.nunito(.footnote)).foregroundStyle(.orange)
                }
                if let p = store.syncProblem { Text(p).font(.nunito(.footnote)).foregroundStyle(.red) }
                HStack {
                    Button("Sync now") { Task { await store.syncWithServer(force: true) } }
                        .buttonStyle(OutlineButtonStyle())
                    Spacer()
                    Button("Sign out", role: .destructive) { store.signOut() }
                        .font(.nunito(.footnote))
                }
                Button("Delete account", role: .destructive) { askDelete = true }
                    .font(.nunito(.footnote)).frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Text("Sign in to keep your Wanderkin safe on the server. You'll need it for trading and friends.")
                    .font(.nunito(.subheadline)).foregroundStyle(theme.muted)
                SignInWithAppleButton(.signIn) { request in
                    let n = Backend.makeNonce()
                    nonce = n.raw
                    request.requestedScopes = [.fullName]
                    request.nonce = n.hashed
                } onCompletion: { result in
                    handle(result)
                }
                .signInWithAppleButtonStyle(colorScheme == .dark || theme.isAtlas ? .white : .black)
                .frame(height: 48)
                .disabled(working)
                if working { ProgressView() }
                if let problem { Text(problem).font(.nunito(.footnote)).foregroundStyle(.red) }
            }
            HStack(spacing: 16) {
                Link("Privacy policy", destination: SiteLinks.privacy)
                Link("Help & support", destination: SiteLinks.support)
            }
            .font(.nunito(.footnote, .bold))
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
        .sheet(isPresented: $pickingName) { NamePicker(current: store.state.server?.name).presentationDetents([.medium]) }
        .confirmationDialog("Delete your online account? Your friends list, trades and the server copy of your Wanderkin are removed for good. Your game stays on this iPhone.",
                            isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { deleting = true }
        }
        .sheet(isPresented: $deleting) { DeleteAccountSheet().presentationDetents([.medium]) }
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            problem = "Sign in didn't work: \(error.localizedDescription)"
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken, let token = String(data: tokenData, encoding: .utf8) else {
                problem = "Apple didn't send a sign-in token. Try again."
                return
            }
            working = true
            problem = nil
            Task {
                defer { working = false }
                do {
                    let uid = try await Backend.signIn(appleIDToken: token, rawNonce: nonce, fullName: cred.fullName)
                    await store.didSignIn(uid: uid)
                } catch {
                    problem = "Couldn't sign in: \(error.localizedDescription)"
                }
            }
        }
    }
}

/// Choose a Wanderer name from two word wheels (no typing, so every name is kid-safe).
struct NamePicker: View {
    @Environment(\.theme) private var theme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var adjective: String
    @State private var noun: String
    @State private var problem: String?
    @State private var saving = false

    init(current: String?) {
        var rng = SystemRandomNumberGenerator()
        let start = current.flatMap(WandererName.parts) ?? WandererName.random(using: &rng)
        _adjective = State(initialValue: start.adjective)
        _noun = State(initialValue: start.noun)
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("Your Wanderer name").heading(.title3)
            Text("\(adjective) \(noun)").font(.nunito(.largeTitle, .extraBold)).contentTransition(.numericText())
            HStack(spacing: 0) {
                Picker("Word 1", selection: $adjective) { ForEach(WandererName.adjectives, id: \.self) { Text($0) } }
                Picker("Word 2", selection: $noun) { ForEach(WandererName.nouns, id: \.self) { Text($0) } }
            }
            .pickerStyle(.wheel)
            .frame(height: 150)
            HStack {
                Button("Shuffle", systemImage: "dice") {
                    var rng = SystemRandomNumberGenerator()
                    let r = WandererName.random(using: &rng)
                    withAnimation { adjective = r.adjective; noun = r.noun }
                }
                .buttonStyle(OutlineButtonStyle())
                Spacer()
                Button(saving ? "Saving…" : "Save") {
                    saving = true
                    Task {
                        problem = await store.setWandererName(adjective: adjective, noun: noun)
                        saving = false
                        if problem == nil { dismiss() }
                    }
                }
                .buttonStyle(InkButtonStyle(compact: true))
                .disabled(saving)
            }
            if let problem { Text(problem).font(.nunito(.footnote)).foregroundStyle(.red) }
            Text("Friends and trade partners see this name.").font(.nunito(.caption)).foregroundStyle(theme.muted)
        }
        .padding(20)
        .themedPage()
    }
}

/// Last step of deleting the account: confirm with Apple (so Apple's sign-in for Wanderkin is revoked too).
struct DeleteAccountSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 14) {
            Text("Confirm with Apple").heading(.title3)
            Text("Sign in once more to confirm it's you. Then your online account is deleted.")
                .font(.nunito(.subheadline)).foregroundStyle(theme.muted).multilineTextAlignment(.center)
            SignInWithAppleButton(.continue) { request in
                request.requestedScopes = []
            } onCompletion: { result in
                guard case .success(let auth) = result,
                      let cred = auth.credential as? ASAuthorizationAppleIDCredential else {
                    if case .failure(let e) = result, (e as? ASAuthorizationError)?.code != .canceled {
                        problem = e.localizedDescription
                    }
                    return
                }
                let code = cred.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
                working = true
                Task {
                    problem = await store.deleteAccount(appleAuthorizationCode: code)
                    working = false
                    if problem == nil { dismiss() }
                }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark || theme.isAtlas ? .white : .black)
            .frame(height: 48)
            .disabled(working)
            if working { ProgressView() }
            if let problem { Text(problem).font(.nunito(.footnote)).foregroundStyle(.red) }
            Button("Cancel") { dismiss() }.buttonStyle(OutlineButtonStyle())
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themedPage()
    }
}
