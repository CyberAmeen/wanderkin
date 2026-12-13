import Foundation
import Observation

/// Holds the player's game, saves it on the phone, and feeds it real steps.
/// (Later the server becomes the source of truth; this stays as the local cache.)
@MainActor
@Observable
final class GameStore {
    private(set) var state: GameState
    /// Things to celebrate, oldest first (a hatch, growing up, the gift egg).
    private(set) var pendingEvents: [GameEvent] = []
    private(set) var stepsToday: Int = 0
    /// A short message when step counting isn't working.
    private(set) var stepProblem: String?

    private(set) var engine = GameEngine(live: GameStore.loadLiveConfig(), coats: CreatureLibrary.coatCatalog,
                                           catalog: CreatureLibrary.catalog)

    /// Events running right now (for the Home banner).
    var activeEvents: [LiveConfig.Event] { engine.live?.activeEvents(at: Date()) ?? [] }

    /// Sky events (full moon, new moon, meteor showers, eclipses) are switched on from the server.
    var skyEventsOn: Bool { engine.live?.isOn("skyEvents") ?? false }
    var skyNow: [SkyEventKind] {
        skyEventsOn ? SkyCalendar.activeKinds(at: Date(), eclipses: engine.live?.eclipses ?? SkyCalendar.defaultEclipses) : []
    }
    var skyUpcoming: [SkyEvent] {
        skyEventsOn ? SkyCalendar.upcoming(after: Date(), count: 3, eclipses: engine.live?.eclipses ?? SkyCalendar.defaultEclipses) : []
    }

    /// A server feature switch ("skyEvents", "kinWeb", "firsts", "migration").
    func isOn(_ flag: String) -> Bool { engine.live?.isOn(flag) ?? false }

    /// Dev tools: try a flagged feature on this phone before the server switch is on (not saved).
    func devSetFlag(_ flag: String, _ on: Bool) {
        var live = engine.live ?? LiveConfig()
        var flags = live.flags ?? [:]
        flags[flag] = on
        live.flags = flags
        engine.live = live
    }

    func devSetSkyEvents(_ on: Bool) { devSetFlag("skyEvents", on) }

    /// Ask the server for newer live events; keep and cache them if they're newer than what we have.
    func refreshLiveConfig() async {
        guard let fresh = await Backend.fetchLiveConfig(), fresh.version > (engine.live?.version ?? 0) else { return }
        engine.live = fresh
        let cache = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("live.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(fresh).write(to: cache, options: .atomic)
    }

    /// The newest live config we have: a cached server copy if newer than the bundled one.
    /// (Fetching from the server comes with the backend.)
    static func loadLiveConfig() -> LiveConfig? {
        var best: LiveConfig?
        if let url = Bundle.main.url(forResource: "live", withExtension: "json", subdirectory: "Data"),
           let data = try? Data(contentsOf: url) { best = try? LiveConfig.load(from: data) }
        let cache = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("live.json")
        if let data = try? Data(contentsOf: cache), let cached = try? LiveConfig.load(from: data),
           cached.version > (best?.version ?? 0) { best = cached }
        return best
    }
    private let source: PedometerStepSource
    @ObservationIgnored private var rng = SystemRandomNumberGenerator()
    @ObservationIgnored private var isRefreshing = false
    private let saveURL: URL

    init(source: PedometerStepSource = PedometerStepSource()) {
        self.source = source
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        saveURL = dir.appendingPathComponent(DemoMode.isOn ? "game-demo.json" : "game.json")
        if DemoMode.isOn {
            // Screenshot mode: a fixed demo game, never the player's real save.
            state = GameState(createdAt: Date())   // every stored property set before using the engine
            state = DemoMode.makeState(engine: engine)
            for flag in DemoMode.flags { devSetFlag(flag, true) }
            stepsToday = 7_842
            return
        }
        if let data = try? Data(contentsOf: saveURL) {
            if let saved = try? JSONDecoder().decode(GameState.self, from: data) {
                state = saved
            } else {
                // Never overwrite a save we couldn't read (a future update can still rescue it).
                let backup = dir.appendingPathComponent("game-unreadable-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.copyItem(at: saveURL, to: backup)
                state = GameState(createdAt: Date())
            }
        } else {
            state = GameState(createdAt: Date())
        }
        if !engine.repair(&state).isEmpty { save() }
    }

    // MARK: Player actions

    func pickStarter(pattern: Int) {
        engine.pickStarter(pattern: pattern, state: &state, now: Date())
        save()
        Task { await refresh() }
    }

    func name(_ kinID: UUID, _ name: String) {
        engine.name(kinID, name, state: &state)
        save()
    }

    func setBuddy(_ kinID: UUID) {
        engine.setBuddy(kinID, state: &state)
        save()
    }

    /// Start a pairing egg. Returns a message if it isn't allowed.
    func startPairing(_ a: UUID, _ b: UUID) -> String? {
        switch engine.startPairing(a, b, catalog: CreatureLibrary.catalog, state: &state, now: Date()) {
        case .success:
            save()
            return nil
        case .failure(.notOwned): return "Pick two of your Wanderkin."
        case .failure(.alreadyPairing): return "One of them is already looking after an egg."
        case .failure(.away): return "One of them is out on a trip."
        case .failure(.notAllowed(let reason)): return reason
        }
    }

    var busyParents: Set<UUID> { engine.busyParents(state).union(engine.awayKin(state)) }

    // MARK: Friends

    var myFriendCode: String { state.friendCode ?? "…" }

    /// Make this player's friend code the first time it's needed.
    func ensureFriendCode() {
        guard state.friendCode == nil else { return }
        _ = engine.myFriendCode(state: &state)
        save()
    }

    /// Add a friend by code; returns a message if it didn't work.
    func addFriend(_ code: String) -> String? {
        ensureFriendCode()
        switch engine.addFriend(code: code, state: &state, now: Date()) {
        case .success: save(); return nil
        case .failure(.invalidCode): return "That code doesn't look right. Check it and try again."
        case .failure(.ownCode): return "That's your own code!"
        case .failure(.alreadyFriends): return "You're already friends."
        case .failure(.tooMany): return "Your friend list is full."
        }
    }

    func removeFriend(_ code: String) {
        engine.removeFriend(code, state: &state)
        save()
    }

    /// The phone's camera opened a wanderkin://friend/<code> link.
    func handle(url: URL) {
        if let code = FriendCode.code(from: url) { Task { _ = await addFriendAnywhere(code) } }
    }

    // MARK: Trading

    /// The open trade window, if any.
    private(set) var trade: TradeSession?
    @ObservationIgnored private var partner: PracticePartner?
    /// Set when a trade finishes: the animals that arrived.
    private(set) var lastTradeArrivals: [Wanderkin] = []

    var untradeable: Set<UUID> { engine.untradeable(state) }

    /// Open a trade with a practice partner (until the server can match real players).
    func startPracticeTrade() {
        let p = PracticePartner(name: PracticePartner.names.randomElement()!)
        partner = p
        var s = TradeSession(partnerName: p.name)
        s.setOffer(PracticePartner.makeOffer(coats: engine.coats), side: .them)
        s.say(.hello, from: .them, at: Date())
        trade = s
        lastTradeArrivals = []
    }

    func setMyOffer(_ ids: [UUID]) {
        if let id = onlineTradeID {
            Task {
                do { try await Backend.setTradeOffer(id, kinIDs: ids.map(\.uuidString)) } catch { tradeProblem = error.localizedDescription }
                await pollOnlineTrade()
            }
            return
        }
        guard var s = trade else { return }
        s.setOffer(ids.compactMap { id in state.kin.first { $0.id == id } }, side: .me)
        trade = s
        partnerReacts(confirming: false)
    }

    func say(_ m: TradeMessage.Preset) {
        if let id = onlineTradeID {
            Task { try? await Backend.sayInTrade(id, m); await pollOnlineTrade() }
            return
        }
        trade?.say(m, from: .me, at: Date())
    }

    /// I confirm the trade as shown. The partner then decides; if both confirmed, the trade happens.
    func confirmTrade() -> String? {
        if let id = onlineTradeID, let s = trade {
            if let blocked = s.mine.first(where: { untradeable.contains($0.id) }) {
                return state.buddyID == blocked.id ? "Your walking buddy can't be traded. Pick another buddy first."
                    : "One of them is busy (on a trip, with an egg, or your First Kin)."
            }
            Task {
                do { try await Backend.confirmTrade(id, revision: s.revision) } catch { tradeProblem = error.localizedDescription }
                await pollOnlineTrade()
            }
            return nil
        }
        guard var s = trade else { return nil }
        s.confirm(.me, revision: s.revision)
        trade = s
        partnerReacts(confirming: true)
        guard let done = trade, done.isComplete else { return nil }
        switch engine.completeTrade(done, me: "You", state: &state, now: Date()) {
        case .success(let arrived):
            lastTradeArrivals = arrived
            trade?.say(.thanks, from: .them, at: Date())
            save()
            return nil
        case .failure(.isBuddy): return "Your walking buddy can't be traded. Pick another buddy first."
        case .failure(.firstKin): return "Your First Kin stays with you."
        case .failure(.busy): return "One of them is on a trip or looking after an egg."
        case .failure: return "That trade couldn't go through."
        }
    }

    func closeTrade() {
        if onlineTradeID != nil {
            // Leaving the window keeps an online trade open; it stays under Trade requests until someone cancels.
            onlineTradeID = nil
            trade = nil
            return
        }
        if trade?.isComplete != true { trade?.cancel() }
        trade = nil
    }

    // MARK: Online trades (signed in, with a friend)

    /// The online trade shown in the window, if any.
    private(set) var onlineTradeID: String?
    private(set) var tradeInvites: [Backend.TradeInvite] = []
    private(set) var tradeProblem: String?
    var isOnlineTrade: Bool { onlineTradeID != nil }

    /// Open a trade with a friend. Their animals and yours are checked by the server.
    func startOnlineTrade(with friendUID: String) async -> String? {
        await syncWithServer(force: true) // what you offer must be registered first
        do {
            let id = try await Backend.openTrade(with: friendUID)
            await joinOnlineTrade(id)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func joinOnlineTrade(_ id: String) async {
        partner = nil
        trade = nil
        lastTradeArrivals = []
        tradeProblem = nil
        onlineTradeID = id
        await pollOnlineTrade()
    }

    func cancelOnlineTrade() {
        guard let id = onlineTradeID else { return }
        tradeInvites.removeAll { $0.tradeID == id }
        onlineTradeID = nil
        trade = nil
        Task { try? await Backend.cancelTrade(id) }
    }

    /// Refresh the open window from the server (the window calls this every couple of seconds).
    func pollOnlineTrade() async {
        guard let id = onlineTradeID else { return }
        do {
            let snap = try await Backend.trade(id)
            guard onlineTradeID == id else { return }
            trade = snap.session
            if snap.status == "done" { applyOnlineTrade(snap) }
            tradeProblem = nil
        } catch {
            tradeProblem = "Couldn't reach the trade. Check your connection."
        }
    }

    /// Fetch trade requests, and carry out any trade that finished while this phone wasn't looking.
    private func syncTrades() async throws {
        let all = try await Backend.openTrades()
        tradeInvites = all.filter { $0.status == "open" }
        let applied = Set(state.server?.appliedTrades ?? [])
        for t in all where t.status == "done" && !applied.contains(t.tradeID) {
            applyOnlineTrade(try await Backend.trade(t.tradeID))
        }
    }

    /// The server already swapped owners; make this phone match: your offer leaves, theirs arrives.
    private func applyOnlineTrade(_ snap: Backend.TradeSnapshot) {
        guard var sync = state.server, !(sync.appliedTrades ?? []).contains(snap.tradeID) else { return }
        let leaving = Set(snap.offers[snap.me] ?? [])
        state.kin.removeAll { leaving.contains($0.id.uuidString) }
        if let b = state.buddyID, leaving.contains(b.uuidString) { state.buddyID = nil }
        let have = Set(state.kin.map(\.id))
        let arrived = snap.offer(snap.partner).filter { !have.contains($0.id) }
        state.kin += arrived
        arrived.forEach { state.markDiscovered($0.species) }
        state.trades = (state.trades ?? 0) + 1
        leaving.forEach { sync.registered[$0] = nil }
        arrived.forEach { sync.registered[$0.id.uuidString] = $0.name ?? "" }
        sync.appliedTrades = (sync.appliedTrades ?? []) + [snap.tradeID]
        state.server = sync
        tradeInvites.removeAll { $0.tradeID == snap.tradeID }
        if onlineTradeID == snap.tradeID { lastTradeArrivals = arrived }
        save()
    }

    private func partnerReacts(confirming: Bool) {
        guard let p = partner, var s = trade else { return }
        let r = p.react(to: s)
        if let m = r.message, s.messages.last?.preset != m || s.messages.last?.side != .them { s.say(m, from: .them, at: Date()) }
        if r.confirms && confirming { s.confirm(.them, revision: s.revision) }
        trade = s
    }

    // MARK: Elders

    func mergeIntoElder(keeper: UUID, others: [UUID]) -> Result<Wanderkin, GameEngine.ElderError> {
        let result = engine.mergeIntoElder(keeper: keeper, others: others, state: &state)
        if case .success = result {
            state.server?.queueElderMerge(keeper: keeper, others: others)
            save()
            Task { await syncWithServer(force: true) }
        }
        return result
    }

    // MARK: Expeditions

    var awayKin: Set<UUID> { engine.awayKin(state) }
    let expeditionRules = ExpeditionBalance()

    /// Send a Wanderkin exploring; returns a message if it can't go.
    func sendOnExpedition(_ kinID: UUID, length: TripLength) -> String? {
        switch engine.sendOnExpedition(kinID, length: length, rules: expeditionRules, state: &state, now: Date()) {
        case .success:
            save()
            return nil
        case .failure(.isBuddy): return "Your walking buddy stays with you. Pick someone else."
        case .failure(.alreadyAway): return "They're already out exploring."
        case .failure(.tooManyTrips): return "Only \(expeditionRules.maxTrips) trips at a time."
        case .failure(.notOwned): return "Pick one of your Wanderkin."
        }
    }

    /// Open a returned trip and keep what it found.
    func collectExpedition(_ tripID: UUID) -> ExpeditionFind? {
        let find = engine.collectExpedition(tripID, decor: Self.decorCatalog, rules: expeditionRules,
                                            state: &state, rng: &rng)
        save()
        return find
    }

    static let decorCatalog: DecorCatalog = {
        guard let url = Bundle.main.url(forResource: "decor", withExtension: "json", subdirectory: "Data"),
              let c = try? DecorCatalog.load(from: url) else { return DecorCatalog(items: []) }
        return c
    }()

    /// Buy decor with walked steps; returns a message if it can't.
    // MARK: Living den (design doc: "Your den > Living den")

    /// Today's wishes (starts a new den day when the date changes).
    var denWishes: [Wish] {
        guard let d = state.denDay, d.day == DayKey.of(Date()) else { return [] }
        return d.wishes
    }

    /// Roll today's wishes if the day changed (call when the den appears).
    func startDenDay() {
        let before = state.denDay?.day
        var rng = SystemRandomNumberGenerator()
        // Phase 1 of the living den: only wishes the den can already grant (treats, toys and photos come later).
        let hasCushion = (state.decor ?? []).contains { $0.item == "bed_cushion" }
        // Phase 2: treat wishes once there's something in the pantry, play wishes for toys you own.
        let pantry = state.supplies ?? DenSupplies()
        engine.denDay(state: &state, now: Date(), allowed: { kind in
            switch kind {
            case .pet, .pond, .sitWith, .walk: true
            case .nap: hasCushion
            case .treat(let t): pantry.count(t) > 0
            case .play(let toy): pantry.toys.contains(toy)
            case .photo: false
            }
        }, rng: &rng)
        if state.denDay?.day != before { save() }
    }

    /// The player petted, played with or fed an animal. Returns bond points added (0 once today's cap is hit).
    @discardableResult
    func denTouch(_ kinID: UUID, _ how: DenTouch) -> Int {
        let before = state.kin.first { $0.id == kinID }
        let added = engine.touch(kinID, how, state: &state, now: Date())
        let after = state.kin.first { $0.id == kinID }
        if added > 0 || before?.personality != after?.personality { save() }
        return added
    }

    /// Something the player just did in the den might grant a wish. Returns the step reward (0 if none).
    @discardableResult
    func denDid(_ kinID: UUID, _ kind: Wish.Kind) -> Int {
        var total = 0
        for w in engine.wishesMatching(kinID, kind, state: state) {
            total += engine.grantWish(w.id, state: &state) ?? 0
        }
        if total > 0 { save() }
        return total
    }

    /// Walk wishes are granted from the den's tag once the steps are walked.
    @discardableResult
    func grantWish(_ wishID: UUID) -> Int {
        guard let reward = engine.grantWish(wishID, state: &state) else { return 0 }
        save()
        return reward
    }

    // MARK: Living den phase 2 (pantry, toys, friendships)

    var supplies: DenSupplies { state.supplies ?? DenSupplies() }

    func buyTreat(_ t: DenTreat, count: Int = 1) -> String? {
        switch engine.buyTreat(t, count: count, state: &state) {
        case .success: save(); return nil
        case .failure(let e): return Self.denShopMessage(e)
        }
    }

    func buyToy(_ toy: DenToy) -> String? {
        switch engine.buyToy(toy, state: &state) {
        case .success: save(); return nil
        case .failure(let e): return Self.denShopMessage(e)
        }
    }

    private static func denShopMessage(_ e: GameEngine.DenShopError) -> String {
        switch e {
        case .notForSale: "That one can only be found on trips."
        case .alreadyOwned: "You already have that toy."
        case .notEnoughSteps(let missing): "Walk \(missing.formatted()) more steps first."
        case .noneLeft: "The basket is out of those."
        }
    }

    /// An animal ate a treat from the basket. Returns bond added (nil if the basket had none left).
    @discardableResult
    func feed(_ kinID: UUID, _ t: DenTreat) -> Int? {
        guard case .success(let added) = engine.feed(kinID, t, state: &state, now: Date()) else { return nil }
        save()
        return added
    }

    func addFriendship(_ a: UUID, _ b: UUID) {
        if engine.addFriendship(a, b, state: &state, now: Date()) > 0 { save() }
    }

    /// Each animal's best friend, if it has one.
    var bestFriends: [UUID: UUID] {
        var out: [UUID: UUID] = [:]
        for k in state.kin { if let f = engine.bestFriend(of: k.id, state: state) { out[k.id] = f } }
        return out
    }

    func mood(_ kinID: UUID) -> DenMood { engine.mood(kinID, state: state, now: Date()) }

    func setRestSpot(_ kinID: UUID, x: Double, depth: Double) {
        engine.setRestSpot(kinID, x: x, depth: depth, state: &state)
        save()
    }

    func discoverFavoriteDecor(_ kinID: UUID) {
        engine.discoverFavoriteDecor(kinID, state: &state)
        save()
    }

    func moveDecor(_ id: UUID, x: Double, depth: Double) {
        engine.moveDecor(id, x: x, depth: depth, state: &state)
        save()
    }

    func buyDecor(_ itemID: String) -> String? {
        let result = engine.buy(itemID, catalog: Self.decorCatalog, state: &state,
                                x: .random(in: 0.1...0.9), depth: [0.0, 0.45, 0.9].randomElement()!)
        switch result {
        case .success:
            save()
            return nil
        case .failure(.notEnoughSteps(let missing)): return "Walk \(missing.formatted()) more steps first."
        case .failure(.unknownItem): return "That item isn't in the shop."
        }
    }

    func devGive(_ species: String, morph: Morph? = nil, carried: Carried? = nil) {
        engine.devGive(species, morph: morph, carried: carried, state: &state, now: Date())
        save()
    }

    func dismissEvent() {
        if !pendingEvents.isEmpty { pendingEvents.removeFirst() }
    }

    // MARK: Steps

    /// Ask the phone for steps since the last count and apply them.
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let now = Date()
        if DemoMode.isOn { return }
        guard source.isAvailable else {
            stepProblem = "This device can't count steps. Use the dev buttons to test."
            return
        }
        do {
            // Today's counter starts at 0 on the day you install (Amin): count from install time on day one.
            let midnight = Calendar.current.startOfDay(for: now)
            stepsToday = try await source.steps(from: max(midnight, state.createdAt), to: now)
            stepProblem = nil
            guard let from = state.stepsCountedThrough else { return }
            let steps = try await source.steps(from: from, to: now)
            apply(steps, through: now)
            Task { await syncWithServer() }
        } catch {
            stepProblem = source.isDenied
                ? "Wanderkin needs Motion & Fitness access to count steps. Turn it on in Settings > Privacy & Security > Motion & Fitness."
                : "Couldn't read steps: \(error.localizedDescription)"
        }
    }

    // MARK: Online (Sign in with Apple)

    /// A short message when the last server sync failed.
    private(set) var syncProblem: String?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var lastSyncAttempt: Date?

    var isSignedIn: Bool { state.server != nil && Backend.currentUID == state.server?.uid }

    func didSignIn(uid: String) async {
        if state.server?.uid != uid { state.server = ServerSync(uid: uid) }
        save()
        await syncWithServer(force: true)
    }

    /// Pick a Wanderer name (two preset words). Returns an error message, or nil when saved.
    func setWandererName(adjective: String, noun: String) async -> String? {
        guard isSignedIn else { return "Sign in first." }
        do {
            let name = try await Backend.setName(adjective: adjective, noun: noun)
            state.server?.name = name
            save()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func signOut() {
        Backend.signOut()
        state.server = nil
        save()
    }

    /// Delete the online account. Your Wanderkin stay in the game on this phone; friends and the server copy go.
    /// Returns an error message, or nil when done.
    func deleteAccount(appleAuthorizationCode: String?) async -> String? {
        guard isSignedIn else { return "You're not signed in." }
        do {
            _ = try await Backend.deleteAccount(appleAuthorizationCode: appleAuthorizationCode)
            state.server = nil
            // Online friends lived on the server; keep only friends added on this phone.
            state.friends = state.friends?.filter { $0.uid == nil }
            worldFirsts = [:]
            newFirsts = []
            migrationStatus = nil
            save()
            return nil
        } catch {
            return "Couldn't delete the account: \(error.localizedDescription)"
        }
    }

    /// Send new steps and register new or renamed Wanderkin. Runs after each step refresh (at most every 2 minutes
    /// unless forced) and right after signing in. Offline or signed out: does nothing.
    func syncWithServer(force: Bool = false) async {
        guard !isSyncing, var sync = state.server, Backend.currentUID == sync.uid else { return }
        let now = Date()
        if !force, let last = lastSyncAttempt, now.timeIntervalSince(last) < 120 { return }
        isSyncing = true
        lastSyncAttempt = now
        defer { isSyncing = false }
        do {
            let total = state.totalSteps
            let steps = sync.pendingSteps(totalSteps: total)
            if steps > 0 {
                _ = try await Backend.syncSteps(steps, from: sync.syncedAt ?? state.createdAt, to: now)
                sync.syncedSteps = total
                sync.syncedAt = now
            }
            for ids in sync.pendingMerges ?? [] {
                _ = try await Backend.mergeElder(ids)
                sync.finishMerge(ids)
            }
            let kin = state.kin
            let pending = sync.pendingKin(kin)
            if !pending.isEmpty {
                let result = try await Backend.registerKin(pending.map(\.serverUpload))
                sync.apply(accepted: result.accepted, refused: result.refused, kin: kin)
                newFirsts += result.firsts
            }
            try await syncFriends(&sync)
            state.server = sync
            try await syncTrades()
            sync = state.server ?? sync
            await refreshCommunity()
            syncProblem = nil
        } catch {
            syncProblem = "Couldn't reach the Wanderkin server. It'll try again soon."
        }
        // Only write back the server bookkeeping; the rest of the game may have moved on meanwhile.
        if state.server?.uid == sync.uid {
            state.server = sync
            save()
        }
    }

    // MARK: Community firsts and the Great Migration (flags "firsts", "migration")

    /// Every First Discoverer worldwide, and the ones you just claimed (for the Home banner).
    private(set) var worldFirsts: [String: WorldFirst] = [:]
    var newFirsts: [String] = []
    private var firstsFetchedAt: Date?
    private(set) var migrationStatus: MigrationStatus?

    var currentMigration: Migration? { isOn("migration") ? engine.live?.migration(at: Date()) : nil }

    /// Firsts at most every 6 hours (sooner after you claim one), Migration at most every 15 minutes.
    func refreshCommunity(force: Bool = false) async {
        guard isSignedIn else { return }
        let now = Date()
        if isOn("firsts"), force || !newFirsts.isEmpty || firstsFetchedAt.map({ now.timeIntervalSince($0) > 6 * 3600 }) ?? true,
           let f = try? await Backend.worldFirsts() {
            worldFirsts = f
            firstsFetchedAt = now
        }
        if let m = currentMigration,
           force || migrationStatus.map({ now.timeIntervalSince($0.fetchedAt) > 15 * 60 || $0.month != m.month }) ?? true,
           let status = try? await Backend.migrationStatus() {
            migrationStatus = status
            if engine.claimMigrationReward(m, status: status, state: &state) != nil { save() }
        }
    }

    /// Reserve the friend code, send friends added offline, then take the server's list.
    private func syncFriends(_ sync: inout ServerSync) async throws {
        if sync.friendCodeConfirmed != true {
            let mine = try await Backend.friendCode(preferred: state.friendCode)
            if !mine.code.isEmpty { state.friendCode = mine.code }
            if !mine.name.isEmpty { sync.name = mine.name }
            sync.friendCodeConfirmed = true
        }
        for f in (state.friends ?? []) where f.uid == nil {
            _ = try? await Backend.addFriend(code: f.code) // not-found codes just stay local
        }
        let server = try await Backend.friends()
        state.friends = Friend.merge(server: server, local: state.friends ?? [])
    }

    /// Add a friend: on the server when signed in (they see you too), otherwise on this phone for now.
    func addFriendAnywhere(_ code: String) async -> String? {
        guard isSignedIn else { return addFriend(code) }
        guard let normalized = FriendCode.normalize(code) else {
            return "That code doesn't look right. Check it and try again."
        }
        do {
            let f = try await Backend.addFriend(code: normalized)
            var list = state.friends ?? []
            list.removeAll { $0.code == f.code }
            list.append(f)
            state.friends = list
            save()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func removeFriendAnywhere(_ friend: Friend) {
        removeFriend(friend.code)
        if let uid = friend.uid, isSignedIn { Task { try? await Backend.removeFriend(uid: uid) } }
    }

    // MARK: Developer tools (prototype only)

    func addDevSteps(_ n: Int, partySize: Int = 1) {
        stepsToday += n
        apply(n, through: state.stepsCountedThrough ?? Date(), partySize: partySize)
    }

    func resetGame() {
        let account = state.server.map { ServerSync(uid: $0.uid) }
        state = GameState(createdAt: Date())
        state.server = account
        pendingEvents = []
        save()
    }

    /// Pretend the game started yesterday, to test the day-two gift egg.
    func devMakeItTomorrow() {
        state.createdAt = state.createdAt.addingTimeInterval(-24 * 3600)
        pendingEvents += engine.grantGiftEggIfDue(state: &state, now: Date())
        save()
    }

    // MARK: Private

    private func apply(_ steps: Int, through time: Date, partySize: Int = 1) {
        let events = engine.addSteps(steps, through: time, partySize: partySize, state: &state, rng: &rng)
        pendingEvents += events
        save()
    }

    /// Swap in a changed state (for game rules that live in extensions, like the Daily Trail) and save it.
    func replaceState(_ s: GameState) {
        state = s
        save()
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: saveURL, options: .atomic)
        } catch {
            print("Save failed: \(error)")
        }
        updateWidgets()
    }
}
