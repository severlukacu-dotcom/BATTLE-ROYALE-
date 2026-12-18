import Combine
import Foundation

struct Preferences: Codable, Equatable {
    var audio = true
    var haptics = true
    var highFrameRate = false
    var firstPerson = false
    var sensitivity: Float = 1
    private var ultraResolution: Bool? = nil

    init() {}

    var wantsUltra: Bool {
        get { ultraResolution ?? false }
        set { ultraResolution = newValue }
    }
}

final class MatchStore: ObservableObject {
    @Published var config: MatchConfig { didSet { encode(config, key: Keys.config) } }
    @Published var preferences: Preferences { didSet { encode(preferences, key: Keys.preferences) } }
    @Published private(set) var history: [MatchResult]
    @Published private(set) var saved: MatchState?

    private enum Keys {
        static let config = "vip.config.v1"
        static let preferences = "vip.preferences.v1"
        static let history = "vip.history.v1"
        static let snapshot = "vip.active.v1"
    }

    private let defaults = UserDefaults.standard

    init() {
        let database = UserDefaults.standard
        config = Self.decode(MatchConfig.self, data: database.data(forKey: Keys.config)) ?? MatchConfig()
        preferences = Self.decode(Preferences.self, data: database.data(forKey: Keys.preferences)) ?? Preferences()
        history = Self.decode([MatchResult].self, data: database.data(forKey: Keys.history)) ?? []
        if let state = Self.decode(MatchState.self, data: database.data(forKey: Keys.snapshot)),
           state.outcome == nil, !state.actors.isEmpty,
           state.actors.enumerated().allSatisfy({ $0.offset == $0.element.id &&
               $0.element.slots.indices.contains($0.element.selected) }) {
            saved = state
        }
    }

    func save(_ state: MatchState, publish: Bool = true) {
        guard state.outcome == nil else { return }
        encode(state, key: Keys.snapshot)
        if publish { saved = state }
    }

    func clearSaved() {
        saved = nil
        defaults.removeObject(forKey: Keys.snapshot)
    }

    @discardableResult
    func finish(_ state: MatchState) -> MatchResult {
        if let existing = history.first(where: { $0.id == state.id }) {
            clearSaved()
            return existing
        }
        let result = MatchResult(state)
        history = Array(([result] + history).prefix(30))
        encode(history, key: Keys.history)
        clearSaved()
        return result
    }

    private func encode<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, data: Data?) -> T? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
