import AppKit

/// S-037 probe: `Cubby.app/Contents/MacOS/Cubby --icloud-probe` checks that the
/// signed build may use iCloud key-value storage, then quits.
enum ICloudProbe {
    static func run() {
        setvbuf(stdout, nil, _IOLBF, 0)
        print("ICLOUD account signed in: \(FileManager.default.ubiquityIdentityToken != nil)")
        let store = NSUbiquitousKeyValueStore.default
        let before = store.string(forKey: "probe")
        print("ICLOUD value from last run: \(before ?? "none")")
        let value = "probe \(Date.now.formatted(.iso8601))"
        store.set(value, forKey: "probe")
        print("ICLOUD synchronize: \(store.synchronize())")
        print("ICLOUD read back: \(store.string(forKey: "probe") == value)")
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: store, queue: .main) { note in
            print("ICLOUD change from iCloud: \(note.userInfo ?? [:])")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { exit(0) }
    }
}
