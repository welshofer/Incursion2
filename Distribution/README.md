# Friends testing and release packaging

Incursion 2 remains independent of Incursion 1. Bundle ID: `com.welshofer.incursion2`; team: `QGNJVQUKK7`.

## Choose the correct distribution channel

**TestFlight is the friends multiplayer path.** Apple's [macOS capabilities matrix](https://developer.apple.com/help/account/reference/supported-capabilities-macos/) lists Game Center for the Apple Developer Program/App Store channel, with no Developer ID support. The [Game Center setup guide](https://developer.apple.com/documentation/gamekit/initializing-and-configuring-game-center) requires incoming and outgoing network connections for sandboxed Mac targets.

The registered macOS app is **Incursion 2 – The Crossing** (Apple ID `6851025782`). Its bundle ID and Game Center setting are configured in App Store Connect. Use the existing record for later builds. Multiplayer acceptance requires two Macs with distinct Game Center accounts.

Developer ID signing/notarization is a separate **solo edition** path. The packaged direct-download build disables Game Center controls so it cannot advertise unsupported multiplayer.

## Build and stage

From this repository:

```sh
Scripts/build-godot-app.sh
python3 Scripts/package-release.py --channel local --output Distribution/builds/local-001
```

The packager checks the native content fingerprint and bundles both game packs with the checksum-verified Godot 4.7.2 release template. Swift retains the map and field JSON files. The original build is preserved. Local mode uses ad hoc signing for solo tests.

## Sign for TestFlight

Sign in to the project team in Xcode. Increment `CURRENT_PROJECT_VERSION` in
`project.yml` before each new upload. From the repository root, use a fresh output
directory for each archive. The first command only builds and verifies locally.

```sh
output="DerivedData/TestFlight/$(date +%Y%m%d-%H%M%S)"
bash Scripts/testflight.sh archive "$output"
# Optional local check of the distribution-signed installer
bash Scripts/testflight.sh export "$output"
# Sends the archive to App Store Connect
bash Scripts/testflight.sh upload "$output"
```

The script runs XcodeGen, stages a TestFlight-specific Info.plist, archives the
Incursion2 scheme, and checks the signatures, sandbox entitlements, app icon,
version, content manifest and both Godot packs. Xcode handles provisioning and
cloud distribution signing. No Apple password, API key or certificate belongs
in the repository. Godot's precompiled 4.7.2 Mac template lacks its own dSYM.
Apple can warn about the helper's symbols while accepting the package. The
native app's dSYM is in the archive.

Check processing in [TestFlight for macOS](https://appstoreconnect.apple.com/apps/6851025782/testflight/macos).
The **Mac Playtest** group uses manual build selection. The upload command does
not send invitations, create a public link or submit the app for App Store review.

### Alternative with local distribution certificates

For a manually provisioned installer, build the local release first, then run
the packager with an App Store profile and the two signing identities.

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

### Build 8 playtest

Start with the same signed **0.1.0 (8)** on both Macs. Record each
version and hardware configuration before matching. Confirm that a build 7
peer cannot enter a build 8 match, then put both Macs back on build 8.

- Let each player find a battle, capture a gun, place a mine and collect a
  case without coaching. Record first sighting, time spent looking for an
  opponent, confusing deaths and whether they choose to play again.
- Use two Vanguards. At close range, compare nose, broadside and rear hits.
  Try both ends of the same broadside. Reverse while keeping the nose
  toward the gun, then rotate just the turret. Compare each player's
  read of the hit with the health loss. Swap hosts and starting sides.
- Fire at visible rocks, a shield and an unseen opponent. Compare the
  shooter's label and sounds with the victim's hull arc. Clouds, unseen
  wall breaks, mines and blind hits must not identify a hidden player.
- Try smoke and a side route with the Scout, radar after losing sight
  with the Vanguard, and an artillery strike on a defended battery with
  the Juggernaut. Listen for the ready click after taking ammo mid-reload.
  Repeat with sound off and reduced motion.
- Before suggesting a tactic, ask each player “What would you try next
  round?” Record the reply and voluntary rematches separately from bots.

### Build 7 playtest

- Leave the lobby hidden for at least two minutes before comparing turns and shots on each Mac. Use **F3** to record press-to-draw and host reply times. Record visible corrections separately.
- Tap fire once while traversing, once during reload and once when ready. Confirm the shell follows the barrel, the early tap stays rejected, and holding fire preserves the class reload interval.
- Drop one mine and activate one ability. Confirm the inventory changes once, only the owner sees the mine, and the other Mac sees the correct effect on contact.
- Capture a gun, let it rebuild, then contest it. Check that the countdown pauses when the rival is visible in the zone. Defend for 30 seconds, compare results, then recapture and confirm progress resets. Kills decide the round independently of defenses.
- Rematch twice on the same map. Opposing players should trade starting positions on the first rematch and return on the second. Record route choices, any unfair opening contact and whether each player wanted another round.

## Window lifecycle acceptance

- Deploy from lobby: only the battlefield is visible; no placeholder remains behind it.
- Minimize, click Dock icon, switch apps and return: correct window restores, cursor stays aligned, audio stops while inactive.
- Full screen, resize, move to the second display and change HUD scale: bars remain equal width/left aligned; pointer projects correctly.
- Open menu in solo: simulation pauses. Online: simulation continues with idle local input.
- Close battlefield, leave via menu, complete a match, restart training: one lobby/results window returns and no orphan helper survives.
- Terminate just the helper during a local test: lobby returns with a recoverable failure.
- Sleep/wake: heartbeat allows wake grace; a real lost connection reports a failure rather than freezing indefinitely.

See the [current status index](../implementation-status.md) and
[latest local acceptance](LocalAcceptance-20260908.md) for dated evidence and remaining checks.
