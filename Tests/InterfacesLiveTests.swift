import XCTest
@testable import TetherCore

/// The VPN check on this machine's real network, not the fakes the other tests use. `swift test` runs
/// on the Mac, and the app in the iOS simulator reads the Mac's network too, so a VPN on the Mac
/// (Tailscale with an exit node, WireGuard, Proton) is checked end to end here. Skipped unless
/// TETHER_LIVE_VPN says what to expect:
///
///     TETHER_LIVE_VPN=none swift test --filter InterfacesLiveTests     # no VPN on
///     TETHER_LIVE_VPN=utun swift test --filter InterfacesLiveTests     # a VPN carries both families
///     TETHER_LIVE_VPN=ipv4only swift test --filter InterfacesLiveTests # a VPN carries IPv4 only
///
/// It prints the interfaces and every probe's route, so a reading that's wrong shows why.
final class InterfacesLiveTests: XCTestCase {
    func testTheVPNCheckOnThisMachinesNetwork() throws {
        guard let expect = ProcessInfo.processInfo.environment["TETHER_LIVE_VPN"] else {
            throw XCTSkip("set TETHER_LIVE_VPN to none, utun or ipv4only to check this machine's network")
        }
        let addresses = Interfaces.addresses()
        print("interfaces:\n  " + addresses.joined(separator: "\n  "))
        for probe in Interfaces.internetProbes { print("route to \(probe): \(Interfaces.route(toward: probe))") }
        // No NAT64 prefix on a Mac with IPv4; the reading then probes only the four addresses.
        let reading = Interfaces.reading(nat64: { nil })
        print("reading: vpn \(reading.vpn ?? "none"), only \(reading.onlyFamily?.rawValue ?? "-")")
        switch expect {
        case "none": XCTAssertNil(reading.vpn, "no VPN is on")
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
