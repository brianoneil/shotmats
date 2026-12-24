# ShotMats · From one shot to a set

An 18-second narrated homepage film with optional English captions. The on-screen copy also carries the story when muted.

## Voice-over

Drop in a screenshot. ShotMats finds the right frame. Got a whole set? Line them up and pick a background you love. Save them one by one, or all together. And just like that, you’re ready to share. ShotMats. For iPhone, iPad, and Mac.

The narration was generated with Sound, then filtered and levelled for playback. The renderer uses the finished track in `sources/narration.flac`. Caption timing lives in `../public/assets/demo-v2.en.vtt`.

## Picture

| Time | Picture and action | On screen |
|---|---|---|
| 0–3 s | A raw Monstera screenshot lands on warm paper. A camera cutout and orange device rim snap around that same image. | One screenshot. / Framed. |
| 3–5 s | The plant list and watering streak slide out from behind it. The three screens settle into a row. | Or a whole set. |
| 5–9 s | Move into the Mac Background inspector. Select the pink and purple gradient. The color spreads across the mat behind all three phones. | Pick a background. |
| 9–12 s | Pull back to show the real Mac editor. Follow the pointer to Export. Cut on the click to the clean artwork. | Export |
| 12–14.7 s | Match cut from three phones to the same project on iPhone, Duo and MacBook. | Ready to share. |
| 14.7–18 s | The app icon and rounded wordmark settle on warm paper. | ShotMats / For iPhone, iPad and Mac |

## Production

The Monstera source image and the Mac Background inspector come from the project's plant-care demo captures. The preset change, framing and pointer are choreographed for the film. The three-device composition and icon use the site's original artwork. The click on Export cuts straight to a finished example and omits the save dialog.

From this directory run `npm ci`, then `node render.cjs` with FFmpeg and libx264 on PATH. The renderer downloads the site's Nunito Black face into the ignored build directory on first use. Run `node render.cjs proof` for a contact sheet. The master and proof live in website/build/video, outside the deployed site. The optimized MP4 and poster go to website/public/assets. Bump the filename version in the renderer and template when replacing immutable assets.
