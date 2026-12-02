# FlowNet privacy

FlowNet's maintainer runs no servers for the app and receives no data from it. The app has no
analytics, advertising, tracking or crash-reporting services. It talks directly to the services you
choose to use, which handle your data under their own policies.

## On your Apple TV

- Profiles, settings, library, watch history and Continue Watching, in the app's local storage.
- Credentials in the Keychain: Usenet passwords, Newznab API keys (per profile),
  metadata API keys, tracking and media-server sign-ins, plugin settings and AI keys.
- The first launch after an earlier FlowNet build removes, once, what the app kept on the Apple TV
  (settings, files and device-only Keychain items). iCloud Keychain and iCloud data are left alone.
- Temporary playback buffers and the Usenet read-ahead cache, deleted when the stream ends.
- Playback diagnostics, which leave the device only if you export them.

## Sent to other services

When you use a feature, its service receives your IP address and the request: add-ons and plugins
you install; Newznab indexers (searches, your API key); Usenet providers (your login); metadata
services (title IDs, your key); tracking services (what you watch); Plex, Jellyfin, SMB and IPTV
sources; Google Gemini or OpenRouter for AI features you turn on (with your key). The update check
and announcements (both can be turned off in About) contact GitHub.

FlowNet has no account and signs in to nothing of its own: profiles, library and watch history
stay on this Apple TV. With **iCloud Settings Sync** on (Main profile only), Main's settings sync
through your iCloud account; other profiles never sync.

## Local network pages

The Newznab Indexers phone page, the Plugins setup page and the diagnostics export open temporary
plain-HTTP pages on your home network. The phone page answers only devices on your home network, needs the random key from
its QR code, stops after 30 minutes or 20 wrong keys, when you leave the app, or when the profile
changes, and never sends back stored keys or passwords. Use these pages
only on a network you trust.

Questions: [issues](https://github.com/Chav1a/FlowNet/issues).
