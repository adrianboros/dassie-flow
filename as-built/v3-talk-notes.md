# V3 talk notes: speaker notes and the talk file

Date: 2026-12-16 · Dassie revision: `610efe75` (the pin; nothing in Dassie was touched)

## Built

- `presentation-v3/index.html`: the `.notes` of all 11 slides rewritten as a spoken script, in this
  order on the scene slides: what is about to be seen, what happens while the recording plays, the
  one point, what to say if time is short. Cues are in square brackets and are not spoken. The
  module notes carry the skip rule and latest start from `demo-script.md`; the phone colours
  (green: a node's own screen, blue: the app) are said once, on D2. Later the same day, at the owner's request, each
  step on D2, D4, D7, D10 and the chain carries the Open Payments calls it consists of, in order,
  in parentheses (IP incoming payment, OP outgoing payment); they are cues, not spoken, and the
  word counts below exclude them. Nothing else in the file changed.
- `presentation-v3/talk.md`: a primer ("know this before you speak"), the 8-minute talk as one
  continuous narrative with the slot times of `demo-script.md`, and thirteen questions a judge may
  ask, each with an answer and the source files in brackets.

## Found

- *Runtime observation* (spoken words counted by script, cues excluded): title 31, question 47,
  network 35, D2 173, D4 119, D7 125, D10 77, chain 87, D9/F2 100, close 48, criteria 56; total
  **898**. At 150 words a minute that is about 6:00 of speech, which fits the 8:00 path because the
  recordings fill the rest of each slot.
- *Inference:* every slot holds its words: title, question and network together 113 words against
  a 45 s slot (112 words); D7 125 against 50 s; the close and the criteria together 104 against
  40 s (100), about a second over. The title, question and network slides are shorter than the
  90–180 words asked for per core slide, because their three slots together allow only 45 s.
- *Runtime observation* (the deck's built-in browser pane, 800 × 600): the notes panel is a fixed
  230 px box that scrolls. After the Open Payments call lists were added in parentheses, D2 needs
  about 2.6 screens of scroll (598 px of text), D4 1.4 (311 px), D7 a little; nothing is cut.
- *Runtime observation:* the panel copies the note's `textContent`, so `<br>` and the line breaks
  of the source do not show: each note reads as one paragraph, cues in brackets. Not changed
  (`deck.js` and `deck.css` were outside this task); `white-space: pre-line` on `#notes-panel`
  with real newlines in the notes would show the paragraphs.
- *Source:* the packet size "ten cents at most" is the largest packet of `notes/node-economics.md`
  (about 1,000 largest packets for 100 XRP or $100) and `demo-script.md`; the "25 dollars 25
  cents" quote is 25.252525253 USD and its margin is STREAM's 1 % (`evidence/s5-1-d4-balanced.md`).
- Not checked: the narration timed aloud with the presenter; the slot lengths are word counts.

## Left

- The D7 slide shows the 14 December run-through output. The notes say so and offer the live
  probes; the presenter decides which on the day.
- Read-aloud check by the presenter once, with the recordings playing, to move any line that lands
  late against a video step.

## AI use
- Model and task: Claude Sonnet 5.5, asked to rewrite the 11 speaker notes of the V3 deck as
  natural spoken script for a presenter who is not a Dassie expert, to write `talk.md` (primer,
  timed narrative, thirteen judge questions with sources) and this record.
- Corrections: the call lists come from `notes/adapter-contract.md` and the D2 run's log lines in
  `evidence/s4-3-d2.md`; the wallet-address GETs are inferred from the SDK flow, not read from a
  log. The first draft ran 1,010 words and overran three slots (title, question and
  network 67 s against 45 s; D7; the close), which the session found by counting and cut; no
  person corrected it.
- Usage: the tool reports no per-session token count or cost to the session; none is recorded.
