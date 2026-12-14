// Names the far end of a hop (the network view's feed, see feed.ts and
// ../../notes/network-view-events.md, "How a hop's far node is named").
//
// A node's packet stream reports a packet's `destination` as `peer:<n>`, the node's own number for
// the peering, and also `destination_node`, the node ID of that peer, filled from the node's own
// peering table (source: Dassie proto/dassie/owner/v1/debug.proto, `Packet`; crates/dassie-node/src/
// engine/core/mod.rs `traced`, and rpc/ledger.rs, at revision 610efe75). The far node of a hop is
// that field, looked up in the node IDs of the demo's nodes. Nothing is joined across nodes, so the
// order in which the nodes' streams arrive cannot matter, and a hop can never be given a node that
// is two hops away. Where the node reports none, or an ID that is not a demo node's, the hop is
// written with `to: null` and a `basis` that says why; it is never guessed.

export type StreamPacket = {
  trace?: { epoch?: unknown; sequence?: unknown };
  source: string;
  destination: string;
  destinationNode?: string;
  receivedAtUnixMs: number | bigint | string;
};
export type HopLine = { src: "hops"; t: string; kind: "hop"; from: string; to: string | null; basis: string };

export const BASIS_NAMED = "the node's own destination_node for the peering, looked up in the demo nodes' IDs";
export const BASIS_NONE = "unplaced: the node reported no destination_node for this peering (one it no longer has)";
export const BASIS_UNKNOWN = "unplaced: the reported destination_node is not one of the demo's nodes";

export class HopNamer {
  private idToName = new Map<string, string>();
  private seen = new Map<string, Set<string>>(); // node -> trace keys already written
  private emit: (line: HopLine) => void;
  private iso: (ms: number | bigint | string) => string;
  constructor(emit: (line: HopLine) => void, iso: (ms: number | bigint | string) => string) {
    this.emit = emit;
    this.iso = iso;
  }

  /** A demo node's own ID, from its own basic state. */
  setNodeId(node: string, id: string) {
    if (id) this.idToName.set(id, node);
  }

  /** One event of `node`'s packet stream. A packet sent to a peer is one hop, written once. */
  onPacket(node: string, p: StreamPacket) {
    if (!p.destination.startsWith("peer:")) return;
    const key = `${p.trace?.epoch}:${p.trace?.sequence}`;
    const set = this.seen.get(node) ?? this.seen.set(node, new Set()).get(node)!;
    if (set.has(key)) return;
    set.add(key);
    if (set.size > 4096) set.delete(set.values().next().value!);
    const id = p.destinationNode ?? "";
    const to = id ? this.idToName.get(id) ?? null : null;
    this.emit({ src: "hops", t: this.iso(p.receivedAtUnixMs), kind: "hop", from: node, to,
      basis: to ? BASIS_NAMED : id ? BASIS_UNKNOWN : BASIS_NONE });
  }
}
