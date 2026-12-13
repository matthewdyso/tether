import CoreLocation

/// The silent sound, and with Settings > Keep running > Use location on, location updates as well.
/// iOS doesn't suspend an app that gets them, and a call, Siri or an alarm, which take the sound,
/// leave them running. They start and stop with the sound, by `KeepAlivePolicy`, so the idle stop
/// and the 10 minutes without a hotspot stop them too. Only the rough location from cell towers,
/// which costs a little battery, and Tether never reads or keeps it. Fine for a personally installed
/// app; App Store review would reject it, like the sound.
final class KeepAliveWithLocation: NSObject, KeepAliveSound, CLLocationManagerDelegate {
    static let key = "keepAlive.location"

    private let sound: KeepAliveSound
    private let enabled: () -> Bool
    private let log: (String) -> Void
    private let manager = CLLocationManager()
    private(set) var locating = false
    private var wanted = false
    private var refusalLogged = false

    init(sound: KeepAliveSound, enabled: @escaping () -> Bool, log: @escaping (String) -> Void) {
        self.sound = sound
        self.enabled = enabled
        self.log = log
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.distanceFilter = CLLocationDistanceMax
        // A hotspot on a desk doesn't move, and paused updates would let iOS suspend Tether.
        manager.pausesLocationUpdatesAutomatically = false
        manager.activityType = .other
    }

    var playing: Bool { sound.playing }
    var sounding: Bool { sound.sounding || locating }
    func takeInterruption() -> Bool { sound.takeInterruption() }

    func start() {
        sound.start()
        follow(want: enabled())
    }

    func stop() {
        sound.stop()
        follow(want: false)
    }

    private func follow(want: Bool) {
        wanted = want
        guard want != locating else { return }
        guard want else {
            manager.stopUpdatingLocation()
            manager.allowsBackgroundLocationUpdates = false
            locating = false
            log("location no longer keeps Tether running")
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            // Always: Start Tether wakes it in the background, where While Using can't start updates.
            manager.requestAlwaysAuthorization()
        case .denied, .restricted:
            if !refusalLogged { log("location can't keep Tether running: it isn't allowed in Settings > Privacy & Security > Location Services") }
            refusalLogged = true
        case .authorizedWhenInUse:
            // Updates started on screen go on in the background, but a background start gets none.
            // Ask once more for Always: iOS offers it after While Using.
            manager.requestAlwaysAuthorization()
            startUpdates()
        default:
            startUpdates()
        }
    }

    private func startUpdates() {
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        locating = true
        refusalLogged = false
        log("location keeps Tether running too, through calls")
    }

    private func lost(_ why: String) {
        guard locating else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        locating = false
        log("location no longer keeps Tether running: \(why)")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .denied, .restricted: lost("it was turned off in Settings > Privacy & Security > Location Services")
        default: if wanted, !locating { follow(want: true) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Denied comes when the permission went; other errors are passing and updates go on.
        if (error as? CLError)?.code == .denied { lost("iOS refused location") }
    }
}
