import SwiftUI

struct AccountSettingsView: View {
    let accentColor: Color
    let activeProfile: Profile?
    let accountEmail: String?
    let isAuthenticated: Bool
    let sessionNeedsReauthentication: Bool
    let onChangeProfileName: ((String, String) -> Void)?
    let onChangeProfileAvatar: ((String, String) -> Void)?
    let onChangeProfileBackground: ((String, String?, String?) -> Void)?
    let onChangeProfilePin: ((String, String?, String?) async -> Bool)?
    let onVerifyProfilePin: ((String, String) async -> Bool)?
    let onSignIn: (() -> Void)?
    let onSignOut: (() -> Void)?
    let onSwitchProfile: (() -> Void)?
    let onPresentPin: (ProfilePinSheetMode) -> Void
    /// Fork (FlowNet TV): deletes the active profile of a Local Account (a Nuvio Account manages its
    /// profiles on the account).
    var onDeleteProfile: ((String) -> Void)? = nil
    /// Fork (FlowNet TV): Change Account in a Nuvio Account, without signing out.
    var onChangeAccount: (() -> Void)? = nil

    @AppStorage(SettingsKey.profileName) private var profileName = "Nuvio User"
    @AppStorage(SettingsKey.profileAutoSelectLast, store: .standard) private var autoSelectLastProfile = true
    @AppStorage(SettingsKey.profileRequireSelectionAfterBackground, store: .standard)
    private var requireProfileSelectionAfterBackground = false
    @AppStorage(SettingsKey.accountSyncWatchState) private var syncWatchState = true
    @AppStorage(SettingsKey.iCloudSyncEnabled, store: .standard) private var iCloudSyncEnabled = false
    @ObservedObject private var iCloudSyncManager = ICloudSettingsSyncManager.shared
    @State private var editableProfileName = ""
    @State private var showingAvatarPicker = false
    @State private var showingBackgroundPicker = false
    @State private var confirmingSignOut = false
    @State private var confirmingProfileDeletion = false

    /// Fork (FlowNet TV): Local Account, chosen on the welcome screen.
    private var isLocalAccount: Bool { !isAuthenticated && FlowNetAccountMode.isLocal }

    /// A Local Account profile other than the primary one can be deleted here.
    private var canDeleteProfile: Bool {
        isLocalAccount && onDeleteProfile != nil && activeProfile.map { !$0.isAdmin } == true
    }

    private var accountStatusText: String {
        guard isAuthenticated else {
            return L10n.string("tvos_account_not_signed_in", fallback: "Not Signed In")
        }
        if sessionNeedsReauthentication {
            return L10n.string(
                "tvos_account_session_expired",
                fallback: "Signed In — session expired, sign in again to resume syncing"
            )
        }
        return L10n.string("tvos_account_signed_in", fallback: "Signed In")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(
                title: L10n.string("settings_profiles", fallback: "Profiles"),
                subtitle: L10n.string(
                    "profile_subtitle",
                    fallback: "Manage user profiles for this account"
                )
            ) {
                HStack(spacing: 22) {
                    ProfileAvatarView(
                        avatarId: activeProfile?.avatarId ?? ProfileAvatarCatalog.defaultId,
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
                        "profile_change_subtitle",
                        fallback: "Switch to another profile on this account"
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
                    title: L10n.string("profile_choose_avatar", fallback: "Choose Avatar"),
                    subtitle: L10n.string(
                        "tvos_profile_avatar_subtitle",
                        fallback: "Choose the avatar shown across FlowNet"
                    ),
                    value: L10n.string("profile_edit_label", fallback: "Edit"),
                    accentColor: accentColor
                ) {
                    showingAvatarPicker = true
                }
                .opacity(activeProfile != nil && onChangeProfileAvatar != nil ? 1 : 0.46)
                .disabled(activeProfile == nil || onChangeProfileAvatar == nil)

                SettingsActionRow(
                    title: L10n.string("profile_background_title", fallback: "Profile Background"),
                    subtitle: L10n.string(
                        "profile_background_subtitle",
                        fallback: "Personalize profile selection with supporter animated backgrounds or custom URLs"
                    ),
                    value: currentBackgroundLabel,
                    accentColor: accentColor
                ) {
                    showingBackgroundPicker = true
                }
                .opacity(activeProfile != nil && onChangeProfileBackground != nil ? 1 : 0.46)
                .disabled(activeProfile == nil || onChangeProfileBackground == nil)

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

            SettingsGroup(
                title: L10n.string("settings_account", fallback: "Account"),
                subtitle: L10n.string(
                    "settings_account_section_subtitle",
                    fallback: "Account and sync status"
                )
            ) {
                // Fork (FlowNet TV): Nuvio Account or Local Account, as chosen on the welcome screen.
                if isAuthenticated || isLocalAccount {
                    SettingsInfoRow(
                        title: L10n.string("settings_account", fallback: "Account"),
                        value: (isAuthenticated ? FlowNetAccountMode.nuvio : .local).title
                    )
                }

                // A session the server will no longer renew still reads as
                // authenticated locally, so "Signed In" would be the one thing
                // on screen contradicting an account that syncs nothing.
                if !isLocalAccount {
                    SettingsInfoRow(
                        title: L10n.string("tvos_account_status", fallback: "Status"),
                        value: accountStatusText
                    )
                }

                if let accountEmail, !accountEmail.isEmpty {
                    SettingsInfoRow(
                        title: L10n.string("tvos_account_email", fallback: "Email"),
                        value: accountEmail
                    )
                }

                // Fork (FlowNet TV): Local Account syncs nothing; its data stays on this Apple TV.
                if !isLocalAccount {
                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_account_sync_watched",
                        fallback: "Sync Watched State"
                    ),
                    subtitle: L10n.string(
                        "tvos_account_sync_watched_subtitle",
                        fallback: "Keep watched history, resume points, and library state eligible for sync"
                    ),
                    isOn: $syncWatchState,
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_account_icloud_sync",
                        fallback: "iCloud Settings Sync"
                    ),
                    subtitle: L10n.string(
                        "tvos_account_icloud_sync_subtitle",
                        fallback: "Sync themes, layout, player preferences, and integration keys across Apple TVs on this iCloud account"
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

                if isAuthenticated {
                    if sessionNeedsReauthentication {
                        SettingsActionRow(
                            title: L10n.string("reauth_action_title", fallback: "Reconnect Account"),
                            subtitle: L10n.string(
                                "reauth_action_subtitle",
                                fallback: "Your session expired. Scan QR or sign in to resume sync"
                            ),
                            value: L10n.string("tvos_account_sign_in", fallback: "Sign In"),
                            accentColor: Color(red: 1.0, green: 0.72, blue: 0.2)
                        ) {
                            onSignIn?()
                        }
                        .opacity(onSignIn != nil ? 1 : 0.46)
                        .disabled(onSignIn == nil)
                    }

                    // Fork (FlowNet TV): switch to Local Account and back without signing out; the Nuvio
                    // Account, session included, is kept on this Apple TV meanwhile.
                    if let onChangeAccount {
                        SettingsActionRow(
                            title: L10n.string("flownet_account_change", fallback: "Change Account"),
                            subtitle: L10n.string(
                                "flownet_account_change_nuvio_subtitle",
                                fallback: "Switch to Local Account and back without signing out of this Nuvio Account"
                            ),
                            value: L10n.string("flownet_account_change_action", fallback: "Change"),
                            accentColor: accentColor
                        ) {
                            onChangeAccount()
                        }
                    }

                    SettingsActionRow(
                        title: L10n.string("tvos_account_sign_out", fallback: "Sign Out"),
                        subtitle: L10n.string(
                            "tvos_account_sign_out_subtitle",
                            fallback: "Remove this Nuvio account from this Apple TV"
                        ),
                        value: L10n.string("action_disconnect", fallback: "Disconnect"),
                        accentColor: Color(red: 1.0, green: 0.43, blue: 0.43)
                    ) {
                        confirmingSignOut = true
                    }
                    .opacity(onSignOut != nil ? 1 : 0.46)
                    .disabled(onSignOut == nil)
                } else {
                    // Fork (FlowNet TV): back to the welcome screen, to choose a Nuvio Account or
                    // keep the Local Account.
                    SettingsActionRow(
                        title: L10n.string("flownet_account_change", fallback: "Change Account"),
                        subtitle: L10n.string(
                            "flownet_account_change_subtitle",
                            fallback: "Choose a Nuvio Account to sync across your devices, or keep using Local Account"
                        ),
                        value: L10n.string("flownet_account_change_action", fallback: "Change"),
                        accentColor: accentColor
                    ) {
                        onSignIn?()
                    }
                    .opacity(onSignIn != nil ? 1 : 0.46)
                    .disabled(onSignIn == nil)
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
        // Signing out removes the account and its local data from this Apple
        // TV, so it is confirmed first, as on Android.
        .alert(
            L10n.string("account_sign_out_confirm_title", fallback: "Sign out?"),
            isPresented: $confirmingSignOut
        ) {
            Button(L10n.string("action_cancel", fallback: "Cancel"), role: .cancel) {}
            Button(L10n.string("tvos_account_sign_out", fallback: "Sign Out"), role: .destructive) {
                onSignOut?()
            }
        } message: {
            Text(L10n.string(
                "account_sign_out_confirm_subtitle",
                fallback: "You will need to sign in again to sync library, watch progress, addons, and plugins on this device."
            ))
        }
        .sheet(isPresented: $showingAvatarPicker) {
            if let profile = activeProfile {
                ProfileAvatarPickerSheet(
                    isPresented: $showingAvatarPicker,
                    title: displayProfileName,
                    selectedAvatarId: profile.avatarId.isEmpty
                        ? ProfileAvatarCatalog.defaultId
                        : profile.avatarId
                ) { avatarId in
                    onChangeProfileAvatar?(profile.id, avatarId)
                }
            }
        }
        .sheet(isPresented: $showingBackgroundPicker) {
            if let profile = activeProfile {
                ProfileBackgroundPickerSheet(
                    isPresented: $showingBackgroundPicker,
                    title: displayProfileName,
                    standardColor: profileColor(for: profile),
                    initialBackgroundId: profile.profileBackgroundId,
                    initialBackgroundUrl: profile.profileBackgroundUrl
                ) { backgroundId, backgroundUrl in
                    onChangeProfileBackground?(profile.id, backgroundId, backgroundUrl)
                }
            }
        }
        .onChange(of: iCloudSyncEnabled) { _, newValue in
            ICloudSettingsSyncManager.shared.isEnabled = newValue
        }
    }

    private var currentBackgroundLabel: String {
        guard let profile = activeProfile else {
            return L10n.string("profile_background_normal", fallback: "Standard")
        }
        let custom = profile.profileBackgroundUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !custom.isEmpty {
            return L10n.string("profile_background_custom", fallback: "Custom")
        }
        if let bgId = profile.profileBackgroundId?.trimmingCharacters(in: .whitespacesAndNewlines), !bgId.isEmpty {
            return ProfileBackgroundCatalogStore.shared.item(for: bgId)?.displayName ?? bgId
        }
        return L10n.string("profile_background_normal", fallback: "Standard")
    }

    private func profileColor(for profile: Profile) -> Color {
        if let item = AvatarCatalogStore.shared.item(for: profile.avatarId),
           let bgHex = item.bgColor, !bgHex.isEmpty {
            return Color(hex: bgHex)
        }
        return Color(hex: "#1E88E5")
    }

    private var displayProfileName: String {
        if !isAuthenticated, activeProfile == nil { return L10n.string("tvos_settings_nuvio_guest", fallback: "Nuvio Guest") }
        return ProfileDisplayName.resolve(profile: activeProfile, settingsName: profileName)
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
            .loginGlassPanel()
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
                .loginGlassCapsule(highlighted: isFocused)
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
                .loginGlassCapsule(highlighted: isFocused)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .scaleEffect(isFocused ? 1.04 : 1)
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}
