<div align="center">

  <img src=".github/fork/branding/flownet-logo.png" alt="FlowNet TV" width="220" />

  <h1>FlowNet TV</h1>

  <p>
    A native Apple TV media player.
    <br />
    An independent, unofficial fork of <a href="https://github.com/bobsupra/NuvioTVOS">bobsupra/NuvioTVOS</a>.
  </p>

  <p>
    <a href="https://github.com/Chav1a/FlowNetTV/releases/latest">
      <img src="https://img.shields.io/github/v/release/Chav1a/FlowNetTV?sort=semver&label=Download%20.ipa&logo=apple&logoColor=white&color=F4511E&style=for-the-badge" alt="Download the latest FlowNet TV .ipa" />
    </a>
  </p>

  <p>
    <a href="https://github.com/Chav1a/FlowNetTV/releases">
      <img src="https://img.shields.io/github/release-date/Chav1a/FlowNetTV?style=for-the-badge&label=Released&color=F4511E" alt="Latest release date" />
    </a>
    <a href="https://github.com/Chav1a/FlowNetTV/releases">
      <img src="https://img.shields.io/github/downloads/Chav1a/FlowNetTV/total?style=for-the-badge&label=Downloads&color=F47732" alt="Downloads" />
    </a>
    <a href="https://github.com/Chav1a/FlowNetTV">
      <img src="https://img.shields.io/github/stars/Chav1a/FlowNetTV?style=for-the-badge&color=F4511E" alt="Stars" />
    </a>
    <a href="https://github.com/Chav1a/FlowNetTV/blob/main/LICENSE">
      <img src="https://img.shields.io/github/license/Chav1a/FlowNetTV?style=for-the-badge&color=44CC11" alt="License" />
    </a>
  </p>

</div>

## About

FlowNet TV is a native Apple TV media player for browsing catalogs and playing media from sources
you configure. It is built on
[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS) by **bobsupra** and its contributors, a native
SwiftUI Nuvio app for Apple TV that builds on the work of the original Nuvio developers. NuvioTVOS
already plays Usenet releases through its own NNTP engine. FlowNet TV adds direct Newznab indexer
search, modelled on the official [Nuvio Android TV app](https://github.com/NuvioMedia/NuvioTV).

Every source, integration and setting of NuvioTVOS remains. FlowNet TV stays close to upstream and
follows its published releases. The existing work belongs to bobsupra, the Nuvio developers and the
upstream contributors.

## Features

- **Native Newznab indexers.** Search your own indexers by IMDb, TVDB or TMDB id, with a title
  fallback, name and year checks, season packs, per-indexer priorities and fetch limits, and
  automatic pauses when an indexer's API limit is reached.
- **QR configuration.** Scan the code on the TV to set up indexers, search options and sorting
  from your phone. API keys are never sent back to the phone.
- **Advanced stream sorting and filtering.** Official Nuvio sorting presets and custom profiles
  (quality tiers, scoring rules, preferred languages and sizes), filters by size, age, resolution
  and release type, and import/export of Nuvio Android TV profiles (`nuvio.stream-ranking`).
- **Independent profile configurations.** Each profile keeps its own indexers, options and sorting.
- **Native NNTP playback.** Results stream through the app's own Usenet engine with your servers,
  in provider-priority order.
- **Simplified Integrations.** Usenet, Tracking, Metadata Providers and Media Servers each open
  their full settings from a compact overview.

Open **Settings → Integrations → Usenet → Manage Usenet → Newznab Indexers** to set it up.

### Inherited from NuvioTVOS

- **Playback:** the AetherEngine player, with MPVKit as its fallback.
- **Sources:** [Plex](https://plex.tv) · [Jellyfin](https://jellyfin.org) · SMB · Live TV (IPTV / M3U) with
  programme guide · Usenet (NNTP) · [Stremio-compatible add-ons](https://stremio.com) · plugins
- **Metadata:** [TMDB](https://www.themoviedb.org) · anime integrations · MDBList ratings and badges
- **Tracking:** [Trakt](https://trakt.tv) · [Simkl](https://simkl.com) · [MDBList](https://mdblist.com) ·
  [WeTrakr](https://wetrakr.com) · [AniList](https://anilist.co) · [MyAnimeList](https://myanimelist.net)
- **More:** Nuvio Account sync · Watch Party · Top Shelf · Surprise Me · AI Subtitles

For playback formats, audio and video capabilities and everything else, see the
[NuvioTVOS README](https://github.com/bobsupra/NuvioTVOS#readme) and its
[documentation](https://github.com/bobsupra/NuvioTVOS/tree/main/docs).

## Download and installation

1. Download the `.ipa` from the [latest release](https://github.com/Chav1a/FlowNetTV/releases/latest).
2. Sign it and install it on your Apple TV with the tvOS signing and installation method of your choice.

The IPA is unsigned. FlowNet TV builds are published only on this repository's
[Releases](https://github.com/Chav1a/FlowNetTV/releases) page; each release lists its known issues
and the upstream release it is built on. FlowNet TV keeps NuvioTVOS's bundle identifier, so,
signed with the same identity, it is expected to install over an existing NuvioTVOS app and keep
its settings. This hasn't yet been verified on a physical Apple TV.

## Credits

- **[bobsupra/NuvioTVOS](https://github.com/bobsupra/NuvioTVOS):** the original Apple TV app, by
  bobsupra and contributors.
- **[NuvioMedia/NuvioTV](https://github.com/NuvioMedia/NuvioTV):** the official Nuvio Android TV
  app, which the built-in Newznab search is modelled on.
- **[NuvioMedia/NuvioMobile](https://github.com/NuvioMedia/NuvioMobile):** the official Nuvio mobile app.

Nuvio Account and Nuvio Sync are services of the Nuvio project, used as the original app uses them.
FlowNet TV doesn't operate them. The NuvioTVOS documentation, community and issue tracker belong to
that project, and its developers don't support FlowNet TV: please don't report FlowNet TV problems
to them.

What FlowNet TV changes is described in [FORK.md](./FORK.md). For development, see
[CONTRIBUTING.md](./CONTRIBUTING.md).

## License

FlowNet TV is free software under the [GNU General Public License v3.0](./LICENSE), like NuvioTVOS
and the official Nuvio apps, and is provided without warranty. Each release's notes name the
commit it was built from. See [NOTICE.md](./NOTICE.md) for attribution and FlowNet TV's
modifications, and [THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md) for the licenses and sources
of the components it includes.

## Legal and privacy

FlowNet TV is a client app. It doesn't host or distribute media, and it provides no indexers,
servers or other sources: media comes only from services you configure, which are independent of
FlowNet TV. Use it only for content you own or are otherwise authorized to access. FlowNet TV
collects no analytics. See [LEGAL.md](./LEGAL.md), including how to report a copyright concern,
and [PRIVACY.md](./PRIVACY.md).
