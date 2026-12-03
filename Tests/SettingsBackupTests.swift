import XCTest
@testable import TetherCore

final class SettingsBackupTests: XCTestCase {
    private let domain = "SettingsBackupTests"
    private var defaults: UserDefaults!
    private var store: InMemorySecrets!
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: domain)
        defaults.removePersistentDomain(forName: domain)
        store = InMemorySecrets()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: domain)
        super.tearDown()
    }

    private func backup() -> SettingsBackup {
        SettingsBackup(defaults: defaults, domain: domain, store: store, now: { [unowned self] in clock })
    }

    /// An install that drops the app's data drops the settings too. The next launch puts them back.
    func testSettingsComeBackAfterTheAppsDataIsReset() {
        let first = backup()
        XCTAssertFalse(first.restoreIfLost(), "a first launch has nothing to put back")
        defaults.set("quad9", forKey: "dns")
        defaults.set(true, forKey: "sharing.onlyThroughVPN")
        first.save()

        defaults.removePersistentDomain(forName: domain) // the reinstall
        XCTAssertNil(defaults.string(forKey: "dns"))
        XCTAssertTrue(backup().restoreIfLost())
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9")
        XCTAssertTrue(defaults.bool(forKey: "sharing.onlyThroughVPN"))
    }

    /// A launch that still has them doesn't overwrite them with an older copy.
    func testSettingsThatAreThereStay() {
        let first = backup()
        first.restoreIfLost()
        defaults.set("quad9", forKey: "dns")
        first.save()
        defaults.set("adguard", forKey: "dns")
        XCTAssertFalse(backup().restoreIfLost())
        XCTAssertEqual(defaults.string(forKey: "dns"), "adguard")
    }

    /// An unchanged round writes nothing to the Keychain.
    func testAnUnchangedSaveWritesNothing() {
        let b = backup()
        b.restoreIfLost()
        defaults.set("quad9", forKey: "dns")
        b.save()
        store.data = Data("sentinel".utf8)
        clock += SettingsBackup.saveEvery
        b.save()
        XCTAssertEqual(store.data, Data("sentinel".utf8))
    }

    /// The data counts change nearly every round: a change is written at most once a minute.
    func testAChangeIsWrittenAtMostOnceAMinute() throws {
        let b = backup()
        b.restoreIfLost()
        defaults.set("quad9", forKey: "dns")
        b.save()
        let first = store.data
        defaults.set("adguard", forKey: "dns")
        clock += 10
        b.save()
        XCTAssertEqual(store.data, first, "not yet")
        clock += SettingsBackup.saveEvery
        b.save()
        XCTAssertNotEqual(store.data, first)
    }

    /// The Local Network intro stands for iOS's permission, which a reinstall resets: it isn't put back.
    func testTheLocalNetworkIntroIsntPutBack() {
        let first = backup()
        first.restoreIfLost()
        defaults.set(true, forKey: LocalNetworkIntro.key)
        defaults.set("quad9", forKey: "dns")
        first.save()
        defaults.removePersistentDomain(forName: domain)
        XCTAssertTrue(backup().restoreIfLost())
        XCTAssertFalse(defaults.bool(forKey: LocalNetworkIntro.key))
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9")
    }

    /// Locked after a restart, the copy can't be read: the empty settings mustn't replace it, and it's
    /// put back once it can be read.
    func testALockedKeychainLeavesTheCopyAlone() throws {
        let first = backup()
        first.restoreIfLost()
        defaults.set("quad9", forKey: "dns")
        first.save()
        let copy = store.data

        defaults.removePersistentDomain(forName: domain)
        let locked = FlakySecrets()
        locked.data = copy
        locked.failing = true
        let b = SettingsBackup(defaults: defaults, domain: domain, store: locked)
        XCTAssertFalse(b.restoreIfLost())
        b.save()
        XCTAssertEqual(locked.data, copy, "not overwritten while locked")
        locked.failing = false
        b.save()
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9", "put back once it can be read")
    }

    /// The first launch of this build on an install that has settings but no copy yet keeps them,
    /// and the next round copies them.
    func testAnUpdateKeepsItsSettingsAndCopiesThem() throws {
        defaults.set("quad9", forKey: "dns")
        let first = backup()
        XCTAssertFalse(first.restoreIfLost())
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9")
        first.save()
        defaults.removePersistentDomain(forName: domain)
        XCTAssertTrue(backup().restoreIfLost())
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9")
    }

    /// A copy that can't be read puts nothing back, and the next save replaces it.
    func testAnUnreadableCopyIsReplaced() throws {
        try store.save(Data("not a property list".utf8))
        defaults.set("quad9", forKey: "dns")
        let first = backup()
        XCTAssertFalse(first.restoreIfLost())
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9")
        first.save()
        defaults.removePersistentDomain(forName: domain)
        XCTAssertTrue(backup().restoreIfLost())
        XCTAssertEqual(defaults.string(forKey: "dns"), "quad9")
    }
}
