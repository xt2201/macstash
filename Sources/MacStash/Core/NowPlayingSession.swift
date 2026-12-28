import Foundation
import AppKit
import SwiftUI

/// Snapshot of a single active media player session reported by `MacStashNowPlaying`.
public struct NowPlayingSession: Identifiable, Equatable {
    public let id: String
    public let pid: Int32
    public let title: String
    public let artist: String
    public let album: String
    public let appName: String
    public let appBundleID: String
    public let rawBundleID: String
    public let parentBundleID: String
    public let isPrimaryClient: Bool
    public let duration: Double
    public let elapsedTime: Double
    public let hasElapsedTime: Bool
    public let isPlaying: Bool
    public let playbackRate: Double
    public let artworkImage: NSImage?
    public let artworkTint: Color
    public let artworkSecondaryTint: Color

    public init(
        id: String,
        pid: Int32,
        title: String,
        artist: String,
        album: String,
        appName: String,
        appBundleID: String,
        rawBundleID: String = "",
        parentBundleID: String = "",
        isPrimaryClient: Bool = false,
        duration: Double,
        elapsedTime: Double,
        hasElapsedTime: Bool,
        isPlaying: Bool,
        playbackRate: Double = 1.0,
        artworkImage: NSImage?,
        artworkTint: Color,
        artworkSecondaryTint: Color
    ) {
        self.id = id
        self.pid = pid
        self.title = title
        self.artist = artist
        self.album = album
        self.appName = appName
        self.appBundleID = appBundleID
        self.rawBundleID = rawBundleID
        self.parentBundleID = parentBundleID
        self.isPrimaryClient = isPrimaryClient
        self.duration = duration
        self.elapsedTime = elapsedTime
        self.hasElapsedTime = hasElapsedTime
        self.isPlaying = isPlaying
        self.playbackRate = playbackRate
        self.artworkImage = artworkImage
        self.artworkTint = artworkTint
        self.artworkSecondaryTint = artworkSecondaryTint
    }

    public static func == (lhs: NowPlayingSession, rhs: NowPlayingSession) -> Bool {
        lhs.id == rhs.id
            && lhs.pid == rhs.pid
            && lhs.title == rhs.title
            && lhs.artist == rhs.artist
            && lhs.album == rhs.album
            && lhs.appName == rhs.appName
            && lhs.appBundleID == rhs.appBundleID
            && lhs.rawBundleID == rhs.rawBundleID
            && lhs.parentBundleID == rhs.parentBundleID
            && lhs.isPrimaryClient == rhs.isPrimaryClient
            && lhs.duration == rhs.duration
            && lhs.elapsedTime == rhs.elapsedTime
            && lhs.isPlaying == rhs.isPlaying
            && abs(lhs.playbackRate - rhs.playbackRate) < 0.001
            && lhs.artworkImage === rhs.artworkImage
    }
}
