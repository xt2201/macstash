import Foundation

/// Strongly typed media playback commands dispatched from SideDock widgets to the host NowPlayingManager.
public enum SideDockMediaCommand: String, Equatable, Sendable, CaseIterable {
    case togglePlayPause
    case play
    case pause
    case nextTrack
    case previousTrack
}
