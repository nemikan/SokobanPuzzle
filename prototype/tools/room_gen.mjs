// Fills the numbered zones of a room template with crates, plates and walls, and climbs toward deeper puzzles.
// Usage: node room_gen.mjs spec.json      prints the best rooms as JSON
// The spec: job (see room_solver.mjs; its rows hold digits for zone cells), put ([{ch, zone, n}]), before and after (cells
// that can be walked to at the start and after the solution), fail (jobs that must have no solution), drop (tiles turned
// into floor, or into wall with a leading "#", with no solution left), max_actions, turns (the fewest wheel turns a solution must take), seconds, seed, show.
import { readFileSync } from "node:fs";
import { Worker, isMainThread, parentPort, workerData } from "node:worker_threads";
import { fileURLToPath } from "node:url";
import os from "node:os";
import { Room } from "./room_solver.mjs";

const WORKERS = 4;  // few, and at low priority, so the computer stays responsive

function climb(sp, seed) {
  let r = seed * 2654435761 >>> 0;
  const rnd = n => { r = Math.imul(r ^ r >>> 15, 1 | r); r = r + Math.imul(r ^ r >>> 7, 61 | r) ^ r; r = (r + 0x6D2B79F5) | 0; return ((r ^ r >>> 14) >>> 0) % n; };
  const T = sp.job.rows, W = T[0].length, zones = {}, slots = sp.put.flatMap(p => Array(p.n).fill(p)), until = Date.now() + sp.seconds * 1000, best = [];
  T.forEach((row, y) => [...row].forEach((c, x) => { if (/\d/.test(c)) (zones[c] ??= []).push(y * W + x); }));
  const pick = (p, taken) => {
    if ("#ihD".includes(p.ch) && !rnd(3)) return -1;  // walls, ice and gaps may be left out
    for (let k = 0; ; k++) { const z = zones[p.zone[rnd(p.zone.length)]], c = z[rnd(z.length)]; if (!taken.includes(c) || k > 200) return c; }
  };
  const fill = at => {
    const g = T.map(row => [...row.replace(/\d/g, ".")]);
    at.forEach((c, i) => { if (c >= 0 && g[c / W | 0][c % W] === ".") g[c / W | 0][c % W] = slots[i].ch; });
    return g.map(row => row.join(""));
  };
  const count = (rows, ch) => rows.join("").split(ch).length;
  const need = {}; for (const p of sp.put) if ("bpmsza".includes(p.ch)) need[p.ch] = (need[p.ch] ?? 1) + p.n;
  for (const ch in need) need[ch] += count(T, ch) - 1;
  const none = job => { const q = new Room(job).solve(); return !q.solved && !q.limit; };
  const score = (rows, than) => {
    for (const ch in need) if (count(rows, ch) < need[ch]) return null;
    let room; try { room = new Room({ ...sp.job, rows }); } catch { return null; }
    const seen = room.flood(room.start);
    if (sp.before?.some(([x, y]) => !seen[y * W + x])) return null;
    const res = room.solve();
    if (!res.solved || res.actions > sp.max_actions) return null;
    const v = res.actions + 3 * res.switches + 4 * (res.turns ?? 0) + Math.log2(res.states);
    if ((sp.turns ?? 0) > (res.turns ?? 0)) return null;
    if (v < than) return null;
    if (sp.after) {
      const y = res.final.findIndex(q => q.includes("@")), end = new Room({ ...sp.job, pieces: [], rows: res.final.map(q => q.replaceAll("j", ".").replaceAll("T", "#")), spawn: [res.final[y].indexOf("@"), y] });
      const cells = end.flood(end.start);
      if (sp.after.some(([x, yy]) => !cells[yy * W + x])) return null;
    }
    if (sp.fail?.some(f => !none({ ...f, rows }))) return null;
    for (const d of sp.drop ?? []) {
      const to = d[0] === "#" ? "#" : ".";
      if (!none({ ...sp.job, rows: rows.map(q => [...q].map((c, i) => i && i < W - 1 && c !== "#" && d.includes(c) ? to : c).join("")) })) return null;
    }
    return { score: v, rows, actions: res.actions, switches: res.switches, states: res.states, events: res.events, turns: res.turns };
  };
  while (Date.now() < until) {
    let cur = []; for (const p of slots) cur.push(pick(p, cur));
    let top = null, stale = 0;
    while (stale < 250 && Date.now() < until) {
      const nx = [...cur];
      for (let k = 1 + rnd(3); k > 0; k--) { const i = rnd(nx.length); nx[i] = -2; nx[i] = pick(slots[i], nx); }
      const got = score(fill(nx), top?.score ?? 0);
      if (got) { if (!top || got.score > top.score) stale = 0; else stale++; top = got; cur = nx; } else stale++;
    }
    if (top) best.push(top);
  }
  return best.sort((a, b) => b.score - a.score).slice(0, sp.show ?? 1);
}

if (isMainThread) {
  try { os.setPriority(os.constants.priority.PRIORITY_LOW); } catch { }
  const sp = JSON.parse(readFileSync(process.argv[2], "utf8")), all = [];
  await Promise.all(Array.from({ length: WORKERS }, (_, w) => new Promise((ok, no) => {
    const k = new Worker(fileURLToPath(import.meta.url), { workerData: { sp, seed: (sp.seed ?? 1) * 100 + w + 1 } });
    k.on("message", m => all.push(...m)); k.on("error", no); k.on("exit", ok);
  })));
  console.log(JSON.stringify(all.sort((a, b) => b.score - a.score).slice(0, sp.show ?? 1)));
} else parentPort.postMessage(climb(workerData.sp, workerData.seed));
