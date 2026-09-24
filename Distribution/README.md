# Friends testing and release packaging

Incursion 2 remains independent of Incursion 1. Bundle ID: `com.welshofer.incursion2`; team: `QGNJVQUKK7`.

## Choose the correct distribution channel

**TestFlight is the friends multiplayer path.** Apple's [macOS capabilities matrix](https://developer.apple.com/help/account/reference/supported-capabilities-macos/) lists Game Center for the Apple Developer Program/App Store channel, with no Developer ID support. The [Game Center setup guide](https://developer.apple.com/documentation/gamekit/initializing-and-configuring-game-center) requires incoming and outgoing network connections for sandboxed Mac targets.

Create/enable this App ID and its Game Center capability in the developer account; create the matching macOS app record in App Store Connect and enable Game Center. Download an App Store distribution provisioning profile, with the corresponding signing identities in the local Keychain. A second Mac must use a different Game Center Apple Account. No new paid developer membership is required for that tester.

Developer ID signing/notarization is a separate **solo edition** path. The packaged direct-download build disables Game Center controls so it cannot advertise unsupported multiplayer.

## Build and stage

From this repository:

```sh
Scripts/build-godot-app.sh
python3 Scripts/package-release.py --channel local --output Distribution/builds/local-001
```

The packager verifies the native build's content fingerprint, exports a PCK with the pinned Godot editor, and replaces the helper with the checksum-verified 4.7.2 release template. The editor/project/import cache is removed from the staged copy; Swift retains only the two shared map JSON files. The source build is preserved. Engine licenses are included inside the PCK. Local mode is ad-hoc signed and is not a friends release.

## Sign for TestFlight

```sh
python3 Scripts/package-release.py --channel testflight \
  --identity 'Apple Distribution: YOUR NAME (TEAM)' \
  --installer-identity '3rd Party Mac Developer Installer: YOUR NAME (TEAM)' \
  --profile /absolute/path/Incursion2.provisionprofile \
  --output Distribution/builds/friends-001
```

The profile must authorize this App ID and Game Center, without a development device list or debugging entitlement. The helper inherits the parent's sandbox; the parent carries Game Center and incoming/outgoing network entitlements. Upload the resulting `Incursion2.pkg` using Transporter or Xcode, then invite testers in App Store Connect. Increment `CURRENT_PROJECT_VERSION` before another upload. App Store/TestFlight processing and live two-account matching remain acceptance gates; packaging alone is not proof they work.

## Optional direct solo release

```sh
python3 Scripts/package-release.py --channel direct \
  --identity 'Developer ID Application: YOUR NAME (TEAM)' \
  --notary-profile Incursion2Notary \
  --output Distribution/builds/solo-001
```

Store notarization credentials with `xcrun notarytool store-credentials` in Keychain first; never paste credentials into source files or chat. This signs inside out with hardened runtime and timestamps, submits the ZIP, requires `Accepted`, staples/verifies the ticket, checks Gatekeeper and creates the final ZIP. There are no JIT, unsigned-memory, library-validation or debugging exceptions.

## Two-Mac acceptance record

Record the date, build number/fingerprint, both Mac models/macOS versions, and **account nicknames only**. For each check, save pass/fail and relevant log paths.

- Install the same TestFlight build on both Macs; sign in with distinct Game Center accounts.
- Invite and accept from each side; both see the same host, tank choices and selected map.
- Try an older/different content build: deployment is blocked with an update message.
- Play one complete match on River Valley and Canyon Pass. Each side should see matching kills, damage, captures and results; start a rematch without reconnecting.
- Earn and spend four through six mines; verify identical inventory on both screens.
- Fire blindly at a known hidden opponent and pillbox within 22 tiles, then beyond range. Verify real damage in range, expiration out of range and no visual reveal.
- Confirm tanks block each other, including opposing movement in a narrow passage.
- Disconnect a client: host continues with its bot replacement. Disconnect host: client returns to results with an explanation.
- Suspend/resume either Mac; check for stale controls, duplicate starts, frozen reload bars and connection recovery/failure text.
- Complete the following lifecycle checks on both display configurations.

## Window lifecycle acceptance

- Deploy from lobby: only the battlefield is visible; no placeholder remains behind it.
- Minimize, click Dock icon, switch apps and return: correct window restores, cursor stays aligned, audio stops while inactive.
- Full screen, resize, move to the second display and change HUD scale: bars remain equal width/left aligned; pointer projects correctly.
- Open menu in solo: simulation pauses. Online: simulation continues with idle local input.
- Close battlefield, leave via menu, complete a match, restart training: one lobby/results window returns and no orphan helper survives.
- Terminate just the helper during a local test: lobby returns with a recoverable failure.
- Sleep/wake: heartbeat allows wake grace; a real lost connection reports a failure rather than freezing indefinitely.

**Not yet certified:** TestFlight upload/processing, notarization, downloaded installation on another Mac, live head-to-head and sleep/two-display lifecycle. See the [current status index](../implementation-status.md) and
[latest local acceptance](LocalAcceptance-20260908.md) for dated evidence and remaining checks.
