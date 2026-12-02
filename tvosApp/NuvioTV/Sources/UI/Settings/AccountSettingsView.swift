import SwiftUI

/// Settings → Profile: the active profile's name, avatar colour, PIN and deletion, the profile
/// selection preferences, and (Main only) iCloud Settings Sync.
struct AccountSettingsView: View {
    let accentColor: Color
    let activeProfile: Profile?
    let onChangeProfileName: ((String, String) -> Void)?
    let onChangeProfileAvatar: ((String, String) -> Void)?
    let onChangeProfilePin: ((String, String?, String?) async -> Bool)?
    let onVerifyProfilePin: ((String, String) async -> Bool)?
    let onSwitchProfile: (() -> Void)?
    let onPresentPin: (ProfilePinSheetMode) -> Void
    /// Fork (FlowNet TV): deletes the active profile; never offered for Main.
    var onDeleteProfile: ((String) -> Void)? = nil

    @AppStorage(SettingsKey.profileName) private var profileName = "Profile"
    @AppStorage(SettingsKey.profileAutoSelectLast, store: .standard) private var autoSelectLastProfile = true
    @AppStorage(SettingsKey.profileRequireSelectionAfterBackground, store: .standard)
    private var requireProfileSelectionAfterBackground = false
    @AppStorage(SettingsKey.iCloudSyncEnabled, store: .standard) private var iCloudSyncEnabled = false
    @ObservedObject private var iCloudSyncManager = ICloudSettingsSyncManager.shared
    @State private var editableProfileName = ""
    @State private var showingAvatarPicker = false
    @State private var confirmingProfileDeletion = false

    /// Any profile but Main can be deleted here.
    private var canDeleteProfile: Bool {
        onDeleteProfile != nil && activeProfile.map { !$0.isMain } == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("settings_profiles", fallback: "Profiles"),
                subtitle: L10n.string(
                    "flownet_profile_subtitle",
                    fallback: "Profiles on this Apple TV, each with its own settings, library and history"
                )
            ) {
                HStack(spacing: 22) {
                    ProfileAvatarView(
                        name: displayProfileName,
                        avatarId: activeProfile?.avatarId ?? ProfileAvatarPalette.defaultID,
                        size: 84
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Text(displayProfileName)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(
                            isPinProtected
                                ? L10n.string(
                                    "profile_pin_enabled_subtitle",
                                    fallback: "This profile requires a 4-digit PIN before switching."
                                )
                                : L10n.string(
                                    "profile_pin_disabled_subtitle",
                                    fallback: "Set a 4-digit PIN to lock this profile."
                                )
                        )
                            .font(.system(size: 19, weight: .medium))
                            .foregroundColor(.white.opacity(0.58))
                    }

                    Spacer()
                }
                .padding(.bottom, 6)

                SettingsActionRow(
                    title: L10n.string("profile_change", fallback: "Switch Profile"),
                    subtitle: L10n.string(
                        "flownet_profile_change_subtitle",
                        fallback: "Switch to another profile on this Apple TV"
                    ),
                    value: L10n.string("profile_switch_label", fallback: "Switch"),
                    accentColor: accentColor
                ) {
                    onSwitchProfile?()
                }
                .settingsEntryAnchor(activeProfile != nil && onSwitchProfile != nil)
                .opacity(activeProfile != nil && onSwitchProfile != nil ? 1 : 0.46)
                .disabled(activeProfile == nil || onSwitchProfile == nil)

                // First focusable row in the pane carries the entry anchor —
                // without one the entry lock leaves the pane unenterable.
                SettingsTextFieldRow(
                    title: L10n.string("profile_name_placeholder", fallback: "Profile name"),
                    subtitle: L10n.string(
                        "tvos_profile_name_subtitle",
                        fallback: "Change the name shown for this profile"
                    ),
                    placeholder: L10n.string("profile_name_placeholder", fallback: "Profile name"),
                    text: $editableProfileName,
                    fieldWidth: 340,
                    centerDisplayText: true,
                    onCommit: saveProfileName
                )
                .settingsEntryAnchor(activeProfile != nil && onSwitchProfile == nil && onChangeProfileName != nil)
                .disabled(activeProfile == nil || onChangeProfileName == nil)

                SettingsActionRow(
                    title: L10n.string("profile_avatar_color_title", fallback: "Colour"),
                    subtitle: L10n.string(
                        "flownet_profile_avatar_color_subtitle",
                        fallback: "The colour of this profile's avatar"
                    ),
                    value: L10n.string("profile_edit_label", fallback: "Edit"),
                    accentColor: accentColor
                ) {
                    showingAvatarPicker = true
                }
                .opacity(activeProfile != nil && onChangeProfileAvatar != nil ? 1 : 0.46)
                .disabled(activeProfile == nil || onChangeProfileAvatar == nil)

                SettingsToggleRow(
                    title: L10n.string("profile_pin_title", fallback: "Profile PIN lock"),
                    subtitle: L10n.string(
                        "profile_pin_enabled_subtitle",
                        fallback: "This profile requires a 4-digit PIN before switching."
                    ),
                    isOn: pinProtectionBinding,
                    accentColor: accentColor
                )
                .settingsEntryAnchor(activeProfile == nil || onChangeProfileName == nil)
                .opacity(canManagePin ? 1 : 0.46)
                .disabled(!canManagePin)

                SettingsToggleRow(
                    title: L10n.string(
                        "advanced_remember_last_profile",
                        fallback: "Remember Last Profile"
                    ),
                    subtitle: L10n.string(
                        "advanced_remember_last_profile_subtitle",
                        fallback: "Remember last selected profile at startup"
                    ),
                    isOn: $autoSelectLastProfile,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "profile_select_on_return",
                        fallback: "Choose Profile on Return"
                    ),
                    subtitle: L10n.string(
                        "profile_select_on_return_subtitle",
                        fallback: "Ask who's watching whenever FlowNet returns from the background"
                    ),
                    isOn: $requireProfileSelectionAfterBackground,
                    accentColor: accentColor
                )

                if canDeleteProfile {
                    SettingsActionRow(
                        title: L10n.string("flownet_profile_delete", fallback: "Delete Profile"),
                        subtitle: L10n.string(
                            "flownet_profile_delete_subtitle",
                            fallback: "Remove this profile and its library, history, settings and sign-ins from this Apple TV"
                        ),
                        value: L10n.string("action_delete", fallback: "Delete"),
                        accentColor: Color(red: 1.0, green: 0.43, blue: 0.43)
                    ) {
                        confirmingProfileDeletion = true
                    }
                }
            }

            // Fork (FlowNet TV): iCloud Settings Sync belongs to the Main profile.
            if activeProfile?.isMain == true {
                SettingsGroup(
                    title: L10n.string("flownet_icloud_title", fallback: "iCloud"),
                    subtitle: L10n.string(
                        "flownet_icloud_subtitle",
                        fallback: "The Main profile's settings, with the Apple Account on this Apple TV"
                    )
                ) {
                    SettingsToggleRow(
                        title: L10n.string(
                            "tvos_account_icloud_sync",
                            fallback: "iCloud Settings Sync"
                        ),
                        subtitle: L10n.string(
                            "flownet_icloud_sync_subtitle",
                            fallback: "Sync the Main profile's settings across Apple TVs on this iCloud account"
                        ),
                        isOn: $iCloudSyncEnabled,
                        accentColor: accentColor
                    )

                    if iCloudSyncEnabled {
                        SettingsActionRow(
                            title: L10n.string("tvos_settings_icloud_sync_now", fallback: "Sync Now"),
                            subtitle: L10n.string(
                                "tvos_settings_icloud_sync_now_subtitle",
                                fallback: "Push and pull the latest settings to and from iCloud"
                            ),
                            value: L10n.string("action_sync", fallback: "Sync"),
                            accentColor: accentColor,
                            action: {
                                ICloudSettingsSyncManager.shared.syncNow()
                            }
                        )

                        if let lastSync = iCloudSyncManager.lastSyncDate {
                            SettingsInfoRow(
                                title: L10n.string("tvos_settings_icloud_last_sync", fallback: "Last iCloud Sync"),
                                value: DateFormatter.localizedString(from: lastSync, dateStyle: .short, timeStyle: .medium)
                            )
                        }
                    }
                }
            }
        }
        .onAppear { refreshEditableName() }
        // Fork (FlowNet TV): the profile's data goes too, so it is confirmed first.
        .alert(
            L10n.string("flownet_profile_delete_confirm_title", fallback: "Delete this profile?"),
            isPresented: $confirmingProfileDeletion
        ) {
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
            Button(L10n.string("action_delete", fallback: "Delete"), role: .destructive) {
                if let profile = activeProfile, canDeleteProfile { onDeleteProfile?(profile.id) }
            }
        } message: {
            Text(L10n.string(
                "flownet_profile_delete_confirm_message",
                fallback: "Its library, watch history, settings and sign-ins are removed from this Apple TV. This can't be undone."
            ))
        }
        .onChange(of: activeProfile) { _, _ in refreshEditableName() }
        .sheet(isPresented: $showingAvatarPicker) {
            if let profile = activeProfile {
                ProfileAvatarPickerSheet(
                    isPresented: $showingAvatarPicker,
                    title: displayProfileName,
                    profileName: displayProfileName,
                    selectedAvatarId: profile.avatarId
                ) { avatarId in
                    onChangeProfileAvatar?(profile.id, avatarId)
                }
            }
        }
        .onChange(of: iCloudSyncEnabled) { _, newValue in
            ICloudSettingsSyncManager.shared.isEnabled = newValue
        }
    }

    private var displayProfileName: String {
        ProfileDisplayName.resolve(profile: activeProfile, settingsName: profileName)
    }

    private var isPinProtected: Bool {
        activeProfile?.isPinProtected == true
    }

    private var canManagePin: Bool {
        activeProfile != nil && onChangeProfilePin != nil && onVerifyProfilePin != nil
    }

    private var pinProtectionBinding: Binding<Bool> {
        Binding(
            get: { isPinProtected },
            set: { requestedValue in
                guard requestedValue != isPinProtected else { return }
                onPresentPin(requestedValue ? .enable : .disable)
            }
        )
    }

    private func refreshEditableName() {
        editableProfileName = displayProfileName
    }

    private func saveProfileName() {
        let name = editableProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let profileId = activeProfile?.id, !name.isEmpty else {
            refreshEditableName()
            return
        }
        editableProfileName = name
        profileName = name
        onChangeProfileName?(profileId, name)
    }
}

enum ProfilePinSheetMode: String, Identifiable {
    case enable
    case disable

    var id: String { rawValue }
}

struct ProfilePinManagementView: View {
    let mode: ProfilePinSheetMode
    let profileName: String
    let onVerify: (String) async -> Bool
    let onSave: (String?, String?) async -> Bool
    let onDismiss: () -> Void

    @State private var enteredPin = ""
    @State private var pendingPin: String?
    @State private var errorMessage: String?
    @State private var isWorking = false
    @FocusState private var focusedPinKey: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.52).ignoresSafeArea()

            VStack(spacing: 24) {
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(.white)

                Text(instructions)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.64))
                    .multilineTextAlignment(.center)

                HStack(spacing: 18) {
                    ForEach(0..<4, id: \.self) { index in
                        Circle()
                            .fill(index < enteredPin.count ? Color.white : Color.white.opacity(0.24))
                            .frame(width: 18, height: 18)
                    }
                }
                .padding(.vertical, 4)

                Text(isWorking ? L10n.string("tvos_settings_saving_pin", fallback: "Saving PIN…") : (errorMessage ?? " "))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(isWorking ? .white.opacity(0.72) : .red)
                    .frame(height: 24)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(80)), count: 3),
                    spacing: 18
                ) {
                    ForEach(1...9, id: \.self) { number in
                        PinButton(
                            number: "\(number)",
                            focus: $focusedPinKey,
                            focusKey: "pin-\(number)"
                        ) {
                            addDigit("\(number)")
                        }
                    }

                    PinButton(number: "", isDisabled: true, focus: $focusedPinKey, focusKey: "pin-empty") {}
                    PinButton(number: "0", focus: $focusedPinKey, focusKey: "pin-0") { addDigit("0") }

                    PinDeleteButton(action: deleteDigit)
                }
                .focusSection()
                .defaultFocusIfAvailable($focusedPinKey, "pin-1")

                PinSheetActionButton(title: L10n.string("action_cancel", fallback: "Cancel"), action: onDismiss)
                    .padding(.top, 4)
            }
            .frame(width: 520)
            .padding(48)
            .glassPanelChrome()
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.38), radius: 32, y: 18)
        }
        .onAppear {
            DispatchQueue.main.async { focusedPinKey = "pin-1" }
        }
        .onExitCommand {
            guard !isWorking else { return }
            onDismiss()
        }
    }

    private var title: String {
        switch mode {
        case .enable:
            return pendingPin == nil ? "Create PIN" : "Confirm PIN"
        case .disable:
            return L10n.string("tvos_settings_turn_off_pin_protection", fallback: "Turn Off PIN Protection")
        }
    }

    private var instructions: String {
        switch mode {
        case .enable:
            return pendingPin == nil
                ? "Enter a 4-digit PIN for \(profileName)."
                : "Enter the same PIN again."
        case .disable:
            return L10n.format(
                "tvos_settings_enter_pin_for_profile",
                fallback: "Enter the current PIN for %@.",
                profileName
            )
        }
    }

    private func addDigit(_ digit: String) {
        guard !isWorking, enteredPin.count < 4 else { return }
        let completedPin = enteredPin + digit
        enteredPin = completedPin
        errorMessage = nil
        guard completedPin.count == 4 else { return }

        switch mode {
        case .enable:
            if pendingPin == nil {
                pendingPin = completedPin
                enteredPin = ""
            } else if pendingPin != completedPin {
                enteredPin = ""
                errorMessage = "PINs did not match. Try again."
            } else {
                savePin(completedPin, currentPin: nil)
            }

        case .disable:
            disablePin(currentPin: completedPin)
        }
    }

    private func savePin(_ pin: String, currentPin: String?) {
        isWorking = true
        Task { @MainActor in
            let saved = await onSave(pin, currentPin)
            isWorking = false
            if saved {
                onDismiss()
            } else {
                enteredPin = ""
                errorMessage = "The PIN could not be saved. Check your connection and try again."
            }
        }
    }

    private func disablePin(currentPin: String) {
        isWorking = true
        Task { @MainActor in
            guard await onVerify(currentPin) else {
                isWorking = false
                enteredPin = ""
                errorMessage = "Incorrect PIN"
                return
            }

            let cleared = await onSave(nil, currentPin)
            isWorking = false
            if cleared {
                onDismiss()
            } else {
                enteredPin = ""
                errorMessage = "PIN protection could not be turned off. Check your connection and try again."
            }
        }
    }

    private func deleteDigit() {
        guard !isWorking, !enteredPin.isEmpty else { return }
        enteredPin.removeLast()
        errorMessage = nil
    }
}

struct PinDeleteButton: View {
    let action: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: "delete.left")
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(isFocused ? .black : .white)
                .frame(width: 80, height: 80)
                .glassCapsuleChrome(highlighted: isFocused)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .scaleEffect(isFocused ? 1.06 : 1)
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

struct PinSheetActionButton: View {
    let title: String
    let action: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(isFocused ? .black : .white)
                .padding(.horizontal, 30)
                .frame(height: 56)
                .glassCapsuleChrome(highlighted: isFocused)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .scaleEffect(isFocused ? 1.04 : 1)
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}
