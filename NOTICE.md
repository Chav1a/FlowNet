# FlowNet TV notices

FlowNet TV is a native Apple TV media player for browsing catalogs and playing media from sources
that its users configure. It is a modified version of NuvioTVOS and is distributed under the
GNU General Public License, version 3 ([LICENSE](LICENSE)), the license of NuvioTVOS.

FlowNet TV is an independent, unofficial project. It is not affiliated with, endorsed by or
supported by the NuvioTVOS developers, the Nuvio project or any third-party service it can connect to.

## Original works

- **NuvioTVOS**, [github.com/bobsupra/NuvioTVOS](https://github.com/bobsupra/NuvioTVOS):
  the native Apple TV app that FlowNet TV is based on, by bobsupra and the NuvioTVOS contributors,
  GPL-3.0. The authors of each part are recorded in this repository's Git history, which keeps
  upstream's commits, authors and dates unchanged.
- **NuvioTV** (official Nuvio Android TV app), [github.com/NuvioMedia/NuvioTV](https://github.com/NuvioMedia/NuvioTV),
  by the NuvioTV contributors, GPL-3.0. FlowNet TV's built-in Newznab search, stream ranking and
  phone configuration page are a Swift port of its `dev` branch, and the phone page's HTML and
  script are generated from its templates (see [FORK.md](FORK.md)).

Copyright in these works remains with their authors. FlowNet TV claims no ownership of them.

## Modifications made in FlowNet TV

As GPL-3.0 section 5(a) requires, these are the modifications FlowNet TV makes to NuvioTVOS
(base commit `e461311e`, 7 commits after NuvioTVOS `tvos-beta-3.5.4`), with their dates. The
exact changes are the commits after `e461311e` in this repository, and each changed upstream file
carries a `Fork (Chav1a/NuvioTVOS)` or `Fork (FlowNet TV)` comment where it was changed.

| Date | Change |
|---|---|
| 2026-11 (first published in Chav1a/NuvioTVOS on 2026-11-27; brought into FlowNet TV on 2026-11-28) | Built-in Newznab indexer search, stream ranking, sorting profiles and phone configuration page, ported from NuvioTV (new files in `Core/Usenet/BuiltIn/`, `UI/Settings/BuiltInUsenetSettingsView.swift`, tests, `.github/fork/phone-page/`; hooks in `StreamsRepository.swift`, `UsenetSettings.swift`, `SettingsView.swift`) |
| 2026-11-28 | FlowNet TV name and icon: display name, app icon, Top Shelf images, launch splash, About and Licenses entries |
| 2026-11-28 | The update check follows FlowNet TV's releases (`FlowNetRelease.swift`, `ReleaseUpdateService.swift`) |
| 2026-11-28 | Integrations settings reorganized into submenus; "Built-in Usenet" entry renamed "Newznab Indexers" |
| 2026-11-28 | Newznab Indexers screen: theme background; phone QR code scrolled into view |
| 2026-11-28 | Build, test, versioning and release automation (`.github/`), documentation |
| 2026-11-28 | Removed native torrent (P2P) playback and the `LibTorrentEngine` binary; the Real-Debrid, TorBox and Premiumize integrations (resolving, cache checks, account sign-in, Cloud Library); and the built-in AIOStreams with its Node.js runtime and installer. Changed files: `Core/Torrent/`, `Core/Debrid/`, `Core/Cloud/CloudLibraryService.swift`, `Core/AIO/`, `UI/Settings/SettingsView.swift`, `UI/Details/DetailsScreen.swift`, `Project.swift`, the bridging header and their tests |
| 2026-11-28 | License texts and third-party notices bundled in the app (`Resources/FlowNetLicenses/`), Licenses & Attributions entries corrected; legal and privacy documents |
| 2026-11-28 | Updated the compatibility player to the regular MPVKit 1.0.0 product and added the corresponding-source and relinking materials. |

Later changes are listed in each release's notes and in the Git history.

FlowNet TV is maintained by Chav1a. The FlowNet TV modifications are licensed under GPL-3.0 like
the rest of the program.

## Third-party components

FlowNet TV includes third-party libraries, frameworks, fonts, models and data under their own
licenses. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Trademarks

Nuvio, Apple TV, tvOS and the names of third-party services are the trademarks of their respective
owners and are used only to identify the software and services FlowNet TV works with. Their use
does not imply any affiliation or endorsement.
