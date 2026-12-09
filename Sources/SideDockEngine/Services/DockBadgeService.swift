//
//  DockBadgeService.swift
//  MacStash
//
//  Reads notification badges (the red number on Mail, Messages, etc.) for
//  running apps and republishes them keyed by bundle identifier so tiles can
//  draw their own badge.
//
//  Source of truth: LaunchServices. The system Dock's accessibility tree has
//  the badge too, but MacStash restarts the Dock to hide it, and the new Dock
//  shows no badge until the app sets it again.
//

import AppKit
import Combine

@MainActor
final class DockBadgeService: ObservableObject {
    static let shared = DockBadgeService()

    /// Badge text per bundle identifier, e.g. ["com.apple.mail": "5"].
    /// Apps with no badge are absent from the map.
    @Published private(set) var badgesByBundleID: [String: String] = [:]

    /// Nothing notifies us of badge changes, so we poll. Each read is one
    /// LaunchServices lookup per running app, offloaded off MainActor.
    private let pollInterval: TimeInterval = 2
    private let badgeQueue = DispatchQueue(label: "com.macstash.sidedock.badges", qos: .utility)

    private var timer: Timer?

    private init() {}

    func badge(forBundleIdentifier bundleIdentifier: String) -> String? {
        badgesByBundleID[bundleIdentifier]
    }

    func start() {
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Polling

    private func refresh() {
        let targets: [(pid_t, String)] = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, let bundleID = app.bundleIdentifier else { return nil }
            return (app.processIdentifier, bundleID)
        }

        badgeQueue.async { [weak self] in
            var newBadges: [String: String] = [:]
            for (pid, bundleID) in targets {
                if let badge = Self.badgeLabel(forProcessIdentifier: pid) {
                    newBadges[bundleID] = badge
                }
            }

            Task { @MainActor [weak self] in
                guard let self, newBadges != self.badgesByBundleID else { return }
                self.badgesByBundleID = newBadges
            }
        }
    }

    /// The badge string the app set (e.g. "5", "•"). Empty / whitespace
    /// means no badge.
    nonisolated private static func badgeLabel(forProcessIdentifier pid: pid_t) -> String? {
        guard let asn = _LSASNCreateWithPid(nil, pid)?.takeRetainedValue(),
              let info = _LSCopyApplicationInformationItem(kLSDefaultSessionID, asn, "StatusLabel" as CFString)?
                .takeRetainedValue() as? [String: Any],
              let label = info["label"] as? String else { return nil }
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
