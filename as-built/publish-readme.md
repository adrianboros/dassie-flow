# Publishing: the README opening

Date: 2026-12-19 · Dassie revision: `610efe75` (the pin; nothing in Dassie was touched)

## Built

- `README.md`: a new opening for a public reader. It replaces "Status: scaffold" with what the
  project is, the question it asks, its status (finished research, pinned, not maintained), who it
  is for, the answer in short, and a "Start here" table (report, docs server, recorded demo,
  running the network, AI use). The rest of the README is unchanged.
- The repository gets a remote, `origin` → `git@github.com:adrianboros/dassie-flow.git`, at the
  owner's direction.
- Afterwards, at the owner's direction: the status line says the project is finished and kept as a
  record (the hackathon ended on 19 December 2026), and the GitHub repository got a description
  and topics.

## Found

- *Runtime observation* (scans of the tracked files and the full history before writing): no
  private keys, API tokens or home-folder paths. The only personal data is the owner's name and
  work email, in the author of every commit and the `From:` line of five patch files. `make check`
  was clean before and after.
- Every relative link in the new opening resolves to a file or folder here, and the
  `report.md#10-how-ai-was-used` anchor matches its heading.

## Left

- Pushing, the repository's description and topics on GitHub, and links from the upstream issues
  are the owner's to do.
- The answer-in-short bullets restate `report.md`'s in fewer words; `report.md` stays the
  reference, with the labels and evidence for each.

## AI use

- Model: Claude Opus 5.5 in Claude Code, asked to check the repository for private material, say
  whether it is worth publishing, write the README opening and add the remote.
- Corrected: a first draft of the front-door bullet said the door "can keep payments"; it was
  narrowed to the report's wording (only together with the core node, from Dassie's design text,
  not run) before commit. No person corrected anything.
- Usage: the app reported 133k tokens in this session's context window (13 % of 1M) when the record
  was written. The tool gives no per-session cost. The account's usage credits stood at US$27.32 of
  US$100 for the month, which includes other sessions.
