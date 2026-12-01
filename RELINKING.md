# Rebuilding and relinking the compatibility player

FlowNet builds the regular MPVKit Swift product. The tvOS XCFrameworks contain static archives.
The app source, Tuist project, build scripts and xcconfig in the matching FlowNet release commit
are the application code used for relinking. Use the Package.resolved supplied with the release.

The source input ZIP contains Git snapshots, checksums, gitlink revisions and Rust crate sources. To assemble it from the app checkout, run `python3 .github/fork/collect_mpvkit_sources.py FlowNet-tvOS-MPVKit-source-inputs.zip FlowNet-tvOS-1.0.1-Package.resolved` with Git and Python 3.11 or newer. Use `sha256sum -c SHA256SUMS` inside the extracted ZIP to verify its contents.

## Library inputs

- MPVKit 1.0.0: [recipe and patches at 288527df](https://github.com/mpvkit/MPVKit/tree/288527dffbc6d3e63cce147fc7b520c64a791603/Sources/BuildScripts).
- [FFmpeg n8.1.2](https://github.com/FFmpeg/FFmpeg/tree/38b88335f99e76ed89ff3c93f877fdefce736c13) and [mpv v0.41.0](https://github.com/mpv-player/mpv/tree/41f6a645068483470267271e1d09966ca3b9f413).
  The three libmpv patches in `MPVKit/Sources/BuildScripts/patch/libmpv/` add the MoltenVK context, adjust the static build and enable AVFoundation audio on tvOS.
- `MPVKit/Package.swift` records each downloaded archive and SHA-256. The build recipes under
  `Sources/BuildScripts/XCFrameworkBuild` in the corresponding upstream build repositories identify
  their source tags, build options and transitive inputs. GnuTLS 3.8.11 uses Nettle 3.10 and GMP
  6.2.1. The libass 0.17.5 build uses FreeType 2.14.3, FriBidi 1.0.16, HarfBuzz 14.2.0 and
  libunibreak 6.1. libbluray 1.4.0 enables bundled udfread. See THIRD_PARTY_NOTICES.md.

The [source input list](.github/fork/mpvkit-source-inputs.tsv) records immutable revisions for the library trees, packaging recipes, shaderc dependencies and MoltenVK external inputs. Git submodules must be initialized at the gitlinks recorded in each tree.

### Recipe revisions for the regular tvOS product

| Build repository | Archive release | Source tree for the recipe |
|---|---|---|
| mpvkit/MPVKit | 1.0.0 | [288527dffbc6](https://github.com/mpvkit/MPVKit/tree/288527dffbc6d3e63cce147fc7b520c64a791603) |
| mpvkit/gnutls-build | 3.8.11 | [e766d4e9a38b](https://github.com/mpvkit/gnutls-build/tree/e766d4e9a38b8360fc8bb61a523e7ab71b1c2303) |
| mpvkit/lcms2-build | 2.17.0 | [9ffcc2ea5588](https://github.com/mpvkit/lcms2-build/tree/9ffcc2ea5588d9f9bc32ed9350d2a6f7394a19c8) |
| mpvkit/libass-build | 0.17.5 | [e08eb5bb3be5](https://github.com/mpvkit/libass-build/tree/e08eb5bb3be5137e845f781dc9477d1843f23261) |
| mpvkit/libbluray-build | 1.4.0 | [a25a5f013ac6](https://github.com/mpvkit/libbluray-build/tree/a25a5f013ac647a168716e26b0d4e03dae35b070) |
| mpvkit/libdav1d-build | 1.5.3 | [d8e86b1c168a](https://github.com/mpvkit/libdav1d-build/tree/d8e86b1c168a8b142e3d2f4787ad8d3b67255cf8) |
| mpvkit/libdovi-build | 3.3.2 | [c08af75cb3e8](https://github.com/mpvkit/libdovi-build/tree/c08af75cb3e8e8fe93f123c5dd81085fbc7ddb9e) |
| mpvkit/libplacebo-build | 7.360.1 | [2e6952065935](https://github.com/mpvkit/libplacebo-build/tree/2e695206593508ce3429ab0807d1962d39a6fc9b) |
| mpvkit/libshaderc-build | 2025.5.0 | [ed375d782f39](https://github.com/mpvkit/libshaderc-build/tree/ed375d782f39ea47d218bbf6bd4ef8ab9081a9d8) |
| mpvkit/libuavs3d-build | 1.2.1-fix | [bfb5c5a79de0](https://github.com/mpvkit/libuavs3d-build/tree/bfb5c5a79de03711af8407a040baefe38a74d9b9) |
| mpvkit/libuchardet-build | 0.0.8 | [e6e7f8bf87f3](https://github.com/mpvkit/libuchardet-build/tree/e6e7f8bf87f35b8919cc32b51575843402aeb479) |
| mpvkit/moltenvk-build | 1.4.2 | [e28ea272b735](https://github.com/mpvkit/moltenvk-build/tree/e28ea272b73573ef02d256c8abd067f47d925103) |
| mpvkit/openssl-build | 3.3.5 | [5634c15217b3](https://github.com/mpvkit/openssl-build/tree/5634c15217b3a457f55923e5aa62c8c0f891c8d8) |

The AVS3 decoder uses [uavs3d at 0e20d2c2](https://github.com/uavs3/uavs3d/tree/0e20d2c291853f196c68922a264bcd8471d75b68) with `0001-fix-cross-compile.patch`. The [packaging job](https://github.com/mpvkit/libuavs3d-build/actions/runs/30140956213) ran at `51f936c182afae3d58da9aa4871ad8a439db4494` using BuildShared `9a88248ae6e676be167535751d339f929b60e70a`.

## Relink on macOS

1. Check out the app release tag (MPVKit is a directory of the repository, not a submodule). Select an Xcode installation with the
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

### Replacing libraries in the other playback paths

The app links the Swift sources in `Vendor/AetherEngine` statically. To relink a modified
engine, edit that local package and archive the app using step 4. For its dynamic FFmpeg
frameworks, use the recorded revisions in `Vendor/FFmpegBuild/BUILD-INFO.txt` and the
matching `Vendor/FFmpegBuild/build.sh` and `patches/`. Running `./build.sh` from that
directory on macOS produces the namespaced replacement frameworks in `Sources/`. The
app's local package references pick up those frameworks on the next archive.

The ASS subtitle renderer also has a separate copy of FriBidi in the `swift-libass` package.
At the revision in the release lockfile, its `Libraries/XCFrameworks` directory holds the
six local binary targets. In a local checkout of that package, rebuild with its
`build-libraries.sh`, using the FFmpegKit recipe and six library revisions recorded in the
source input list, or install an interface-compatible replacement in the matching
XCFramework directory. Add the checkout as a local package override in the generated
Xcode workspace, archive the NuvioTV scheme for a generic tvOS device, and sign the
replacement app and extension as in step 5. For a workspace with local overrides,
archive directly in Xcode to preserve the override when building.
