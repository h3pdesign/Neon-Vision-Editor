import Foundation

#if os(macOS)
#if APP_STORE_BUILD || !canImport(Sparkle)
/// The Mac App Store distributes updates itself, so its build does not link Sparkle.
@MainActor
final class SparkleUpdateController {
    static let shared = SparkleUpdateController()

    private init() {}

    func checkForUpdates() {}
    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {}
    func setUpdateCheckInterval(_ interval: AppUpdateCheckInterval) {}
    func setAutomaticallyDownloadsUpdates(_ enabled: Bool) {}
}
#else
import Sparkle

/// Owns the supported sandbox-aware updater for direct macOS distribution.
@MainActor
final class SparkleUpdateController {
    static let shared = SparkleUpdateController()

    /// Sparkle keeps its own choices in the app's user defaults under these keys.
    nonisolated static let sparkleAutomaticChecksKey = "SUEnableAutomaticChecks"
    nonisolated static let sparkleCheckIntervalKey = "SUScheduledCheckInterval"
    nonisolated static let sparkleAutomaticallyUpdateKey = "SUAutomaticallyUpdate"

    private let updaterDelegate: SparkleUpdateDelegate
    private let controller: SPUStandardUpdaterController
    private let defaults: UserDefaults
    private var settingsObservations: [NSKeyValueObservation] = []

    private var updater: SPUUpdater { controller.updater }

    private init() {
        defaults = .standard
        updaterDelegate = SparkleUpdateDelegate()
        updaterDelegate.removeStaleTemporaryUpdates()
        controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: updaterDelegate,
            userDriverDelegate: nil
        )
        // Settle the settings before the updater schedules its first check.
        reconcileSettingsAtLaunch()
        controller.startUpdater()
        observeUpdaterSettings()
    }

    func checkForUpdates() {
        guard ReleaseRuntimePolicy.isUpdaterEnabledForCurrentDistribution else { return }
        controller.checkForUpdates(nil)
    }

    // MARK: - Settings > Updates

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        guard !isStored(Self.sparkleAutomaticChecksKey) || updater.automaticallyChecksForUpdates != enabled else { return }
        updater.automaticallyChecksForUpdates = enabled
    }

    func setUpdateCheckInterval(_ interval: AppUpdateCheckInterval) {
        guard !isStored(Self.sparkleCheckIntervalKey) || abs(updater.updateCheckInterval - interval.seconds) >= 1 else { return }
        updater.updateCheckInterval = interval.seconds
    }

    func setAutomaticallyDownloadsUpdates(_ enabled: Bool) {
        // Sparkle only allows this with automatic checks on. Before Sparkle has asked about
        // checks, Settings already shows them on, so turning this on settles that too.
        if enabled, !updater.allowsAutomaticUpdates, !isStored(Self.sparkleAutomaticChecksKey),
           defaults.object(forKey: AppUpdateManager.autoCheckEnabledKey) as? Bool ?? true {
            updater.automaticallyChecksForUpdates = true
        }
        guard updater.allowsAutomaticUpdates else { return }
        guard !isStored(Self.sparkleAutomaticallyUpdateKey) || updater.automaticallyDownloadsUpdates != enabled else { return }
        updater.automaticallyDownloadsUpdates = enabled
    }

    /// Sparkle's stored answers win, so a choice made in its permission prompt or update
    /// window is kept. Where Sparkle has none yet, an explicit choice made earlier in
    /// Settings > Updates is handed to it. With neither, Sparkle asks the user itself.
    private func reconcileSettingsAtLaunch() {
        if !isStored(Self.sparkleAutomaticChecksKey),
           let enabled = defaults.object(forKey: AppUpdateManager.autoCheckEnabledKey) as? Bool {
            updater.automaticallyChecksForUpdates = enabled
        }
        if !isStored(Self.sparkleCheckIntervalKey),
           let raw = defaults.string(forKey: AppUpdateManager.updateIntervalKey),
           let interval = AppUpdateCheckInterval(rawValue: raw) {
            updater.updateCheckInterval = interval.seconds
        }
        if !isStored(Self.sparkleAutomaticallyUpdateKey),
           let enabled = defaults.object(forKey: AppUpdateManager.autoInstallEnabledKey) as? Bool,
           updater.allowsAutomaticUpdates {
            updater.automaticallyDownloadsUpdates = enabled
        }
        mirrorUpdaterSettings()
    }

    /// Keeps Settings > Updates showing what Sparkle will actually do.
    private func observeUpdaterSettings() {
        let mirror: @Sendable (SPUUpdater, Any) -> Void = { [weak self] _, _ in
            Task { @MainActor in self?.mirrorUpdaterSettings() }
        }
        settingsObservations = [
            updater.observe(\.automaticallyChecksForUpdates, options: [.new]) { mirror($0, $1) },
            updater.observe(\.updateCheckInterval, options: [.new]) { mirror($0, $1) },
            updater.observe(\.automaticallyDownloadsUpdates, options: [.new]) { mirror($0, $1) }
        ]
    }

    private func mirrorUpdaterSettings() {
        // Only mirror what Sparkle has settled, so its first-run permission prompt still appears.
        if isStored(Self.sparkleAutomaticChecksKey) {
            writeIfChanged(updater.automaticallyChecksForUpdates, forKey: AppUpdateManager.autoCheckEnabledKey)
            writeIfChanged(updater.automaticallyDownloadsUpdates, forKey: AppUpdateManager.autoInstallEnabledKey)
        }
        if isStored(Self.sparkleCheckIntervalKey) {
            let interval = AppUpdateCheckInterval.closest(toSeconds: updater.updateCheckInterval)
            if defaults.string(forKey: AppUpdateManager.updateIntervalKey) != interval.rawValue {
                defaults.set(interval.rawValue, forKey: AppUpdateManager.updateIntervalKey)
            }
        }
    }

    private func isStored(_ key: String) -> Bool {
        defaults.object(forKey: key) != nil
    }

    private func writeIfChanged(_ value: Bool, forKey key: String) {
        if defaults.object(forKey: key) as? Bool != value {
            defaults.set(value, forKey: key)
        }
    }
}

@MainActor
private final class SparkleUpdateDelegate: NSObject, SPUUpdaterDelegate {
    private let temporaryUpdatePrefix = "nve-update-"
    private let staleUpdateAge: TimeInterval = 60 * 60

    func updater(_ updater: SPUUpdater, failedToDownloadUpdate item: SUAppcastItem, error: Error) {
        removeTemporaryUpdates()
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        removeTemporaryUpdates()
    }

    func removeStaleTemporaryUpdates() {
        removeTemporaryUpdates(olderThan: staleUpdateAge)
    }

    private func removeTemporaryUpdates(olderThan age: TimeInterval = 0) {
        let fileManager = FileManager.default
        let temporaryDirectory = fileManager.temporaryDirectory
        guard let entries = try? fileManager.contentsOfDirectory(
            at: temporaryDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let cutoff = Date().addingTimeInterval(-age)
        for entry in entries where entry.lastPathComponent.hasPrefix(temporaryUpdatePrefix) {
            guard let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                  values.isDirectory == true,
                  age == 0 || (values.contentModificationDate ?? .distantPast) < cutoff else { continue }
            try? fileManager.removeItem(at: entry)
        }
    }
}
#endif
#endif
