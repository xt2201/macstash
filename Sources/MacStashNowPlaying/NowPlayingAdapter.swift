import Foundation
import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

// MARK: - MediaRemote Private Framework Bridge (Loaded inside /usr/bin/perl Platform Binary)

private final class MediaRemoteAdapter: @unchecked Sendable {
    static let shared = MediaRemoteAdapter()

    typealias RegisterNotificationsFn = @convention(c) (DispatchQueue) -> Void
    typealias SetWantsNotificationsFn = @convention(c) (Bool) -> Void
    typealias GetClientsFn = @convention(c) (DispatchQueue, @escaping (NSArray?) -> Void) -> Void
    typealias GetClientFn = @convention(c) (DispatchQueue, @escaping (AnyObject?) -> Void) -> Void
    typealias GetAppPIDFn = @convention(c) (DispatchQueue, @escaping (Int32) -> Void) -> Void
    typealias GetAppDisplayIDFn = @convention(c) (DispatchQueue, @escaping (CFString?) -> Void) -> Void
    typealias GetAppIsPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    typealias GetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping (NSDictionary?) -> Void) -> Void
    typealias GetNowPlayingInfoForPlayerFn = @convention(c) (AnyObject, Bool, DispatchQueue, @escaping (NSDictionary?) -> Void) -> Void
    typealias GetPlaybackStateForPlayerFn = @convention(c) (AnyObject, DispatchQueue, @escaping (UInt32) -> Void) -> Void
    typealias ClientGetPIDFn = @convention(c) (AnyObject) -> Int32
    typealias ClientGetStringFn = @convention(c) (AnyObject) -> Unmanaged<CFString>?
    typealias SendCommandFn = @convention(c) (Int32, CFDictionary?) -> Bool
    typealias SendCommandToPlayerFn = @convention(c) (Int32, CFDictionary?, AnyObject, Int32, DispatchQueue, @escaping (UInt32, NSArray?) -> Void) -> Void
    typealias ArtworkCopyImageDataFn = @convention(c) (AnyObject) -> Unmanaged<CFData>?
    typealias SetElapsedTimeFn = @convention(c) (Double) -> Void

    let queue = DispatchQueue(label: "com.macstash.nowplaying.adapter", qos: .userInteractive)

    var registerNotifications: RegisterNotificationsFn?
    var setWantsNotifications: SetWantsNotificationsFn?
    var getClients: GetClientsFn?
    var getClient: GetClientFn?
    var getAppPID: GetAppPIDFn?
    var getAppDisplayID: GetAppDisplayIDFn?
    var getAppIsPlaying: GetAppIsPlayingFn?
    var getNowPlayingInfo: GetNowPlayingInfoFn?
    var getNowPlayingInfoForPlayer: GetNowPlayingInfoForPlayerFn?
    var getPlaybackStateForPlayer: GetPlaybackStateForPlayerFn?
    var clientGetPID: ClientGetPIDFn?
    var clientGetBundleID: ClientGetStringFn?
    var clientGetParentBundleID: ClientGetStringFn?
    var clientGetDisplayName: ClientGetStringFn?
    var sendCommand: SendCommandFn?
    var sendCommandToPlayer: SendCommandToPlayerFn?
    var artworkCopyImageData: ArtworkCopyImageDataFn?
    var setElapsedTime: SetElapsedTimeFn?
    var optionPlaybackPositionKey: CFString = "kMRMediaRemoteOptionPlaybackPosition" as CFString
    var optionSkipIntervalKey: CFString = "kMRMediaRemoteOptionSkipInterval" as CFString

    private var lastActivePlayerPath: AnyObject?
    private var lastPlayerPathsByPID: [Int32: AnyObject] = [:]
    private var lastPlayingByPID: [Int32: Bool] = [:]
    private var lastArtworkSignatureByKey: [String: Int] = [:]
    private var missingArtworkRetriesByTrackKey: [String: Int] = [:]
    private var isCollecting: Bool = false
    private var pendingCollect: Bool = false
    private var pendingForceFullSync: Bool = false

    private init() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW) else {
            return
        }

        func sym<T>(_ name: String, as type: T.Type) -> T? {
            guard let ptr = dlsym(handle, name) else { return nil }
            return unsafeBitCast(ptr, to: type)
        }

        registerNotifications = sym("MRMediaRemoteRegisterForNowPlayingNotifications", as: RegisterNotificationsFn.self)
        setWantsNotifications = sym("MRMediaRemoteSetWantsNowPlayingNotifications", as: SetWantsNotificationsFn.self)
        getClients = sym("MRMediaRemoteGetNowPlayingClients", as: GetClientsFn.self)
        getClient = sym("MRMediaRemoteGetNowPlayingClient", as: GetClientFn.self)
        getAppPID = sym("MRMediaRemoteGetNowPlayingApplicationPID", as: GetAppPIDFn.self)
        getAppDisplayID = sym("MRMediaRemoteGetNowPlayingApplicationDisplayID", as: GetAppDisplayIDFn.self)
        getAppIsPlaying = sym("MRMediaRemoteGetNowPlayingApplicationIsPlaying", as: GetAppIsPlayingFn.self)
        getNowPlayingInfo = sym("MRMediaRemoteGetNowPlayingInfo", as: GetNowPlayingInfoFn.self)
        getNowPlayingInfoForPlayer = sym("MRMediaRemoteGetNowPlayingInfoForPlayer", as: GetNowPlayingInfoForPlayerFn.self)
        getPlaybackStateForPlayer = sym("MRMediaRemoteGetPlaybackStateForPlayer", as: GetPlaybackStateForPlayerFn.self)
        clientGetPID = sym("MRNowPlayingClientGetProcessIdentifier", as: ClientGetPIDFn.self)
        clientGetBundleID = sym("MRNowPlayingClientGetBundleIdentifier", as: ClientGetStringFn.self)
        clientGetParentBundleID = sym("MRNowPlayingClientGetParentAppBundleIdentifier", as: ClientGetStringFn.self)
        clientGetDisplayName = sym("MRNowPlayingClientGetDisplayName", as: ClientGetStringFn.self)
        sendCommand = sym("MRMediaRemoteSendCommand", as: SendCommandFn.self)
        sendCommandToPlayer = sym("MRMediaRemoteSendCommandToPlayer", as: SendCommandToPlayerFn.self)
        artworkCopyImageData = sym("MRNowPlayingArtworkCopyImageData", as: ArtworkCopyImageDataFn.self)
        setElapsedTime = sym("MRMediaRemoteSetElapsedTime", as: SetElapsedTimeFn.self)

        if let posPtr = dlsym(handle, "kMRMediaRemoteOptionPlaybackPosition"),
           let key = posPtr.assumingMemoryBound(to: CFString?.self).pointee {
            optionPlaybackPositionKey = key
        }
        if let skipPtr = dlsym(handle, "kMRMediaRemoteOptionSkipInterval"),
           let key = skipPtr.assumingMemoryBound(to: CFString?.self).pointee {
            optionSkipIntervalKey = key
        }
    }

    struct CandidateSnapshot {
        var playerPath: AnyObject?
        var pid: Int32 = 0
        var bundleID: String = ""
        var parentBundleID: String = ""
        var displayName: String = ""
        var isPlaying: Bool = false
        var title: String = ""
        var artist: String = ""
        var album: String = ""
        var duration: Double = 0.0
        var elapsedTime: Double = 0.0
        var hasElapsedTime: Bool = false
        var playbackRate: Double = 0.0
        var artworkData: Data? = nil
        var artworkMIMEType: String = ""
        var isPrimaryClient: Bool = false
    }

    func extractString(_ fn: ClientGetStringFn?, client: AnyObject) -> String {
        guard let fn = fn, let unmanaged = fn(client) else { return "" }
        return unmanaged.takeUnretainedValue() as String
    }

    /// Constructs an `MRPlayerPath` targeting a specific process PID and bundle identifier.
    /// When `mrClient` is provided from `MRMediaRemoteGetNowPlayingClients`, it is reused directly,
    /// and `setPlayer(nil)` is explicitly applied so `mediaremoted` resolves the client's true active player
    /// (e.g. Apple Music uses player `"Music"` rather than `"MediaRemote-DefaultPlayer"`).
    func makePlayerPath(
        pid: Int32,
        bundleIdentifier: String,
        mrClient existingClient: AnyObject? = nil,
        clearPlayer: Bool = true
    ) -> AnyObject? {
        guard pid > 0 else { return nil }
        guard let playerPathClass = NSClassFromString("MRPlayerPath") as? NSObject.Type else {
            return nil
        }

        let localPlayerPathSel = NSSelectorFromString("localPlayerPath")
        let setClientSel = NSSelectorFromString("setClient:")
        let setPlayerSel = NSSelectorFromString("setPlayer:")

        guard (playerPathClass as AnyObject).responds(to: localPlayerPathSel),
              let baseUnmanaged = (playerPathClass as AnyObject).perform(localPlayerPathSel),
              let baseObj = baseUnmanaged.takeUnretainedValue() as? NSObject,
              let playerPath = baseObj.copy() as? NSObject else {
            return nil
        }

        let resolvedBundle = bundleIdentifier.isEmpty
            ? (NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "com.apple.WebKit.GPU")
            : bundleIdentifier

        let resolvedClient: AnyObject
        if let existingClient = existingClient {
            resolvedClient = existingClient
        } else {
            guard let clientClass = NSClassFromString("MRClient") as? NSObject.Type else {
                return nil
            }
            let initBundleSel = NSSelectorFromString("initWithBundleIdentifier:")
            let setPIDSel = NSSelectorFromString("setProcessIdentifier:")

            let allocSel = NSSelectorFromString("alloc")
            guard let allocatedUnmanaged = (clientClass as AnyObject).perform(allocSel) else {
                return nil
            }
            let allocatedObj = allocatedUnmanaged.takeUnretainedValue() as AnyObject
            guard allocatedObj.responds(to: initBundleSel),
                  let clientUnmanaged = allocatedObj.perform(initBundleSel, with: resolvedBundle as NSString) else {
                return nil
            }
            let synthesizedClient = clientUnmanaged.takeRetainedValue() as AnyObject

            if synthesizedClient.responds(to: setPIDSel),
               let mrClientNSObj = synthesizedClient as? NSObject {
                typealias SetPIDIMP = @convention(c) (AnyObject, Selector, Int32) -> Void
                let imp = mrClientNSObj.method(for: setPIDSel)
                let setPID = unsafeBitCast(imp, to: SetPIDIMP.self)
                setPID(synthesizedClient, setPIDSel, pid)
            }
            resolvedClient = synthesizedClient
        }

        if playerPath.responds(to: setClientSel) {
            _ = playerPath.perform(setClientSel, with: resolvedClient)
        }
        if playerPath.responds(to: setPlayerSel) {
            if clearPlayer {
                _ = playerPath.perform(setPlayerSel, with: nil)
            } else if resolvedBundle == "com.apple.Music",
                      let playerClass = NSClassFromString("MRPlayer") as? NSObject.Type,
                      let allocPl = (playerClass as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() {
                let initPlayerSel = NSSelectorFromString("initWithIdentifier:displayName:")
                if allocPl.responds(to: initPlayerSel),
                   let plUnmanaged = allocPl.perform(initPlayerSel, with: "Music" as NSString, with: "Music" as NSString) {
                    _ = playerPath.perform(setPlayerSel, with: plUnmanaged.takeRetainedValue())
                }
            }
        }

        return playerPath
    }

    func collectAndEmit(deduplicateArtwork: Bool, completion: (@Sendable () -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else {
                completion?()
                return
            }
            if self.isCollecting {
                self.pendingCollect = true
                if !deduplicateArtwork {
                    self.pendingForceFullSync = true
                }
                completion?()
                return
            }
            self.isCollecting = true
            self.performCollection(deduplicateArtwork: deduplicateArtwork) {
                self.queue.async {
                    self.isCollecting = false
                    if self.pendingCollect {
                        self.pendingCollect = false
                        let replayDeduplicate = !self.pendingForceFullSync
                        self.pendingForceFullSync = false
                        self.collectAndEmit(deduplicateArtwork: replayDeduplicate, completion: nil)
                    }
                    completion?()
                }
            }
        }
    }

    private func performCollection(deduplicateArtwork: Bool, done: @escaping @Sendable () -> Void) {
        let topGroup = DispatchGroup()

        var clientObjects: [AnyObject] = []
        var activeClientObj: AnyObject? = nil
        var globalPID: Int32 = 0
        var globalDisplayID: String = ""
        var globalIsPlaying: Bool = false
        var globalInfoDict: NSDictionary? = nil

        if let getClients = getClients {
            topGroup.enter()
            getClients(queue) { arr in
                if let arr = arr {
                    for item in arr {
                        clientObjects.append(item as AnyObject)
                    }
                }
                topGroup.leave()
            }
        }

        if let getClient = getClient {
            topGroup.enter()
            getClient(queue) { client in
                activeClientObj = client
                topGroup.leave()
            }
        }

        if let getAppPID = getAppPID {
            topGroup.enter()
            getAppPID(queue) { pid in
                globalPID = pid
                topGroup.leave()
            }
        }

        if let getAppDisplayID = getAppDisplayID {
            topGroup.enter()
            getAppDisplayID(queue) { disp in
                if let disp = disp {
                    globalDisplayID = disp as String
                }
                topGroup.leave()
            }
        }

        if let getAppIsPlaying = getAppIsPlaying {
            topGroup.enter()
            getAppIsPlaying(queue) { playing in
                globalIsPlaying = playing
                topGroup.leave()
            }
        }

        if let getNowPlayingInfo = getNowPlayingInfo {
            topGroup.enter()
            getNowPlayingInfo(queue) { dict in
                globalInfoDict = dict
                topGroup.leave()
            }
        }

        topGroup.notify(queue: queue) { [weak self] in
            guard let self = self else {
                done()
                return
            }

            let activePID = activeClientObj.flatMap { self.clientGetPID?($0) } ?? globalPID

            // Ensure activeClientObj is included in clientObjects if not already present
            if let active = activeClientObj {
                let aPID = self.clientGetPID?(active) ?? 0
                let exists = clientObjects.contains { (self.clientGetPID?($0) ?? -1) == aPID }
                if !exists {
                    clientObjects.insert(active, at: 0)
                }
            }

            // Build candidate descriptors from MRNowPlayingClients
            struct ClientDescriptor {
                var pid: Int32
                var bundleID: String
                var parentBundleID: String
                var displayName: String
                var mrClient: AnyObject?
            }

            var descriptors: [ClientDescriptor] = []
            var seenPIDs = Set<Int32>()

            for client in clientObjects {
                let cPID = self.clientGetPID?(client) ?? 0
                guard cPID > 0, !seenPIDs.contains(cPID) else { continue }
                seenPIDs.insert(cPID)

                let runApp = NSRunningApplication(processIdentifier: cPID)
                let cBundle = self.extractString(self.clientGetBundleID, client: client)
                let resolvedBundle = !cBundle.isEmpty ? cBundle : (runApp?.bundleIdentifier ?? "")
                let cParent = self.extractString(self.clientGetParentBundleID, client: client)
                let cName = self.extractString(self.clientGetDisplayName, client: client)
                let resolvedName = !cName.isEmpty ? cName : (runApp?.localizedName ?? "")

                descriptors.append(
                    ClientDescriptor(
                        pid: cPID,
                        bundleID: resolvedBundle,
                        parentBundleID: cParent,
                        displayName: resolvedName,
                        mrClient: client
                    )
                )
            }

            if globalPID > 0 && !seenPIDs.contains(globalPID) {
                seenPIDs.insert(globalPID)
                let runApp = NSRunningApplication(processIdentifier: globalPID)
                descriptors.append(
                    ClientDescriptor(
                        pid: globalPID,
                        bundleID: runApp?.bundleIdentifier ?? globalDisplayID,
                        parentBundleID: globalDisplayID,
                        displayName: runApp?.localizedName ?? "",
                        mrClient: nil
                    )
                )
            }

            // Also scan NSWorkspace.shared.runningApplications for active standalone media/browser apps.
            // Omit `com.apple.WebKit.GPU` here because WebKit media players already register with
            // MRMediaRemoteGetNowPlayingClients carrying their real parentBundleID; scanning arbitrary
            // WebKit.GPU XPC helpers causes unrelated apps (e.g. Google Drive) to echo another tab's media.
            let candidatePrefixes = [
                "com.apple.Music",
                "com.spotify.client",
                "com.pauldavis.crest",
                "com.apple.Safari",
                "com.google.Chrome",
                "company.thebrowser.Browser",
                "com.brave.Browser",
                "org.mozilla.firefox",
                "com.microsoft.edgemac",
                "com.operasoftware.Opera",
                "com.vivaldi.Vivaldi",
                "com.colliderli.iina",
                "org.videolan.vlc",
                "com.tidal.desktop",
                "com.amazon.music"
            ]
            for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
                let pid = app.processIdentifier
                guard pid > 0, !seenPIDs.contains(pid), let bid = app.bundleIdentifier else { continue }
                if candidatePrefixes.contains(where: { bid.hasPrefix($0) }) {
                    seenPIDs.insert(pid)
                    descriptors.append(
                        ClientDescriptor(
                            pid: pid,
                            bundleID: bid,
                            parentBundleID: "",
                            displayName: app.localizedName ?? "",
                            mrClient: nil
                        )
                    )
                }
            }

            guard !descriptors.isEmpty,
                  let getInfoForPlayer = self.getNowPlayingInfoForPlayer else {
                let snap = self.buildSnapshot(
                    playerPath: nil,
                    pid: globalPID,
                    bundleID: globalDisplayID,
                    parentBundleID: "",
                    displayName: "",
                    isPlaying: globalIsPlaying,
                    info: globalInfoDict,
                    isPrimary: true
                )
                let list = (!snap.title.isEmpty || snap.isPlaying) ? [snap] : []
                self.emitSnapshot(snap, allSessions: list, deduplicateArtwork: deduplicateArtwork)
                done()
                return
            }

            let clientGroup = DispatchGroup()
            var snapshots: [CandidateSnapshot] = []

            for desc in descriptors {
                guard let playerPath = self.makePlayerPath(pid: desc.pid, bundleIdentifier: desc.bundleID, mrClient: desc.mrClient, clearPlayer: true) else {
                    continue
                }
                let cmdPlayerPath = self.makePlayerPath(pid: desc.pid, bundleIdentifier: desc.bundleID, mrClient: desc.mrClient, clearPlayer: false) ?? playerPath

                var cState: UInt32 = 0
                var cInfo: NSDictionary? = nil

                clientGroup.enter()
                let itemGroup = DispatchGroup()

                if let getState = self.getPlaybackStateForPlayer {
                    itemGroup.enter()
                    getState(playerPath, self.queue) { state in
                        cState = state
                        itemGroup.leave()
                    }
                }

                itemGroup.enter()
                getInfoForPlayer(playerPath, true, self.queue) { dict in
                    cInfo = dict
                    itemGroup.leave()
                }

                itemGroup.notify(queue: self.queue) {
                    let isPrimary = desc.pid == activePID && activePID != 0
                    let rate = (cInfo?["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0.0
                    let rawTitle = (cInfo?["kMRMediaRemoteNowPlayingInfoTitle"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let rawDur = (cInfo?["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0.0
                    let hasTrackContent = !rawTitle.isEmpty || rawDur > 0.0
                    let hasExplicitState = (cState != 0)
                    let playing = (cState == 1)
                        || (rate > 0.0001)
                        || (!hasExplicitState && hasTrackContent && globalIsPlaying && (desc.pid == globalPID || isPrimary))
                    var mergedInfo: NSDictionary? = cInfo ?? (desc.pid == globalPID ? globalInfoDict : nil)
                    if let cDict = cInfo,
                       cDict["kMRMediaRemoteNowPlayingInfoArtworkData"] == nil,
                       (desc.pid == globalPID || isPrimary),
                       let gDict = globalInfoDict,
                       gDict["kMRMediaRemoteNowPlayingInfoArtworkData"] != nil {
                        let mutable = NSMutableDictionary(dictionary: cDict)
                        mutable["kMRMediaRemoteNowPlayingInfoArtworkData"] = gDict["kMRMediaRemoteNowPlayingInfoArtworkData"]
                        if let gMime = gDict["kMRMediaRemoteNowPlayingInfoArtworkMIMEType"] {
                            mutable["kMRMediaRemoteNowPlayingInfoArtworkMIMEType"] = gMime
                        }
                        mergedInfo = mutable
                    }
                    let snap = self.buildSnapshot(
                        playerPath: cmdPlayerPath,
                        pid: desc.pid,
                        bundleID: desc.bundleID,
                        parentBundleID: desc.parentBundleID,
                        displayName: desc.displayName,
                        isPlaying: playing,
                        info: mergedInfo,
                        isPrimary: isPrimary
                    )
                    snapshots.append(snap)
                    clientGroup.leave()
                }
            }

            clientGroup.notify(queue: self.queue) {
                self.lastPlayerPathsByPID.removeAll()
                self.lastPlayingByPID.removeAll()
                for snap in snapshots {
                    if snap.pid > 0 {
                        self.lastPlayingByPID[snap.pid] = snap.isPlaying
                        if let pp = snap.playerPath {
                            self.lastPlayerPathsByPID[snap.pid] = pp
                        }
                    }
                }

                let sorted = snapshots.sorted { a, b in
                    if a.isPlaying != b.isPlaying { return a.isPlaying }
                    let aHasTitle = !a.title.isEmpty
                    let bHasTitle = !b.title.isEmpty
                    if aHasTitle != bHasTitle { return aHasTitle }
                    if a.isPrimaryClient != b.isPrimaryClient { return a.isPrimaryClient }
                    if (a.artworkData != nil) != (b.artworkData != nil) { return a.artworkData != nil }
                    return a.pid > b.pid
                }

                var uniqueSessions: [CandidateSnapshot] = []
                var seenKeys = Set<String>()
                for snap in sorted where !snap.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (snap.isPlaying && snap.duration > 0.0) {
                    let effectiveID = !snap.parentBundleID.isEmpty ? snap.parentBundleID : snap.bundleID
                    let key = "\(snap.pid):\(effectiveID)"
                    guard seenKeys.insert(key).inserted else { continue }

                    let isWebKit = snap.bundleID == "com.apple.WebKit.GPU" || snap.parentBundleID == "com.apple.WebKit.GPU"
                    let cleanTitle = snap.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if isWebKit, !cleanTitle.isEmpty {
                        let cleanArtist = snap.artist.trimmingCharacters(in: .whitespacesAndNewlines)
                        let roundedDur = Int(round(snap.duration))
                        let mirrorsExisting = uniqueSessions.contains { existing in
                            (existing.bundleID == "com.apple.WebKit.GPU" || existing.parentBundleID == "com.apple.WebKit.GPU")
                                && existing.title.trimmingCharacters(in: .whitespacesAndNewlines) == cleanTitle
                                && existing.artist.trimmingCharacters(in: .whitespacesAndNewlines) == cleanArtist
                                && Int(round(existing.duration)) == roundedDur
                                && abs(existing.elapsedTime - snap.elapsedTime) < 1.25
                        }
                        if mirrorsExisting {
                            continue
                        }
                    }

                    uniqueSessions.append(snap)
                }

                // Stabilize carousel ordering by (effectiveID, pid) so dots do not swap on Play/Pause
                let stableSessions = uniqueSessions.sorted { a, b in
                    let idA = !a.parentBundleID.isEmpty ? a.parentBundleID : a.bundleID
                    let idB = !b.parentBundleID.isEmpty ? b.parentBundleID : b.bundleID
                    if idA != idB { return idA < idB }
                    return a.pid < b.pid
                }

                if let best = uniqueSessions.first {
                    self.lastActivePlayerPath = best.playerPath
                    self.emitSnapshot(best, allSessions: stableSessions, deduplicateArtwork: deduplicateArtwork)
                } else {
                    let fallback = self.buildSnapshot(
                        playerPath: sorted.first?.playerPath,
                        pid: globalPID,
                        bundleID: globalDisplayID,
                        parentBundleID: "",
                        displayName: "",
                        isPlaying: globalIsPlaying,
                        info: globalInfoDict,
                        isPrimary: true
                    )
                    self.lastActivePlayerPath = fallback.playerPath
                    let list = (!fallback.title.isEmpty || fallback.isPlaying) ? [fallback] : []
                    self.emitSnapshot(fallback, allSessions: list, deduplicateArtwork: deduplicateArtwork)
                }
                done()
            }
        }
    }

    private func buildSnapshot(
        playerPath: AnyObject?,
        pid: Int32,
        bundleID: String,
        parentBundleID: String,
        displayName: String,
        isPlaying: Bool,
        info: NSDictionary?,
        isPrimary: Bool
    ) -> CandidateSnapshot {
        var snap = CandidateSnapshot(
            playerPath: playerPath,
            pid: pid,
            bundleID: bundleID,
            parentBundleID: parentBundleID,
            displayName: displayName,
            isPlaying: isPlaying,
            isPrimaryClient: isPrimary
        )

        if let dict = info {
            if let t = dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String {
                snap.title = t
            }
            if let a = dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String {
                snap.artist = a
            }
            if let alb = dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String {
                snap.album = alb
            }
            if let dur = (dict["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue {
                snap.duration = dur
            }
            if let elap = (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue {
                var computed = elap
                if snap.isPlaying, let tsDate = dict["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date {
                    let delta = Date().timeIntervalSince(tsDate)
                    let rate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 1.0
                    if delta > 0 && rate > 0.001 {
                        computed += delta * rate
                    }
                }
                if snap.duration > 0 {
                    computed = max(0.0, min(snap.duration, computed))
                } else {
                    computed = max(0.0, computed)
                }
                snap.elapsedTime = computed
                snap.hasElapsedTime = true
            }
            if let rate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue {
                snap.playbackRate = rate
            }
            if let artData = dict["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data, !artData.isEmpty {
                snap.artworkData = artData
            } else if let artObj = dict["kMRMediaRemoteNowPlayingInfoArtworkData"],
                      let copyFn = artworkCopyImageData,
                      let cfData = copyFn(artObj as AnyObject)?.takeRetainedValue() as Data?,
                      !cfData.isEmpty {
                snap.artworkData = cfData
            }
            if let mime = dict["kMRMediaRemoteNowPlayingInfoArtworkMIMEType"] as? String {
                snap.artworkMIMEType = mime
            }
        }
        return snap
    }

    private func computeArtworkSignature(_ data: Data?) -> Int {
        guard let data = data, !data.isEmpty else { return 0 }
        var hasher = Hasher()
        hasher.combine(data.count)
        let prefixCount = min(512, data.count)
        let suffixCount = min(512, data.count)
        hasher.combine(data.prefix(prefixCount))
        hasher.combine(data.suffix(suffixCount))
        return hasher.finalize()
    }

    private func downsampleArtworkIfNeeded(_ rawData: Data, fallbackMIMEType: String) -> (data: Data, mimeType: String) {
        guard !rawData.isEmpty else { return (rawData, fallbackMIMEType) }
        guard let source = CGImageSourceCreateWithData(
            rawData as CFData,
            [kCGImageSourceShouldCache: false] as CFDictionary
        ) else {
            return (rawData, fallbackMIMEType)
        }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let pixelWidth = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let pixelHeight = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        if max(pixelWidth, pixelHeight) > 0 && max(pixelWidth, pixelHeight) <= 256 && rawData.count <= 40_000 {
            return (rawData, fallbackMIMEType)
        }

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 256,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: false
        ]
        let encoded = NSMutableData()
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary),
              let destination = CGImageDestinationCreateWithData(
                encoded as CFMutableData,
                UTType.jpeg.identifier as CFString,
                1,
                nil
              ) else {
            return (rawData, fallbackMIMEType)
        }
        let encodeOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.82
        ]
        CGImageDestinationAddImage(destination, thumbnail, encodeOptions as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return (rawData, fallbackMIMEType)
        }
        let shrunkData = encoded as Data
        if shrunkData.isEmpty || shrunkData.count >= rawData.count {
            return (rawData, fallbackMIMEType)
        }
        return (shrunkData, "image/jpeg")
    }

    private func sessionKey(for snap: CandidateSnapshot) -> String {
        let effectiveDisplayID = !snap.parentBundleID.isEmpty ? snap.parentBundleID : snap.bundleID
        return "\(snap.pid):\(effectiveDisplayID)"
    }

    private func trackRetryKey(for snap: CandidateSnapshot) -> String {
        let key = sessionKey(for: snap)
        let title = snap.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let artist = snap.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(key):\(title):\(artist)"
    }

    private func buildPayload(
        for snap: CandidateSnapshot,
        deduplicateArtwork: Bool,
        updateSignatureCache: Bool
    ) -> [String: Any] {
        let effectiveDisplayID = !snap.parentBundleID.isEmpty ? snap.parentBundleID : snap.bundleID
        let sessionKey = "\(snap.pid):\(effectiveDisplayID)"

        var payload: [String: Any] = [
            "sessionID": sessionKey,
            "pid": snap.pid,
            "displayID": effectiveDisplayID,
            "bundleID": snap.bundleID,
            "parentBundleID": snap.parentBundleID,
            "appName": snap.displayName,
            "isPlaying": snap.isPlaying,
            "isActiveSystemClient": snap.isPrimaryClient,
            "kMRMediaRemoteNowPlayingInfoTitle": snap.title,
            "kMRMediaRemoteNowPlayingInfoArtist": snap.artist,
            "kMRMediaRemoteNowPlayingInfoAlbum": snap.album,
            "kMRMediaRemoteNowPlayingInfoDuration": snap.duration,
            "kMRMediaRemoteNowPlayingInfoElapsedTime": snap.elapsedTime,
            "hasElapsedTime": snap.hasElapsedTime,
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": snap.playbackRate
        ]

        let sig = computeArtworkSignature(snap.artworkData)
        if let artData = snap.artworkData, !artData.isEmpty {
            payload["hasArtwork"] = true
            if deduplicateArtwork && sig != 0 && sig == lastArtworkSignatureByKey[sessionKey] {
                payload["artworkUnchanged"] = true
            } else {
                if updateSignatureCache {
                    lastArtworkSignatureByKey[sessionKey] = sig
                }
                let prepared = downsampleArtworkIfNeeded(artData, fallbackMIMEType: snap.artworkMIMEType)
                payload["artworkUnchanged"] = false
                payload["artworkBase64"] = prepared.data.base64EncodedString()
                if !prepared.mimeType.isEmpty {
                    payload["artworkMIMEType"] = prepared.mimeType
                }
            }
        } else {
            if updateSignatureCache {
                lastArtworkSignatureByKey.removeValue(forKey: sessionKey)
            }
            payload["hasArtwork"] = false
            payload["artworkUnchanged"] = false
        }
        return payload
    }

    private func scheduleMissingArtworkRetriesIfNeeded(for sessions: [CandidateSnapshot]) {
        var activeRetryKeys = Set<String>()
        var scheduledDelays: [TimeInterval] = []

        for snap in sessions {
            let cleanTitle = snap.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanTitle.isEmpty else { continue }
            let rKey = trackRetryKey(for: snap)
            activeRetryKeys.insert(rKey)

            if let artData = snap.artworkData, !artData.isEmpty {
                missingArtworkRetriesByTrackKey.removeValue(forKey: rKey)
            } else {
                let attempts = missingArtworkRetriesByTrackKey[rKey] ?? 0
                if attempts < 2 {
                    missingArtworkRetriesByTrackKey[rKey] = attempts + 1
                    let delay: TimeInterval = (attempts == 0) ? 0.22 : 0.55
                    if !scheduledDelays.contains(delay) {
                        scheduledDelays.append(delay)
                    }
                }
            }
        }

        missingArtworkRetriesByTrackKey = missingArtworkRetriesByTrackKey.filter { activeRetryKeys.contains($0.key) }

        for delay in scheduledDelays {
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.collectAndEmit(deduplicateArtwork: true)
            }
        }
    }

    private func emitSnapshot(
        _ snap: CandidateSnapshot,
        allSessions: [CandidateSnapshot],
        deduplicateArtwork: Bool
    ) {
        var payloadsByKey: [String: [String: Any]] = [:]
        var sessionPayloads: [[String: Any]] = []
        sessionPayloads.reserveCapacity(allSessions.count)

        for sessionSnap in allSessions {
            let entry = buildPayload(
                for: sessionSnap,
                deduplicateArtwork: deduplicateArtwork,
                updateSignatureCache: true
            )
            payloadsByKey[sessionKey(for: sessionSnap)] = entry
            sessionPayloads.append(entry)
        }

        let primaryKey = sessionKey(for: snap)
        var payload = payloadsByKey[primaryKey] ?? buildPayload(
            for: snap,
            deduplicateArtwork: deduplicateArtwork,
            updateSignatureCache: false
        )
        payload["sessions"] = sessionPayloads

        let activeKeys = Set(allSessions.map { sessionKey(for: $0) })
        lastArtworkSignatureByKey = lastArtworkSignatureByKey.filter { activeKeys.contains($0.key) }
        scheduleMissingArtworkRetriesIfNeeded(for: allSessions)

        guard JSONSerialization.isValidJSONObject(payload),
              let jsonData = try? JSONSerialization.data(withJSONObject: payload, options: []),
              var jsonString = String(data: jsonData, encoding: .utf8) else {
            return
        }
        jsonString.append("\n")
        if let outData = jsonString.data(using: .utf8) {
            do {
                try FileHandle.standardOutput.write(contentsOf: outData)
                fflush(stdout)
            } catch {
                exit(0)
            }
        }
    }

    func handleCommandLine(_ rawLine: String) {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if trimmed == "refresh" {
            queue.async { [weak self] in
                self?.lastArtworkSignatureByKey.removeAll()
                self?.collectAndEmit(deduplicateArtwork: false)
            }
            return
        }

        if trimmed == "sync" {
            queue.async { [weak self] in
                self?.collectAndEmit(deduplicateArtwork: true)
            }
            return
        }

        let parts = trimmed.split(separator: " ").map(String.init)
        var targetPID: Int32 = 0
        var commandWord = trimmed.lowercased()
        var seekParam: Double? = nil

        let firstWord = parts.first?.lowercased() ?? ""
        let isSeekLikeCommand = (firstWord == "seek" || firstWord == "forward" || firstWord == "skip_forward" || firstWord == "backward" || firstWord == "skip_backward")

        if parts.count >= 4 && firstWord == "play", let parsedPID = Int32(parts[1]) {
            targetPID = parsedPID
            commandWord = parts[3].lowercased()
        } else if parts.count >= 3 && firstWord == "seek", let parsedPID = Int32(parts[1]), let sec = Double(parts[2]) {
            targetPID = parsedPID
            commandWord = "seek"
            seekParam = sec
        } else if parts.count == 2 && isSeekLikeCommand, let sec = Double(parts[1]) {
            commandWord = firstWord
            seekParam = sec
        } else if parts.count == 2, let parsedPID = Int32(parts[1]) {
            targetPID = parsedPID
            commandWord = firstWord
        } else if parts.count == 2, let sec = Double(parts[1]) {
            commandWord = firstWord
            seekParam = sec
        }

        if commandWord == "seek" || commandWord == "forward" || commandWord == "skip_forward" || commandWord == "backward" || commandWord == "skip_backward" {
            let isSkipForward = (commandWord == "forward" || commandWord == "skip_forward")
            let isSkipBackward = (commandWord == "backward" || commandWord == "skip_backward")

            let targetSeconds = max(0.0, seekParam ?? 0.0)
            let cmdID: Int32
            let options: CFDictionary
            if isSkipForward || isSkipBackward {
                // kMRMediaRemoteCommandSkipForward = 17, kMRMediaRemoteCommandSkipBackward = 18
                cmdID = isSkipForward ? 17 : 18
                let delta = max(1.0, seekParam ?? 10.0)
                options = [
                    optionSkipIntervalKey: NSNumber(value: delta)
                ] as CFDictionary
            } else {
                // kMRMediaRemoteCommandSeekToPlaybackPosition = 24
                cmdID = 24
                options = [
                    optionPlaybackPositionKey: NSNumber(value: targetSeconds)
                ] as CFDictionary
            }

            queue.async { [weak self] in
                guard let self = self else { return }
                let targetPlayerPath: AnyObject? = targetPID > 0
                    ? (self.lastPlayerPathsByPID[targetPID] ?? self.makePlayerPath(pid: targetPID, bundleIdentifier: "", mrClient: nil, clearPlayer: false))
                    : self.lastActivePlayerPath
                let isLikelyActiveTarget = (targetPID <= 0)
                    || (self.lastPlayingByPID[targetPID] == true)
                    || (targetPlayerPath === self.lastActivePlayerPath)

                if let playerPath = targetPlayerPath, let sendToPlayer = self.sendCommandToPlayer {
                    sendToPlayer(cmdID, options, playerPath, 1, self.queue) { [weak self] status, responseStatuses in
                        guard let self = self else { return }
                        let handlerFailed = (responseStatuses as? [NSNumber])?.contains { $0.intValue != 0 } ?? false
                        if (status != 0 || handlerFailed), isLikelyActiveTarget {
                            let globalOK = self.sendCommand?(cmdID, options) ?? false
                            if (!globalOK || cmdID == 24), cmdID == 24 {
                                self.setElapsedTime?(targetSeconds)
                            }
                        }
                        self.schedulePostCommandEmit()
                    }
                } else {
                    if isLikelyActiveTarget {
                        let globalOK = self.sendCommand?(cmdID, options) ?? false
                        if (!globalOK || cmdID == 24), cmdID == 24 {
                            self.setElapsedTime?(targetSeconds)
                        }
                    }
                    self.schedulePostCommandEmit()
                }
            }
            return
        }

        let commandID: Int32
        switch commandWord {
        case "play":
            commandID = 0
        case "pause":
            commandID = 1
        case "toggle", "toggleplaypause":
            commandID = 2
        case "stop":
            commandID = 3
        case "next", "nexttrack":
            commandID = 4
        case "previous", "previoustrack", "prev":
            commandID = 5
        default:
            return
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let allowGlobalFallback = (targetPID <= 0)
            let targetPlayerPath: AnyObject? = targetPID > 0
                ? (self.lastPlayerPathsByPID[targetPID] ?? self.makePlayerPath(pid: targetPID, bundleIdentifier: "", mrClient: nil, clearPlayer: false))
                : self.lastActivePlayerPath

            if let playerPath = targetPlayerPath, let sendToPlayer = self.sendCommandToPlayer {
                sendToPlayer(commandID, nil, playerPath, 1, self.queue) { [weak self] status, responseStatuses in
                    guard let self = self else { return }
                    let handlerFailed = (responseStatuses as? [NSNumber])?.contains { $0.intValue != 0 } ?? false
                    if status != 0 || handlerFailed {
                        if commandID == 2 {
                            // Some clients (e.g. WebKit.GPU) omit TogglePlayPause(2) and only implement Play(0)/Pause(1).
                            let wasPlaying = self.lastPlayingByPID[targetPID] ?? false
                            let fallbackCmd: Int32 = wasPlaying ? 1 : 0
                            sendToPlayer(fallbackCmd, nil, playerPath, 1, self.queue) { [weak self] _, _ in
                                self?.schedulePostCommandEmit()
                            }
                            return
                        }
                        if allowGlobalFallback, let sendGlobal = self.sendCommand {
                            _ = sendGlobal(commandID, nil)
                        }
                    }
                    self.schedulePostCommandEmit()
                }
            } else if allowGlobalFallback, let sendGlobal = self.sendCommand {
                _ = sendGlobal(commandID, nil)
                self.schedulePostCommandEmit()
            }
        }
    }

    private func schedulePostCommandEmit() {
        queue.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.collectAndEmit(deduplicateArtwork: true)
        }
        queue.asyncAfter(deadline: .now() + 0.28) { [weak self] in
            self?.collectAndEmit(deduplicateArtwork: true)
        }
        queue.asyncAfter(deadline: .now() + 0.75) { [weak self] in
            self?.collectAndEmit(deduplicateArtwork: true)
        }
    }

    func startWatchLoop() {
        setWantsNotifications?(true)
        registerNotifications?(DispatchQueue.main)

        let notificationNames = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingInfoArtworkDidChangeNotification",
            "MRNowPlayingInfoArtworkDidChangeNotification",
            "kMRMediaRemoteOriginNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
            "kMRMediaRemoteNowPlayingClientDidChangeNotification",
            "kMRMediaRemotePlayerIsPlayingDidChangeNotification",
            "kMRMediaRemotePlayerNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingPlayersDidChangeNotification",
            "kMRMediaRemotePlayerPlaybackStateDidChangeNotification",
            "kMRMediaRemoteNowPlayingPlayerStateDidChange",
            "kMRMediaRemoteNowPlayingApplicationClientStateDidChange"
        ]

        let center = NotificationCenter.default
        for name in notificationNames {
            center.addObserver(
                forName: Notification.Name(name),
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.collectAndEmit(deduplicateArtwork: true)
            }
        }

        var stdinBuffer = Data()
        FileHandle.standardInput.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                exit(0)
            }
            stdinBuffer.append(chunk)
            while let newlineRange = stdinBuffer.range(of: Data([0x0A])) {
                let lineData = stdinBuffer.subdata(in: 0..<newlineRange.lowerBound)
                stdinBuffer.removeSubrange(0..<newlineRange.upperBound)
                if let line = String(data: lineData, encoding: .utf8) {
                    self?.handleCommandLine(line)
                }
            }
        }

        collectAndEmit(deduplicateArtwork: false)

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
        timer.setEventHandler { [weak self] in
            self?.collectAndEmit(deduplicateArtwork: true)
        }
        timer.resume()

        withExtendedLifetime(timer) {
            RunLoop.main.run()
        }
    }
}

@_cdecl("macstash_now_playing_get")
public func macstash_now_playing_get() -> Int32 {
    let sema = DispatchSemaphore(value: 0)
    MediaRemoteAdapter.shared.collectAndEmit(deduplicateArtwork: false) {
        sema.signal()
    }
    _ = sema.wait(timeout: .now() + 2.5)
    Darwin.exit(0)
}

@_cdecl("macstash_now_playing_watch")
public func macstash_now_playing_watch() -> Int32 {
    MediaRemoteAdapter.shared.startWatchLoop()
    Darwin.exit(0)
}

@_cdecl("macstash_now_playing_watch_all")
public func macstash_now_playing_watch_all() -> Int32 {
    MediaRemoteAdapter.shared.startWatchLoop()
    Darwin.exit(0)
}
