import SwiftUI
import MacStashCore
import MacStashDesignSystem

/// Senior-crafted inline Liquid Glass options panel for Keep Awake inside the Menu Bar popover.
/// Uses balanced typography, segmented short pills + contextual caption (zero truncation),
/// native macOS mini switches, and real `pmset` closed-lid sleep status.
public struct KeepAwakeOptionsDrawer: View {
    @ObservedObject var keepAwake: KeepAwakeManager

    public init(keepAwake: KeepAwakeManager) {
        self.keepAwake = keepAwake
    }

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    private let presets: [(label: String, minutes: Int)] = [
        ("15m", 15),
        ("30m", 30),
        ("1h", 60),
        ("2h", 120),
        ("5h", 300),
        ("∞", -1)
    ]

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerSection
            durationSection
            sleepModeSection
            Divider().opacity(0.45)
            closedLidSection
            Divider().opacity(0.45)
            triggersSection
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    (keepAwake.isActive || keepAwake.isClosedLidSleepDisabled)
                        ? Color.orange.opacity(0.28)
                        : Color.primary.opacity(0.08),
                    lineWidth: 0.8
                )
        )
        .task {
            await keepAwake.refreshClosedLidHardwareState()
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        HStack(spacing: 6) {
            Text(localized("keepAwake.sectionTitle"))
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.6)
                .foregroundColor(.secondary)

            Spacer(minLength: 4)

            let stateText: String = {
                guard keepAwake.isActive else { return localized("keepAwake.statusOff") }
                return keepAwake.durationMinutes < 0
                    ? localized("keepAwake.statusIndefinite")
                    : keepAwake.formattedRemaining
            }()

            statusBadge(
                text: stateText,
                color: keepAwake.isActive ? .orange : .secondary,
                icon: keepAwake.isActive ? "bolt.fill" : nil
            )
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var durationSection: some View {
        HStack(spacing: 4) {
            ForEach(presets, id: \.minutes) { preset in
                let isSelected = keepAwake.isActive && keepAwake.durationMinutes == preset.minutes
                Button {
                    keepAwake.activate(minutes: preset.minutes)
                } label: {
                    Text(preset.label)
                        .font(.system(size: 10.5, weight: isSelected ? .bold : .semibold))
                        .monospacedDigit()
                        .foregroundColor(isSelected ? .white : .primary)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Color.orange : Color.primary.opacity(0.065))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if keepAwake.isActive {
                Button {
                    keepAwake.deactivate()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.red)
                        .frame(width: 28, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.red.opacity(0.13))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(localized("general.turnOffKeepAwake"))
            }
        }
    }

    private var sleepModeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                segmentedModeButton(
                    title: localized("keepAwake.modeDisplayShort"),
                    icon: "sun.max.fill",
                    mode: .displayAndSystem
                )
                segmentedModeButton(
                    title: localized("keepAwake.modeSystemShort"),
                    icon: "moon.zzz.fill",
                    mode: .systemOnly
                )
            }

            Text(
                keepAwake.sleepMode == .displayAndSystem
                    ? localized("keepAwake.modeDisplayCaption")
                    : localized("keepAwake.modeSystemCaption")
            )
            .font(.system(size: 10))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var closedLidSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "macbook.gen2")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(keepAwake.isClosedLidSleepDisabled ? .orange : .secondary)
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(localized("keepAwake.closedLidTitle"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.primary)

                        if keepAwake.isClosedLidSleepDisabled {
                            statusBadge(
                                text: localized("keepAwake.closedLidActiveBadge"),
                                color: .orange,
                                icon: nil
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    Text(localized("keepAwake.closedLidSubtitle"))
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                if keepAwake.isClosedLidAuthPending {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Toggle("", isOn: Binding(
                        get: { keepAwake.keepAwakeWhenLidClosed },
                        set: { keepAwake.keepAwakeWhenLidClosed = $0 }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(.orange)
                }
            }

            if keepAwake.isClosedLidSleepDisabled && !keepAwake.isActive {
                Button {
                    keepAwake.restoreSystemSleepNow()
                } label: {
                    Label(localized("keepAwake.closedLidRestore"), systemImage: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.orange)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.orange.opacity(0.12))
                        )
                }
                .buttonStyle(.plain)
            }

            passwordlessHelperRow

            if let err = keepAwake.closedLidErrorMessage, !err.isEmpty {
                Text(err)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var passwordlessHelperRow: some View {
        HStack(spacing: 6) {
            if keepAwake.isClosedLidHelperInstalled {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.green)

                Text(localized("keepAwake.passwordlessReady"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.secondary)

                Spacer(minLength: 4)

                Button {
                    keepAwake.removeClosedLidHelper()
                } label: {
                    Text(localized("keepAwake.removePasswordless"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .disabled(keepAwake.isClosedLidAuthPending)
            } else {
                Button {
                    keepAwake.installClosedLidHelper()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(localized("keepAwake.setupPasswordless"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(.orange)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.orange.opacity(0.09))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.24), lineWidth: 0.7)
                    )
                }
                .buttonStyle(.plain)
                .disabled(keepAwake.isClosedLidAuthPending)
            }
        }
    }

    private var triggersSection: some View {
        VStack(spacing: 5) {
            triggerSwitchRow(
                title: localized("keepAwake.autoOnAC"),
                icon: "bolt.fill",
                isOn: Binding(
                    get: { keepAwake.autoActivateOnACPower },
                    set: { keepAwake.autoActivateOnACPower = $0 }
                )
            )
            triggerSwitchRow(
                title: localized("keepAwake.autoOnDisplay"),
                icon: "rectangle.on.rectangle",
                isOn: Binding(
                    get: { keepAwake.autoActivateOnExternalDisplay },
                    set: { keepAwake.autoActivateOnExternalDisplay = $0 }
                )
            )
            triggerSwitchRow(
                title: localized("keepAwake.batteryGuard"),
                icon: "battery.25",
                isOn: Binding(
                    get: { keepAwake.batteryCutoffPercent > 0 },
                    set: { keepAwake.batteryCutoffPercent = $0 ? 20 : 0 }
                )
            )
        }
    }

    // MARK: - Subcomponents

    private func segmentedModeButton(title: String, icon: String, mode: KeepAwakeSleepMode) -> some View {
        let isSelected = keepAwake.sleepMode == mode
        return Button {
            keepAwake.sleepMode = mode
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(isSelected ? .orange : .secondary)
            .frame(maxWidth: .infinity, minHeight: 28)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.orange.opacity(0.15) : Color.primary.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? Color.orange.opacity(0.45) : Color.clear, lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func triggerSwitchRow(title: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(isOn.wrappedValue ? .orange : .secondary)
                .frame(width: 14)

            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(.orange)
        }
        .padding(.vertical, 1)
    }

    private func statusBadge(text: String, color: Color, icon: String?) -> some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 9.5, weight: .semibold))
                .monospacedDigit()
        }
        .foregroundColor(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}
