import Foundation
import PawgressArt

/// Keeps the preferences, and tells the app about every change.
@MainActor
final class Store: ObservableObject {
    @Published var preferences: Preferences {
        didSet {
            guard preferences != oldValue else { return }
            if let data = try? JSONEncoder().encode(preferences) { UserDefaults.standard.set(data, forKey: Self.key) }
            UserDefaults.standard.synchronize() // Another process is about to read them.
            changed(preferences)
        }
    }
    var changed: (Preferences) -> Void = { _ in }

    private static let key = "preferences"

    init() { preferences = Self.saved }

    /// True once, for somebody who has never opened the app before.
    static func isFirstLaunch() -> Bool {
        defer { UserDefaults.standard.set(true, forKey: "welcomed") }
        return !UserDefaults.standard.bool(forKey: "welcomed") && UserDefaults.standard.data(forKey: key) == nil
    }

    static var saved: Preferences { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences() }
}
