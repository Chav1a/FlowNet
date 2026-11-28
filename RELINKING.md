# Rebuilding and relinking the compatibility player

FlowNet TV builds the regular MPVKit Swift product. The tvOS XCFrameworks contain static archives.
The app source, Tuist project, build scripts and xcconfig in the matching FlowNet TV release commit
are the application code used for relinking. Use the Package.resolved supplied with the release.

## Library inputs

- MPVKit 1.0.0: [recipe and patches at 288527df](https://github.com/mpvkit/MPVKit/tree/288527dffbc6d3e63cce147fc7b520c64a791603/Sources/BuildScripts).
- [FFmpeg n8.1.2](https://github.com/FFmpeg/FFmpeg/tree/38b88335f99e76ed89ff3c93f877fdefce736c13) and [mpv v0.41.0](https://github.com/mpv-player/mpv/tree/41f6a645068483470267271e1d09966ca3b9f413).
  The three libmpv patches in `MPVKit/Sources/BuildScripts/patch/libmpv/` add the MoltenVK context, adjust the static build and enable AVFoundation audio on tvOS.
- `MPVKit/Package.swift` records each downloaded archive and SHA-256. The build recipes under
  `Sources/BuildScripts/XCFrameworkBuild` in the corresponding upstream build repositories identify
  their source tags, build options and transitive inputs. GnuTLS 3.8.11 uses Nettle 3.10 and GMP
  6.2.1. The libass 0.17.5 build uses FreeType 2.14.3, FriBidi 1.0.16, HarfBuzz 14.2.0 and
  libunibreak 6.1. libbluray 1.4.0 enables bundled udfread. See THIRD_PARTY_NOTICES.md.

## Relink on macOS

1. Check out the app release tag including submodules. Select an Xcode installation with the
   tvOS SDK and install the Tuist version in `mise.toml` with `mise install`.
2. Prepare an interface-compatible modified XCFramework with the original module and headers and
   the tvOS device slice. To rebuild MPVKit libraries, start with the tagged MPVKit recipe above
   and its Makefile (`make build platform=tvos`, regular build). Apply your source changes as a
   patch in the recipe's patch directory for the library before building.
3. Place the replacement under `MPVKit/Replacements/`. In your copy of `MPVKit/Package.swift`,
   change only the corresponding regular binary target from URL and checksum to a local path,
   for example `.binaryTarget(name: "Libmpv", path: "Replacements/Libmpv.xcframework")`.
   Other targets keep their original checksums.
4. Run `mise exec -- tuist generate --path tvosApp --no-open` and place the supplied
   `Package.resolved` at `tvosApp/NuvioTV.xcworkspace/xcshareddata/swiftpm/Package.resolved`.
   With the same marketing version and build number appended to a local copy of
   `.github/fork/Fork.xcconfig`, set `XCODE_XCCONFIG_FILE` to its absolute path. Run
   `mise exec -- bash scripts/build-ipa.sh` from the repository root.
5. The unsigned IPA is in `build-ipa/`. Use your own Apple development signing identity and
   provisioning profile for your Apple TV, sign the app and Top Shelf extension with matching
   App Group entitlements, and install using Xcode's Devices and Simulators window.
