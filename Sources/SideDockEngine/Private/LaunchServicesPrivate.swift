//
//  LaunchServicesPrivate.swift
//  MacStash
//
//  LaunchServices SPI, the same calls `lsappinfo` uses. Not for App Store submission without review.
//

import CoreFoundation
import Darwin

/// `kLSDefaultSessionID`.
let kLSDefaultSessionID: Int32 = -2

private enum LaunchServicesSymbols {
    typealias LSASNCreateWithPidFn = @convention(c) (CFAllocator?, pid_t) -> Unmanaged<CFTypeRef>?
    typealias LSCopyApplicationInformationItemFn = @convention(c) (Int32, CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/Frameworks/CoreServices.framework/CoreServices",
        RTLD_LAZY
    )

    static let createASN: LSASNCreateWithPidFn? = {
        guard let handle, let sym = dlsym(handle, "_LSASNCreateWithPid") else { return nil }
        return unsafeBitCast(sym, to: LSASNCreateWithPidFn.self)
    }()

    static let copyAppInfoItem: LSCopyApplicationInformationItemFn? = {
        guard let handle, let sym = dlsym(handle, "_LSCopyApplicationInformationItem") else { return nil }
        return unsafeBitCast(sym, to: LSCopyApplicationInformationItemFn.self)
    }()
}

func _LSASNCreateWithPid(_ allocator: CFAllocator?, _ pid: pid_t) -> Unmanaged<CFTypeRef>? {
    LaunchServicesSymbols.createASN?(allocator, pid)
}

func _LSCopyApplicationInformationItem(_ sessionID: Int32, _ asn: CFTypeRef, _ key: CFString) -> Unmanaged<CFTypeRef>? {
    LaunchServicesSymbols.copyAppInfoItem?(sessionID, asn, key)
}
