# Rahman Keyboard

Fresh native UIKit iOS host app + system keyboard extension. No Gemini ZIP used.
Targets iPhone 14 Plus; deployment minimum iOS 16. iOS 27.2.2 behavior requires
physical testing; CI records the SDK/runtime it actually uses.

## Download

Successful runs of **Native iOS keyboard — build and verify** publish an unsigned
IPA in [Releases](https://github.com/LuciferMorningStar733/Keyboard-ios/releases).
The same IPA and SHA-256 report are retained as Actions artifacts. Each release
identifies its exact source commit. Failed tests never publish an IPA.

## Windows installation

An unsigned IPA cannot be installed directly. Use a Windows sideloading tool
that signs **both** the host application and its embedded `.appex`. Do not strip
the keyboard extension. Sign both with the same Apple team and preserve unique
bundle IDs with the extension prefixed by the host ID.

The shared settings/keychain features additionally require correctly provisioned
App Groups and Keychain Sharing. Entitlements in this repository are templates:
`group.com.rahman.keyboard` and `<TeamPrefix>com.rahman.keyboard.keys`. Your signing
profile must authorize them, and both bundles must agree. A free signing route
may remove or fail to provision these capabilities. If so, ordinary offline
keyboard typing can still be tested, but shared host settings/API keys cannot be
claimed functional. Configure height, correction, Gemini key and model directly
in keyboard settings instead. Direct key import uses the extension's own Keychain
if shared Keychain access is not provisioned. Never grant unrelated credentials to obtain installation.
Shared host-to-extension settings may require an Apple Developer profile that
authorizes the matching groups; keyboard-local configuration does not depend on
that shared-container path.

After signing/installing: Settings → General → Keyboard → Keyboards → Add New
Keyboard → Rahman Keyboard. Select it using the globe. Full Access is optional
for offline typing; it is required for clipboard import and Gemini network use.
The host app has a typing field and a production-surface preview.

## Implementation and current limits

* Native `UIInputViewController`, a single custom multitouch UIKit key surface,
  ordered touch tickets, serial off-main correction/swipe decoding with queued input,
  full-cell hit areas, coalesced swipe samples, key popups,
  backspace repeat, shift/caps-lock, spacebar cursor drag, accessible keys.
* Layouts transcribed from three reference photos: permanent alphabet number row,
  symbols with ₹, secondary symbols, calculator-style numeric pad, dark theme.
  Photos have perspective; exact pixel identity is **not yet established**.
  Symbol pages keep the alphabet key-row height; the numeric pad uses larger
  digit cells. Toolbar functions differ where iOS cannot provide Android microphone access.
  Suggestions replace the middle toolbar icons while typing; numeric pad retains the reference
  number grid rather than adding a redundant top number row.
* Offline frequency-ranked two-edit symmetric-delete correction, common transpositions and
  spelling fixes, prefix completions, 30,000 corpus bigrams plus an authored next-word table,
  English (India) vocabulary. Apple `UITextChecker` supplements suggestions
  (`en_IN` when available, otherwise `en_GB`, then `en_US`). Supplemental iOS
  lexicon words are protected from automatic replacement.
* Original open-source Swift decoder with a memory-mapped, two-delete prefix index, bounded edit generation, keyboard
  proximity costs and banded DTW swipe template matching over an attributed
  CC-BY-SA frequency lexicon. No proprietary Gboard/SwiftKey model. These
  engines **do not establish Gboard-level prediction or swipe accuracy**.
* Height slider (240–420 pt), clipboard import/history/pins/delete/clear,
  maximum 50 entries. iOS prevents background clipboard monitoring; import is
  explicit and may trigger a paste permission prompt.
* Gemini correction: custom Keychain API key and configurable model in host app or directly in keyboard settings;
  keyboard settings opt-in, explicit clipboard import for key/model, key deletion,
  explicit text preview/send, review/apply result,
  stale-context guard, HTTPS ephemeral session, timeouts/error UI. No automatic
  upload of keystrokes. No API key is included. Live API operation is untested
  until a user-provided key is configured.
* No document logs, analytics, or background network requests. Imported clipboard
  text stays locally stored until removed; not encrypted separately from the
  iOS app container. The key stays in the Keychain. No clipboard content is sent
  by the clipboard feature.
* iOS owns the bottom area, app restrictions, secure fields, keyboard process
  lifecycle and available context. Cannot prevent iOS replacing a keyboard in
  secure/phone fields or apps that prohibit extensions.

## Verification

CI uses a macOS runner: XcodeGen project creation, iPhone 14 Plus simulator tests,
Release arm64 build, IPA structure/resource/architecture/unsigned checks, SHA-256,
retained xcresult + screenshots + logs, release only after all gates pass.
Unit tests cover layouts/hit coverage, 10,000 overlapping ordered inputs,
correction/casing, India vocabulary, predictions, synthetic swipe paths and a
correction benchmark. UI test exercises the actual production surface in the
host preview. **That preview is not a cross-app extension test.**

Required physical acceptance: fast two-thumb typing with genuine simultaneous
contacts, accidental-key rate, correction quality on personal English (India),
swipe corpus, notifications/OTP interruptions, app switching, orientation,
clipboard/pins after process termination, height, memory/extension restarts,
and Gemini with valid signing/full access. Simulator tests cannot prove these.

## Rebuild

Install XcodeGen on macOS, run `python3 scripts/build_delete_index.py`, then `xcodegen generate`, then build/test scheme
`RahmanKeyboard`. `project.yml` is the source of truth. The repository includes
the pinned lexicon; CI does not fetch a moving language model. See
`Resources/lexicon-manifest.json` and `Resources/LEXICON-NOTICE.txt` for provenance.
Code: MIT. Adapted unigram data: CC-BY-SA-4.0. Bigrams: CC-BY-3.0.

### Layout revision

The toolbar, Roboto typography, calculator proportions and symbol-page row gaps
have been revised against the supplied photographs. CI captures all three actual
production pages and checks their measured geometry; see
[reference measurements](Reference/measurements.json) and
[validation method](ENGINEERING.md#reference-layout-revision). Optional Gemini
translation is available from the translate button. The microphone button shows
system-dictation instructions because extensions have no direct microphone access.
This does not establish pixel-exact reproduction or Gboard prediction parity.

### Optional Liquid Glass

Choose **Liquid Glass** under **Keyboard Settings → Appearance**, or in the host
app. Reference dark remains available with the same layout. Glass follows the
phone's light/dark appearance, uses native iOS glass material on iOS 26+, and
keeps all typing features. Reduce Transparency uses opaque keys. Screenshot
assets for both glass appearances are included with verified releases.
