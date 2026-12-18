# V3 deck cleanup: one recording notice per scene

Date: 2026-12-18 · Dassie revision: `610efe75` (the pin; nothing in Dassie was touched)

## Built

- `presentation-v3/index.html`, committed as `93e050a`:
  - **One "recording" notice per scene.** The network view's banner ("REPLAY OF A RECORDED RUN · not
    live · …") is now the only one. On the module slides (D10, S3, D9) the yellow badge drops "a
    recording of an earlier run … not live" and reads "Module · 15 Dec 2026 · played at 2×", plus
    the part B note on S3 and "with two labelled cuts" on D9.
  - **Footnotes keep only what is specific to the slide.** The opening "Replay of a recorded run (…),
    the view following the phone video's clock" is gone from all five scene slides. D2 and D4 start
    with "Run 2 of the run-through, 14 Dec 2026". The packet-dot sentence and the phone colour key
    (green: a node's screen; blue: the harness app) are said once, on D2, where the speaker notes
    explain them.
  - **D7:** the opening definition of a front door is gone. The network slide and D7's bottom
    paragraph still say it holds no key and cannot approve.
  - The HTML comments say "C the result" and "C jumps to the result", matching the footer and the
    `c` key, which goes to the Result slide.
- `presentation-v3/deck.js`: the load-error message names `presentation-v3/serve.ts` and
  `/presentation-v3/`.
- `presentation-v3/README.md`: the run and check commands and the URL point to `presentation-v3/`.
  The badge text is V3's, and a new sentence says the banner is the scene's only recording notice.
- **Notes panel in paragraphs** (`deck.js` `showNotes`, `deck.css`): each `<br>`-separated line of a
  slide's notes becomes its own paragraph, with space between paragraphs. Before, the lines broke but
  had no gap, so the panel read as one block. The notes' text is unchanged.
- **Wording, later the same day:** slide 3's note says parents reach each other through Kidgarten's
  node too (seen in the chain run: d8 → d5 → d9, d10 → d5 → d9). Slide 2's note says the third
  scenario gives a family's home node an address others can pay. Slide 9 (the chain) names who is
  who: the teacher's node is d9, drawn as Parent 2, at its front-door address, and Parent 1 (d8)
  and Parent 3 (d10) paid it in part A. `talk.md` has the same changes.
- **Slide 9 plays parts A and B** (`scenes.js`, `index.html`, `talk.md`, `README.md`): the chain scene
  now runs the whole video from 0 s at 4× (67.5 s), so the parents' payments into the teacher's node
  d9 are seen before d9 pays the kindergarten. Part A's phone-screen timeline was added to `SCREENS`.
  The title, badge, footnote, speaker note and the talk now say what happens in each part. The
  timeline's basis and the new digest (`437314e4`) are in `evidence/v3-phone-screens.md`.

## Found

- *Runtime observation* (the Claude app's built-in browser pane, before the change): each module
  slide said it was a recording three times (the badge, the view's banner and the footnote), and D2
  and D4 said it twice (the banner and the footnote). Every scene footnote repeated the colour
  sentence word for word, and D2 and D4 both had the packet-dot sentence.
- *Runtime observation* (same pane, after the change): read from the page, every scene slide has
  the banner, and the badges and footnotes read as listed under Built. D7 and D10 were looked at
  on screen; nothing overlaps or is cut.
- *Runtime observation:* `node presentation-v3/check-scenes.mjs` ran without error and listed all
  five scenes. Only text outside the replay changed, so the scene digests are not affected
  (*inference*). `make check` in the workspace came back clean before the commit.

## Left

- Not checked: every slide at full-screen size on the presenting laptop. The removed lines only
  make the slides shorter.

## AI use
- Model and task: Claude Opus 5.5, asked to review the V3 deck for clutter and fix what it found
  (starting with the repeated recording notices), fix the README paths, commit, explain the front
  door, and write this record.
- Corrections: the owner pointed out that some slides had two recording notices. The model found
  a third (the view's banner) on the module slides. In the first review the model left the README
  paths alone; the owner asked for them to be fixed too. No other corrections.
- Usage: the app reported 127k tokens in this session's context window (13 % of 1M) when the record
  was written. The tool gives no per-session cost. The account's usage credits stood at US$27.32 of
  US$100 for the month, which includes other sessions.
