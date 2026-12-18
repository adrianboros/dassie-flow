# Docs server

Shows this repository's Markdown as linked pages, with the folder tree beside each page. It runs on
loopback only and needs no build step.

    cd docs-server
    pnpm install            # once: one dependency, marked
    node serve.ts           # Node 26; port 8766 by default, or: node serve.ts <port>

Then open `http://localhost:8766/`.

- **A page's URL is its file's path**, so every relative link in the Markdown works as it does on
  GitHub. Headings get GitHub-style anchors, so `README.md#layout` lands on its heading.
- **A folder** shows its `README.md`, or a list of its files if it has none.
- **Any other file** (logs, `.jsonl`, `.patch`, images, video) is served as it is. Text files are
  served as plain text, and video supports seeking.
- **The tree** lists every `.md` file except those under `deps/`, `node_modules/`, `_build/` and
  `state/`, which are not served either. The filter box narrows the tree by path.
- **`?raw`** after a `.md` path shows the Markdown source.

A link the server cannot follow (a 404, or an anchor with no heading) is broken on GitHub too:
the server adds no link rewriting.
