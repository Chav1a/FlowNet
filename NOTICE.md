# FlowNet notices

FlowNet is a modified version of NuvioTVOS, distributed under the GNU General Public License,
version 3 ([LICENSE](LICENSE)). It is maintained by Chav1a and is not affiliated with the NuvioTVOS
developers or the Nuvio project.

## Original works

- **[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS)** by bobsupra and the NuvioTVOS
  contributors (GPL-3.0): the app FlowNet is based on. This repository's Git history keeps
  upstream's commits, authors and dates.
- **[NuvioTV](https://github.com/NuvioMedia/NuvioTV)** by the NuvioTV contributors (GPL-3.0):
  FlowNet's Newznab search, stream ranking and phone page are ported from it.
- **[Nuvio Mobile](https://github.com/NuvioMedia/NuvioMobile)** by tapframe and the Nuvio
  contributors (GPL-3.0): the original Nuvio app. The mobile code inherited from it through
  NuvioTVOS (`composeApp/`, `iosApp/` and the Gradle build) was removed from FlowNet's source tree
  on 2026-11-30. It remains in this repository's Git history, for example at tag `v1.0.1`.

Copyright in these works remains with their authors.

## Modifications (GPL-3.0 section 5(a))

All changes are the commits after upstream `e461311e` in this repository; changed upstream files
carry a `Fork (FlowNet TV)` or `Fork (Chav1a/NuvioTVOS)` comment.

| Date | Change |
|---|---|
| 2026-11-27 | Built-in Newznab search, stream ranking, sorting profiles and QR phone page (first in Chav1a/NuvioTVOS) |
| 2026-11-28 | FlowNet TV name, icon and artwork; update check follows this repository; Integrations reorganized; Newznab Indexers screen fixes |
| 2026-11-28 | Removed native torrent playback, the Real-Debrid, TorBox and Premiumize integrations and the built-in AIOStreams |
| 2026-11-28 | Official MPVKit 1.0.0 for the compatibility player; license texts and notices bundled in the app; build and release automation |
| 2026-11-28 | A deleted profile's Newznab settings are removed with it; Newznab search timing fixes; Home stays navigable without catalogs and drops a deleted add-on's rows |
| 2026-11-29 | Home leaves no removed title as its backdrop; turning a catalog add-on off and on again keeps its rows on |
| 2026-11-29 | Independent development: manual, approved releases; NuvioTVOS's sync, distribution, community and AIOStreams build workflows removed |
| 2026-11-29 | FlowNet name and own identity (`chav1a.flownet`, `flownet` scheme); FlowNet app icon colourways; FlowNet's own announcements feed |
| 2026-11-29 | Welcome screen with Nuvio Account or Local Account; App Style replaces Nuvio Android TV Styling (Nuvio Icon Sidebar, Continue Watching Perish Animation and Nuvio Branding removed); About without Engine Core; repository renamed to Chav1a/FlowNet |
| 2026-11-30 | Inherited code FlowNet doesn't use was removed from the source tree: the Nuvio mobile app (`composeApp/`, `iosApp/`, Gradle), the inactive Supabase Trakt function, NuvioTVOS's release notes and reports, and unused scripts and Swift files |
| 2026-11-30 | The remaining code of the removed torrent, debrid (including the Cloud Library) and built-in AIOStreams integrations is removed (compatibility with saved settings and account data kept); unwired Reshaped IPTV sync and unused localization keys removed |
| 2026-12-01 | Code review pass without behaviour changes: `SettingsView.swift` split by pane, with its settings models moved to `Core/`; unused types and functions removed; repeated code in the app shell, Home, Settings and the profile manager shared |
| 2026-12-02 | Nuvio Account, Nuvio Sync, Watch Party, Nuvio-hosted avatars and supabase-swift removed; independent local profiles (protected Main, never-reused ids, complete deletion, monogram avatars); one-time fresh start; iCloud Settings Sync for Main only |

## Third-party components and trademarks

Third-party components keep their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
and [RELINKING.md](RELINKING.md). Nuvio, Apple TV, tvOS and other service names are trademarks of
their owners, used only to identify them.
