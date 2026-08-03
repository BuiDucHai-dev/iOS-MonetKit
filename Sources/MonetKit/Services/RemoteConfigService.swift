//
//  RemoteConfigService.swift
//  MonetKit
//

import Foundation
import FirebaseRemoteConfig

public enum RemoteConfigService {
    /// One-shot launch entry point: register defaults, start the realtime
    /// update listener, then fetch + activate the latest server values.
    /// Call once at launch, after `FirebaseApp.configure()`.
    /// Safe to run in the background; failures fall back to defaults/last values.
    ///
    /// - Parameter defaults: values used until the first successful server fetch.
    public static func configure(defaults: [String: NSObject]) async {
        let remoteConfig = RemoteConfig.remoteConfig()

        #if DEBUG
        // No fetch throttling while developing (default is 12h in production).
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 0
        remoteConfig.configSettings = settings
        #endif

        remoteConfig.setDefaults(defaults)

        // Realtime updates: activate new values as soon as they are published.
        _ = remoteConfig.addOnConfigUpdateListener { _, error in
            guard error == nil else { return }
            remoteConfig.activate()
        }

        // Initial fetch: pull the latest server values right away.
        do {
            _ = try await remoteConfig.fetchAndActivate()
        } catch {
            #if DEBUG
            print("[RemoteConfig] fetch failed: \(error.localizedDescription)")
            #endif
        }
    }

    // MARK: - Typed reads

    public static func bool(for key: String) -> Bool {
        RemoteConfig.remoteConfig().configValue(forKey: key).boolValue
    }

    /// Same as `bool(for:)` but distinguishes "key has no value at all" from "key is false".
    /// Firebase reports `false` for a missing key, which would silently disable whatever
    /// the flag guards — pass the value to assume when nothing has been published yet.
    public static func bool(for key: String, default defaultValue: Bool) -> Bool {
        let value = RemoteConfig.remoteConfig().configValue(forKey: key)
        // `.static` means neither the server nor the registered defaults supplied a value.
        guard value.source != .static else { return defaultValue }
        return value.boolValue
    }

    public static func string(for key: String) -> String {
        RemoteConfig.remoteConfig().configValue(forKey: key).stringValue ?? ""
    }

    public static func int(for key: String) -> Int {
        RemoteConfig.remoteConfig().configValue(forKey: key).numberValue.intValue
    }

    /// Decode a JSON-valued key into a Codable type. Returns nil on missing/invalid JSON.
    public static func decode<T: Decodable>(_ type: T.Type, for key: String) -> T? {
        let data = RemoteConfig.remoteConfig().configValue(forKey: key).dataValue
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
