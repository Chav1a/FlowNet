# FlowNet TV privacy

This page describes what the FlowNet TV app does with your information, based on its source code.
FlowNet TV's maintainers run **no servers for the app** and receive no data from it. The app talks
directly to the services you choose to use. Those services, including the Nuvio Account service,
are operated by others and handle your data under their own privacy policies.

## What FlowNet TV does not do

- It contains no analytics, advertising or tracking SDKs and no crash-reporting service.
- It has no FlowNet TV account and sends nothing to FlowNet TV's maintainers.

## What stays on your Apple TV

- **Profiles and settings:** each profile's settings, sources, add-ons, plugins, catalogs,
  library, watch history, watch progress and Continue Watching, in the app's local storage.
- **Credentials, in the Apple TV Keychain** (some older values may also be in the app's settings
  storage): Usenet server passwords; Newznab indexer API keys; TMDB and MDBList API keys; Trakt,
  Simkl, MDBList, WeTrakr, AniList, MyAnimeList and Kitsu sign-ins; Plex and Jellyfin sign-ins; SMB
  passwords; IPTV and Google Drive sign-ins; plugin settings; AI Subtitles and Surprise Me AI keys;
  and the Nuvio Account session. Newznab indexer keys are stored per profile and never synced.
- **Values from removed integrations:** Real-Debrid, TorBox and Premiumize keys and settings, and
  built-in AIOStreams settings, that an earlier app or your Nuvio Account stored stay where they
  are. FlowNet TV doesn't use them or send them to those services. Debrid keys are still carried
  unchanged by the Nuvio Account sync (below) so that your other Nuvio apps keep them.
- **Temporary media data:** memory buffers while you watch, and the Usenet disk read-ahead cache
  (on by default, size set in Settings, deleted when the stream ends).
- **Diagnostics:** playback diagnostics stay on the device. A persistent playback timeline is kept
  only if you turn it on in Advanced settings. Diagnostics leave the device only when you export
  them yourself (see Local network pages).

## What is sent to other services, and when

FlowNet TV contacts a service when you use a feature that needs it, and some, such as the update
check, are on by default. Each service receives your IP address and the request (for example a
title's ID, your search, or your credentials for that service), and may log them under its own
policy.

| Feature | Who receives data | What |
|---|---|---|
| Catalogs, add-ons, plugins | the Stremio-compatible add-ons and plugins you install, and the services they contact | catalog, metadata, subtitle and stream requests for the titles you open |
| Newznab indexers | the indexers you add | searches (IMDb, TVDB or TMDB ids, or titles), your API key, the Search/API User-Agent |
| Usenet playback | your Usenet providers | your server login and the articles being played |
| Metadata | TMDB, Cinemeta, IMDb, MDBList, AniList, TVmaze, arm-server and similar services, when used | title IDs and searches, and your API key where one is needed |
| Tracking | Trakt, Simkl, MDBList, WeTrakr, AniList, MyAnimeList and Kitsu, when connected | what you watch and your progress, as set for each service in the app |
| Media servers, IPTV | your Plex, Jellyfin, SMB and IPTV sources | your sign-in, browsing and playback requests |
| Watch Party (when you start or join one) | the Nuvio Account service and the party's other members | your display name and avatar, the title, playback position, and the source you play: its link and request headers, which can carry that source's access token, so members can play the same source |
| AI Subtitles, Surprise Me AI (off by default) | Google Gemini or OpenRouter, with your own key | subtitle text to translate; for Surprise Me, the titles and preferences it bases suggestions on |
| Update check (on by default; can be turned off in About) | GitHub (`api.github.com`) | a request for FlowNet TV's latest release |
| Announcements (can be turned off in About) | GitHub (`raw.githubusercontent.com`) | a request for the NuvioTVOS maintainers' notice feed |
| atvloadly (off by default) | your own atvloadly server on your network | app and update requests |

## Nuvio Account and Nuvio Sync

Signing in to a Nuvio Account is optional. The Nuvio Account service is operated by the Nuvio
project (`api.nuvio.tv`), or by whoever runs a self-hosted backend you configure, **not by FlowNet
TV**. While you're signed in, FlowNet TV syncs:

- your profiles, profile settings, library, watch progress and watched items, collections, Home
  catalog settings, add-ons and plugins;
- provider credentials: TMDB and MDBList API keys, and the Debrid keys and settings stored in your
  account or on this Apple TV, passed through unchanged;
- Usenet servers and their passwords, only if you turn on Save to Nuvio Account in the Usenet
  settings;
- your account's AIOStreams settings, which FlowNet TV leaves unchanged (it neither reads nor
  rewrites them).

The app also registers this Apple TV in your account's device list (device name, tvOS version,
app name and version). Newznab indexers and their API keys are never synced. See the Nuvio
project's own terms for how that service handles data.

## Local network pages

Some features open a temporary web page on your home network so you can type on a phone or
computer instead of the Siri Remote: the Newznab Indexers **phone page**, the Plugins setup page
and the playback diagnostics export.

- The phone page runs only while the Newznab Indexers screen is open and the app is in front, and
  stops after 30 minutes. Every request needs the new random 16-character key from the QR code,
  and the page stops after 20 wrong-key requests. It never sends back stored API keys, passwords
  or NNTP servers.
- The Plugins page runs only while its screen is open and stops after 15 minutes without a
  request. Its address carries a random token, and saved passwords are never sent back in full.
- The diagnostics export serves one snapshot, only after you choose to export it.

These pages use plain HTTP, so anyone who can see your home network's traffic could read what you
type into them. Use them only on a network you trust.

## Your choices

You can sign out of services, remove credentials, and turn off syncing, the update check,
announcements and AI features in Settings. Deleting the app removes its local data, but Keychain
items may stay on the device. Data held by other services, including a Nuvio Account, must be
deleted through those services.

## Changes

This page changes with the app. The version in each release's source is the one that applies to
that release. Questions can be raised in the repository's
[issues](https://github.com/Chav1a/FlowNetTV/issues); FlowNet TV has no private contact address.
