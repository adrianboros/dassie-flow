# Network view

The animated view of what the network did during a demo: nodes, peerings, payments and their
routes, drawn from a recorded event log. A replayed simulation says so on screen, with its seed
and the commit it replays at.

## Files

- `network-view.js`, `network-view.css`: the component (SVG and JavaScript, no build step, no
  dependencies). `NetworkModel` turns each event into drawing operations; `NetworkView` draws them;
  `Replayer` plays a log in `seq` order.
- `index.html`: replay a recorded log from a static page, with nothing else running:
  `index.html?log=<url>&speed=0|1|4&autoplay=0`, or choose a file. It prints the digest of the
  operations drawn, which equals `harness/network-view-feed/replay_check.mjs`'s for the same log.
- `test/`: `node --test test/` (a hand-made log, labelled synthetic, and the model's rules).
- The event format: [`../notes/network-view-events.md`](../notes/network-view-events.md).

Serve the folder with any static server, for example `python3 -m http.server 8765` inside it.
