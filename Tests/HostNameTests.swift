import dnssd
import XCTest
@testable import TetherCore

/// The iPhone's name on the hotspot (#65), see `HostName`.
final class HostNameTests: XCTestCase {
    /// The start of the server's public key, so it's the same for as long as the keys are.
    func testTheNameComesFromTheServersKey() {
        XCTAssertEqual(HostName.name(for: Data([0x2a, 0x9a, 0xff, 0x01])), "tether-2a9a.local")
        XCTAssertEqual(HostName.name(for: Data([0x00, 0x07])), "tether-0007.local")
    }

    /// A device's saved host is a name or an address.
    func testANameIsToldFromAnAddress() {
        XCTAssertTrue(HostName.isName("tether-2a9a.local"))
        XCTAssertFalse(HostName.isName("172.20.10.1"))
        XCTAssertFalse(HostName.isName("2607:fb91::1"))
    }

    // MARK: PickedHostName (fork only)

    /// What's typed becomes a DNS label: lower case, ".local" dropped, letters, digits and hyphens.
    func testAPickedNameIsMadeADNSLabel() {
        XCTAssertEqual(HostName.valid("  Matthew-iPhone.local "), "matthew-iphone")
        XCTAssertEqual(HostName.valid("a"), "a")
        XCTAssertEqual(HostName.valid(String(repeating: "a", count: 63)), String(repeating: "a", count: 63))
        for bad in ["", ".local", "-a", "a-", "a b", "a.b", "a_b", "ü", String(repeating: "a", count: 64)] {
            XCTAssertNil(HostName.valid(bad), bad)
        }
    }

    /// The picked name is saved without ".local", a new launch reads it, and empty goes back to the
    /// one from the key. Something that isn't a name changes nothing.
    @MainActor
    func testAPickedNameIsSavedAndReadAgain() {
        let store = FlakySecrets()
        let picked = PickedHostName(store: store)
        XCTAssertNil(picked.name, "nothing saved: the one from the key")
        XCTAssertEqual(picked.pick("Matthew-iPhone"), .picked)
        XCTAssertEqual(picked.name, "matthew-iphone.local")
        XCTAssertEqual(store.data, Data("matthew-iphone".utf8))
        XCTAssertEqual(PickedHostName(store: store).name, "matthew-iphone.local", "a new launch, or a reinstall")

        XCTAssertEqual(picked.pick("not a name"), .notAName)
        XCTAssertEqual(picked.name, "matthew-iphone.local")
        let saves = store.saves
        XCTAssertEqual(picked.pick("matthew-iphone.local"), .picked)
        XCTAssertEqual(store.saves, saves, "the same name isn't saved again")

        XCTAssertEqual(picked.pick(" "), .picked)
        XCTAssertNil(picked.name)
        XCTAssertNil(PickedHostName(store: store).name)
    }

    /// A name saved before the 1.13 rebase, in the same Keychain item, comes back as it was.
    @MainActor
    func testANamePickedBeforeTheRebaseComesBack() {
        XCTAssertEqual(PickedHostName.service, "tether.hostname")
        let store = FlakySecrets()
        store.data = Data("travel-phone".utf8)
        XCTAssertEqual(PickedHostName(store: store).name, "travel-phone.local")
        store.data = Data("Not A Name!".utf8)
        var lines: [String] = []
        XCTAssertNil(PickedHostName(store: store, log: { lines.append($0) }).name, "anything else: the one from the key")
        XCTAssertEqual(lines, ["Hotspot name: the saved one isn't a name, the one from the key is used"])
    }

    /// While the Keychain can't be read, after a restart before the first unlock, it's read again
    /// next time, so the picked name comes back without a relaunch. A failed save keeps the old name.
    @MainActor
    func testALockedKeychainIsReadAgainLater() {
        let store = FlakySecrets()
        store.data = Data("travel-phone".utf8)
        store.failing = true
        var lines: [String] = []
        let picked = PickedHostName(store: store, log: { lines.append($0) })
        XCTAssertNil(picked.name)
        XCTAssertNil(picked.name)
        XCTAssertEqual(picked.pick(""), .notSaved, "never writes over a name it hasn't read")
        XCTAssertEqual(picked.pick("other"), .notSaved)
        XCTAssertEqual(store.saves, 0)
        store.failing = false
        XCTAssertEqual(picked.name, "travel-phone.local")

        store.savesFail = true
        XCTAssertEqual(picked.pick("other"), .notSaved)
        XCTAssertEqual(picked.name, "travel-phone.local")
        XCTAssertEqual(lines, ["Hotspot name: can't be read yet: Locked()", "Hotspot name: can't be saved: Locked()"], "each read failure said once")
    }

    // MARK: MDNSHostName

    /// A name that can't be answered is said once, and tried again after 10 seconds, then twice as
    /// long each time, up to 10 minutes. A new address tries at once.
    @MainActor
    func testAFailureIsLoggedOnceAndTriedAgainLessAndLessOften() {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        var tries = 0
        var lines: [String] = []
        let mdns = MDNSHostName(interfaces: { tries += 1; return [] }, now: { now }, log: { lines.append($0) })
        var changes = 0
        mdns.onChange = { changes += 1 }
        let a = "2001:db8::1"
        mdns.publish("tether-2a9a.local", at: a)
        XCTAssertEqual(changes, 1, "told once it fails")
        XCTAssertEqual(tries, 1)
        XCTAssertEqual(mdns.failure, "no interface has \(a)")
        XCTAssertNil(mdns.published)
        var waits: [TimeInterval] = []
        var since = now
        for _ in 0..<100 {
            now += 5
            mdns.publish("tether-2a9a.local", at: a)
            if tries > waits.count + 1 { waits.append(now.timeIntervalSince(since)); since = now }
        }
        XCTAssertEqual(waits, [10, 20, 40, 80, 160], "500 seconds")
        XCTAssertEqual(lines, ["mDNS: tether-2a9a.local: no interface has \(a), tries again later"])
        XCTAssertEqual(changes, 1, "the same failure again isn't a change")
        mdns.publish("tether-2a9a.local", at: "2001:db8::2")
        XCTAssertEqual(tries, waits.count + 2, "a new address at once")
        mdns.publish("tether-2a9a.local", at: nil)
        XCTAssertNil(mdns.failure)
        XCTAssertEqual(lines.last, "mDNS: tether-2a9a.local withdrawn")
        XCTAssertEqual(MDNSHostName.lastRetry, 600)
    }

    /// The real thing, on this Mac's loopback: mDNSResponder confirms the name, and a lookup gets the
    /// AAAA record and no A record.
    @MainActor
    func testTheNameIsAnsweredWithIPv6Only() throws {
        let name = "tether-test-\(UUID().uuidString.prefix(8).lowercased()).local"
        var lines: [String] = []
        let mdns = MDNSHostName(interfaces: { ["lo0: ::1"] }, log: { lines.append($0) })
        var changes = 0
        mdns.onChange = { changes += 1 }
        mdns.publish(name, at: "2001:db8::1") // on no interface here
        XCTAssertNotNil(mdns.failure)
        mdns.publish(name, at: "::1")
        XCTAssertNotNil(mdns.failure, "kept until the new address is confirmed, so a device on the name stays told")
        let deadline = Date().addingTimeInterval(10)
        while mdns.published == nil, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        XCTAssertEqual(mdns.published, HostNameRecord(name: name, address: "::1"), "\(lines)")
        XCTAssertNil(mdns.failure)
        XCTAssertEqual(changes, 2, "failed, then answered")
        XCTAssertEqual(lookUp(name, type: kDNSServiceType_AAAA), [Data(repeating: 0, count: 15) + [1]])
        XCTAssertEqual(lookUp(name, type: kDNSServiceType_A), [])
        mdns.publish(name, at: nil)
        XCTAssertNil(mdns.published)
    }

    /// The answers' data for `name` on loopback, for 2 seconds.
    @MainActor
    private func lookUp(_ name: String, type: Int) -> [Data] {
        final class Box { var answers: [Data] = [] }
        let box = Box()
        var ref: DNSServiceRef?
        let error = DNSServiceQueryRecord(&ref, 0, if_nametoindex("lo0"), name + ".", UInt16(type), UInt16(kDNSServiceClass_IN),
                                          { _, _, _, error, _, _, _, length, data, _, context in
            guard error == DNSServiceErrorType(kDNSServiceErr_NoError), let data, let context else { return }
            Unmanaged<Box>.fromOpaque(context).takeUnretainedValue().answers.append(Data(bytes: data, count: Int(length)))
        }, Unmanaged.passUnretained(box).toOpaque())
        guard error == DNSServiceErrorType(kDNSServiceErr_NoError), let ref else { return [] }
        defer { DNSServiceRefDeallocate(ref) }
        DNSServiceSetDispatchQueue(ref, .main)
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        return box.answers
    }
}
