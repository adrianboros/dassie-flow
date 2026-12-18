// Serves this repository's Markdown as linked pages, on loopback only. Node 26, one dependency
// (marked). A page's URL is its file's path, so every relative link in the Markdown works as it is.
//
//   cd docs-server && pnpm install && node serve.ts [port]   # then open http://localhost:<port>/
//
// A .md file is rendered as a page with the repository's tree beside it; a folder shows its
// README.md, or a listing; any other file is served as it is (text files as plain text).
import { createReadStream, readdirSync, readFileSync, statSync } from "node:fs";
import { createServer } from "node:http";
import { extname, join, normalize, relative, resolve, sep } from "node:path";
import { Marked } from "marked";

const root = resolve(import.meta.dirname, "..");
const port = Number(process.argv[2] ?? 8766);
// Folders that are not the project's own writing: dependencies, build output, local state.
const skip = new Set([".git", "node_modules", "deps", "_build", "state", ".elixir_ls"]);

const text = "text/plain; charset=utf-8";
const types: Record<string, string> = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8", ".svg": "image/svg+xml", ".png": "image/png", ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg", ".gif": "image/gif", ".mp4": "video/mp4", ".pdf": "application/pdf",
  ".txt": text, ".log": text, ".jsonl": text, ".patch": text, ".diff": text, ".ts": text, ".mjs": text,
  ".ex": text, ".exs": text, ".sh": text, ".yml": text, ".yaml": text, ".toml": text, ".rs": text,
  ".heex": text, ".lock": text,
};

const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);

// GitHub-style heading anchors, so links like `README.md#layout` land on their heading.
function render(md: string): { html: string; title?: string } {
  const seen = new Map<string, number>();
  let title: string | undefined;
  const marked = new Marked({ gfm: true });
  marked.use({
    renderer: {
      heading({ tokens, depth, text: raw }) {
        const plain = raw.replace(/<[^>]+>/g, "").replace(/[`*_~]|\[([^\]]*)\]\([^)]*\)/g, "$1");
        title ??= depth === 1 ? plain : undefined;
        let slug = plain.toLowerCase().trim().replace(/[^\p{L}\p{N}\s-]/gu, "").replace(/\s/g, "-");
        const n = seen.get(slug) ?? 0;
        seen.set(slug, n + 1);
        if (n) slug += `-${n}`;
        return `<h${depth} id="${esc(slug)}"><a class="anchor" href="#${esc(slug)}">#</a>${this.parser.parseInline(tokens)}</h${depth}>\n`;
      },
    },
  });
  return { html: marked.parse(md) as string, title };
}

// The tree beside every page: the repository's folders and their .md files, README first.
type Node = { name: string; path: string; dir: boolean; kids: Node[] };
function tree(dir: string, rel = ""): Node[] {
  const out: Node[] = [];
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    if (e.name.startsWith(".") || skip.has(e.name)) continue;
    const path = rel + e.name;
    if (e.isDirectory()) {
      const kids = tree(join(dir, e.name), path + "/");
      if (kids.length) out.push({ name: e.name, path: path + "/", dir: true, kids });
    } else if (e.name.endsWith(".md")) out.push({ name: e.name, path, dir: false, kids: [] });
  }
  const rank = (n: Node) => (n.name === "README.md" ? 0 : n.dir ? 2 : 1);
  return out.sort((a, b) => rank(a) - rank(b) || a.name.localeCompare(b.name));
}

function nav(nodes: Node[], current: string): string {
  return `<ul>${nodes.map((n) => n.dir
    ? `<li><details${current.startsWith(n.path) ? " open" : ""}><summary><a href="/${esc(n.path)}">${esc(n.name)}/</a></summary>${nav(n.kids, current)}</details></li>`
    : `<li><a href="/${esc(n.path)}"${n.path === current ? ' class="here"' : ""}>${esc(n.name.replace(/\.md$/, ""))}</a></li>`).join("")}</ul>`;
}

function crumbs(path: string): string {
  const parts = path.split("/").filter(Boolean);
  let href = "/";
  const out = [`<a href="/">dassie-flow</a>`];
  parts.forEach((p, i) => {
    href += p + (i < parts.length - 1 || path.endsWith("/") ? "/" : "");
    out.push(i === parts.length - 1 ? `<span>${esc(p)}</span>` : `<a href="${esc(href)}">${esc(p)}</a>`);
  });
  return out.join(" / ");
}

function page(path: string, title: string, body: string, file?: string): string {
  const raw = file ? ` · <a href="/${esc(file)}?raw">raw</a>` : "";
  return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} · Dassie Flow</title><link rel="stylesheet" href="/docs-server/docs.css"></head><body>
<aside><a class="home" href="/">Dassie Flow</a><input id="filter" type="search" placeholder="Filter pages…" autocomplete="off">
<nav>${nav(tree(root), path)}</nav></aside>
<main><div class="crumbs">${crumbs(path)}${raw}</div><article>${body}</article></main>
<script>
// Filter: show only pages whose path contains the text, with their folders opened.
const f = document.getElementById("filter");
f.addEventListener("input", () => {
  const q = f.value.trim().toLowerCase();
  for (const li of document.querySelectorAll("nav li")) {
    const d = li.querySelector(":scope > details");
    if (d) continue;
    li.hidden = q && !li.querySelector("a").getAttribute("href").toLowerCase().includes(q);
  }
  for (const d of [...document.querySelectorAll("nav details")].reverse()) {
    const any = [...d.querySelectorAll("li")].some((li) => !li.hidden && !li.querySelector(":scope > details"));
    d.parentElement.hidden = q && !any;
    if (q) d.open = any;
  }
});
document.querySelector("nav .here")?.scrollIntoView({ block: "center" });
</script></body></html>`;
}

function listing(dir: string, path: string): string {
  const rows = readdirSync(dir, { withFileTypes: true })
    .filter((e) => !e.name.startsWith(".") && !skip.has(e.name))
    .sort((a, b) => Number(b.isDirectory()) - Number(a.isDirectory()) || a.name.localeCompare(b.name))
    .map((e) => `<li><a href="${esc(e.name)}${e.isDirectory() ? "/" : ""}">${esc(e.name)}${e.isDirectory() ? "/" : ""}</a></li>`);
  return `<h1>${esc(path)}</h1><ul class="listing">${rows.join("")}</ul>`;
}

function send(res: import("node:http").ServerResponse, status: number, type: string, body: string) {
  res.writeHead(status, { "content-type": type, "cache-control": "no-store" }).end(body);
}

createServer((req, res) => {
  const url = new URL(req.url ?? "/", "http://x");
  let path: string;
  try { path = decodeURIComponent(url.pathname); } catch { return send(res, 400, text, "bad path"); }
  const file = normalize(join(root, path));
  if (file !== root && !file.startsWith(root + sep)) return send(res, 403, text, "outside the repository");
  if (relative(root, file).split(sep).some((p) => skip.has(p))) return send(res, 404, text, "not served");
  let st;
  try { st = statSync(file); } catch { return send(res, 404, "text/html; charset=utf-8", page(path, "Not found", `<h1>Not found</h1><p><code>${esc(path)}</code> is not in this repository.</p>`)); }
  const rel = relative(root, file).split(sep).join("/");

  if (st.isDirectory()) {
    if (!path.endsWith("/")) return void res.writeHead(301, { location: path + "/" + url.search }).end();
    const readme = join(file, "README.md");
    try {
      const { html, title } = render(readFileSync(readme, "utf8"));
      return send(res, 200, "text/html; charset=utf-8", page(rel ? rel + "/" : "", title ?? rel, html, (rel ? rel + "/" : "") + "README.md"));
    } catch {
      return send(res, 200, "text/html; charset=utf-8", page(rel + "/", rel, listing(file, rel + "/")));
    }
  }
  if (extname(file) === ".md" && !url.searchParams.has("raw")) {
    const { html, title } = render(readFileSync(file, "utf8"));
    return send(res, 200, "text/html; charset=utf-8", page(rel, title ?? rel, html, rel));
  }
  const type = extname(file) === ".md" ? text : types[extname(file).toLowerCase()] ?? text;
  const headers = { "content-type": type, "accept-ranges": "bytes", "cache-control": "no-store" };
  const range = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range ?? "");
  if (range) {
    const size = st.size;
    const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
    const end = range[1] && range[2] ? Math.min(Number(range[2]), size - 1) : size - 1;
    if (start > end || start >= size) return void res.writeHead(416, { "content-range": `bytes */${size}` }).end();
    res.writeHead(206, { ...headers, "content-range": `bytes ${start}-${end}/${size}`, "content-length": end - start + 1 });
    return void createReadStream(file, { start, end }).pipe(res);
  }
  res.writeHead(200, { ...headers, "content-length": st.size });
  createReadStream(file).pipe(res);
}).listen(port, "127.0.0.1", () => console.log(`docs at http://localhost:${port}/`));
