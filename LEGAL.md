# FlowNet TV legal information

This page explains what FlowNet TV is, how it may be used, and how to report a copyright concern.
It is not legal advice.

## What FlowNet TV is

FlowNet TV is a native Apple TV media player for browsing catalogs and playing media from sources
that each user configures. It is free software: an independent, unofficial modified version of
[NuvioTVOS](https://github.com/bobsupra/NuvioTVOS), distributed under the GNU General Public License,
version 3. See [NOTICE.md](NOTICE.md) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). It is
maintained by Chav1a.

FlowNet TV is client software. Its maintainer publishes source code and an unsigned app package on
GitHub. FlowNet TV does not host, upload, index, sell or distribute films, series, live channels or
other media, and its maintainer does not operate any media service, indexer, Usenet provider,
add-on, media server or IPTV service.

## How media reaches it

Media reaches FlowNet TV only through sources the user chooses and configures, for example:

- their own media servers (Plex, Jellyfin, SMB shares);
- Stremio-compatible add-ons and plugins they install;
- Usenet providers they subscribe to and Newznab indexers they add, which FlowNet TV can search directly;
- IPTV playlists they add;
- metadata services (such as TMDB) that describe titles but provide no media.

These services are independent third parties. FlowNet TV doesn't control or review what they
offer, and it can't tell whether a source is authorized to make a work available. A catalog entry
or a search result doesn't mean that the content is lawful to access.

FlowNet TV has no torrent client, never connects to torrent peers and doesn't upload media to
anyone. It has no built-in integration with debrid services and doesn't run AIOStreams on the
device. Add-ons and plugins that a user installs remain the user's choice and their operators'
responsibility.

## Storage on the Apple TV

To play smoothly, FlowNet TV temporarily keeps media data on the Apple TV while you watch: memory
buffers and, for Usenet playback, a disk read-ahead cache whose size you set in Settings and whose
files are deleted when the stream ends. This is temporary playback caching on your own device. It
isn't a library, and it isn't hosting or distribution.

## Authorized use

FlowNet TV is intended only for accessing media that you own, that you are licensed to access, or
that you are otherwise legally permitted to access. You are responsible for:

- the sources you add and the content you access through them;
- complying with copyright law and the other laws that apply where you are;
- complying with the terms of every service you connect, including your Usenet provider, indexers,
  add-ons, plugins and IPTV providers;
- what you share in a Watch Party: members receive the link of the source you play.

Don't use FlowNet TV to obtain or view content without authorization. FlowNet TV doesn't provide,
recommend or endorse sources of unauthorized content. Notices and disclaimers like this one don't
make unauthorized use lawful, and they don't remove anyone's legal responsibility.

## Independent project and trademarks

FlowNet TV is not affiliated with, endorsed by or supported by bobsupra and the NuvioTVOS
contributors, the Nuvio project (including Nuvio Account and Nuvio Sync), Apple, or any service it
can connect to. Nuvio, Apple TV, tvOS and the names of third-party services are trademarks of their
owners and are used only to identify them. Please don't report FlowNet TV problems to those projects.

## No warranty

FlowNet TV is provided **without any warranty**, to the extent permitted by applicable law, as
sections 15 and 16 of the [GNU General Public License v3](LICENSE) set out: the program is
provided "as is", and the copyright holders and others who distribute it are not liable for
damages arising from its use, except where applicable law requires otherwise.

## Reporting a copyright concern

Choose the case that fits:

1. **FlowNet TV's own source code, documentation, images or app package.** For example, you
   believe this repository includes your work without permission or without the attribution its
   license requires.
   - Open an issue in [Chav1a/FlowNetTV](https://github.com/Chav1a/FlowNetTV/issues), and the
     maintainer will review and correct license and attribution problems.
   - For a formal notice, use GitHub's
     [DMCA takedown process](https://docs.github.com/en/site-policy/content-removal-policies/dmca-takedown-policy)
     ([how to submit](https://docs.github.com/en/site-policy/content-removal-policies/guide-to-submitting-a-dmca-takedown-notice)).
     GitHub hosts this repository and its releases.
2. **Media offered by a third-party service** (an indexer, Usenet provider, add-on, plugin, IPTV
   provider or website): contact that service. FlowNet TV doesn't host or control that media and
   can't remove it.
3. **Media a user plays through a source they configured:** FlowNet TV's maintainer can't see,
   track or remove what individual users access. Contact the service that offers the media.

FlowNet TV has no agent designated with the U.S. Copyright Office, no private contact address for
legal notices, and doesn't claim any safe harbor under 17 U.S.C. § 512.
