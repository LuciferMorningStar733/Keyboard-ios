# Install the test keyboard from Windows

No Mac or programming is needed for this step. The IPA is intentionally unsigned:
Windows signing/installation and physical iPhone acceptance are still required.

## Download and sign

1. Download `RahmanKeyboard-unsigned.ipa` from this repository's verified test
   release. Keep the `.ipa` extension; do not unzip it for installation.
2. Get the Windows version of **Sideloadly** from its official site:
   https://sideloadly.io/. Follow the vendor's current Windows prerequisites:
   https://sideloadly.io/faq.
3. Connect the unlocked iPhone to your PC with a USB cable. Accept **Trust This
   Computer** on the phone if asked. Select the phone in Sideloadly.
4. Drag the IPA into Sideloadly. Use the ordinary Apple-ID signing/install mode.
   Complete Apple account authentication in the signing application yourself;
   no credentials or verification codes need to be sent to this project.
5. In its advanced options, **keep the app extensions / PlugIns**. Do not enable
   removal of extensions: the keyboard is the embedded `.appex`. Both the host
   app and extension need signing with the same Apple account/team.
6. Install. If prompted by iOS, enable **Developer Mode** in Settings → Privacy &
   Security and complete the phone's confirmation/restart. Trust the development
   app in Settings → General → VPN & Device Management if iOS requests it.

The vendor documents free-account signatures lasting seven days, with an
optional PC auto-refresh daemon. This project's exact package has not been
physically installed until you complete this step; vendor iOS support alone is
not proof that signing preserved every entitlement.

## Enable the keyboard

1. Open **Rahman Keyboard** once.
2. Open iPhone **Settings → General → Keyboard → Keyboards → Add New Keyboard**.
3. Choose **Rahman Keyboard**.
4. Open Notes, hold the globe button, and choose **Rahman Keyboard**.
5. Offline typing should work without Full Access. For clipboard Import and
   Gemini, enable **Allow Full Access** on this keyboard's iOS settings page.

## Shared-settings / Gemini signing requirements

The IPA includes an app and a keyboard extension, but unsigned files cannot
carry an installed signing profile. The two signing profiles must authorize
matching App Groups and Keychain Sharing to share host settings and the Gemini
API key. Template identifiers are `group.com.rahman.keyboard` and
`<AppIdentifierPrefix>com.rahman.keyboard.keys`; a signer must provision/rewrite
these consistently in both bundles. A generic sideloader may strip unsupported
entitlements or fail to provision them. Do not assume a free profile preserves
shared-container features.

If shared entitlements are unavailable, keyboard-local settings and ordinary
offline typing can be tested via the fallback store. Host-to-extension API-key
sharing has not been verified in that configuration. For independent Gemini
setup, enable Full Access, copy your key, then open keyboard Settings → Import
Gemini API key from clipboard. Import a model ID there as needed and enable
Gemini correction. The key is stored in the extension's own Keychain when shared
Keychain access is unavailable. A correctly provisioned Apple Developer profile
may be necessary for shared host-to-extension settings, but the keyboard-local
configuration path avoids that dependency. If the
host saves a key but the extension cannot see it, report the signing result;
do not repeatedly enter or send your secret key.

## First physical checks

- In Notes, type `teh `, `adn ` and `recieve `; inspect correction. Immediately
  press backspace after a correction to check undo.
- Type a paragraph quickly with both thumbs. Note missed, duplicated or
  reordered letters separately from unwanted corrections.
- Compare alphabet, `?123` symbols and the numeric keypad to the three reference
  photos. Check ₹, question-mark position, row spacing and height.
- Swipe common words and check the suggestions. Synthetic CI paths are not a
  substitute for natural finger gestures.
- Open keyboard settings and adjust height. Import clipboard text, pin it,
  switch apps, then check persistence. Imports are manual; iOS prevents inactive
  keyboards from continuously collecting clipboard contents.
- Test notifications, OTP/secure-field transitions, switching apps and rotation.
  Secure/phone fields and apps that reject extensions use Apple's keyboard.
- Optionally configure your Gemini key/model in the host app, enable Gemini in
  keyboard settings, preview the text, send, review, and apply the result. Live
  Gemini operation requires your own key and has not been verified without it.

If installation fails, provide the error text with Apple ID, password, API key,
device identifiers and tokens removed. A failed install is not proof the source
needs rebuilding: the installer log must first distinguish signing,
provisioning and package errors.
