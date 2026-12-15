# Which screen the phone shows: the V3 deck's timelines

The V3 deck ([`../presentation-v3/`](../presentation-v3/)) marks, while a recorded run replays, which
screen the phone video shows and who owns it. This note records how the timelines in
[`../presentation-v3/scenes.js`](../presentation-v3/scenes.js) (`SCREENS`) were made, and what they
rest on. Labels: **source**, **inference**, **runtime observation**.

## What was done

1. **Header colours, per second (runtime observation).** For each of the four phone videos
   (`evidence/s7-2-capture/run2-phone.mp4`, `evidence/demo-v2/{d10,chain,f2}-phone.mp4`), the band
   360 × 36 px at y = 44 (just under the status bar) was averaged per second with ffmpeg's `signalstats`
   (Y, U, V). The four kinds of screen differ there: the harness app has a dark header (Y about 55 to
   70); the front door's approval page is white (Y 228 to 231, U = V = 128); Safari's tab switcher is a
   warm grey (Y about 204, U 124, V 132, or dimmer in the middle of a transition); the wallet is cream
   (Y about 206 to 208, U 117 to 123, V 131 to 134). The script is the one-liner under "Reproduce".
2. **Runs of one kind (runtime observation).** Within the scene ranges, the app, approval, tabs and
   wallet runs, to the second. They agree with the 4-second contact sheets read by eye (for example in
   the run-through video: approval page 42 to 47 s, tab switcher 48 to 53 s, wallet 54 to 71 s).
3. **Whose screen (inference, from the log and the sources).** The approval page's address is
   `kidgarten.localhost`, the front door's name, and the patch to that page is the front door's consent
   page (`patches/front-door-consent-csp.patch`), so the page is marked as the **Front door** node `fd`.
   The wallet is the paying parent's node: `d9` in D2 and in the chain's part B, `d10` in D4, D10 and
   D9/F2 (the wallet's own text: "Up to $ 27.77 …", "Up to XRP 55.56 …"; the log's `payer` field).
4. **The app's detail (inference, by eye).** "organiser's view" and "payment page" were read from the
   stills and 4-second sheets; they are good to about 2 s. The kinds in step 2 are exact to the second.

## What the overlay is

An **explanation** drawn over the replay (the deck says so under each scene): a coloured frame and
caption on the phone, a ring and phone icon on the owning node, an "App (harness)" chip for the app.
It reads only the video's clock. The logs, their order and the digests are untouched:
`node presentation-v3/check-scenes.mjs` prints the same digests as the original (D2 `3f5cfd3d`, D4
`0545429b`, D10 `63239ac3`, chain `6beabd6a`, D9/F2 `462dbf74`) and checks that each scene's video range
is covered by the timeline without gap or overlap, and that every named node is in the log's topology.

## Checked, and not checked

- **Checked (runtime observation, built-in browser pane, about 800 × 600):** the caption, the frame, the
  ring and the icon change at the listed seconds in all five scenes (seeking, and playing D2 at 4× from
  39 s: app, approval page at 43 s, tabs at 49 s, wallet at 55 s), and the original deck is unchanged.
- **Not checked:** desktop Safari or Chrome, full-screen layout, the exact second of the app's detail.
- **Wording to keep in mind:** "Parent 2" is the node's label in the view; in the chain's part B the
  page calls the same payer the teacher (node `d9`).

## Reproduce

    ffmpeg -hide_banner -i evidence/demo-v2/f2-phone.mp4 -vf "fps=1,crop=360:36:0:44,signalstats,metadata=print:file=-" -f null - 2>/dev/null | grep -E "YAVG|UAVG|VAVG"
