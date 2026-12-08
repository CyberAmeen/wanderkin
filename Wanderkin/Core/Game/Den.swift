import Foundation

/// Decor you can buy for the den with steps.
public struct DecorCatalog: Codable {
    public struct Item: Codable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var price: Int
    }
    public var items: [Item]

    public static func load(from url: URL) throws -> DecorCatalog {
        try JSONDecoder().decode(DecorCatalog.self, from: Data(contentsOf: url))
    }
    public func item(_ id: String) -> Item? { items.first { $0.id == id } }
}

/// One decor item standing in the den.
public struct PlacedDecor: Codable, Equatable, Identifiable {
    public var id: UUID
    public var item: String
    /// 0 = left edge of the den, 1 = right edge.
    public var x: Double
    /// 0 = back row, 1 = front row.
    public var depth: Double
}

/// The den's light follows the real clock.
public enum TimeOfDay: String, CaseIterable {
    case dawn, day, sunset, night

    public static func at(_ date: Date, calendar: Calendar = .current) -> TimeOfDay {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let h = Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
        switch h {
        case 5..<7.5: return .dawn
        case 7.5..<17.5: return .day
        case 17.5..<20: return .sunset
        default: return .night
        }
    }

    /// Wanderkin nap through the night.
    public var isSleepy: Bool { self == .night }
}

extension GameEngine {
    public enum ShopError: Error, Equatable { case unknownItem, notEnoughSteps(missing: Int) }

    /// Spend walked steps on decor. Steps can only be walked, never bought.
    public func buy(_ itemID: String, catalog: DecorCatalog, state: inout GameState,
                    x: Double, depth: Double) -> Result<PlacedDecor, ShopError> {
        guard let item = catalog.item(itemID) else { return .failure(.unknownItem) }
        let wallet = state.wallet ?? 0
        guard wallet >= item.price else { return .failure(.notEnoughSteps(missing: item.price - wallet)) }
        state.wallet = wallet - item.price
        let placed = PlacedDecor(id: UUID(), item: itemID, x: min(1, max(0, x)), depth: min(1, max(0, depth)))
        state.decor = (state.decor ?? []) + [placed]
        return .success(placed)
    }

    public func moveDecor(_ id: UUID, x: Double, depth: Double? = nil, state: inout GameState) {
        guard let i = state.decor?.firstIndex(where: { $0.id == id }) else { return }
        state.decor?[i].x = min(1, max(0, x))
        if let depth { state.decor?[i].depth = min(1, max(0, depth)) }
    }
}
