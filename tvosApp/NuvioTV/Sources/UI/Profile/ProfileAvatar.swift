import SwiftUI

/// Fork (FlowNet TV): profile avatars are drawn here, not downloaded: the first letter of the
/// profile's name on one of these colours. A profile stores the colour's id (`Profile.avatarId`).
enum ProfileAvatarPalette {
    struct Entry: Identifiable, Equatable {
        let id: String
        let name: String
        let color: Color
    }

    static let defaultID = "blue"

    static let entries: [Entry] = [
        Entry(id: "blue", name: "Blue", color: Color(red: 0.12, green: 0.47, blue: 0.95)),
        Entry(id: "teal", name: "Teal", color: Color(red: 0.0, green: 0.62, blue: 0.66)),
        Entry(id: "green", name: "Green", color: Color(red: 0.2, green: 0.66, blue: 0.33)),
        Entry(id: "yellow", name: "Yellow", color: Color(red: 0.93, green: 0.69, blue: 0.08)),
        Entry(id: "orange", name: "Orange", color: Color(red: 0.96, green: 0.49, blue: 0.13)),
        Entry(id: "red", name: "Red", color: Color(red: 0.88, green: 0.23, blue: 0.25)),
        Entry(id: "pink", name: "Pink", color: Color(red: 0.91, green: 0.3, blue: 0.6)),
        Entry(id: "purple", name: "Purple", color: Color(red: 0.55, green: 0.33, blue: 0.87))
    ]

    /// The colour for a stored id, or nil when it isn't a palette colour.
    static func color(withID id: String) -> Color? {
        entries.first { $0.id == id }?.color
    }

    /// The colour a profile shows: its own, or the default for an unset one.
    static func color(for avatarId: String) -> Color {
        color(withID: avatarId) ?? color(withID: defaultID) ?? .blue
    }

    /// The letter on the avatar: the name's first letter, upper-cased.
    static func monogram(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "?"
    }
}

/// A profile's avatar: its initial on its colour.
struct ProfileAvatarView: View {
    let name: String
    let avatarId: String
    var size: CGFloat
    var isFocused: Bool = false
    var showsFocusOutline: Bool = true

    var body: some View {
        let color = ProfileAvatarPalette.color(for: avatarId)
        ZStack {
            Circle().fill(
                LinearGradient(
                    colors: [color.opacity(0.95), color],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Text(ProfileAvatarPalette.monogram(for: name))
                .font(.system(size: size * 0.46, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 2)
        }
        .frame(width: size, height: size)
        .overlay(
            Circle()
                .stroke(
                    (isFocused && showsFocusOutline) ? AppFocusOutline.color : Color.white.opacity(0.28),
                    lineWidth: (isFocused && showsFocusOutline) ? AppFocusOutline.width : 1
                )
        )
        .shadow(color: .black.opacity(0.24), radius: isFocused ? 24 : 10, x: 0, y: 8)
        .accessibilityHidden(true)
    }
}

/// A row of palette colours to choose a profile's avatar colour from.
struct ProfileAvatarColorPicker: View {
    let name: String
    @Binding var selectedID: String

    var body: some View {
        HStack(spacing: 26) {
            ForEach(ProfileAvatarPalette.entries) { entry in
                ProfileAvatarColorCell(
                    name: name,
                    entry: entry,
                    isSelected: entry.id == selectedID
                ) {
                    selectedID = entry.id
                }
            }
        }
        .focusSection()
    }
}

private struct ProfileAvatarColorCell: View {
    let name: String
    let entry: ProfileAvatarPalette.Entry
    let isSelected: Bool
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ProfileAvatarView(name: name, avatarId: entry.id, size: 96, isFocused: isFocused)
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(.white, .black.opacity(0.7))
                        }
                    }
                Text(entry.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white.opacity(isFocused || isSelected ? 1 : 0.62))
            }
            .scaleEffect(isFocused ? 1.08 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .accessibilityLabel(entry.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
