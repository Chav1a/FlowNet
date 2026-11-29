<div align="center">

  <img src=".github/fork/branding/flownet-logo.png" alt="FlowNet TV" width="220" />

  <h1>FlowNet TV</h1>

  <p>
    A native Apple TV media player.
    <br />
    Independently maintained, originally forked from <a href="https://github.com/bobsupra/NuvioTVOS">NuvioTVOS</a>.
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

FlowNet TV is an independently maintained native Apple TV media player originally forked from
[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS). It browses catalogs and plays media from
sources you configure, and adds direct Newznab indexer search modelled on the official
[Nuvio Android TV app](https://github.com/NuvioMedia/NuvioTV). FlowNet TV follows its own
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

Set it up in **Settings → Integrations → Usenet**.

## Download and installation

1. Download the `.ipa` from the [latest release](https://github.com/Chav1a/FlowNetTV/releases/latest).
2. Sign it and install it on your Apple TV with the tvOS signing tool of your choice.

The IPA is unsigned. It keeps NuvioTVOS's bundle identifier, so, signed with the same identity, it
is expected to install over an existing NuvioTVOS app and keep its settings. This hasn't been
verified on a physical Apple TV yet.

## Acknowledgments

Special thanks to the original Nuvio developers, the NuvioTVOS development team, and all
contributors whose work made this project possible:

- **[Nuvio](https://github.com/NuvioMedia)** by tapframe and the Nuvio contributors: the original
  Nuvio apps ([Nuvio Mobile](https://github.com/NuvioMedia/NuvioMobile),
  [Nuvio Android TV](https://github.com/NuvioMedia/NuvioTV)), the foundation these projects build on.
- **[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS)** by bobsupra and the NuvioTVOS
  contributors: the Apple TV app FlowNet TV originated from. This repository keeps its history and
  authors.

## Credits and license

FlowNet TV is an independent, unofficial project, not affiliated with NuvioTVOS or Nuvio; please
don't report its problems to them. It is free software under the
[GNU General Public License v3.0](./LICENSE), without warranty. See [NOTICE.md](./NOTICE.md),
[THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md), [LEGAL.md](./LEGAL.md) and
[PRIVACY.md](./PRIVACY.md). Maintenance notes are in [FORK.md](./FORK.md).
