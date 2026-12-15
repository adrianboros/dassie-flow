// Pasted into the console of https://localhost:4443/view (the harness's network view) by hand.
// It compares what the page has drawn with the log the harness serves, at the moment it is run.
// Nothing is changed on the page. Run it when no payment is moving, or accept that the log may
// be a few events ahead of the page.
window.__chk = async () => {
  const text = await (await fetch("/view/log.jsonl")).text();
  const events = window.parseNetworkLog(text);
  const logSeqs = events.map((e) => e.seq);
  const logSet = new Set(logSeqs);
  // 1. the log itself: seq 1..n with no hole
  const holesInLog = logSeqs.filter((s, i) => s !== i + 1).length;
  // 2. the page's model, against a fresh model that applies the whole log
  const fresh = new window.NetworkModel();
  events.forEach((e) => fresh.apply(e));
  const page = window.view.model;
  // 3. every operation the page drew carries a seq that is a line of the log
  const opsWithoutLogLine = page.ops.filter((o) => !logSet.has(o.seq)).length;
  // 4. every element on the page that carries a data-seq (other than the legend) names a log line
  const els = [...document.querySelectorAll("[data-seq]")].filter((e) => e.dataset.seq !== "legend");
  const elsWithoutLogLine = els.filter((e) => !logSet.has(Number(e.dataset.seq))).length;
  // 5. the event list on the page (the newest 200 are kept): contiguous, and equal to the log's tail
  const rows = [...document.querySelectorAll('[data-nv="log"]')].map((e) => Number(e.dataset.seq));
  const rowsAscending = rows.slice().sort((a, b) => a - b);
  const rowGaps = rowsAscending.filter((s, i) => i > 0 && s !== rowsAscending[i - 1] + 1).length;
  const tail = logSeqs.slice(-rows.length);
  const rowsEqualLogTail = JSON.stringify(rowsAscending) === JSON.stringify(tail);
  return {
    logEvents: logSeqs.length, logLastSeq: logSeqs[logSeqs.length - 1], holesInLog,
    pageDigest: page.digest(), freshDigest: fresh.digest(), digestsEqual: page.digest() === fresh.digest(),
    pageOps: page.ops.length, freshOps: fresh.ops.length,
    opsWithoutLogLine, elementsWithSeq: els.length, elsWithoutLogLine,
    rowsOnPage: rows.length, rowGaps, rowsEqualLogTail,
    socketConnected: window.liveSocket.isConnected(),
  };
};
"installed";
