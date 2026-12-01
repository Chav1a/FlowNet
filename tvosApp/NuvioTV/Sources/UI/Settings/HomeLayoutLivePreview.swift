import SwiftUI

struct HomeLayoutLivePreview: View {
    let layout: String
    let heroEnabled: Bool
    var fullscreenHeroBackdrop: Bool = true
    var heroRatingsEnabled = true
    let posterLabels: Bool
    let catalogAddonNames: Bool
    var landscapePosters: Bool = false
    var gridRows: Int = TVHomeGridLayout.defaultRows
    var gridItemsPerRow: Int = TVHomeGridLayout.defaultItemsPerRow
    let accentColor: Color

    @AppStorage(SettingsKey.cardCornerRadius) private var cardCornerRadius = AppCardStyle.defaultCornerRadiusRaw
    @AppStorage(SettingsKey.liquidGlassCards) private var liquidGlassCards = true

    private func cardCornerRadius(forWidth width: CGFloat, isLandscape: Bool = false) -> CGFloat {
        let opt = CardCornerRadiusOption.from(rawValue: cardCornerRadius)
        if opt == .sharp { return 0 }
        if isLandscape {
            let fullRadius = AppCardStyle.episodeCornerRadius(for: cardCornerRadius)
            return max(1, fullRadius * (width / 340.0))
        } else {
            let fullRadius = opt.radius
            return max(1, fullRadius * (width / 210.0))
        }
    }

    private var miniCornerRadius: CGFloat {
        cardCornerRadius(forWidth: 66, isLandscape: false)
    }

    private var miniShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: miniCornerRadius, style: .continuous)
    }

    private var miniLandscapeCornerRadius: CGFloat {
        cardCornerRadius(forWidth: 172, isLandscape: true)
    }

    private var miniLandscapeShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: miniLandscapeCornerRadius, style: .continuous)
    }

    private struct MovieItem {
        let title: String
        let colors: [Color]
        let hasWatchedBadge: Bool
    }

    private let movies: [MovieItem] = [
        MovieItem(title: "The Invite", colors: [Color(red: 0.76, green: 0.65, blue: 0.48), Color(red: 0.18, green: 0.12, blue: 0.08)], hasWatchedBadge: false),
        MovieItem(title: "Don't Say Good Luck", colors: [Color(red: 0.28, green: 0.48, blue: 0.36), Color(red: 0.08, green: 0.16, blue: 0.10)], hasWatchedBadge: false),
        MovieItem(title: "Project Hail Mary", colors: [Color(red: 0.20, green: 0.45, blue: 0.72), Color(red: 0.05, green: 0.12, blue: 0.25)], hasWatchedBadge: true),
        MovieItem(title: "Masters of Universe", colors: [Color(red: 0.78, green: 0.35, blue: 0.18), Color(red: 0.22, green: 0.08, blue: 0.06)], hasWatchedBadge: false),
        MovieItem(title: "Disclosure Day", colors: [Color(red: 0.45, green: 0.60, blue: 0.68), Color(red: 0.12, green: 0.16, blue: 0.20)], hasWatchedBadge: false),
        MovieItem(title: "Severance", colors: [Color(red: 0.15, green: 0.45, blue: 0.55), Color(red: 0.04, green: 0.10, blue: 0.15)], hasWatchedBadge: false),
        MovieItem(title: "Fallout", colors: [Color(red: 0.75, green: 0.55, blue: 0.15), Color(red: 0.18, green: 0.12, blue: 0.04)], hasWatchedBadge: true)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Centered 16:9 Widescreen TV Mockup
            ZStack(alignment: .topLeading) {
                // Cinematic Full-Bleed Ambient Backdrop
                let previewBg = Color(red: 0.04, green: 0.05, blue: 0.08)
                ZStack(alignment: .topTrailing) {
                    previewBg

                    if fullscreenHeroBackdrop {
                        LinearGradient(
                            colors: [
                                Color(red: 0.14, green: 0.18, blue: 0.24),
                                Color(red: 0.08, green: 0.10, blue: 0.14),
                                previewBg
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )

                        // Left & Bottom gradient shadow
                        LinearGradient(
                            stops: [
                                .init(color: previewBg.opacity(0.95), location: 0.0),
                                .init(color: previewBg.opacity(0.70), location: 0.45),
                                .init(color: .clear, location: 0.85)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )

                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.2),
                                .init(color: previewBg.opacity(0.85), location: 0.7),
                                .init(color: previewBg, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    } else {
                        LinearGradient(
                            colors: [
                                Color(red: 0.16, green: 0.22, blue: 0.30),
                                Color(red: 0.10, green: 0.13, blue: 0.18),
                                previewBg
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                        .frame(width: 380, height: 165)
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black.opacity(0.30), location: 0.28),
                                    .init(color: .black, location: 0.65)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0),
                                    .init(color: .black, location: 0.48),
                                    .init(color: .black.opacity(0.40), location: 0.78),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                }

                // Screen Layout Contents
                VStack(alignment: .leading, spacing: 6) {
                    Spacer(minLength: 0)

                    if heroEnabled {
                        heroDetailsSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }

                    if layout == "Grid View" {
                        gridViewSection
                            .transition(.opacity)
                    } else if layout == "Compact" {
                        compactRowsSection
                            .transition(.opacity)
                    } else {
                        modernRowsSection
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .frame(width: 640, height: 330)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.50), radius: 20, y: 8)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: layout)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: heroEnabled)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: fullscreenHeroBackdrop)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: heroRatingsEnabled)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: posterLabels)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: catalogAddonNames)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: cardCornerRadius)
        .animation(.spring(response: 0.32, dampingFraction: 0.80), value: liquidGlassCards)
    }

    // MARK: - Hero Details Section (Matches Modern Home reference)

    private var heroDetailsSection: some View {
        return VStack(alignment: .leading, spacing: 4) {
            // Glowing stylized title logo
            Text("DUNE: PART TWO")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, Color(red: 0.85, green: 0.92, blue: 1.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // Metadata line
            HStack(spacing: 5) {
                Text("Movie · Sci-Fi · 2h 46m · Mar 1, 2024\(heroRatingsEnabled ? " · IMDb 8.6 · TMDB 81 · RT 96%" : "")")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.white.opacity(0.70))
            }

            // Multi-line synopsis
            Text("Paul Atreides unites with Chani and the Fremen while seeking revenge against the conspirators who destroyed his family.")
                .font(.system(size: 7.8, weight: .regular))
                .foregroundColor(.white.opacity(0.68))
                .lineLimit(2)
                .frame(maxWidth: 420, alignment: .leading)
                .lineSpacing(1.5)
        }
        .padding(.bottom, 4)
    }

    // MARK: - Row Header

    @ViewBuilder
    private func rowHeader(title: String, addon: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(.white.opacity(0.92))

            if catalogAddonNames {
                Text(addon)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(accentColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(accentColor.opacity(0.18), in: Capsule())
            }
        }
    }

    // MARK: - Modern Rows Layout (Expanded 16:9 Focused Card + Portrait Row)

    private var modernRowsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            // First Row
            VStack(alignment: .leading, spacing: 4) {
                rowHeader(title: "Popular - Movies", addon: "Cinemeta")

                HStack(spacing: 10) {
                    // 1. FOCUSED CARD (Expands to 16:9 Landscape Card)
                    VStack(alignment: .leading, spacing: 2) {
                        ZStack {
                            LinearGradient(
                                colors: [
                                    Color(red: 0.12, green: 0.18, blue: 0.28),
                                    Color(red: 0.05, green: 0.07, blue: 0.12)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )

                            VStack(spacing: 2) {
                                Text("FOCUS")
                                    .font(.system(size: 13, weight: .heavy, design: .monospaced))
                                    .tracking(3)
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [.cyan, .white, .orange],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                Text("F E A T U R E S")
                                    .font(.system(size: 6, weight: .bold))
                                    .tracking(2)
                                    .foregroundColor(.white.opacity(0.70))
                            }
                        }
                        .frame(width: 172, height: 98)
                        .clipShape(miniLandscapeShape)
                        .modifier(
                            LiquidGlassCardModifier(
                                cornerRadius: miniLandscapeCornerRadius,
                                isFocused: true,
                                isEnabled: liquidGlassCards
                            )
                        )
                        .overlay(
                            miniLandscapeShape
                                .stroke(AppFocusOutline.color, lineWidth: 2)
                        )

                        if posterLabels {
                            Text("Dune: Part Two")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .frame(width: 172, alignment: .leading)
                        }
                    }

                    // 2. PORTRAIT / LANDSCAPE POSTER CARDS
                    if landscapePosters {
                        ForEach(0..<2, id: \.self) { idx in
                            let item = movies[idx % movies.count]
                            miniLandscapeCard(width: 172, height: 98, item: item)
                        }
                    } else {
                        ForEach(0..<5, id: \.self) { idx in
                            let item = movies[idx % movies.count]
                            miniPortraitCard(width: 66, height: 98, item: item)
                        }
                    }
                }
            }

            // Second Row Peeking (Popular - Series)
            VStack(alignment: .leading, spacing: 4) {
                rowHeader(title: "Popular - Series", addon: "TMDB")

                HStack(spacing: 10) {
                    if landscapePosters {
                        ForEach(2..<5, id: \.self) { idx in
                            let item = movies[idx % movies.count]
                            miniLandscapeCard(width: 172, height: 40, item: item, isPeeking: true)
                        }
                    } else {
                        ForEach(2..<8, id: \.self) { idx in
                            let item = movies[idx % movies.count]
                            miniPortraitCard(width: 66, height: 40, item: item, isPeeking: true)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Compact Rows Layout

    private var compactRowsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                rowHeader(title: "Popular - Movies", addon: "Cinemeta")

                HStack(spacing: 8) {
                    ForEach(0..<8, id: \.self) { idx in
                        let item = movies[idx % movies.count]
                        miniPortraitCard(width: 62, height: 86, item: item, isFocused: idx == 0)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                rowHeader(title: "Popular - Series", addon: "TMDB")

                HStack(spacing: 8) {
                    ForEach(1..<9, id: \.self) { idx in
                        let item = movies[idx % movies.count]
                        miniPortraitCard(width: 62, height: 86, item: item)
                    }
                }
            }
        }
    }

    // MARK: - Grid View Layout

    private var gridViewSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            let itemsPerRow = TVHomeGridLayout.clampedItemsPerRow(gridItemsPerRow)
            let previewLimit = TVHomeGridLayout.previewItemCount(rows: gridRows, itemsPerRow: itemsPerRow)
            let rowLayoutLabel = TVHomeGridLayout.showsAllItems(itemsPerRow: gridItemsPerRow)
                ? "See All · \(gridRows) Rows"
                : "\(itemsPerRow) × \(gridRows) Grid"
            rowHeader(title: "All Catalogs Grid", addon: rowLayoutLabel)

            ScrollView(.horizontal) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(75), spacing: 10), count: itemsPerRow),
                    spacing: 6
                ) {
                    let previewCount = heroEnabled
                        ? min(itemsPerRow, previewLimit)
                        : min(itemsPerRow * 2, previewLimit)
                    ForEach(0..<previewCount, id: \.self) { idx in
                        let item = movies[idx % movies.count]
                        miniPortraitCard(width: 75, height: heroEnabled ? 80 : 92, item: item, isFocused: idx == 0)
                    }
                }
                .frame(width: CGFloat(itemsPerRow) * 75 + CGFloat(itemsPerRow - 1) * 10, alignment: .leading)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - Mini Portrait Card

    private func miniPortraitCard(
        width: CGFloat,
        height: CGFloat,
        item: MovieItem,
        isFocused: Bool = false,
        isPeeking: Bool = false
    ) -> some View {
        let radius = cardCornerRadius(forWidth: width, isLandscape: false)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return VStack(alignment: .leading, spacing: 2) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(
                    colors: item.colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Watched checkmark badge (like Project Hail Mary in screenshot)
                if item.hasWatchedBadge && !isPeeking {
                    Circle()
                        .fill(Color(red: 0.10, green: 0.75, blue: 0.40))
                        .frame(width: 12, height: 12)
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.system(size: 7, weight: .heavy))
                                .foregroundColor(.white)
                        )
                        .padding(4)
                }
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .modifier(
                LiquidGlassCardModifier(
                    cornerRadius: radius,
                    isFocused: isFocused,
                    isEnabled: liquidGlassCards
                )
            )
            .overlay(
                shape
                    .stroke(
                        isFocused ? AppFocusOutline.color : Color.clear,
                        lineWidth: isFocused ? 2 : 0
                    )
            )

            if posterLabels && !isPeeking {
                Text(item.title)
                    .font(.system(size: 7, weight: isFocused ? .bold : .medium))
                    .foregroundColor(isFocused ? .white : .white.opacity(0.65))
                    .lineLimit(1)
                    .frame(width: width, alignment: .leading)
            }
        }
    }

    private func miniLandscapeCard(
        width: CGFloat,
        height: CGFloat,
        item: MovieItem,
        isFocused: Bool = false,
        isPeeking: Bool = false
    ) -> some View {
        let radius = cardCornerRadius(forWidth: width, isLandscape: true)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return VStack(alignment: .leading, spacing: 2) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(
                    colors: item.colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if item.hasWatchedBadge && !isPeeking {
                    Circle()
                        .fill(Color(red: 0.10, green: 0.75, blue: 0.40))
                        .frame(width: 12, height: 12)
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.system(size: 7, weight: .heavy))
                                .foregroundColor(.white)
                        )
                        .padding(4)
                }
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .modifier(
                LiquidGlassCardModifier(
                    cornerRadius: radius,
                    isFocused: isFocused,
                    isEnabled: liquidGlassCards
                )
            )
            .overlay(
                shape
                    .stroke(
                        isFocused ? AppFocusOutline.color : Color.clear,
                        lineWidth: isFocused ? 2 : 0
                    )
            )

            if posterLabels && !isPeeking {
                Text(item.title)
                    .font(.system(size: 7, weight: isFocused ? .bold : .medium))
                    .foregroundColor(isFocused ? .white : .white.opacity(0.65))
                    .lineLimit(1)
                    .frame(width: width, alignment: .leading)
            }
        }
    }
}
