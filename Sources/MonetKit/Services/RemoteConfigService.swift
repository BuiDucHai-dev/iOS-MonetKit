//
//  RemoteConfigService.swift
//  MonetKit
//

import Foundation
import FirebaseCore
import FirebaseRemoteConfig

public enum RemoteConfigService {
    /// `nil` khi `FirebaseApp.configure()` chưa chạy — `RemoteConfig.remoteConfig()`
    /// ném exception trong trường hợp đó. Đọc cấu hình sớm hơn Firebase (hoặc đọc
    /// từ unit test không dựng Firebase) thì phải rơi về mặc định, không phải crash.
    private static var remoteConfig: RemoteConfig? {
        guard FirebaseApp.app() != nil else { return nil }
        return RemoteConfig.remoteConfig()
    }

    /// One-shot launch entry point: register defaults, start the realtime
    /// update listener, then fetch + activate the latest server values.
    /// Call once at launch, after `FirebaseApp.configure()`.
    /// Safe to run in the background; failures fall back to defaults/last values.
    ///
    /// - Parameter defaults: values used until the first successful server fetch.
    public static func configure(defaults: [String: NSObject]) async {
        guard let remoteConfig else {
            #if DEBUG
            print("[RemoteConfig] bỏ qua: FirebaseApp.configure() chưa chạy.")
            #endif
            return
        }

        #if DEBUG
        // No fetch throttling while developing (default is 12h in production).
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 0
        remoteConfig.configSettings = settings
        #endif

        remoteConfig.setDefaults(defaults)

        // Realtime updates: activate new values as soon as they are published, then
        // push the fresh ad catalog into MonetAds — activating alone only updates the
        // stored values; the ad layer keeps whatever it read at apply time.
        _ = remoteConfig.addOnConfigUpdateListener { _, error in
            guard error == nil else { return }
            remoteConfig.activate { _, _ in
                Task { @MainActor in
                    MonetAds.shared.reloadConfig()
                }
            }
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
        remoteConfig?.configValue(forKey: key).boolValue ?? false
    }

    /// Same as `bool(for:)` but distinguishes "key has no value at all" from "key is false".
    /// Firebase reports `false` for a missing key, which would silently disable whatever
    /// the flag guards — pass the value to assume when nothing has been published yet.
    public static func bool(for key: String, default defaultValue: Bool) -> Bool {
        guard let value = remoteConfig?.configValue(forKey: key) else { return defaultValue }
        // `.static` means neither the server nor the registered defaults supplied a value.
        guard value.source != .static else { return defaultValue }
        return value.boolValue
    }

    public static func string(for key: String) -> String {
        remoteConfig?.configValue(forKey: key).stringValue ?? ""
    }

    public static func int(for key: String) -> Int {
        remoteConfig?.configValue(forKey: key).numberValue.intValue ?? 0
    }

    /// Decode a JSON-valued key into a Codable type. Returns nil on missing/invalid JSON.
    public static func decode<T: Decodable>(_ type: T.Type, for key: String) -> T? {
        guard let data = remoteConfig?.configValue(forKey: key).dataValue else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
