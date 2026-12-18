# Docs server: the repository's Markdown as linked pages

Date: 2026-12-18 · Dassie revision: `610efe75` (the pin; nothing in Dassie was touched)

## Built

- `docs-server/serve.ts`: a TypeScript server for Node 26 on `127.0.0.1` (port 8766 by default).
  It renders any `.md` file at its own path as a page with the repository's tree beside it, so
  relative links work unchanged. A folder shows its `README.md` or a file list. Other files are
  served as they are (text as plain text, with HTTP Range for video). Headings get GitHub-style
  anchors (lowercase, punctuation dropped, spaces to hyphens, `-1`, `-2` for repeats). `?raw`
  shows a page's Markdown source. Paths outside the repository are refused, and `deps/`,
  `node_modules/`, `_build/`, `state/` and `.elixir_ls/` are neither listed nor served.
- `docs-server/docs.css`: the page style, light or dark with the system.
- `docs-server/package.json` and `pnpm-lock.yaml`: one dependency, `marked` 18.4.2.
- `docs-server/README.md`: how to run it. `README.md`: a `docs-server/` row in the layout table.

## Found

- *Runtime observation* (a link crawler run against the server, starting from every page in the
  tree): 198 pages and folders were reached. 10 links returned 404, all in
  `evidence/s6-2a-claims.md`. They are inside quoted Dassie spec text, which links relative to
  Dassie's own `spec/` folder.
- *Runtime observation* (same crawl): 5 links point at anchors no heading produces. They are
  `report.md` → `#roles-custody-…` (the heading starts "4. ", so its anchor starts `4-`),
  `evidence/s5-1-f5.md` → `s5-1-d4.md#harness-findings-recorded-not-fixed-here` (the heading is now
  "Harness findings"), `notes/network.md` → `connector.md#routing` (there is no "Routing"
  heading), and two `#the-largest-packet` links in the quoted spec text. *Inference:* these are
  broken on GitHub too, since the anchors follow GitHub's rule. They are left as they are.
- *Runtime observation* (the Claude app's built-in browser pane): the tree, the open folder of the
  current page, the filter box (typing "front" leaves the front-door pages and their folders) and
  page rendering were checked on screen. `%2e%2e` and `/../` in a path stay inside the repository.

## Left

- The three real broken anchors were fixed afterwards, at the owner's request: `report.md` now links
  `#4-roles-…`, `evidence/s5-1-f5.md` links `s5-1-d4.md#harness-findings`, and `notes/network.md`
  links `connector.md#how-a-route-and-a-next-hop-are-chosen`. A second crawl (208 pages) found no
  other problems outside the quoted spec text in `evidence/s6-2a-claims.md`.
- No full-text search: the filter matches paths only.

## AI use
- Model and task: Claude Opus 5.5, asked to make the repository's Markdown readable from a server
  with links between pages, as MkDocs would. The owner chose a small Node server over MkDocs.
- Corrections: the first link crawl started from the root page only and reached one page. It was
  rerun from every page in the tree. The filter box first scrolled out of view with the tree and
  was made to stay at the top. No person corrected anything.
- Usage: the app reported 182k tokens in this session's context window (18 % of 1M) when the record
  was written; the session also did the V3 deck cleanup. The tool gives no per-session cost. The
  account's usage credits stood at US$27.32 of US$100 for the month, which includes other sessions.
