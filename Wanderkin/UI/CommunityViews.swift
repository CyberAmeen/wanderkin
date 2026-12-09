import SwiftUI

/// "You're the first Wanderer on Earth to hatch a Shadow Fox!" (flag `firsts`).
struct NewFirstBanner: View {
    @Environment(\.theme) private var theme
    let keys: [String]
    var dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "globe.americas.fill").font(.title).foregroundStyle(Theme.Palette.gold)
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: "World first!")
                Text("You're the first Wanderer on Earth to hatch \(Self.names(keys)).").heading(.title3)
                Text("Your name is on it forever.").font(.nunito(.subheadline)).foregroundStyle(theme.muted)
            }
            Spacer(minLength: 0)
            Button(action: dismiss) { Image(systemName: "xmark").font(.headline) }
                .buttonStyle(.plain).foregroundStyle(theme.muted).accessibilityLabel("Dismiss")
        }
        .padding().paperCard()
    }

    /// "a Shadow Fox", "a Fox and a Cloud Owl"
    static func names(_ keys: [String]) -> String {
        let parts = keys.compactMap(WorldFirst.parse).map { p in
            ((p.morph.map { $0.title + " " } ?? "") + CreatureLibrary.displayName(for: p.species))
        }
        let withArticle = parts.map { n -> String in
            let vowel = n.first.map { "AEIOU".contains($0) } ?? false
            return (vowel ? "an " : "a ") + n
        }
        switch withArticle.count {
        case 0: return "something new"
        case 1: return withArticle[0]
        default: return withArticle.dropLast().joined(separator: ", ") + " and " + withArticle.last!
        }
    }
}

/// The month's shared walking goal: a world progress bar and your share (flag `migration`).
struct MigrationCard: View {
    @Environment(\.theme) private var theme
    let migration: Migration
    let status: MigrationStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(text: "Great Migration")
                Spacer()
                if let status, status.goalReached(migration) {
                    Text("Goal reached!").font(.nunito(.caption, .black)).foregroundStyle(Theme.Palette.gold)
                }
            }
            Text(migration.title).heading(.title3)
            Text(migration.blurb).font(.nunito(.subheadline))
            if let status {
                ThemedBar(value: status.progress(migration))
                Text("\(Self.km(status.totalKm)) of \(Self.km(migration.goalKm)) walked by everyone")
                    .font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
                Text(status.myKm >= migration.minimumKm
                     ? "Your share: \(Self.km(status.myKm)). You're in for the reward!"
                     : "Your share: \(Self.km(status.myKm)). Walk \(Self.km(migration.minimumKm)) this month to share the reward.")
                    .font(.nunito(.subheadline, .bold))
            } else {
                Text("Sign in on the Friends tab to join in.").font(.nunito(.caption, .bold)).foregroundStyle(theme.muted)
            }
        }
        .padding().paperCard()
    }

    static func km(_ v: Double) -> String {
        v >= 100 ? "\(Int(v.rounded()).formatted()) km" : String(format: "%.1f km", v)
    }
}
