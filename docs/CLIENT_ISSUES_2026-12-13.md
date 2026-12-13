# Client issues, 13 Dec 2026 (branch fix/collections-restructure-dec2026)

## Done in code
- Collections page: the 5 catalogue PDFs on top (Designers Choice, Grazia Gold, Premium 3D Cultured, Designer Signature,
  Cultured Volume Series -> Stone Series / Brick Series / Designer Stones). The older series boxes stay below (nothing removed).
  All PDF data was already in Supabase (38 collections, 321 active stones, every collection has designs); no migration.
  A new PDF = one entry in `catalogueBooks` (lib/core/models/collection.dart).
- Home: Grazia Catalogue + Private Walkthrough tiles removed.
- Login: "Continue as guest". Account-only sections (cart, orders, wishlist, saved designs, AI renders, Aarna, dealer) still ask to sign in.
- Decimal size bug (below, 4a) and stale 3D wall texture (6b) fixed.

## 3. Google sign-in shows "jrrmjtbauimrrxwjvmzh.supabase.co"
Cause: the app always uses the browser OAuth flow, because GOOGLE_IOS_CLIENT_ID / GOOGLE_WEB_CLIENT_ID / GOOGLE_ANDROID_NATIVE are
not set and Info.plist has no Google URL scheme. The native flow (shows "Grazia Stones") is already coded in
auth_repository.dart `signInWithGoogle`. Free fix, needs config only:
1. Google Cloud (project of the existing Web OAuth client used by Supabase): create an iOS OAuth client (bundle id) and
   Android OAuth clients (Play app-signing SHA-1 + upload SHA-1).
2. Supabase > Auth > Providers > Google: add the client IDs to Authorized Client IDs; turn on Skip nonce checks (iOS).
3. .env: GOOGLE_WEB_CLIENT_ID, GOOGLE_IOS_CLIENT_ID, GOOGLE_ANDROID_NATIVE=true. Info.plist: CFBundleURLSchemes = reversed iOS client id.
Alternative (Supabase custom domain, e.g. auth.graziastones.com) is a paid add-on on a paid plan: not needed.

## 4. AI Room Studio: wrong size on some products
a. FIXED: '1066.8 × 381 mm' parsed as 8 × 381 (stone_repository.dart). Affected 2-Barcode, Archo, Kite (size dropped) and
   Ferro, Mobis (told ~10x smaller).
b. OPEN, data: no size sent, so the model guesses scale: all Grazia Gold, all Designer Signature, Designers Choice items with
   no size (Arctic Chevron Strata, Golden Arc Rhythm, Indigo Linear Weave, Industrial Strata, Ornamental Stone Strata,
   Textured Bronze Patchwork, Verdigris Copper Bloom), European Stack, Fossile Rock, Opus, Sierra. Needs sizes from the client.

## 5. Live AR: glitches, product sometimes does not load
- Image download (ar_camera_view_mobile.dart ~91-108): 15 s timeout, failure only logged, no retry, no message -> blank wall.
- No cache, preload is a no-op on Android and for network URLs on iOS: every swipe re-downloads the full-size photo.
- Android setTexture decodes full resolution + SeamlessTile + mipmaps on the main thread, no downscale -> freezes/glitches,
  possible max-texture-size failures on big photos.
- iOS: patch height is set before the async texture decode -> previous stone drawn at the next stone's scale on fast swipes.
- Scale: Egyptian, Fossile Rock, Lakhori and Designer Signature fall back to the 0.9 m default (1.5-3x too big);
  Exclusive/Designers Choice all use an estimated 0.6 m.
FIXED (commit after fba14c7): cached download + one retry + 'Could not load this design / Retry' toast; iOS scale and texture
now change together. Live photos are small (sampled 7-360 KB per collection), so size is not the main load problem.
OPEN: Android setTexture still decodes + SeamlessTile on the main thread (test on a device before moving it);
per-design scale for Egyptian / Fossile Rock / Lakhori / Signature not changed: the 0.31-0.6 m values were measured on the
bundled crops, not on the per-design photos, so copying them would be a guess. Measure on device.

## 6. 3D Wall Visualizer (client wrote only "issue")
a. Stones without a size get invented defaults (490×100×35 mm badge, 1.6×0.8 ft grid, aspect 2.0): Grazia Gold, Designer Signature,
   size-less items above. Should read "Size on request". Ask the client which issue they saw.
b. FIXED: previous stone's texture stayed on the wall while/when the next one failed to load.
c. FIXED via 4a: tile count exploded for Archo, Kite, 2-Barcode.
