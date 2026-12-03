# Keyboard engineering

Target: iPhone 14 Plus, non-jailbroken. Preserve system keyboard bottom area. Prioritize ordered touch input, offline autocorrection, Indian English layout, and reproducible IPA builds. Accuracy and memory targets require physical device verification.

## Reference layout revision

The three camera photographs are measured in `Reference/measurements.json`.
Alphabet and symbol touch-row boundaries now lie between the photographed key
centres. The symbol page retains the alphabet page height with larger vertical
gaps; the calculator has three tall number rows and a short bottom row. Visual
gutters remain part of contiguous touch targets. Reference defaults: 300 pt total,
56 pt toolbar on iPhone 14 Plus; height remains adjustable.

The renderer bundles Roboto Regular under Apache 2.0 and draws original Android
style control vectors. Toolbar order is tools, clipboard, translate, settings,
microphone help. Translation uses the optional configured Gemini key, requires an
explicit send, previews the response, and guards against changed text. Next
keyboard and AI correction remain in Tools. The pictured microphone cannot record
inside an iOS keyboard extension; its button explains how to use system dictation.

CI captures the actual production canvas in a search-field fixture containing
`00`, matching the reference context. It measures connected key backgrounds from
those PNGs and checks row counts, key heights, centres, widths and calculator panel
height against photo measurements with a 1.8% keyboard-width tolerance. This is a
geometry check, **not** proof of pixel identity, calibrated colours, Gboard model
parity, or device-level typing reliability. The references have camera distortion
and glare. Release evidence contains `layout-verification.json` and test PNGs.

## Optional Liquid Glass appearance

Reference dark remains the default. The host and keyboard settings offer Liquid
Glass, which follows iOS light/dark appearance. On iOS 26+ it uses one native
`UIGlassEffect` backdrop; older systems use a material blur. Its backing colours
are contained inside the keyboard extension; it does not capture the host app.
Keys use translucent gradient fills, fine rims, system typography and native
control glyphs. Rendering shares the original multitouch canvas, ordering,
correction worker and geometric key specifications. There are no per-key blur
views or continuous animations. Reduce Transparency removes the compositor
material and uses opaque key fills. Input processing never waits for animations.

UI tests compare all 44 alphabet touch frames before and after theme switching,
exercise real correction and numeric typing in light and dark glass, capture all
three pages in each appearance, and check persistence across relaunch. Clipboard
import, pin survival after clearing unpinned entries, paste and persistence are
also tested in the host production-surface harness. This still does not test
signed-extension entitlements or iOS cross-app lifecycle on a physical phone.
