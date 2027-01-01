# Meta glasses: test build and release

Version 1 ships without Meta glasses support: Meta hasn't approved NutraVision, so the glasses can't work for the
public, and App Review may reject Bluetooth and Wi-Fi permissions that nothing uses. The code is still here, inside
`#if canImport(MWDATCore)`. A separate test build adds Meta's SDK and brings back **Glasses Mode** with its
glasses/phone menu, More > Glasses, and the guided setup.

## 1. Put the test build on your iPhone

```bash
scripts/install-on-iphone.sh --glasses                # the only connected iPhone
scripts/install-on-iphone.sh --glasses "My iPhone"    # or pick one
```

It replaces NutraVision on the phone and keeps its data. Run the script without `--glasses` to go back.

You need:

- What the normal install needs ([INSTALL-ON-IPHONE.md](INSTALL-ON-IPHONE.md)), and **Xcode 26.4 or later**.
- A **paid** Apple Developer team. A free Apple ID can't sign the Wi-Fi capabilities the glasses camera uses.
- A **verified** Meta developer account. Since December 9, 2026 Developer Mode needs one
  ([verification](https://wearables.developer.meta.com/docs/develop/verification/)): verify your identity or business,
  name a test account, and sign in to the Meta AI app with that account.

Then follow More > Glasses in the app.

## 2. What the test build adds

| File | What it does |
|---|---|
| `ios/project-glasses.yml` | `project.yml` plus the SDK, pinned to the version the code was checked against |
| `ios/GlassesBuild/Info-extra.plist` | Bluetooth, Local Network and `MWDAT` keys, added to the app's `Info.plist` |
| `ios/GlassesBuild/Entitlements-extra.plist` | Hotspot and Wi-Fi information, added to the app's entitlements |
| `ios/GlassesBuild/generate.sh` | Merges those (into a git-ignored folder) and makes `NutraVisionGlasses.xcodeproj` |

`NutraVision.xcodeproj` stays the App Store project, and each build has its own build folder, so the SDK can't get into
the App Store build. CI builds both and checks that.

To work in Xcode, run `ios/GlassesBuild/generate.sh` and open `ios/NutraVisionGlasses.xcodeproj`.

**Updating the SDK:** change `exactVersion` in `project-glasses.yml` and read Meta's
[changelog](https://github.com/meta/meta-wearables-dat-ios/blob/main/CHANGELOG.md). Don't use features it marks
experimental: apps that use them can't be published.

## 3. Can the public use it?

**With Meta: yes, after review.** Submissions opened in December 2026. Meta's
[FAQ](https://developers.meta.com/wearables/faq/) says an approved app can be released from the Wearables Developer
Center, and people can then use it without Developer Mode.

**In the App Store: not confirmed, so don't plan a release around it yet.** Meta's
[iOS guide](https://wearables.developer.meta.com/docs/develop/dat/build-integration-ios/) still says App Store publishing
isn't supported, because the SDK uses Apple's ExternalAccessory framework and lacks a privacy manifest, which can get an
app rejected. SDK 1.2.0 still links that framework and has no privacy manifest. Ask Meta before submitting.

(Checked January 1, 2027, from search excerpts of Meta's pages, so read the pages themselves before deciding.)

To apply: register NutraVision in the [Wearables Developer Center](https://wearables.developer.meta.com), set `MetaAppID`
and add `ClientToken` next to it in `Info-extra.plist` (`TeamID` is already there), then submit it for review.

## 4. Before an App Store release with glasses

- Move the SDK, the plist keys and the entitlements into `project.yml`, `Info.plist` and `NutraVision.entitlements`, and
  remove the checks that keep them out (`ios-device.yml`, `scripts/check-release.sh`, `scripts/release-to-app-store.sh`).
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
  appears. Turn Local Network off for NutraVision in iOS Settings and start again. **Expect:** "Local Network is off for
  NutraVision…". Turn it back on, start again and tap **Cancel** instead of **Join**. **Expect:** "…couldn't join the
  glasses' Wi-Fi…".
- [ ] **GL3 (P1) Glasses update.** If Glasses Mode says "Your glasses need an update from Meta AI…", tap **Update
  glasses**. **Expect:** Meta AI opens on the update for your glasses; install it, come back, tap **Try again**, and
  the live picture appears. (Also under More › Glasses › Update the app on your glasses.)
- [ ] **GL4 (P1) Clear errors.** With the glasses folded or in the case, start Glasses Mode. **Expect:** "Meta AI
  can't reach your glasses…", with **Glasses setup** and **Try again** buttons. It should never say "not connected"
  when the real problem is approval. Then unfold them but leave them on the table. **Expect:** either it starts, or
  "you're not wearing your glasses. Put them on…".
- [ ] **GL5 (P1) Take the glasses off / fold them.** **Expect:** Glasses Mode ends with "Glasses disconnected"
  or "The glasses camera stopped: your glasses were folded or taken off…", and doesn't hang.

### Voice through the glasses

Wear the glasses, have a plate of food and a packaged food ready, and keep the phone **unlocked with Glasses Mode open** (it can be in a
pocket after GV1). The app can't hear you while it's speaking, or for half a second after.

- [ ] **GV1 (P1) The right microphone.** Start Glasses Mode. **Expect:** "Ready. Say scan this…" in the glasses, and **Listening through**
  your glasses' name on the phone, not "iPhone". If it says iPhone, check that the glasses are connected in iPhone Settings > Bluetooth.
- [ ] **GV2 (P1) Scan.** Put the phone in your pocket, look at the food, say "scan this". **Expect:** "Scanning.", then the food, its
  calories and whether it fits your plan. Do it 10 times at a normal voice and write down how many worked.
- [ ] **GV3 (P1) Save.** Say "add it to lunch". **Expect:** "Added…", and the food is in the Diary under Lunch, once.
- [ ] **GV4 (P1) Refuse.** Scan again and say "don't add it". **Expect:** "Skipped.", and nothing new in the Diary. Repeat with "skip" and "no".
- [ ] **GV5 (P1) Not its own voice.** Scan and stay silent while it talks. **Expect:** it doesn't scan, save or skip by itself.
- [ ] **GV6 (P1) Other people talking.** Talk to someone for two minutes with no scan waiting. **Expect:** nothing is scanned or saved.
  Then say "scan this". **Expect:** it works the first time. *(While a scan is waiting, "yes" or "yeah" saves it, whoever you say it to.)*
- [ ] **GV7 (P1) Noise.** Repeat GV2 and GV3 with a tap running or music on. **Expect:** it may miss you or ask "I'm not sure I heard you",
  but it must never save food you didn't ask for.
- [ ] **GV8 (P2) Other phrases.** "What's in this?", "take a picture", "say that again", "how am I doing?", "help", "add it and scan this".
- [ ] **GV9 (P2) Barcode.** Look at a barcode from about 20 cm, without speaking. **Expect:** "Found a barcode.", then the product.
- [ ] **GV10 (P2) Change of microphone.** Connect AirPods during Glasses Mode. **Expect:** the phone shows the glasses' name again within seconds.
- [ ] **GV11 (P2) Interruption.** Take a short phone call, come back to the app. **Expect:** "scan this" works again.
- [ ] **GV12 (P1) Leave.** Say "stop scanning". **Expect:** the screen closes and the orange microphone dot goes away.

What it understands: **scan this**, take a picture, what's this, what's in this, how many calories is this · **add it**, log it, save it, yes, add
it to breakfast/lunch/dinner/snack, add it and scan this · **skip**, no, cancel, don't add it · how am I doing, calories left · help, say that again ·
**stop scanning**, exit. Start "Hey Meta" only for the glasses' own assistant: NutraVision ignores it.

Meta lists a [known problem](https://wearables.developer.meta.com/docs/develop/dat/knownissues/): an iPhone 17 on iOS 26 may get no sound from a
Bluetooth microphone, which iOS 27 fixes. If GV1 passes but nothing is ever heard, write down your iPhone model and iOS version.

If one fails, send Claude the number, what you said, and the text on the phone under the picture.
