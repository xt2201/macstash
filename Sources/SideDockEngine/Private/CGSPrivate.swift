//
//  CGSPrivate.swift
//  MacStash
//
//  SkyLight (CoreGraphics Services) SPI used by SideDockEngine for window blur,
//  off-space window liveness, window previews, and Dock notifications.
//  Not eligible for Mac App Store submission.
//
//  Note: Unused bindings (CGSGetActiveSpace, CGSCopyManagedDisplaySpaces,
//  CGSGetWindowAlpha, CGSSetWindowAlpha) were removed to minimize SPI surface.
//

import AppKit
import ApplicationServices
import CoreGraphics

typealias CGSConnectionID = Int

@_silgen_name("CGSMainConnectionID")
func CGSMainConnectionID() -> CGSConnectionID

// Returns the system CGWindowID backing an AX window element. Preferred over
// the AXWindowNumber attribute, which some apps populate with their own
// internal IDs rather than the system window number.
@_silgen_name("_AXUIElementGetWindow") @discardableResult
func _AXUIElementGetWindow(_ element: AXUIElement, _ wid: inout CGWindowID) -> AXError

@_silgen_name("CGSSetWindowBackgroundBlurRadius")
func CGSSetWindowBackgroundBlurRadius(
    _ connection: CGSConnectionID,
    _ windowID: Int,
    _ radius: Int
) -> Int32

// `CGWindowListCreateImage` follows the CoreFoundation Create Rule (+1).
// Declaring the raw binding as `Unmanaged<CGImage>?` opts out of implicit ARC
// so we consume the +1 explicitly via `takeRetainedValue()`.
@_silgen_name("CGWindowListCreateImage")
private func _CGWindowListCreateImagePrivate(
    _ screenBounds: CGRect,
    _ listOption: CGWindowListOption,
    _ windowID: CGWindowID,
    _ imageOption: CGWindowImageOption
) -> Unmanaged<CGImage>?

func CGWindowListCreateImagePrivate(
    _ screenBounds: CGRect,
    _ listOption: CGWindowListOption,
    _ windowID: CGWindowID,
    _ imageOption: CGWindowImageOption
) -> CGImage? {
    _CGWindowListCreateImagePrivate(
        screenBounds,
        listOption,
        windowID,
        imageOption
    )?.takeRetainedValue()
}

// MARK: - SkyLight Process Switching (SLPS)

struct ProcessSerialNumber {
    var highLongOfPSN: UInt32 = 0
    var lowLongOfPSN: UInt32 = 0
}

@_silgen_name("GetProcessForPID")
func GetProcessForPID(_ pid: pid_t, _ psn: UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus

enum SLPSMode: UInt32 {
    case allWindows = 0x100
    case userGenerated = 0x200
    case noWindows = 0x400
}

private enum SkyLightSymbols {
    typealias SLPSSetFrontProcessWithOptionsType = @convention(c) (
        UnsafeMutableRawPointer,
        CGWindowID,
        UInt32
    ) -> CGError

    typealias SLPSPostEventRecordToType = @convention(c) (
        UnsafeMutableRawPointer,
        UnsafeMutablePointer<UInt8>
    ) -> CGError

    typealias SLSWindowIsOrderedInType = @convention(c) (
        CGSConnectionID,
        CGWindowID,
        UnsafeMutablePointer<Bool>
    ) -> CGError

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
        RTLD_LAZY
    )

    static let setFrontProcess: SLPSSetFrontProcessWithOptionsType? = {
        guard let handle, let sym = dlsym(handle, "_SLPSSetFrontProcessWithOptions") else { return nil }
        return unsafeBitCast(sym, to: SLPSSetFrontProcessWithOptionsType.self)
    }()

    static let postEventRecord: SLPSPostEventRecordToType? = {
        guard let handle, let sym = dlsym(handle, "SLPSPostEventRecordTo") else { return nil }
        return unsafeBitCast(sym, to: SLPSPostEventRecordToType.self)
    }()

    static let windowIsOrderedIn: SLSWindowIsOrderedInType? = {
        guard let handle, let sym = dlsym(handle, "SLSWindowIsOrderedIn") else { return nil }
        return unsafeBitCast(sym, to: SLSWindowIsOrderedInType.self)
    }()
}

// Whether the window server has the window mapped on some Space — distinguishes
// live off-Space windows from stale CGWindowListCopyWindowInfo entries.
func SLSWindowIsOrderedIn(_ connection: CGSConnectionID, _ windowID: CGWindowID) -> Bool {
    guard let fn = SkyLightSymbols.windowIsOrderedIn else { return false }
    var orderedIn = false
    guard fn(connection, windowID, &orderedIn) == .success else { return false }
    return orderedIn
}

@discardableResult
func _SLPSSetFrontProcessWithOptions(
    _ psn: UnsafeMutablePointer<ProcessSerialNumber>,
    _ wid: CGWindowID,
    _ mode: SLPSMode.RawValue
) -> CGError {
    guard let fn = SkyLightSymbols.setFrontProcess else { return .failure }
    return fn(psn, wid, mode)
}

@discardableResult
func SLPSPostEventRecordTo(
    _ psn: UnsafeMutablePointer<ProcessSerialNumber>,
    _ bytes: UnsafeMutablePointer<UInt8>
) -> CGError {
    guard let fn = SkyLightSymbols.postEventRecord else { return .failure }
    return fn(psn, bytes)
}

// MARK: - Dock Notifications (HIServices)

private enum HIServicesSymbols {
    typealias CoreDockSendNotificationType = @convention(c) (CFString, Int32) -> Void

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/Frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/Versions/A/HIServices",
        RTLD_LAZY
    )

    static let coreDockSendNotification: CoreDockSendNotificationType? = {
        guard let handle, let sym = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(sym, to: CoreDockSendNotificationType.self)
    }()
}

func CoreDockSendNotification(_ message: String) {
    guard let fn = HIServicesSymbols.coreDockSendNotification else { return }
    fn(message as CFString, 0)
}

func slpsMakeKeyWindow(psn: inout ProcessSerialNumber, windowID: CGWindowID) {
    var bytes = [UInt8](repeating: 0, count: 0xF8)
    bytes[0x04] = 0xF8
    bytes[0x3A] = 0x10
    var wid = UInt32(windowID)
    memcpy(&bytes[0x3C], &wid, MemoryLayout<UInt32>.size)
    memset(&bytes[0x20], 0xFF, 0x10)
    bytes[0x08] = 0x01
    _ = SLPSPostEventRecordTo(&psn, &bytes)
    bytes[0x08] = 0x02
    _ = SLPSPostEventRecordTo(&psn, &bytes)
}
