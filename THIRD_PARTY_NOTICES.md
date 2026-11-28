# Third-party notices

FlowNet TV (GPL-3.0, see [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md)) includes the components
below in its unsigned IPA. Each remains under its own license, and each license listed allows
distribution as part of a GPL-3.0 program.

**In the app.** The full texts of the GPL-3.0, LGPL-3.0, LGPL-2.1 and Apache-2.0, AetherEngine's
license with its exception, and every component's copyright and license notice
(`THIRD_PARTY_NOTICES.txt`) are included in the app bundle, from
[tvosApp/NuvioTV/Resources/FlowNetLicenses](tvosApp/NuvioTV/Resources/FlowNetLicenses). Settings →
About → Licenses & Attributions summarizes them.

**Source.** Each release tag (`vX.Y.Z`) names the commit its IPA was built from; that commit identifies FlowNet TV's app source and build scripts (`scripts/build-ipa.sh`,
`tvosApp/Project.swift`, `.github/fork/Fork.xcconfig`, `.github/workflows/fork-ci.yml`). The
release also carries `FlowNetTV-X.Y.Z-Package.resolved`, the exact Swift package revisions the
build resolved. Components built elsewhere are pinned by version and checksum, and their sources
and build recipes are linked below.

## Playback engine (AetherEngine path)

| Component | Version / pin | Source | License |
|---|---|---|---|
| AetherEngine (Copyright (C) 2026 Vincent Herbst), with Nuvio's patches | 7.66.0, upstream `8e74bbb5`; patched copy in `Vendor/AetherEngine` | [superuser404notfound/AetherEngine](https://github.com/superuser404notfound/AetherEngine) | LGPL-3.0 with an App Store / DRM exception ([Vendor/AetherEngine/LICENSE](Vendor/AetherEngine/LICENSE)) |
| FFmpeg libavcodec, libavformat, libavutil, libswresample, libswscale, libavfilter (dynamic `AetherLib*` frameworks) | FFmpegBuild 3.15.0 (`d445e6da`), FFmpeg n8.1.3 (`1041abdc`); configured **without** `--enable-gpl`, `--enable-version3` and `--enable-nonfree` ([BUILD-INFO.txt](Vendor/FFmpegBuild/BUILD-INFO.txt)); local [patches](Vendor/FFmpegBuild/patches) | [superuser404notfound/FFmpegBuild](https://github.com/superuser404notfound/FFmpegBuild), [ffmpeg.org](https://ffmpeg.org) | LGPL-2.1-or-later |
| dav1d | 1.5.5 (`6c7bee68`) | [videolan/dav1d](https://code.videolan.org/videolan/dav1d) | BSD-2-Clause |
| zimg | release-3.0.6 | [sekrit-twc/zimg](https://github.com/sekrit-twc/zimg) | WTFPL |
| libzvbi (its three GPL-2 files removed by the build) | v0.2.46 | [zapping-vbi/zvbi](https://github.com/zapping-vbi/zvbi) | LGPL-2.0-or-later, used under LGPL-2.1; `ure.c` MIT |
| LibDovi (dovi_tool `dolby_vision`) | 2.2.0 (`caff7009`) | [superuser404notfound/LibDovi](https://github.com/superuser404notfound/LibDovi), [quietvoid/dovi_tool](https://github.com/quietvoid/dovi_tool) | MIT |
| LibTrueHD (truehdd `truehd`, `oamd`) | 3.2.0 (`12b26e48`) | [superuser404notfound/LibTrueHD](https://github.com/superuser404notfound/LibTrueHD) | MIT; Apache-2.0 (truehd, oamd) |
| SMBClient | 0.3.1 (`e636c2b2`) | [kishikawakatsumi/SMBClient](https://github.com/kishikawakatsumi/SMBClient) | MIT |
| LibDTSX notices (DTS:X decoding is an optional AetherEngine trait) | — | [AudioLicenses](tvosApp/NuvioTV/Resources/AudioLicenses) | Apache-2.0; parts based on FFmpeg under LGPL-2.1-or-later |

## Compatibility player (MPVKit, LGPL product)

FlowNet TV links MPVKit's **LGPL** product (`MPVKit`), not `MPVKit-GPL`. These are prebuilt
binaries that the build downloads from the MPVKit project's releases, pinned by URL and SHA-256 in
[MPVKit/Package.swift](MPVKit/Package.swift). The [relinking instructions](RELINKING.md) identify the tagged inputs. Their sources and build recipes are in the linked
repositories; FlowNet TV does not modify them.

| Component | Version | Source / build recipe | License |
|---|---|---|---|
| MPVKit | 1.0.0 | [mpvkit/MPVKit](https://github.com/mpvkit/MPVKit) | LGPL-3.0 |
| libmpv (built without mpv's GPL parts) | mpv 0.41.0 | [mpv-player/mpv](https://github.com/mpv-player/mpv) | LGPL-2.1-or-later |
| FFmpeg (LGPL build) | n8.1.2 | [FFmpeg source](https://github.com/FFmpeg/FFmpeg/tree/38b88335f99e76ed89ff3c93f877fdefce736c13) | LGPL-3.0-or-later |
| OpenSSL | 3.3.5 | [mpvkit/openssl-build](https://github.com/mpvkit/openssl-build) | Apache-2.0 |
| GnuTLS; Nettle, GMP | 3.8.11 build | [mpvkit/gnutls-build](https://github.com/mpvkit/gnutls-build) | LGPL-2.1-or-later; LGPL-3.0-or-later (used under the LGPL) |
| libass, FreeType, FriBidi, HarfBuzz, libunibreak | libass 0.17.5 build | [mpvkit/libass-build](https://github.com/mpvkit/libass-build) | ISC; FreeType License; LGPL-2.1-or-later; MIT; zlib |
| libplacebo | 7.360.1 | [mpvkit/libplacebo-build](https://github.com/mpvkit/libplacebo-build) | LGPL-2.1-or-later |
| MoltenVK | 1.4.2 | [mpvkit/moltenvk-build](https://github.com/mpvkit/moltenvk-build) | Apache-2.0 |
| shaderc (glslang, SPIRV-Tools) | 2025.5.0 | [mpvkit/libshaderc-build](https://github.com/mpvkit/libshaderc-build) | Apache-2.0; glslang BSD-3-Clause, MIT and others |
| Little CMS 2 | 2.17.0 | [mpvkit/lcms2-build](https://github.com/mpvkit/lcms2-build) | MIT |
| libdovi | 3.3.2 | [mpvkit/libdovi-build](https://github.com/mpvkit/libdovi-build) | MIT |
| dav1d | 1.5.3 | [mpvkit/libdav1d-build](https://github.com/mpvkit/libdav1d-build) | BSD-2-Clause |
| uavs3d | 1.2.1-fix (build tag) | [mpvkit/libuavs3d-build](https://github.com/mpvkit/libuavs3d-build), [uavs3/uavs3d](https://github.com/uavs3/uavs3d) | BSD-3-Clause-style |
| libbluray | 1.4.0 | [mpvkit/libbluray-build](https://github.com/mpvkit/libbluray-build) | LGPL-2.1-or-later |
| uchardet | 0.0.8 | [mpvkit/libuchardet-build](https://github.com/mpvkit/libuchardet-build) | MPL-1.1, GPL-2.0-or-later or LGPL-2.1-or-later (used under the LGPL) |

## Swift packages

Resolved by the build; exact revisions in the release's `Package.resolved`.

| Package | Used for | License |
|---|---|---|
| swift-ass-renderer, with swift-libass (libass, FreeType, FriBidi, HarfBuzz, Fontconfig, libpng) and combine-schedulers | ASS/SSA subtitles | MIT; libass ISC; FreeType License; FriBidi LGPL-2.1; HarfBuzz MIT; Fontconfig permissive license; PNG Reference Library License |
| supabase-swift (only its `Realtime` product), with swift-http-types, swift-clocks, swift-concurrency-extras and xctest-dynamic-overlay | Nuvio Sync realtime updates | MIT; Apache-2.0 (swift-http-types) |
| SwiftSoup | HTML parsing for plugins | MIT |
| SMBClient, LibDovi, LibTrueHD | see the playback table | |

Resolved for the build but **not included in the app** (test-only or used by products FlowNet TV
doesn't link): swift-crypto, swift-asn1, cryptoswift, swift-secp256k1, opentelemetry-swift-core,
swift-custom-dump, swift-snapshot-testing, swift-syntax, mocker.

## Other bundled material

| Component | Source | License |
|---|---|---|
| SwiftNZB, ported into `UsenetNNTP.swift` and `UsenetYEnc.swift` | [valentinlehmann/swiftnzb](https://github.com/valentinlehmann/swiftnzb) | MIT, Copyright (c) 2026 Valentin Lehmann |
| crypto-js, minified in `PluginLibraries.swift` | [brix/crypto-js](https://github.com/brix/crypto-js) | MIT, Copyright (c) 2009-2013 Jeff Mott, Copyright (c) 2013-2016 Evan Vosberg |
| Bro IPTV Player (parts ported) | — | MIT, Copyright (c) 2026 Mikhail Demidov ([ThirdParty/BroIPTV-LICENSE.txt](ThirdParty/BroIPTV-LICENSE.txt)) |
| OpenIPTV (parts ported) | — | MIT, Copyright (c) 2026 Paulo Batista ([ThirdParty/OpenIPTV-LICENSE.txt](ThirdParty/OpenIPTV-LICENSE.txt)) |
| SFace and YuNet face models | OpenCV Zoo | [SFace: Apache-2.0](tvosApp/NuvioTV/Resources/SceneModels/SFace-LICENSE.txt); [YuNet: MIT](tvosApp/NuvioTV/Resources/SceneModels/YuNet-LICENSE.txt) |
| Inter typeface | [rsms/inter](https://github.com/rsms/inter) | SIL Open Font License 1.1, Copyright (c) 2016 The Inter Project Authors |
| Stream badge marks | Wikimedia Commons | CC BY-SA 4.0 (DTS:X mark, by CinemaLover24680, changed to one color); public domain (others); all marks are trademarks of their owners |
| FlowNet TV logo and icon | FlowNet TV | Provided by the FlowNet TV maintainer for this project |

FlowNet TV ships Core ML conversions of the OpenCV Zoo models. The conversion script pins each original ONNX checksum. The SFace directory declares Apache-2.0 for all files. The training provenance of the particular weights is under discussion in [OpenCV Zoo issue 313](https://github.com/opencv/opencv_zoo/issues/313).

Data sources used at run time (TMDB, Trakt, AniList, arm-server / anime-offline-database, TVmaze,
MDBList and others) are listed with their terms in the app under Settings → About → Licenses &
Attributions. This product uses the TMDB API but is not endorsed or certified by TMDB.

Apple's tvOS frameworks (AVFoundation, VideoToolbox, Core Media, AudioToolbox, Metal) are part of
the operating system and are not distributed with FlowNet TV.

## No longer included

FlowNet TV 1.0.0 removed native torrent playback (`LibTorrentEngine`, libtorrent), the built-in
AIOStreams with its Node.js runtime, and the Real-Debrid, TorBox and Premiumize clients. Verify their absence from each release IPA. Copies remain in the
repository's history (inherited from NuvioTVOS), where the `LibTorrentEngine` binary's source and
build recipe were never recorded; see [FORK.md](FORK.md).
