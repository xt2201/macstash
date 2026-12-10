import Foundation
import Combine
import SwiftUI
import MacStashCore

/// Isolated 60Hz observable store driving `DancingVisualizerView` without triggering SwiftUI
/// re-renders across parent media cards (`MenuBarNowPlayingCard`, `EdgeMediaIslandView`).
@MainActor
public final class AudioSpectrumStore: ObservableObject {
    public static let shared = AudioSpectrumStore()

    @Published public private(set) var levels: [CGFloat] = AudioSpectrumEngine.zeroBands.map { CGFloat($0) }
    public private(set) var signalState: AudioTapSignalState = .idle

    private init() {}

    public func update(levels newLevels: [Double], signalState newState: AudioTapSignalState) {
        signalState = newState
        let normalized: [CGFloat]
        if newLevels.count == AudioSpectrumEngine.bandCount {
            normalized = newLevels.map { CGFloat(max(0.0, min(1.0, $0))) }
        } else {
            normalized = AudioSpectrumEngine.zeroBands.map { CGFloat($0) }
        }

        var changed = levels.count != normalized.count
        if !changed {
            for i in 0..<normalized.count {
                if abs(levels[i] - normalized[i]) > 0.002 {
                    changed = true
                    break
                }
            }
        }
        guard changed else { return }

        levels = normalized
    }

    public func reset() {
        update(levels: AudioSpectrumEngine.zeroBands, signalState: .idle)
    }
}
