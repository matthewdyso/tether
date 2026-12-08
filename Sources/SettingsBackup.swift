import Foundation

/// A copy of Tether's settings in the Keychain, next to the keys, put back on a launch that finds
/// them gone. Installing a build through SideStore can drop the app's data, and with it the DNS
/// choice, the idle stop, the notification switches, the data each device used and the IPv6
/// address its configs point at, while the Keychain keeps the devices. Foundation only, so
/// `swift test` covers it.
final class SettingsBackup {
    /// The Keychain service of the copy, apart from the setup's.
    static let service = "tether.settings"
    /// Set in the settings once they're saved or put back: a launch without it has lost them.
    static let marker = "settingsBackup.present"

    private let defaults: UserDefaults
    private let domain: String
    private let store: SecretStore
    private let log: (String) -> Void
    /// The last copy saved, so an unchanged round writes nothing.
    private var saved: Data?
    /// When the copy was last written: the data counts change nearly every round while devices
    /// use data, so the Keychain is written at most once a minute.
    private var savedAt: Date?
    private let now: () -> Date
    static let saveEvery: TimeInterval = 60
    /// Flags that stand for an iOS permission, which a reinstall resets: put back, Tether would skip
    /// asking on screen first (the Local Network intro, #92). `LocalNetworkIntro.key`, written out:
    /// that view's key is main-actor isolated. `testTheLocalNetworkIntroIsntPutBack` checks they match.
    static let notCopied: Set<String> = ["localNetworkIntroduced"]

    /// `domain` is the settings' own, the app's bundle identifier for `.standard`.
    init(defaults: UserDefaults, domain: String, store: SecretStore, log: @escaping (String) -> Void = { _ in },
         now: @escaping () -> Date = Date.init) {
        self.now = now
        self.defaults = defaults
        self.domain = domain
        self.store = store
        self.log = log
    }

    /// Puts the copy back when the settings were lost since it was made. Call it at launch, before
    /// anything reads them. Says whether it did.
    @discardableResult
    func restoreIfLost() -> Bool {
        guard !defaults.bool(forKey: Self.marker) else { return false }
        // Locked since a restart: not known yet, so neither put back nor marked, and `save` waits.
        let loaded: Data?
        do { loaded = try store.load() } catch { return false }
        guard let data = loaded, !data.isEmpty else {
            defaults.set(true, forKey: Self.marker) // nothing to put back: a first launch
            return false
        }
        guard let copy = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            // The next save replaces it with the settings as they are.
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

    /// Saves the settings as they are now, when they changed since the last save.
    /// Waits for `restoreIfLost` to have decided, so settings a reset dropped never replace the copy.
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
