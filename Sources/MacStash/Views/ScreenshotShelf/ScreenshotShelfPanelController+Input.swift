import AppKit
import MacStashCore

extension ScreenshotShelfPanelController {
    // MARK: - Keyboard Navigation

    public func handleKeyDown(_ event: NSEvent) -> Bool {
        guard manager.isPresented else { return false }
        let items = manager.filteredItems
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

        switch event.keyCode {
        case 123: // Left
            moveFocus(by: -1, count: items.count)
            return true
        case 124: // Right
            moveFocus(by: 1, count: items.count)
            return true
        case 126: // Up
            let step = (manager.layoutMode == .grid) ? -5 : -1
            moveFocus(by: step, count: items.count)
            return true
        case 125: // Down
            let step = (manager.layoutMode == .grid) ? 5 : 1
            moveFocus(by: step, count: items.count)
            return true
        case 48: // Tab
            let allModes = ScreenshotFilterMode.allCases
            if let idx = allModes.firstIndex(of: manager.filterMode) {
                manager.filterMode = allModes[(idx + 1) % allModes.count]
                manager.focusedIndex = manager.filteredItems.isEmpty ? nil : 0
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            }
            return true
        case 49: // Space -> toggle Hover Preview
            toggleSpacePreview()
            return true
        case 8: // C or Cmd+C -> Smart Copy
            if flags.isEmpty || flags == .command {
                let targets = manager.resolvedActionItems(primaryItem: nil)
                manager.copyItems(targets)
                return true
            }
        case 17: // T -> Quick OCR
            if flags.isEmpty, let item = focusedOrSelectedPrimaryItem(), item.kind == .image {
                manager.runOCR(for: item)
                return true
            }
        case 35: // P -> Pin / Unpin
            if flags.isEmpty, let item = focusedOrSelectedPrimaryItem() {
                manager.togglePin(for: item)
                return true
            }
        case 15: // Cmd+R -> Reveal in Finder
            if flags == .command {
                let targets = manager.resolvedActionItems(primaryItem: nil)
                manager.revealInFinder(targets)
                return true
            }
        case 36: // Return / Cmd+Return
            let targets = manager.resolvedActionItems(primaryItem: nil)
            if flags == .command {
                manager.revealInFinder(targets)
                return true
            } else if flags.isEmpty, let first = targets.first {
                manager.openItem(first)
                dismissShelf()
                return true
            }
        case 51: // Cmd+Backspace -> Move to Trash
            if flags == .command {
                let targets = manager.resolvedActionItems(primaryItem: nil)
                manager.trashItems(targets)
                return true
            }
        default:
            break
        }

        if flags.isEmpty {
            let digitMap: [UInt16: Int] = [
                18: 0, 19: 1, 20: 2, 21: 3,
                23: 4, 22: 5, 26: 6, 28: 7, 25: 8
            ]
            if let idx = digitMap[event.keyCode], items.indices.contains(idx) {
                manager.selectSingle(items[idx])
                manager.copyItems([items[idx]])
                return true
            }
        }
        return false
    }

    private func moveFocus(by delta: Int, count: Int) {
        guard count > 0 else { return }
        let current = manager.focusedIndex ?? 0
        let next = max(0, min(count - 1, current + delta))
        if next != manager.focusedIndex {
            manager.focusedIndex = next
            manager.selectedIDs = [manager.filteredItems[next].id]
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
        }
    }

    func focusedOrSelectedPrimaryItem() -> ScreenshotMediaItem? {
        if let idx = manager.focusedIndex, manager.filteredItems.indices.contains(idx) {
            return manager.filteredItems[idx]
        }
        return manager.filteredItems.first
    }
}
