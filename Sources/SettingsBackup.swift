import Foundation

/// A copy of Tether's settings in the Keychain, next to the keys, put back on a launch that finds
/// them gone. Installing a build through SideStore can drop the app's data, and with it the DNS
/// choice, the idle stop, the notification switches, the data each device used and the IPv6
/// address its configs point at, while the Keychain keeps the devices. Foundation only, so
/// `swift test` covers it.
final class SettingsBackup {
    static let service = "tether.settings"
    static let marker = "settingsBackup.present"

    private let defaults: UserDefaults
    private let domain: String
    private let store: SecretStore
    private let log: (String) -> Void
    private var saved: Data?
    private var savedAt: Date?
    private let now: () -> Date
    static let saveEvery: TimeInterval = 60
    /// Flags that stand for an iOS permission, which a reinstall resets: put back, Tether would skip
    /// asking on screen first (the Local Network intro, #92). `LocalNetworkIntro.key`, written out:
    /// that view's key is main-actor isolated. `testTheLocalNetworkIntroIsntPutBack` checks they match.
    static let notCopied: Set<String> = ["localNetworkIntroduced"]

    init(defaults: UserDefaults, domain: String, store: SecretStore, log: @escaping (String) -> Void = { _ in },
         now: @escaping () -> Date = Date.init) {
        self.now = now
        self.defaults = defaults
        self.domain = domain
        self.store = store
        self.log = log
    }

    @discardableResult
    func restoreIfLost() -> Bool {
        guard !defaults.bool(forKey: Self.marker) else { return false }
        // Locked since a restart: not known yet, so neither put back nor marked, and `save` waits.
        let loaded: Data?
        do { loaded = try store.load() } catch { return false }
        guard let data = loaded, !data.isEmpty else {
            defaults.set(true, forKey: Self.marker)
            return false
        }
        guard let copy = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            log("the settings' copy in the Keychain couldn't be read, so nothing was put back")
            defaults.set(true, forKey: Self.marker)
            return false
        }
        for (key, value) in copy { defaults.set(value, forKey: key) }
        defaults.set(true, forKey: Self.marker)
        saved = data
        log("settings put back from the Keychain: the app's data was reset, by an install say")
        return true
    }

    func save() {
        if !defaults.bool(forKey: Self.marker) {
            restoreIfLost()
            guard defaults.bool(forKey: Self.marker) else { return }
        }
        if let savedAt, now().timeIntervalSince(savedAt) < Self.saveEvery { return }
        var settings = defaults.persistentDomain(forName: domain) ?? [:]
        settings[Self.marker] = nil
        for key in Self.notCopied { settings[key] = nil }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0),
              data != saved else { return }
        do {
            try store.save(data)
            saved = data
            savedAt = now()
        } catch {
            log("settings couldn't be copied to the Keychain: \(error)")
        }
    }
}
