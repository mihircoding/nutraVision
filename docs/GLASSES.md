# Meta glasses: turning them back on

Version 1 ships without Meta glasses support: NutraVision has no Meta app ID, so the glasses can't work for the
public, and App Review may reject Bluetooth and Wi-Fi permissions that nothing uses. The code is still here, inside
`#if canImport(MWDATCore)`. Put the SDK and the settings below back and the glasses return with no Swift edits:
**Glasses Mode** with its glasses/phone menu, More > Glasses, and the guided setup.

Commit `cf5c95e` is the last one with glasses enabled, if you want to compare.

## 1. The SDK, in `ios/project.yml`

Under `packages:`

```yaml
  MWDAT:
    url: https://github.com/meta/meta-wearables-dat-ios
    from: 1.0.0
```

Under `targets: > NutraVision: > dependencies:`

```yaml
      - package: MWDAT
        product: MWDATCore
      - package: MWDAT
        product: MWDATCamera
```

## 2. `ios/NutraVision/Info.plist`

Inside the top-level `<dict>`:

```xml
	<!-- Meta glasses (DAT SDK): the session is set up over Bluetooth LE (bluetooth-central) and the camera streams
	     over a Wi-Fi network the glasses host (Local Network + Bonjour here, Hotspot Configuration in the
	     entitlements). Without these the glasses end the session right after it starts. No external-accessory /
	     com.meta.ar.wearable: that's the optional Bluetooth Classic path, which App Review ties to MFi. -->
	<key>UIBackgroundModes</key>
	<array>
		<string>bluetooth-central</string>
		<string>bluetooth-peripheral</string>
	</array>

	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>Needed to connect to Meta AI glasses.</string>
	<key>NSBluetoothPeripheralUsageDescription</key>
	<string>Needed to connect to Meta AI glasses.</string>
	<key>NSLocalNetworkUsageDescription</key>
	<string>Lets your phone find and connect to your Meta glasses over Wi-Fi to see through their camera.</string>
	<key>NSBonjourServices</key>
	<array>
		<string>_bonjour._tcp</string>
	</array>

	<key>MWDAT</key>
	<dict>
		<key>AppLinkURLScheme</key>
		<string>nutravision://</string>
		<key>MetaAppID</key>
		<string></string>
		<key>TeamID</key>
		<string>$(DEVELOPMENT_TEAM)</string>
		<!-- A health app: don't let the SDK send Meta usage analytics. -->
		<key>Analytics</key>
		<dict>
			<key>OptOut</key>
			<true/>
		</dict>
	</dict>
```

## 3. `ios/NutraVision/NutraVision.entitlements`

Inside the top-level `<dict>`:

```xml
	<!-- Meta glasses camera: the phone joins a Wi-Fi network the glasses host (as in Meta's CameraAccess sample). -->
	<key>com.apple.developer.networking.HotspotConfiguration</key>
	<true/>
	<key>com.apple.developer.networking.wifi-info</key>
	<true/>
```

## 4. Build

Run `xcodegen` in `ios/` again (the install script and CI do it themselves). Going the other way, from a build with the
SDK to one without, clean the build folder first: a leftover `MWDATCore.framework` still counts for `canImport`.

## 5. Meta's side

- **Your own glasses (testing):** leave `MetaAppID` empty, turn on Developer Mode in Meta AI, and follow More > Glasses.
  Meta now asks for a [verified developer account](https://developers.meta.com/blog/submissions-open-ai-glasses/) for
  Developer Mode.
- **The public:** register NutraVision in the [Wearables Developer Center](https://wearables.developer.meta.com), set
  `MetaAppID` and add `ClientToken` next to it in the `MWDAT` dict (`TeamID` is already there), then submit the
  integration for Meta's review. As of December 2026 submissions are open, but we found no Meta page confirming that
  approved apps can be released to everyone. Check that before planning an App Store release around it.

## 6. Before an App Store release with glasses

- The setup screen (`GlassesSetupView`, step 2) tells people to turn on Developer Mode. Remove that step once Meta has
  approved the app.
- Mention the glasses again in More > Privacy & data, the privacy policy and the App Store listing and review notes.

## Manual tests (real glasses)

Also run section G of [MANUAL-TESTS.md](MANUAL-TESTS.md) through the glasses.

- [ ] **GL1 (P1) Guided setup.** + > Glasses Mode > Meta glasses on a phone where NutraVision isn't approved yet.
  **Expect:** the 4-step Glasses setup screen, not a "not connected" error. Follow it: Developer Mode in Meta AI
  (Settings › App Info, tap App version 5 times) > **Open Meta AI to approve** > approve > you're back with step 3
  ticked > **Allow camera in Meta AI** > Allow always > step 4 ticked > **Start Glasses Mode**.
- [ ] **GL2 (P1) First camera start.** After GL1, the first Glasses Mode start. **Expect:** iOS asks to find devices
  on your Local Network (tap **Allow**) and to join the glasses' Wi-Fi network (tap **Join**); then the live view
  appears. Deny Local Network instead. **Expect:** "…couldn't join the glasses' Wi-Fi. Turn on Local Network…", not
  "the glasses ended the session". *(Before this fix the app lacked the Bluetooth LE and Wi-Fi settings the glasses
  need, and every start ended with "the glasses ended the session".)*
- [ ] **GL3 (P1) Glasses update.** If Glasses Mode says "Your glasses need an update from Meta AI…", tap **Update
  glasses**. **Expect:** Meta AI opens on the update for your glasses; install it, come back, tap **Try again**, and
  the live picture appears. (Also under More › Glasses › Update the app on your glasses.)
- [ ] **GL4 (P1) Clear errors.** With the glasses folded or in the case, start Glasses Mode. **Expect:** "Meta AI
  can't reach your glasses…", with **Glasses setup** and **Try again** buttons. It should never say "not connected"
  when the real problem is approval.
- [ ] **GL5 (P1) Take the glasses off / fold them.** **Expect:** Glasses Mode ends with "Glasses disconnected"
  and doesn't hang.
