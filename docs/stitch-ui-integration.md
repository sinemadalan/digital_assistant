# GiDA Stitch UI integration

## Branch and source

The Flutter UI work is on feature/app-limits-stitch-native, created from the
freshly fetched origin/feature/app-limits tip 8a93cb4.

The reference screens are in
C:\Users\credit\Desktop\stitch_teen_digital_safety_ux_flow. The design-system
file defines a 390 px mobile layout, 20 px page gutters, warm surfaces, rounded
cards, and the GiDA light palette. Its ten HTML screens cover welcome, pairing,
pairing errors, permissions, home with and without permissions, daily usage,
weekly usage, usage without permission, and the profile sheet.

## Flutter structure

- lib/app/gida_theme.dart defines the light palette, spacing-compatible text
  styles, and transitions. It keeps separate color constants for a future dark
  palette.
- lib/app/gida_strings.dart centralizes the UI copy for later localization.
- lib/app/gida_runtime.dart owns app lifetime wiring for enrollment, saved
  native auth, permission state, app-usage data, the capture event stream, and
  the existing ContentSender.
- It checks the native reauthentication flag before restoring a paired
  session and observes native revocation updates.
- lib/screens/ contains onboarding, pairing, permission, home, usage, and
  profile surfaces. lib/widgets/gida_widgets.dart holds shared cards, pills,
  buttons, icons, and navigation.
- The original capture, service, and screen sources are retained under
  lib/legacy/ for reference; the old Browser tab shell is deleted. The new
  entry point is lib/main.dart.
- The old Flutter Browser tab and its app wrapper have been deleted. No
  WebView widget, WebView plugin, or Stitch HTML asset is used by the app.

## Native and service integration

The existing capture and active blocking implementation remains in
CaptureAccessibilityService and ContentSender. The new runtime keeps one
AccessibilityService.contentStream subscription mounted across all UI
screens, sends events through ContentSender.enqueueContent, and forwards
server block commands to the existing blockSite method. It loads and saves
auth through the existing native token store. A successful re-pair calls
ContentSender.resume() so a previous 401 reenrollment block does not keep the
sender paused.

CaptureAccessibilityService still recognizes WebView nodes in other apps'
browser accessibility trees so existing browser capture works. This is native
content inspection, not a Flutter WebView or a way of rendering the Stitch
screens.

| Channel | Use |
| --- | --- |
| com.gida.app/accessibility_events | Native capture events delivered to AccessibilityService.contentStream |
| com.gida.app/accessibility_control | Accessibility status, site blocking, auth persistence, and clearing |
| com.your.package/accessibility_commands | Native auth state, permission settings, notifications, and pause/resume |
| com.your.package/auth_status | Native reauthentication/revocation updates |
| com.gida.app/screen_time | Today’s usage and Usage Access settings |
| com.gida.app/usage_limits | Existing daily app-limit stream |
| com.gida.app/external_links | Opens the resource placeholder links outside GiDA |

The openAccessibilitySettings handler now completes its method-channel result.
Pairing still posts to the existing /v1/enroll endpoint through
ContentSender; native auth is installed only after a valid token and device ID
are returned. The UI maps the known enrollment responses (400 invalid code and
409 already-used/duplicate code) and displays a server status only when the
endpoint actually returned it. Network failures do not show a made-up HTTP code.

## Intentional design deviations

- The provided welcome photograph is bundled at
  assets/images/welcome_screen.png. The HTML references a remote image that
  did not load in the local design preview.
- The design names Bricolage Grotesque, Lato, and Spline Sans Mono, but the
  Stitch folder has no font files and this app has no bundled copies. The theme
  declares those family names and falls back to Android sans/monospace fonts.
  This affects text-shape fidelity until font assets are added.
- Material Symbols in the HTML are represented by the closest built-in Flutter
  Material icons. Some glyph outlines will differ.
- The Stitch login-error reference is a gallery of alternate states. In the
  live flow, pairing stays on the form and shows only the specific error from
  the current attempt inline.
- The notifications permission card and the home/usage account button use a
  white surface for the requested contrast against the warm page background.
- The current Android screen-time bridge exposes today’s usage and daily limits,
  not a seven-day aggregate. The weekly screen therefore shows an unavailable
  state instead of the design’s sample chart, totals, weekly limits, average,
  and break nudge. The daily screen omits the average comparison and nudge for
  the same reason; it does not invent usage.
- The enrollment implementation returns 400 for an invalid pairing code and
  409 for duplicate/used enrollment. It does not distinguish expired codes
  from other invalid codes. Too-many-attempts is shown only if the server
  actually returns 429; other returned statuses are shown as received, and
  network failures do not show an HTTP code.
- The profile reads the saved device name. Parent and teacher entries are
  labeled examples with placeholder descriptions because no linked-contact
  API exists. The Android version row currently says Android • GiDA v1.0.
- Resource cards preserve their Stitch copy, but all three open example.com as
  requested.
- The pairing code and phone name begin empty (with the design hints) rather
  than submitting the prototype’s sample values.
- Revoke access asks for confirmation before clearing the native enrollment.
- Screens use a 390 px content width for onboarding and up to 430 px for the
  main app so the phone composition remains centered on wide preview surfaces.

## Missing functionality and known risks

- Linked-parent and linked-teacher data needs a backend/native source before
  replacing the profile placeholders.
- Seven-day usage aggregation and weekly per-app limits need a native/API
  contract before the weekly design can show real values.
- The native capture EventChannel still depends on a live Flutter listener.
  The screen redesign does not replace the event transport or make it durable
  while Flutter is absent.
- The notes in n and m describe additional capture, URL-filtering, screenshot,
  auth migration, and queue/session risks. They are outside this UI pass; the
  capture parser and active blocking rules were not rewritten.
- Existing legacy auth helpers remain archived under lib/legacy/. The new UI
  uses the native token store directly and does not expose the legacy
  debug-token login screen.

## Preview

The source HTML was served locally and each of the ten reference pages was
opened and reviewed in the built-in browser. The Flutter screens are native
widgets; the HTML is not embedded in the app.
