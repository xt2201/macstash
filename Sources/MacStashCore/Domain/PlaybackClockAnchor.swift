import Foundation

/// Immutable monotonic playback clock anchor for 60Hz/120Hz real-time extrapolation
/// matching Apple `MPNowPlayingInfoCenter` / `AVPlayer` snapshot semantics.
public struct PlaybackClockAnchor: Equatable, Sendable {
    public let anchorElapsed: Double
    public let anchorUptime: TimeInterval
    public let duration: Double
    public let playbackRate: Double
    public let isPlaying: Bool

    public init(
        anchorElapsed: Double = 0.0,
        anchorUptime: TimeInterval = 0.0,
        duration: Double = 0.0,
        playbackRate: Double = 1.0,
        isPlaying: Bool = false
    ) {
        self.anchorElapsed = max(0.0, anchorElapsed)
        self.anchorUptime = anchorUptime
        self.duration = max(0.0, duration)
        self.playbackRate = playbackRate
        self.isPlaying = isPlaying
    }

    /// Extrapolates exact playback elapsed seconds at the given monotonic uptime.
    public func elapsed(at uptime: TimeInterval) -> Double {
        let base = max(0.0, anchorElapsed)
        let effectiveRate = isPlaying ? (playbackRate > 0.001 ? playbackRate : 1.0) : 0.0
        let dt = (isPlaying && anchorUptime > 0) ? max(0.0, min(3600.0, uptime - anchorUptime)) : 0.0
        let raw = base + dt * effectiveRate
        return duration > 0.0 ? max(0.0, min(duration, raw)) : raw
    }

    /// Extrapolates normalized progress in `0.0...1.0` at the given monotonic uptime.
    public func progressFraction(at uptime: TimeInterval) -> Double {
        guard duration > 0.0 else { return 0.0 }
        return max(0.0, min(1.0, elapsed(at: uptime) / duration))
    }
}
