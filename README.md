<div align="center">

  <img src=".github/fork/branding/flownet-logo.png" alt="FlowNet" width="220" />

  <h1>FlowNet</h1>

  <p>
    A native Apple TV media player.
    <br />
    Independently maintained, originally forked from <a href="https://github.com/bobsupra/NuvioTVOS">NuvioTVOS</a>.
  </p>

  <p>
    <a href="https://github.com/Chav1a/FlowNet/releases/latest">
      <img src="https://img.shields.io/github/v/release/Chav1a/FlowNet?sort=semver&label=Download%20.ipa&logo=apple&logoColor=white&color=F4511E&style=for-the-badge" alt="Download the latest FlowNet .ipa" />
    </a>
  </p>

  <p>
    <a href="https://github.com/Chav1a/FlowNet/releases">
      <img src="https://img.shields.io/github/release-date/Chav1a/FlowNet?style=for-the-badge&label=Released&color=F4511E" alt="Latest release date" />
    </a>
    <a href="https://github.com/Chav1a/FlowNet/releases">
      <img src="https://img.shields.io/github/downloads/Chav1a/FlowNet/total?style=for-the-badge&label=Downloads&color=F47732" alt="Downloads" />
    </a>
    <a href="https://github.com/Chav1a/FlowNet">
      <img src="https://img.shields.io/github/stars/Chav1a/FlowNet?style=for-the-badge&color=F4511E" alt="Stars" />
    </a>
    <a href="https://github.com/Chav1a/FlowNet/blob/main/LICENSE">
      <img src="https://img.shields.io/github/license/Chav1a/FlowNet?style=for-the-badge&color=44CC11" alt="License" />
    </a>
  </p>

</div>

## About

FlowNet is an independently maintained native Apple TV media player originally forked from
[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS). It browses catalogs and plays media from
sources you configure, and adds direct Newznab indexer search modelled on the official
[Nuvio Android TV app](https://github.com/NuvioMedia/NuvioTV). FlowNet follows its own
development roadmap, feature selection and release schedule while respecting the original
projects' authorship, licensing and contributions.

## Features

- **Native Usenet:** search your Newznab indexers directly and stream through the built-in NNTP
  engine, with indexer and provider priorities.
- **Sorting and filtering:** official Nuvio sorting profiles, compatible with Nuvio Android TV.
- **QR setup:** configure indexers and sorting from your phone.
- **Per-profile settings** for indexers and sorting.
- **Inherited from NuvioTVOS:** the AetherEngine player with MPVKit fallback; Stremio-compatible
  add-ons and plugins; Plex, Jellyfin, SMB and IPTV; TMDB and anime metadata; Trakt, Simkl,
  MDBList, WeTrakr, AniList and MyAnimeList; Nuvio Account sync, Watch Party and Top Shelf.
- **Your choice of account:** sign in to a Nuvio Account to sync across your devices, or use a
  Local Account, with every feature and multiple profiles, without signing in.

Set it up in **Settings → Integrations → Usenet**.

FlowNet doesn't include native torrent playback, Real-Debrid, TorBox or Premiumize integration, a
debrid Cloud Library or a built-in AIOStreams. Torrent-only sources from add-ons are shown as
unplayable, and add-ons that return direct links, including a hosted AIOStreams, still work.

## Project direction

FlowNet is developed independently. It runs on Apple TV (tvOS); an iPhone and iPad app is planned
as a separate native Swift project in its own repository. There are no plans for Android, macOS or
web apps. NuvioTVOS changes are never merged automatically; they're reviewed and adopted by hand
when they fit.

## Download and installation

1. Download the `.ipa` from the [latest release](https://github.com/Chav1a/FlowNet/releases/latest).
2. Sign it and install it on your Apple TV with the tvOS signing tool of your choice.

The IPA (`FlowNet-tvOS-X.Y.Z-unsigned.ipa`) is unsigned. Since 1.0.1 FlowNet has its own bundle
identifier (`chav1a.flownet`), so it installs as a separate app beside NuvioTVOS and FlowNet TV
1.0.0. The Top Shelf needs the App Group `group.chav1a.flownet` in your signing profile. On first
launch, choose a Nuvio Account or a Local Account. Coming from 1.0.0, sign in to your Nuvio
Account to bring back your synced profiles, add-ons and library; see the 1.0.1 release notes for
what to set up again.

## Acknowledgments

Special thanks to the original Nuvio developers, the NuvioTVOS development team, and all
contributors whose work made this project possible:

- **[Nuvio](https://github.com/NuvioMedia)** by tapframe and the Nuvio contributors: the original
  Nuvio apps ([Nuvio Mobile](https://github.com/NuvioMedia/NuvioMobile),
  [Nuvio Android TV](https://github.com/NuvioMedia/NuvioTV)), the foundation these projects build on.
- **[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS)** by bobsupra and the NuvioTVOS
  contributors: the Apple TV app FlowNet originated from. This repository keeps its history and
  authors.

## Credits and license

FlowNet is an independent, unofficial project, not affiliated with NuvioTVOS or Nuvio; please
don't report its problems to them. It is free software under the
[GNU General Public License v3.0](./LICENSE), without warranty. See [NOTICE.md](./NOTICE.md),
[THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md), [LEGAL.md](./LEGAL.md) and
[PRIVACY.md](./PRIVACY.md). Maintenance notes are in [FORK.md](./FORK.md).
