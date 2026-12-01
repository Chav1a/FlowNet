# FlowNet privacy

FlowNet's maintainer runs no servers for the app and receives no data from it. The app has no
analytics, advertising, tracking or crash-reporting services. It talks directly to the services you
choose to use, which handle your data under their own policies.

## On your Apple TV

- Profiles, settings, library, watch history and Continue Watching, in the app's local storage.
- Credentials in the Keychain: Usenet passwords, Newznab API keys (per profile),
  metadata API keys, tracking and media-server sign-ins, plugin settings, AI keys and the Nuvio
  Account session.
- Values from removed integrations (Debrid keys, built-in AIOStreams settings) stay where they
  are, unused.
- Temporary playback buffers and the Usenet read-ahead cache, deleted when the stream ends.
- Playback diagnostics, which leave the device only if you export them.

## Sent to other services

When you use a feature, its service receives your IP address and the request: add-ons and plugins
you install; Newznab indexers (searches, your API key); Usenet providers (your login); metadata
services (title IDs, your key); tracking services (what you watch); Plex, Jellyfin, SMB and IPTV
sources; Google Gemini or OpenRouter for AI features you turn on (with your key). The update check
and announcements (both can be turned off in About) contact GitHub.

With a **Local Account** FlowNet signs in to nothing: profiles, library and watch history stay on
this Apple TV, and iCloud settings sync stays off. **Nuvio Account** (optional) is operated by the Nuvio project at `api.nuvio.tv`, or by a
self-hosted backend you configure, not by FlowNet. While you're signed in, it syncs profiles,
settings, library, progress, add-ons, plugins, TMDB/MDBList keys and stored Debrid values (passed
through unchanged), and Usenet servers only if you turn on Save to Nuvio Account. With
**iCloud Settings Sync** on (Nuvio Account only), settings sync through your iCloud account, and
built-in Usenet's Newznab indexers, API keys included, are kept in iCloud Keychain for that Nuvio
account and profile so a reinstall or another Apple TV gets them back. The Nuvio Account also lists
this Apple TV in your account (device name, tvOS version, app version). **Watch Party** shares your
display name, the title, playback position and the source you play (its link and request headers,
which can include an access token) with the party's members through that service.

## Local network pages

The Newznab Indexers phone page, the Plugins setup page and the diagnostics export open temporary
plain-HTTP pages on your home network. The phone page answers only devices on your home network, needs the random key from
its QR code, stops after 30 minutes or 20 wrong keys, when you leave the app, or when the profile
or account changes, and never sends back stored keys or passwords. Use these pages
only on a network you trust.

Questions: [issues](https://github.com/Chav1a/FlowNet/issues).
