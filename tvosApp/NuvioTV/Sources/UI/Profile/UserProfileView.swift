import SwiftUI
import Foundation
import UIKit

public struct UserProfileView: View {
    @StateObject private var viewModel: ProfileViewModel
    private let onProfileCreated: (() -> Void)?
    @State private var showingAddProfile = false
    @State private var newProfileName = ""
    @State private var newProfilePin = ""
    @State private var newProfileAvatarId = ProfileAvatarPalette.defaultID
    @State private var focusedColor = ProfileAvatarPalette.color(for: ProfileAvatarPalette.defaultID)
    @FocusState private var focusedItem: String?

    private static let addProfileFocusId = "add_profile"

    public init(viewModel: ProfileViewModel, onProfileCreated: (() -> Void)? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onProfileCreated = onProfileCreated
    }

    public var body: some View {
        ZStack {
            ProfileBackground(targetColor: focusedColor)

            VStack(spacing: 0) {
                Spacer().frame(height: 162)

                Text(L10n.string("profile_selection_title", fallback: "Who's watching?"))
                    .font(.appFont(size: 62, weight: .bold))
                    .foregroundColor(.white)

                Spacer().frame(height: 14)

                Text(L10n.string("profile_selection_subtitle", fallback: "Select a profile to continue"))
                    .font(.appFont(size: 28, weight: .regular))
                    .foregroundColor(.white.opacity(0.6))

                if let profileCreationError = viewModel.profileCreationError {
                    Spacer().frame(height: 18)
                    Text(profileCreationError)
                        .font(.appFont(size: 20, weight: .regular))
                        .foregroundColor(.red.opacity(0.9))
                        .lineLimit(2)
                        .frame(maxWidth: 900)
                }

                Spacer()

                // Centered single row of profiles.
                HStack(alignment: .top, spacing: 56) {
                    if let error = viewModel.profileLoadError {
                        VStack {
                            Text(error)
                            Button("Retry") {
                                viewModel.loadProfiles()
                                viewModel.loadActiveProfile()
                            }
                        }
                    }
                    ForEach(viewModel.profiles, id: \.id) { profile in
                        ProfileCard(
                            profile: profile,
                            isFocused: focusedItem == profile.id
                        ) {
                            viewModel.requestSwitch(to: profile)
                        }
                        .focused($focusedItem, equals: profile.id)
                    }

                    if viewModel.canAddProfile {
                        AddProfileButton(
                            isFocused: focusedItem == Self.addProfileFocusId
                        ) {
                            showingAddProfile = true
                        }
                        .focused($focusedItem, equals: Self.addProfileFocusId)
                    }
                }
                .padding(.horizontal, 80)
                .frame(maxWidth: .infinity)
                .defaultFocusIfAvailable($focusedItem, initialFocusTarget())

                Spacer()

                Spacer().frame(height: 56)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .disabled(viewModel.isPinEntryVisible || showingAddProfile)

            if viewModel.isPinEntryVisible {
                ProfilePinView(viewModel: viewModel)
            }

            if showingAddProfile {
                AddProfileView(
                    isPresented: $showingAddProfile,
                    name: $newProfileName,
                    pin: $newProfilePin,
                    avatarId: $newProfileAvatarId
                ) {
                    viewModel.createProfile(
                        name: newProfileName,
                        pin: newProfilePin.isEmpty ? nil : newProfilePin,
                        avatarId: newProfileAvatarId,
                        onCreated: onProfileCreated
                    )
                    newProfileName = ""
                    newProfilePin = ""
                    newProfileAvatarId = ProfileAvatarPalette.defaultID
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: showingAddProfile)
        .onAppear {
            if focusedItem == nil {
                focusedItem = initialFocusTarget()
            }
            updateFocusedColor(for: focusedItem ?? initialFocusTarget())
        }
        .onChange(of: focusedItem) { _, newFocus in
            updateFocusedColor(for: newFocus)
        }
        .onChange(of: viewModel.profiles) { _, newProfiles in
            if focusedItem == Self.addProfileFocusId && !viewModel.canAddProfile {
                focusedItem = newProfiles.last?.id ?? newProfiles.first?.id
            }
            updateFocusedColor(for: focusedItem ?? initialFocusTarget())
        }
    }

    private func initialFocusTarget() -> String? {
        let activeOrLastId = viewModel.activeProfile?.id ?? viewModel.lastActiveProfileId
        if let activeOrLastId, viewModel.profiles.contains(where: { $0.id == activeOrLastId }) {
            return activeOrLastId
        }
        return viewModel.profiles.first?.id
    }

    private func updateFocusedColor(for itemId: String?) {
        if itemId == Self.addProfileFocusId {
            focusedColor = Color(hex: "#555555")
            return
        }
        let profile = itemId.flatMap { id in viewModel.profiles.first { $0.id == id } }
            ?? viewModel.profiles.first
        if let profile {
            focusedColor = ProfileAvatarPalette.color(for: profile.avatarId)
        }
    }
}

/// The who's-watching background: a dark base washed with the focused profile's colour.
struct ProfileBackground: View {
    var targetColor: Color = ProfileAvatarPalette.color(for: ProfileAvatarPalette.defaultID)

    private static let background = Color(hex: "#0D0D0F")
    private static let backgroundElevated = Color(hex: "#1A1A1E")

    var body: some View {
        let gradientTop = Self.backgroundElevated.lerp(to: targetColor, fraction: 0.30)
        let gradientMid = Self.background.lerp(to: targetColor, fraction: 0.14)
        let halfFadeStrong = targetColor.opacity(0.26)
        let halfFadeSoft = targetColor.opacity(0.08)

        ZStack {
            Self.background

            GeometryReader { proxy in
                let extent = max(proxy.size.width, proxy.size.height)
                ZStack {
                    RadialGradient(
                        colors: [targetColor.opacity(0.36), targetColor.opacity(0.12), .clear],
                        center: .topLeading,
                        startRadius: 20,
                        endRadius: extent * 0.72
                    )
                    RadialGradient(
                        colors: [targetColor.opacity(0.20), .clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: extent * 0.55
                    )
                    RadialGradient(
                        colors: [targetColor.opacity(0.15), .clear],
                        center: .bottomLeading,
                        startRadius: 20,
                        endRadius: extent * 0.65
                    )
                    RadialGradient(
                        colors: [Self.backgroundElevated.opacity(0.85), .clear],
                        center: .bottomTrailing,
                        startRadius: 40,
                        endRadius: extent * 0.80
                    )
                }
            }

            LinearGradient(
                stops: [
                    .init(color: gradientTop, location: 0.0),
                    .init(color: gradientMid, location: 0.42),
                    .init(color: Self.background, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            LinearGradient(
                stops: [
                    .init(color: halfFadeStrong, location: 0.0),
                    .init(color: halfFadeSoft, location: 0.45),
                    .init(color: .clear, location: 0.72),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.52), value: targetColor)
    }
}

fileprivate extension Color {
    func lerp(to target: Color, fraction: CGFloat) -> Color {
        let clamped = max(0, min(1, fraction))
        let c1 = UIColor(self)
        let c2 = UIColor(target)

        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0

        guard c1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              c2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else {
            return fraction > 0.5 ? target : self
        }

        return Color(
            red: Double(r1 + clamped * (r2 - r1)),
            green: Double(g1 + clamped * (g2 - g1)),
            blue: Double(b1 + clamped * (b2 - b1)),
            opacity: Double(a1 + clamped * (a2 - a1))
        )
    }
}

struct ProfileCard: View {
    let profile: Profile
    let isFocused: Bool
    let action: () -> Void

    private let avatarSize: CGFloat = 180

    var body: some View {
        Button(action: action) {
            VStack(spacing: 18) {
                ProfileAvatarView(
                    name: profile.name,
                    avatarId: profile.avatarId,
                    size: avatarSize,
                    isFocused: isFocused
                )
                .overlay(alignment: .bottomTrailing) { badge }

                VStack(spacing: 4) {
                    Text(profile.name)
                        .font(.appFont(size: 28, weight: .bold))
                        .foregroundColor(isFocused ? .white : Color.white.opacity(0.6))
                        .lineLimit(1)

                    if profile.isMain {
                        Text(L10n.string("profile_selection_main_badge", fallback: "MAIN"))
                            .font(.appFont(size: 16, weight: .bold))
                            .tracking(1.5)
                            .foregroundColor(ProfileAvatarStyle.accent)
                    }
                }
            }
            .scaleEffect(isFocused ? 1.12 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isFocused)
        }
        .buttonStyle(ProfilePlainButtonStyle())
        .focusEffectDisabled() // suppress tvOS default white halo; we draw our own ring
        .accessibilityLabel(profile.name)
    }

    @ViewBuilder private var badge: some View {
        if profile.isPinProtected {
            Image(systemName: "lock.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
                .padding(12)
                .background(Circle().fill(Color.black.opacity(0.8)))
                .offset(x: 2, y: 2)
        }
    }
}

struct AddProfileButton: View {
    let isFocused: Bool
    let action: () -> Void

    private let avatarSize: CGFloat = 180

    var body: some View {
        Button(action: action) {
            VStack(spacing: 18) {
                Circle()
                    .fill(Color.white.opacity(isFocused ? 0.16 : 0.06))
                    .frame(width: avatarSize, height: avatarSize)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 62, weight: .light))
                            .foregroundColor(isFocused ? .white : Color.white.opacity(0.55))
                    )
                    .overlay(
                        Circle()
                            .stroke(isFocused ? AppFocusOutline.color : Color.white.opacity(0.3),
                                    lineWidth: isFocused ? AppFocusOutline.width : 2)
                    )

                Text(L10n.string("profile_add", fallback: "Add Profile"))
                    .font(.appFont(size: 28, weight: .bold))
                    .foregroundColor(isFocused ? .white : Color.white.opacity(0.6))
            }
            .scaleEffect(isFocused ? 1.12 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isFocused)
        }
        .buttonStyle(ProfilePlainButtonStyle())
        .focusEffectDisabled() // suppress tvOS default white halo; we draw our own ring
    }
}

/// Renders only the button's label so tvOS doesn't draw its default focused
/// platter -- the avatar's own scale + white ring is the sole focus visual.
private struct ProfilePlainButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

/// Stable accent used by the Main profile's label.
enum ProfileAvatarStyle {
    static let accent = Color(red: 0.98, green: 0.67, blue: 0.12)
}

struct AddProfileView: View {
    @Binding var isPresented: Bool
    @Binding var name: String
    @Binding var pin: String
    @Binding var avatarId: String
    var onSave: () -> Void

    @FocusState private var focusedField: Field?
    @State private var showingPinSheet = false

    fileprivate enum Field {
        case name
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (pin.isEmpty || pin.count == 4)
    }

    var body: some View {
        ZStack {
            ProfileBackground(targetColor: ProfileAvatarPalette.color(for: avatarId))
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .center, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.string("profile_add", fallback: "Add Profile"))
                            .font(.system(size: 42, weight: .bold))
                            .foregroundColor(.white)

                        Text(L10n.string(
                            "profile_create_for_another_viewer",
                            fallback: "Create a profile for another viewer"
                        ))
                            .font(.system(size: 22, weight: .medium))
                            .foregroundColor(.white.opacity(0.62))
                    }

                    Spacer()

                    ProfileAvatarView(name: name, avatarId: avatarId, size: 112)
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text(L10n.string("profile_info", fallback: "Profile Info"))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white.opacity(0.62))

                    HStack(spacing: 18) {
                        AddProfileTextField(
                            placeholder: L10n.string("library_list_name_label", fallback: "Name"),
                            text: $name,
                            focusedField: $focusedField,
                            field: .name
                        )

                        AddProfilePinButton(pinIsSet: !pin.isEmpty) {
                            showingPinSheet = true
                        }
                    }
                }

                Text(L10n.string("profile_avatar_color_title", fallback: "Colour"))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white.opacity(0.62))

                ProfileAvatarColorPicker(name: name, selectedID: $avatarId)

                Spacer(minLength: 0)

                HStack(spacing: 16) {
                    ProfileDialogButton(title: L10n.string("profile_cancel", fallback: "Cancel"), systemImage: "xmark") {
                        isPresented = false
                    }

                    ProfileDialogButton(
                        title: L10n.string("profile_save", fallback: "Save"),
                        systemImage: "checkmark",
                        prominent: true,
                        disabled: !canSave
                    ) {
                        onSave()
                        isPresented = false
                    }
                }
            }
            .padding(.horizontal, 84)
            .padding(.vertical, 62)
            .frame(maxWidth: 1180, maxHeight: .infinity)
            .disabled(showingPinSheet)

            if showingPinSheet {
                ProfilePinManagementView(
                    mode: .enable,
                    profileName: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "this profile"
                        : name.trimmingCharacters(in: .whitespacesAndNewlines),
                    onVerify: { _ in true },
                    onSave: { newPin, _ in
                        pin = newPin ?? ""
                        return true
                    },
                    onDismiss: {
                        showingPinSheet = false
                    }
                )
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: showingPinSheet)
        .onExitCommand(perform: handleExitCommand)
        .onAppear {
            DispatchQueue.main.async { focusedField = .name }
        }
    }

    private func handleExitCommand() {
        if showingPinSheet {
            showingPinSheet = false
        } else {
            isPresented = false
        }
    }
}

private struct AddProfileTextField: View {
    let placeholder: String
    @Binding var text: String
    var focusedField: FocusState<AddProfileView.Field?>.Binding
    let field: AddProfileView.Field

    @State private var isEditing = false

    var body: some View {
        Button {
            isEditing = true
        } label: {
            SettingsGlassTextField(
                text: $text,
                placeholder: placeholder,
                focused: focusedField.wrappedValue == field,
                isEditing: $isEditing,
                fieldWidth: 490,
                centerDisplayText: true
            )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused(focusedField, equals: field)
        .focusEffectDisabledIfAvailable()
    }
}

private struct AddProfilePinButton: View {
    let pinIsSet: Bool
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Label(
                pinIsSet ? "PIN Set" : "Set PIN (Optional)",
                systemImage: pinIsSet ? "lock.fill" : "lock"
            )
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white.opacity(pinIsSet ? 1 : 0.62))
            .frame(width: 490, height: 48)
            .modifier(GlassCapsule(focused: isFocused))
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
    }
}

/// Settings → Profile → Avatar: the profile's avatar colour.
struct ProfileAvatarPickerSheet: View {
    @Binding var isPresented: Bool
    let title: String
    let profileName: String
    @State private var selectedAvatarId: String
    let onSave: (String) -> Void

    init(isPresented: Binding<Bool>, title: String, profileName: String, selectedAvatarId: String,
         onSave: @escaping (String) -> Void) {
        _isPresented = isPresented
        self.title = title
        self.profileName = profileName
        _selectedAvatarId = State(initialValue: ProfileAvatarPalette.color(withID: selectedAvatarId) == nil
            ? ProfileAvatarPalette.defaultID : selectedAvatarId)
        self.onSave = onSave
    }

    var body: some View {
        ZStack {
            ProfileBackground(targetColor: ProfileAvatarPalette.color(for: selectedAvatarId))
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .center, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.string("profile_choose_avatar_color", fallback: "Choose a Colour"))
                            .font(.system(size: 42, weight: .bold))
                            .foregroundColor(.white)

                        Text(title)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundColor(.white.opacity(0.62))
                    }

                    Spacer()

                    ProfileAvatarView(name: profileName, avatarId: selectedAvatarId, size: 112)
                }

                ProfileAvatarColorPicker(name: profileName, selectedID: $selectedAvatarId)

                Spacer(minLength: 0)

                HStack(spacing: 16) {
                    ProfileDialogButton(title: L10n.string("profile_cancel", fallback: "Cancel"), systemImage: "xmark") {
                        isPresented = false
                    }

                    ProfileDialogButton(
                        title: L10n.string("profile_save", fallback: "Save"),
                        systemImage: "checkmark",
                        prominent: true
                    ) {
                        onSave(selectedAvatarId)
                        isPresented = false
                    }
                }
            }
            .padding(.horizontal, 84)
            .padding(.vertical, 62)
            .frame(maxWidth: 1180, maxHeight: .infinity)
        }
        .onExitCommand { isPresented = false }
    }
}

private struct ProfileDialogButton: View {
    let title: String
    let systemImage: String
    var prominent: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(foreground)
                .padding(.horizontal, 28)
                .frame(height: 58)
                .frame(minWidth: 190)
                .glassCapsuleChrome(highlighted: isFocused, prominent: prominent)
                .opacity(disabled ? 0.5 : 1)
                .scaleEffect(isFocused && !disabled ? 1.03 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .disabled(disabled)
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }

    private var foreground: Color {
        if isFocused { return .black }
        return prominent ? .black : .white
    }
}
