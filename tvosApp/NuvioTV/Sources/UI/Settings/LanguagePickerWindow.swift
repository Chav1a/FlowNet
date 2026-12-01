import SwiftUI

struct LanguagePickerWindow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    @Binding var selection: [String]
    let languages: [String]
    let allowsMultiple: Bool
    let accentColor: Color
    let onDone: () -> Void

    @FocusState private var focusedControl: Control?
    @State private var lastFocusedLanguage: String?

    private enum Control: Hashable {
        case language(String)
        case done
        case leftGuard
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 18) {
                    Image(systemName: systemImage)
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundColor(accentColor)
                        .frame(width: 58, height: 58)
                        .settingsGlass(shape: Circle(), isProminent: true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.system(size: 34, weight: .bold))
                            .foregroundColor(.white)
                        Text(subtitle)
                            .font(.system(size: 19, weight: .medium))
                            .foregroundColor(.white.opacity(0.58))
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(languages, id: \.self) { language in
                            LanguagePickerListRow(
                                language: language,
                                priority: priority(for: language),
                                isSelected: isSelected(language),
                                isFocused: focusedControl == .language(language),
                                accentColor: accentColor
                            ) {
                                toggle(language)
                            }
                            .focused($focusedControl, equals: .language(language))
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 420)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(alignment: .leading) {
                    Button(action: {}) {
                        Color.white.opacity(0.001)
                            .frame(width: 24, height: 390)
                    }
                    .buttonStyle(PosterCardButtonStyle())
                    .focused($focusedControl, equals: .leftGuard)
                    .focusEffectDisabledIfAvailable()
                    .offset(x: -18)
                    .accessibilityHidden(true)
                }
                .focusSection()

                HStack {
                    Spacer()
                    Button(action: onDone) {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 18, weight: .bold))
                            Text(L10n.string("tvos_common_done", fallback: "Done"))
                                .font(.system(size: 21, weight: .bold))
                        }
                        .foregroundColor(focusedControl == .done ? .black : .white)
                        .padding(.horizontal, 26)
                        .frame(height: 58)
                        .modifier(
                            TvDetailsGlassBackground(
                                filled: focusedControl == .done,
                                shape: Capsule()
                            )
                        )
                    }
                    .buttonStyle(PosterCardButtonStyle())
                    .focused($focusedControl, equals: .done)
                    .focusEffectDisabledIfAvailable()
                    .scaleEffect(focusedControl == .done ? 1.06 : 1)
                    .animation(.easeOut(duration: 0.14), value: focusedControl == .done)
                }
            }
            .padding(34)
            .frame(width: 900)
            .settingsGlass(shape: RoundedRectangle(cornerRadius: 34, style: .continuous), isProminent: true)
            .overlay(
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )
            .onAppear {
                let initialLanguage = selectedLanguages.first ?? "System"
                let initialFocus = languages.contains(initialLanguage)
                    ? initialLanguage
                    : (languages.first ?? "System")
                lastFocusedLanguage = initialFocus
                DispatchQueue.main.async {
                    focusedControl = .language(initialFocus)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusSection()
        .onChange(of: focusedControl) { _, control in
            if case .language(let language) = control {
                lastFocusedLanguage = language
            } else if control == .leftGuard {
                let language = lastFocusedLanguage ?? selectedLanguages.first ?? "System"
                DispatchQueue.main.async {
                    focusedControl = .language(languages.contains(language) ? language : (languages.first ?? "System"))
                }
            }
        }
        .onMoveCommand(perform: handleHorizontalMove)
        .onExitCommand(perform: onDone)
    }

    private var selectedLanguages: [String] {
        SubtitleLanguagePreferences.ordered(selection)
    }

    private func priority(for language: String) -> Int? {
        guard allowsMultiple, language != "System" else { return nil }
        return selectedLanguages.firstIndex(of: language).map { $0 + 1 }
    }

    private func isSelected(_ language: String) -> Bool {
        if language == "System" {
            return selectedLanguages.isEmpty
        }
        return selectedLanguages.contains(language)
    }

    private func toggle(_ language: String) {
        if language == "System" {
            selection = []
            return
        }

        guard allowsMultiple else {
            selection = [language]
            return
        }

        var selected = selectedLanguages
        if let index = selected.firstIndex(of: language) {
            selected.remove(at: index)
        } else {
            selected.append(language)
        }
        selection = selected
    }

    private func handleHorizontalMove(_ direction: MoveCommandDirection) {
        guard direction == .right,
              case .language(let language) = focusedControl else {
            return
        }
        lastFocusedLanguage = language
        focusedControl = .done
    }
}

private struct LanguagePickerListRow: View {
    let language: String
    let priority: Int?
    let isSelected: Bool
    let isFocused: Bool
    let accentColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(language)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Spacer(minLength: 24)

                if let priority {
                    Text("\(priority)")
                        .font(.system(size: 18, weight: .black))
                        .foregroundColor(accentColor == .white ? .black : .white)
                        .frame(width: 34, height: 34)
                        .background(accentColor, in: Circle())
                }

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 20, weight: .black))
                        .foregroundColor(accentColor)
                }
            }
            .padding(.horizontal, 24)
            .frame(height: 72)
            .settingsGlass(shape: Capsule(), isProminent: isFocused)
            .overlay(
                Capsule()
                    .strokeBorder(isFocused ? AppFocusOutline.color : Color.white.opacity(isSelected ? 0.28 : 0.12), lineWidth: isFocused ? AppFocusOutline.width : 1)
            )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focusEffectDisabledIfAvailable()
    }
}
