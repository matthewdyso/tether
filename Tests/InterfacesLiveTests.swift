import XCTest
@testable import TetherCore

/// The VPN check on this machine's real network, not the fakes the other tests use. `swift test` runs
/// on the Mac, and the app in the iOS simulator reads the Mac's network too, so a VPN on the Mac
/// (Tailscale with an exit node, WireGuard, a company VPN) can be checked end to end here. Skipped unless
/// TETHER_LIVE_VPN says what to expect:
///
///     TETHER_LIVE_VPN=none swift test --filter InterfacesLiveTests     # no VPN on
///     TETHER_LIVE_VPN=utun swift test --filter InterfacesLiveTests     # a VPN carries both families
///     TETHER_LIVE_VPN=ipv4only swift test --filter InterfacesLiveTests # a VPN carries IPv4 only
///     TETHER_LIVE_VPN=blocks swift test --filter InterfacesLiveTests   # one family, the other blocked
///
/// It prints the interfaces and every probe's route, so a reading that's wrong shows why.
final class InterfacesLiveTests: XCTestCase {
    func testTheVPNCheckOnThisMachinesNetwork() throws {
        guard let expect = ProcessInfo.processInfo.environment["TETHER_LIVE_VPN"] else {
            throw XCTSkip("set TETHER_LIVE_VPN to none, utun, ipv4only or blocks to check this machine's network")
        }
        let addresses = Interfaces.addresses()
        print("interfaces:\n  " + addresses.joined(separator: "\n  "))
        for probe in Interfaces.internetProbes { print("route to \(probe): \(Interfaces.route(toward: probe))") }
        // With an IPv4 route only the four addresses are probed; without one, nil means the
        // well-known NAT64 prefix.
        let reading = Interfaces.reading(nat64: { nil })
        print("reading: vpn \(reading.vpn ?? "none"), only \(reading.onlyFamily?.rawValue ?? "-"), blocks IPv6 \(reading.blocksOther ?? "-")")
        print("probes: \(reading.probes)")
        XCTAssertFalse(reading.probes.isEmpty, "the log says why")
        switch expect {
        case "none":
            XCTAssertNil(reading.vpn, "no VPN is on")
            XCTAssertNil(reading.blocksOther)
        case "blocks":
            XCTAssertNil(reading.vpn)
            XCTAssertNotNil(reading.blocksOther, "a tunnel carries one family and blocks the other")
        case "ipv4only":
            XCTAssertNil(reading.vpn)
            XCTAssertEqual(reading.onlyFamily, .ipv4, "a VPN that carries IPv4 only is told apart from none")
        default:
            let vpn = try XCTUnwrap(reading.vpn, "a VPN carries the internet")
            XCTAssertTrue(vpn.hasPrefix(expect), vpn)
        }
    }
}

/// Readings recorded on real machines with `InterfacesLiveTests`, so what was seen there stays
/// covered when nobody runs the live check.
final class InterfacesRecordedTests: XCTestCase {
    /// A Mac on home Wi-Fi, 2026-12-07: a tunnel with an IPv4 address that carries nothing to the
    /// internet (utun4) and Wi-Fi calling's ipsec0 with a carrier IPv6 address. Every probe leaves on
    /// en0, so there's no VPN, and none of the tunnels is taken for one.
    func testAMacWithIdleTunnelsAndWiFiCallingHasNoVPN() {
        let addresses = [
            "en0: fe80::c8f:dc2f:af3c:31e9%en0", "en0: 2600:4041:583c:c400:10ba:befb:1ccc:73db",
            "en0: 2600:4041:583c:c400:b477:5a9:5519:aad6", "en0: 192.168.1.174",
            "utun0: fe80::781e:4281:6398:17cc%utun0", "utun4: 172.16.35.54",
            "ipsec0: fe80::d410:66f3:72b4:c19%ipsec0", "ipsec0: 2607:fb91:2cf4:84db:75bc:35f4:74c4:229b",
        ]
        let routes: [String: Interfaces.Route] = [
            "1.1.1.1": .local("192.168.1.174"), "151.101.0.1": .local("192.168.1.174"),
            "2606:4700:4700::1111": .local("2600:4041:583c:c400:b477:5a9:5519:aad6"),
            "2a04:4e42::1": .local("2600:4041:583c:c400:b477:5a9:5519:aad6"),
        ]
        let reading = Interfaces.reading(nat64: { nil }, addresses: addresses, route: { routes[$0] ?? .unknown })
        XCTAssertEqual(reading, Interfaces.Reading())
    }
}

/// A tunnel that carries IPv4 and blocks IPv6 (fork only), as recorded on the Mac on 2026-12-08
/// with WireGuard's tunnel to Tether on (Address 10.7.0.2/32 only, AllowedIPs ::/0), and on
/// 2026-12-09 with a company VPN: IPv6 finds no route while the Mac's Wi-Fi has IPv6.
final class InterfacesBlockingTests: XCTestCase {
    private let addresses = [
        "en0: 2600:4041:583c:c400:b477:5a9:5519:aad6", "en0: 192.168.1.174", "utun7: 10.7.0.2",
        "ipsec0: 2607:fb91:2cf4:84db:75bc:35f4:74c4:229b",
    ]

    private func reading(_ routes: [String: Interfaces.Route], addresses: [String]? = nil) -> Interfaces.Reading {
        Interfaces.reading(nat64: { nil }, addresses: addresses ?? self.addresses, route: { routes[$0] ?? .unknown })
    }

    func testATunnelForIPv4ThatBlocksIPv6IsNamed() {
        let read = reading(["1.1.1.1": .local("10.7.0.2"), "151.101.0.1": .local("10.7.0.2"),
                            "2606:4700:4700::1111": .none, "2a04:4e42::1": .none])
        XCTAssertNil(read.vpn, "not at once: the session waits for it to hold")
        XCTAssertNil(read.onlyFamily)
        XCTAssertEqual(read.blocksOther, "utun7")
    }

    /// One IPv6 probe leaves on Wi-Fi: IPv6 isn't blocked, it goes around the tunnel.
    func testOneProbeAroundTheTunnelIsntBlocking() {
        let read = reading(["1.1.1.1": .local("10.7.0.2"), "151.101.0.1": .local("10.7.0.2"),
                            "2606:4700:4700::1111": .none, "2a04:4e42::1": .local("2600:4041:583c:c400:b477:5a9:5519:aad6")])
        XCTAssertNil(read.vpn)
        XCTAssertNil(read.blocksOther)
    }

    /// IPv4 itself goes out on Wi-Fi: no tunnel carries anything.
    func testNoRouteWithoutATunnelIsntBlocking() {
        let read = reading(["1.1.1.1": .local("192.168.1.174"), "151.101.0.1": .local("192.168.1.174"),
                            "2606:4700:4700::1111": .none, "2a04:4e42::1": .none])
        XCTAssertNil(read.blocksOther)
    }

    /// A probe whose question failed (unknown, not no route) says nothing about blocking.
    func testAnUnknownRouteIsntBlocking() {
        let read = reading(["1.1.1.1": .local("10.7.0.2"), "151.101.0.1": .local("10.7.0.2"),
                            "2606:4700:4700::1111": .none, "2a04:4e42::1": .unknown])
        XCTAssertNil(read.blocksOther)
    }

    /// A company VPN on the Mac, 2026-12-09: IPv4's default route on utun4, and IPv6's defaults only
    /// interface-scoped, so an unbound socket (as Tether opens) has no IPv6 route at all. Blocking.
    func testACompanyVPNThatTakesIPv6sRouteIsBlocking() {
        let read = reading(["1.1.1.1": .local("172.16.35.54"), "151.101.0.1": .local("172.16.35.54"),
                            "2606:4700:4700::1111": .none, "2a04:4e42::1": .none],
                           addresses: ["en0: 2600:4041:583c:c400:15bb:b746:b1c4:c82c", "en0: 192.168.1.174",
                                       "utun4: 172.16.35.54", "ipsec0: 2607:fb91:797c:a1f:1c5b:cf9d:b9e3:6c7a"])
        XCTAssertEqual(read.blocksOther, "utun4")
    }

    /// Not the other way round: a tunnel that carries IPv6 while IPv4 has no route doesn't block
    /// IPv4, whose traffic would leave through NAT64 (nat64.go), maybe on Wi-Fi around the tunnel.
    func testATunnelForIPv6WithoutIPv4IsntBlocking() {
        let read = reading(["1.1.1.1": .none, "151.101.0.1": .none,
                            "2606:4700:4700::1111": .local("2001:db8::2"), "2a04:4e42::1": .local("2001:db8::2"),
                            "64:ff9b::101:101": .local("2600:4041:583c:c400:b477:5a9:5519:aad6")],
                           addresses: addresses + ["utun8: 2001:db8::2"])
        XCTAssertNil(read.vpn)
        XCTAssertNil(read.blocksOther)
    }

    /// The log line says what this reading's probes found, without probing again: an interface by
    /// name, a no-route that counts as unknown on an iPhone with that family, an unknown.
    func testTheProbesLineIsTheReadingsOwn() {
        let line = Interfaces.describe([("1.1.1.1", .local("10.7.0.2"), nil), ("151.101.0.1", .local("10.7.0.2"), nil),
                                        ("2606:4700:4700::1111", .none, 65), ("2a04:4e42::1", .unknown, 1)],
                                       addresses: addresses)
        XCTAssertEqual(line, "1.1.1.1 utun7, 151.101.0.1 utun7, 2606:4700:4700::1111 no route (65), counts as unknown, 2a04:4e42::1 unknown (1)")
        let noPrefix = Interfaces.describe(Interfaces.internetProbes.map { ($0, .none, 65) }, addresses: ["utun7: 2001:db8::2"])
        XCTAssertTrue(noPrefix.hasSuffix(", NAT64 prefix unknown"), noPrefix)
    }

    /// The Mac changing networks, 2026-12-08: for a second every probe had no route, then all left on
    /// en0. No tunnel carries anything, so it isn't blocking (and the 20 s hold would outlast it).
    func testEveryProbeWithoutARouteIsntBlocking() {
        let read = reading(["1.1.1.1": .none, "151.101.0.1": .none, "2606:4700:4700::1111": .none, "2a04:4e42::1": .none])
        XCTAssertNil(read.vpn)
        XCTAssertNil(read.blocksOther)
    }

    /// An iPhone with no IPv6 address of its own: no route is the answer, and the tunnel is a VPN at
    /// once, as before.
    func testWithoutIPv6OfItsOwnTheTunnelIsAVPNAtOnce() {
        let read = reading(["1.1.1.1": .local("10.7.0.2"), "151.101.0.1": .local("10.7.0.2"),
                            "2606:4700:4700::1111": .none, "2a04:4e42::1": .none],
                           addresses: ["en0: 192.168.1.174", "utun7: 10.7.0.2"])
        XCTAssertEqual(read.vpn, "utun7")
        XCTAssertNil(read.blocksOther)
    }
}
