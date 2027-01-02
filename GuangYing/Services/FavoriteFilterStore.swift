import Combine
import Foundation

/// Persists favorited filter preset IDs locally in UserDefaults (no network).
@MainActor
final class FavoriteFilterStore: ObservableObject {
    static let shared = FavoriteFilterStore()

    private let storageKey = "guangying.favoriteFilterIDs"
    @Published private(set) var favoriteIDs: [String] = []

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: storageKey) ?? []
        self.favoriteIDs = saved.filter { $0 != FilterPreset.originalID }
    }

    func isFavorite(_ id: String) -> Bool {
        favoriteIDs.contains(id)
    }

    func toggle(_ id: String) {
        guard id != FilterPreset.originalID else { return }
        if let index = favoriteIDs.firstIndex(of: id) {
            favoriteIDs.remove(at: index)
        } else {
            favoriteIDs.insert(id, at: 0)
        }
        UserDefaults.standard.set(favoriteIDs, forKey: storageKey)
    }

    var favoritePresets: [FilterPreset] {
        favoriteIDs.compactMap { id in
            let preset = FilterPreset.preset(withID: id)
            return preset.isOriginal ? nil : preset
        }
    }
}
