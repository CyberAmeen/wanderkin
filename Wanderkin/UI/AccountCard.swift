import AuthenticationServices
import SwiftUI

/// Sign in with Apple. Signing in backs your Wanderkin up on the server, which owns each one from then on
/// (no copies, no double claims) and is what trades and friends will run through.
struct AccountCard: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(GameStore.self) private var store
    @State private var nonce = ""
    @State private var problem: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Wanderer account").heading(.title3)
            if !Backend.isConfigured {
                Text("Online play isn't set up in this build.").font(.nunito(.subheadline)).foregroundStyle(theme.muted)
            } else if store.isSignedIn, let sync = store.state.server {
                Label("Signed in with Apple", systemImage: "checkmark.seal.fill")
                    .font(.nunito(.headline, .bold)).foregroundStyle(.tint)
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().paperCard()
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
