import SwiftUI
import UIKit

/// True while focus is still in the sidebar and hasn't entered the detail pane.
/// Every focusable detail row reads this and disables itself when set, so the
/// only focusable target on a right-press is the pane's first row (which opts out
/// via `.settingsEntryAnchor()`). That makes "right" always land on the first row
/// instead of whichever row happens to line up with the sidebar pill's height.
private struct SettingsEntryLockedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var settingsEntryLocked: Bool {
        get { self[SettingsEntryLockedKey.self] }
        set { self[SettingsEntryLockedKey.self] = newValue }
    }
}

extension View {
    /// Marks the detail pane's first row so it stays focusable while the rest of
    /// the pane is entry-locked — i.e. the row a right-press should land on.
    func settingsEntryAnchor() -> some View {
        modifier(ConditionalSettingsEntryAnchor(isActive: true))
    }

    /// Conditional variant: anchors only when `isActive`, otherwise leaves the
    /// inherited lock untouched. For panes whose first focusable row changes
    /// (e.g. Account & Profiles swaps its first row for a non-focusable info
    /// row when signed out).
    func settingsEntryAnchor(_ isActive: Bool) -> some View {
        modifier(ConditionalSettingsEntryAnchor(isActive: isActive))
    }

    /// Disables this focusable row whenever the pane is entry-locked (focus still
    /// in the sidebar), reading the flag from the environment so call sites don't
    /// have to thread it. Composes with any other `.disabled(...)` on the row.
    func entryLockable() -> some View {
        modifier(EntryLockable())
    }
}

private struct EntryLockable: ViewModifier {
    @Environment(\.settingsEntryLocked) private var locked
    func body(content: Content) -> some View {
        content.disabled(locked)
    }
}

private struct ConditionalSettingsEntryAnchor: ViewModifier {
    let isActive: Bool
    @Environment(\.settingsEntryLocked) private var locked
    func body(content: Content) -> some View {
        content.environment(\.settingsEntryLocked, isActive ? false : locked)
    }
}

struct SettingsFeatureSummaryCard: View {
    let featureName: String
    let status: String
    let actionSubtitle: String
    let accentColor: Color
    var isEntryAnchor = false
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(featureName)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)

                Text(status)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white.opacity(0.56))
            }

            SettingsActionRow(
                title: L10n.format("tvos_settings_manage_feature", fallback: "Manage %@", featureName),
                subtitle: actionSubtitle,
                value: L10n.string("tvos_settings_open", fallback: "Open"),
                accentColor: accentColor,
                action: action
            )
            .settingsEntryAnchor(isEntryAnchor)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsGlass(shape: RoundedRectangle(cornerRadius: 30, style: .continuous), isProminent: false)
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

struct SettingsFeatureSettingsSheet<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(title)
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)

                        Text(subtitle)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white.opacity(0.62))
                    }

                    content
                }
                .frame(width: 1_000, alignment: .leading)
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
        .onExitCommand { dismiss() }
    }
}

func settingsCountSummary(_ count: Int, singular: String, plural: String) -> String {
    "\(count) \(count == 1 ? singular : plural)"
}

/// A few paragraphs of explanation in a settings window (how to log in, which ids add-ons get);
/// **bold** and *italic* as Markdown.
struct SettingsHelpText: View {
    let title: String
    let paragraphs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white.opacity(0.88))
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(LocalizedStringKey(paragraph))
                    .font(.system(size: 19, weight: .regular))
                    .foregroundColor(.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.05)))
        .accessibilityElement(children: .combine)
    }
}

struct ProviderLoginGlassButton: View {
    let title: String
    let isPrimary: Bool
    var focusBinding: FocusState<Bool>.Binding? = nil
    let action: () -> Void

    @FocusState private var internalIsFocused: Bool

    private var resolvedFocusBinding: FocusState<Bool>.Binding {
        focusBinding ?? $internalIsFocused
    }

    private var isFocused: Bool {
        focusBinding?.wrappedValue ?? internalIsFocused
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(isFocused || isPrimary ? .black : .white)
                .padding(.horizontal, 34)
                .frame(height: 58)
                .loginGlassCapsule(
                    highlighted: isFocused,
                    prominent: isPrimary
                )
                .scaleEffect(isFocused ? 1.04 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused(resolvedFocusBinding)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

struct SMBRowButton: View {
    let title: String
    let accentColor: Color
    var enabled: Bool = true
    var isLoading: Bool = false
    let action: () -> Void

    @FocusState private var isFocused: Bool

    /// Focused, the capsule takes the accent color: with the White accent
    /// (the default) the label turns black, or it would vanish.
    private var contentColor: Color {
        guard enabled else { return .white.opacity(0.4) }
        return isFocused && accentColor == .white ? .black : .white
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(contentColor).scaleEffect(0.7)
                }
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(contentColor)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                Capsule().fill(isFocused && enabled ? accentColor : Color.white.opacity(0.08))
            )
            .overlay(
                Capsule().strokeBorder(isFocused ? AppFocusOutline.color : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focusEffectDisabledIfAvailable()
        .focused($isFocused)
        .entryLockable()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// Delete button shared by the SMB and Jellyfin server rows: an outlined
/// trash glyph that fills solid on focus, matching the "settle in" cue
/// `SMBRowButton` gives its focus ring.
struct SMBDeleteButton: View {
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(role: .destructive, action: action) {
            Image(systemName: isFocused ? "trash.circle.fill" : "trash.circle")
                .foregroundColor(.white.opacity(0.6))
        }
        .buttonStyle(PosterCardButtonStyle())
        .focusEffectDisabledIfAvailable()
        .focused($isFocused)
        .entryLockable()
    }
}

/// Shared Cancel/primary button pair for the SMB sheets. The confirm
/// (`isPrimary`) button reads slightly translucent at rest and brightens
/// on focus, rather than jumping straight to solid white — the same "settle
/// in" cue `SettingsMiniButton`/`SMBRowButton` give their focus ring.
struct SMBDialogButton: View {
    let title: String
    let isPrimary: Bool
    var enabled: Bool = true
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 21, weight: .bold))
                .foregroundColor(isPrimary ? .black : .white)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(Capsule().fill(backgroundColor))
                .overlay(
                    Capsule().strokeBorder(isFocused ? AppFocusOutline.color : Color.clear, lineWidth: 2)
                )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .disabled(isPrimary && !enabled)
    }

    private var backgroundColor: Color {
        guard isPrimary else { return Color.white.opacity(0.12) }
        guard enabled else { return Color.white.opacity(0.3) }
        return Color.white.opacity(isFocused ? 0.9 : 0.75)
    }
}

/// Chevron button for moving an add-on up/down in the priority order.
struct AddonReorderButton: View {
    let systemImage: String
    let disabled: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(focused ? .black : .white.opacity(0.8))
                .frame(width: 52, height: 52)
                .background(focused ? Color.white : Color.white.opacity(0.1))
                .clipShape(Circle())
                .opacity(disabled ? 0.35 : 1)
                .scaleEffect(focused && !disabled ? 1.08 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .disabled(disabled)
        .focused($focused)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: focused)
        .entryLockable()
    }
}

struct SettingsDetailHeader: View {
    let title: String
    let subtitle: String
    let iconName: String
    let accentColor: Color

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            Image(systemName: iconName)
                .font(.system(size: 36, weight: .semibold))
                .foregroundColor(accentColor)
                .frame(width: 70, height: 70)
                .settingsGlass(shape: Circle(), isProminent: true)
                .overlay(
                    Circle()
                        .strokeBorder(accentColor.opacity(0.55), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.appFont(size: 40, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(subtitle)
                    .font(.appFont(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(2)
            }

            Spacer()
        }
    }
}

struct SettingsGroup<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.appFont(size: 28, weight: .bold))
                    .foregroundColor(.white)

                Text(subtitle)
                    .font(.appFont(size: 18, weight: .medium))
                    .foregroundColor(.white.opacity(0.56))
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                content
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsGlass(shape: RoundedRectangle(cornerRadius: 32, style: .continuous), isProminent: false)
        .overlay(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

struct SettingsToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool
    let accentColor: Color
    var enabled: Bool = true
    var isAvailable: Bool = true

    @FocusState private var isFocused: Bool

    private var displayedIsOn: Bool { isOn && isAvailable }
    private var canInteract: Bool { enabled && isAvailable }

    var body: some View {
        Button {
            guard canInteract else { return }
            isOn.toggle()
        } label: {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                SettingsRowText(title: title, subtitle: subtitle)

                Spacer(minLength: 24)

                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(displayedIsOn ? accentColor : Color.white.opacity(0.24))
                        .frame(width: 54, height: 30)
                        .overlay(alignment: displayedIsOn ? .trailing : .leading) {
                            Circle()
                                .fill(displayedIsOn && accentColor == .white ? Color.black : Color.white)
                                .frame(width: 22, height: 22)
                                .padding(4)
                        }
                }
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
        .opacity(canInteract ? 1 : 0.46)
        .disabled(!canInteract)
        .accessibilityValue(displayedIsOn ? L10n.string("subtitle_on", fallback: "On") : L10n.string("playback_afr_off", fallback: "Off"))
    }
}

struct SettingsOptionRow: View {
    let title: String
    let subtitle: String
    @Binding var selection: String
    let options: [String]
    /// Options that can't be picked, such as players not installed on this
    /// Apple TV. Clicking the row skips them.
    var disabledOptions: Set<String> = []
    let accentColor: Color
    var optionLabel: (String) -> String = { L10n.optionLabel($0) }

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: selectNext) {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                SettingsRowText(title: title, subtitle: subtitle)

                Spacer(minLength: 24)

                HStack(spacing: 10) {
                    Text(optionLabel(currentStored))
                        .font(.appFont(size: 19, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(accentColor)
                }
                .frame(maxWidth: 260, alignment: .trailing)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
    }

    private var currentStored: String {
        options.contains(selection) ? selection : (options.first ?? selection)
    }

    private func selectNext() {
        guard !options.isEmpty else { return }
        let currentIndex = options.firstIndex(of: currentStored) ?? 0
        // The next option that can be picked, wrapping around the list.
        for step in 1...options.count {
            let option = options[(currentIndex + step) % options.count]
            if !disabledOptions.contains(option) {
                selection = option
                return
            }
        }
    }
}

/// Like `SettingsOptionRow` but presents all options in a dropdown-style picker
/// (the app's confirmation-dialog pattern) instead of cycling one-by-one — nicer
/// when a list has several entries, e.g. Preferred Audio.
struct SettingsChoiceRow: View {
    let title: String
    let subtitle: String
    @Binding var selection: String
    let options: [String]
    var optionLabels: [String: String]? = nil
    let accentColor: Color

    @FocusState private var isFocused: Bool
    @State private var showOptions = false

    var body: some View {
        Button { showOptions = true } label: {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                SettingsRowText(title: title, subtitle: subtitle)

                Spacer(minLength: 24)

                HStack(spacing: 10) {
                    Text(displayLabel(for: currentStored))
                        .font(.appFont(size: 19, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(accentColor)
                }
                .frame(maxWidth: 260, alignment: .trailing)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
        .confirmationDialog(title, isPresented: $showOptions, titleVisibility: .visible) {
            ForEach(options, id: \.self) { option in
                Button(displayLabel(for: option)) { selection = option }
            }
        }
    }

    private func displayLabel(for option: String) -> String {
        if let custom = optionLabels?[option] {
            return custom
        }
        return L10n.optionLabel(option)
    }

    private var currentStored: String {
        options.contains(selection) ? selection : (options.first ?? selection)
    }
}

struct SettingsStepperRow: View {
    let title: String
    let subtitle: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let suffix: String
    let accentColor: Color
    var displayValue: String? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
            SettingsRowText(title: title, subtitle: subtitle)

            Spacer(minLength: 24)

            HStack(spacing: 12) {
                SettingsMiniButton(
                    systemName: "minus",
                    accentColor: accentColor,
                    isAtBound: value <= range.lowerBound
                ) {
                    value = max(range.lowerBound, value - step)
                }

                Text(displayValue ?? "\(value)\(suffix)")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 78)

                SettingsMiniButton(
                    systemName: "plus",
                    accentColor: accentColor,
                    isAtBound: value >= range.upperBound
                ) {
                    value = min(range.upperBound, value + step)
                }
            }
        }
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
    }
}

struct SettingsTextFieldRow: View {
    let title: String
    let subtitle: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var fieldWidth: CGFloat = 300
    var centerDisplayText = false
    var onCommit: () -> Void = {}

    @FocusState private var isFocused: Bool
    @State private var isEditing = false

    var body: some View {
        // The whole row is the focusable button (not just the right-hand capsule),
        // so it matches every other settings row: full-width and left-aligned. That
        // also fixes detail-pane entry — a right-press from the sidebar lands on this
        // first row instead of skipping past the narrow capsule to the next row down.
        Button {
            isEditing = true
        } label: {
            SettingsRowShell(isFocused: isFocused, accentColor: .white) {
                SettingsRowText(title: title, subtitle: subtitle)

                Spacer(minLength: 24)

                SettingsGlassTextField(
                    text: $text,
                    placeholder: placeholder,
                    isSecure: isSecure,
                    focused: isFocused,
                    isEditing: $isEditing,
                    fieldWidth: fieldWidth,
                    centerDisplayText: centerDisplayText,
                    onCommit: onCommit
                )
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
    }
}

/// Uses the system tvOS text field directly. Credential drafts intentionally
/// stay local until the user chooses Connect.
struct SettingsNativeTextFieldRow: View {
    let title: String
    let subtitle: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    /// Shown as dots and a length, but edited in a plain field: a secure field clears itself
    /// when typed into again, which can leave a long pasted token cut short.
    var hidesText: Bool = false
    var fieldWidth: CGFloat = 300
    var status: String? = nil
    var statusColor: Color = .white.opacity(0.56)
    var subtitleLineLimit: Int = 2
    var onCommit: () -> Void = {}

    @FocusState private var isFocused: Bool

    var body: some View {
        SettingsRowShell(isFocused: isFocused, accentColor: .white) {
            SettingsRowText(
                title: title,
                subtitle: subtitle,
                status: status,
                statusColor: statusColor,
                subtitleLineLimit: subtitleLineLimit
            )

            Spacer(minLength: 24)

            ZStack(alignment: .leading) {
                Group {
                    if isSecure {
                        SecureField("", text: $text)
                    } else {
                        TextField("", text: $text)
                    }
                }
                .textFieldStyle(.plain)
                .focused($isFocused)
                .focusEffectDisabledIfAvailable()
                .submitLabel(.done)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(onCommit)
                .frame(width: fieldWidth, height: 48)
                // Keep the reliable native editor in the focus hierarchy, but
                // hide tvOS's hard-coded white focus pill.
                .opacity(0.02)

                Text(displayText)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(text.isEmpty ? .white.opacity(0.45) : .white)
                    .lineLimit(1)
                    .frame(
                        width: fieldWidth - (text.isEmpty ? 0 : 32),
                        alignment: text.isEmpty ? .center : .leading
                    )
                    .padding(.horizontal, text.isEmpty ? 0 : 16)
                    .allowsHitTesting(false)
            }
            .frame(width: fieldWidth, height: 48)
            .modifier(GlassCapsule(focused: isFocused))
        }
        .entryLockable()
    }

    private var displayText: String {
        guard !text.isEmpty else { return placeholder }
        if hidesText { return "•••••• \(text.count)" }
        return isSecure ? String(repeating: "•", count: text.count) : text
    }
}

/// Display half of the text-field row, styled to match the Search tab's glass
/// capsule. A hidden, off-screen UITextField drives editing (a native focused
/// TextField/SecureField on tvOS always paints its own white pill); the owning
/// row supplies focus and toggles `isEditing` when clicked.
struct SettingsGlassTextField: View {
    @Binding var text: String
    let placeholder: String
    var isSecure: Bool = false
    var focused: Bool
    @Binding var isEditing: Bool
    var fieldWidth: CGFloat = 300
    var centerDisplayText = false
    var keyboardType: UIKeyboardType = .default
    var onCommit: () -> Void = {}

    var body: some View {
        ZStack(alignment: .leading) {
            HiddenSettingsTextField(
                text: $text,
                isEditing: $isEditing,
                isSecure: isSecure,
                keyboardType: keyboardType,
                onCommit: onCommit
            )
                .frame(width: 1, height: 1)
                .offset(x: -4_000)
                .allowsHitTesting(false)

            Text(displayText)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(text.isEmpty ? .white.opacity(0.45) : .white)
                .lineLimit(1)
                .frame(
                    width: fieldWidth - (displayTextIsCentered ? 0 : 32),
                    alignment: displayTextIsCentered ? .center : .leading
                )
                .padding(.horizontal, displayTextIsCentered ? 0 : 16)
                .allowsHitTesting(false)
        }
        .frame(width: fieldWidth, height: 48)
        .modifier(GlassCapsule(focused: focused || isEditing))
    }

    private var displayText: String {
        guard !text.isEmpty else { return placeholder }
        return isSecure ? String(repeating: "•", count: text.count) : text
    }

    private var displayTextIsCentered: Bool {
        text.isEmpty || centerDisplayText
    }
}

struct HiddenSettingsTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isEditing: Bool
    var isSecure: Bool = false
    var keyboardType: UIKeyboardType = .default
    var onCommit: () -> Void = {}

    func makeUIView(context: Context) -> HiddenSettingsUITextField {
        let textField = HiddenSettingsUITextField(frame: .zero)
        textField.delegate = context.coordinator
        textField.backgroundColor = .clear
        textField.textColor = .clear
        textField.tintColor = .clear
        textField.returnKeyType = .done
        textField.keyboardAppearance = .dark
        textField.keyboardType = keyboardType
        textField.autocorrectionType = .no
        textField.autocapitalizationType = .none
        textField.isSecureTextEntry = isSecure
        textField.addTarget(
            context.coordinator,
            action: #selector(Coordinator.textDidChange(_:)),
            for: .editingChanged
        )
        return textField
    }

    func updateUIView(_ uiView: HiddenSettingsUITextField, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }

        if isEditing && !uiView.isFirstResponder {
            DispatchQueue.main.async {
                uiView.becomeFirstResponder()
            }
        } else if !isEditing && uiView.isFirstResponder {
            DispatchQueue.main.async {
                if uiView.isFirstResponder {
                    uiView.resignFirstResponder()
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, isEditing: $isEditing, onCommit: onCommit)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        private let text: Binding<String>
        private let isEditing: Binding<Bool>
        private let onCommit: () -> Void
        private var committedCurrentEditingSession = false

        init(text: Binding<String>, isEditing: Binding<Bool>, onCommit: @escaping () -> Void) {
            self.text = text
            self.isEditing = isEditing
            self.onCommit = onCommit
        }

        @objc func textDidChange(_ sender: UITextField) {
            text.wrappedValue = sender.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            committedCurrentEditingSession = false
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            commit(textField)
            textField.resignFirstResponder()
            return true
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            // The real tvOS keyboard can dismiss with Done without delivering
            // the simulator's editingChanged/Return sequence. Read the UIKit
            // value directly so Client IDs and API keys are not lost.
            commit(textField)
        }

        private func commit(_ textField: UITextField) {
            text.wrappedValue = textField.text ?? ""
            isEditing.wrappedValue = false
            guard !committedCurrentEditingSession else { return }
            committedCurrentEditingSession = true
            onCommit()
        }
    }
}

final class HiddenSettingsUITextField: UITextField {
    override var canBecomeFocused: Bool { false }
}

struct SettingsActionRow: View {
    let title: String
    let subtitle: String
    let value: String
    let accentColor: Color
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                SettingsRowText(title: title, subtitle: subtitle)

                Spacer(minLength: 24)

                Text(value)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(accentColor)
                    .lineLimit(1)

                Image(systemName: "chevron.right")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(accentColor)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
    }
}

struct SettingsInfoRow: View {
    let title: String
    let value: String
    /// Diagnostics are read off a TV by photographing the screen, so they must
    /// not elide — the useful part is usually the tail (the error text).
    var isDiagnostic: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(.white)

            Spacer(minLength: 24)

            Text(value)
                .font(.system(size: isDiagnostic ? 17 : 21, weight: isDiagnostic ? .regular : .bold))
                .foregroundColor(.white.opacity(0.62))
                .multilineTextAlignment(.trailing)
                .lineLimit(isDiagnostic ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 64)
        .settingsGlass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isProminent: false)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

struct SettingsSwatch: Identifiable {
    let id: String
    let label: String
    let color: Color
}

struct SettingsSwatchRow: View {
    let swatches: [SettingsSwatch]
    @Binding var selection: String
    let accentColor: Color

    var body: some View {
        HStack(spacing: 14) {
            ForEach(swatches) { swatch in
                SettingsSwatchButton(
                    swatch: swatch,
                    isSelected: selection == swatch.id,
                    accentColor: accentColor
                ) {
                    selection = swatch.id
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The App Icon choices as a row of icon tiles, drawn like the theme swatches.
struct SettingsAppIconRow: View {
    @Binding var selection: String
    let accentColor: Color
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsRowText(title: title, subtitle: subtitle)
            HStack(spacing: 22) {
                ForEach(NuvioAppIcon.allCases) { icon in
                    SettingsAppIconButton(
                        icon: icon,
                        isSelected: selection == icon.rawValue,
                        accentColor: accentColor
                    ) {
                        selection = icon.rawValue
                    }
                }
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 1)
                .padding(.horizontal, 20)
        }
    }
}

private struct SettingsAppIconButton: View {
    let icon: NuvioAppIcon
    let isSelected: Bool
    let accentColor: Color
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(icon.previewImageName)
                    .resizable()
                    .scaledToFit()
                    .padding(12)
                    .frame(width: 84, height: 84)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.black)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(ringColor, lineWidth: isFocused ? AppFocusOutline.width : (isSelected ? 4 : 0))
                            .padding(-4)
                    )
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.black, .white)
                                .offset(x: 8, y: -8)
                        }
                    }

                Text(icon.label)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white.opacity(isFocused || isSelected ? 1 : 0.65))
                    .lineLimit(1)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .scaleEffect(isFocused ? 1.12 : 1.0)
        .zIndex(isFocused ? 1 : 0)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }

    private var ringColor: Color {
        if isFocused { return AppFocusOutline.color }
        return isSelected ? accentColor : .clear
    }
}

private struct SettingsSwatchButton: View {
    let swatch: SettingsSwatch
    let isSelected: Bool
    let accentColor: Color
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Circle()
                    .fill(swatch.color)
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
                .overlay(
                    Circle()
                        .strokeBorder(ringColor, lineWidth: isFocused ? AppFocusOutline.width : (isSelected ? 4 : 0))
                        .padding(-4)
                )

                Text(swatch.label)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white.opacity(isFocused || isSelected ? 1 : 0.65))
                    .lineLimit(1)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
        .scaleEffect(isFocused ? 1.18 : 1.0)
        .zIndex(isFocused ? 1 : 0)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }

    private var ringColor: Color {
        if isFocused { return AppFocusOutline.color }
        return isSelected ? accentColor : .clear
    }
}

struct SettingsRowShell<Content: View>: View {
    let isFocused: Bool
    let accentColor: Color
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 16) {
            content
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(minHeight: 74)
        .settingsGlass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isProminent: false)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(isFocused ? AppFocusOutline.color : Color.white.opacity(0.10), lineWidth: isFocused ? AppFocusOutline.width : 1)
        )
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

struct SettingsRowText: View {
    let title: String
    let subtitle: String
    /// A status after the subtitle in its own color (a key's check, say).
    var status: String? = nil
    var statusColor: Color = .white.opacity(0.56)
    var subtitleLineLimit: Int = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.appFont(size: 22, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            subtitleText
                .font(.appFont(size: 17, weight: .medium))
                .lineLimit(subtitleLineLimit)
                .minimumScaleFactor(0.82)
        }
    }

    private var subtitleText: Text {
        let base = Text(subtitle).foregroundColor(.white.opacity(0.56))
        guard let status, !status.isEmpty else { return base }
        return base + Text(" " + status).foregroundColor(statusColor)
    }
}

private struct SettingsMiniButton: View {
    let systemName: String
    let accentColor: Color
    /// Whether the stepper is at its min/max — drives the dimmed look. Kept
    /// separate from `.disabled` so the entry-lock can disable focus without
    /// also dimming the button while the sidebar is focused.
    var isAtBound: Bool = false
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(isAtBound ? .white.opacity(0.32) : .white)
                .frame(width: 44, height: 44)
                .settingsGlass(shape: Circle(), isProminent: isFocused)
                .overlay(
                    Circle()
                        .strokeBorder(isFocused ? AppFocusOutline.color : Color.white.opacity(0.12), lineWidth: isFocused ? AppFocusOutline.width : 1)
                )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .disabled(isAtBound)
        .entryLockable()
    }
}

extension View {
    @ViewBuilder
    func settingsGlass<S: InsettableShape>(shape: S, isProminent: Bool) -> some View {
        if #available(tvOS 26.0, *), AppleTVCapability.current.supportsLiquidGlass {
            self
                .background(isProminent ? Color.white.opacity(0.13) : Color.white.opacity(0.045), in: shape)
                .glassEffect(.regular, in: shape)
        } else {
            self.background(
                (isProminent ? Color.white.opacity(0.18) : Color.white.opacity(0.07)),
                in: shape
            )
        }
    }
}

/// Makes a sheet's system plate transparent so liquid-glass content can frost
/// over the presenter (Settings). No-op on older OS versions.
struct ClearPresentationBackgroundIfAvailable: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.4, *) {
            content.presentationBackground(.clear)
        } else {
            content
        }
        #elseif os(tvOS)
        if #available(tvOS 16.4, *) {
            content.presentationBackground(.clear)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct SettingsSearchGlassBackground<S: InsettableShape>: ViewModifier {
    let filled: Bool
    let shape: S

    @ViewBuilder
    func body(content: Content) -> some View {
        if filled {
            content.background(Color.white, in: shape)
        } else if #available(tvOS 26.0, *), AppleTVCapability.current.supportsLiquidGlass {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
        }
    }
}
