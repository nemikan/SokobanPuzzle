// Fast search over one room's crate puzzle. It follows the rules of zone.gd (the game is the authority; the selftest
// replays every solution found here through the game). A search node is the crates plus the area the player can walk,
// so walking costs nothing and a solution is short in actions (pushes and tool uses).
//
// Path letters: N S W E are key presses (a press into something solid only turns the player), and digits are the tool
// keys of the game: 6 Magnet Glove, 7 Repulsor Badge, 8 Oil Dispenser, 9 Glue Pot, 0 Gale Rune. U uses the thing faced.
//
// Water: 'w' is a flooded channel, 'u' a dry one, and a wheel 'V' (or a spindle 'U', with the Valve Handle) swaps them all.
// '~' is a pool that never drains. A crate in water floats: it cannot be pushed, and the player can stand on it. In a
// layout 'E', 'F' and 'G' are a crate on 'w', 'u' and '~'.
//
// A job: { id, rows, spawn, pieces, oil, glue, gale (charges), magnet, repulsor (true or false),
//   handle (the player has the Valve Handle), solve (every plate must hold a crate; default true), smash (a metal crate must break a boulder), reach ([[x, y]], cells
//   the player must be able to walk to), hold (stop once a crate sits on every switch), max (nodes), weight }
// Usage: node room_solver.mjs solve < jobs.json > results.json
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const DIRS = "NSWE";
const BOX = 1, METAL = 2, PIT = 4, DEEP = 8, LOG = 16, OIL = 32;               // things that change, one bit each per cell
const FREE = 1, PLATE = 2, SWITCH = 4, ICE = 8, ARCH = 16, GATE = 32, BOULDER = 64, WALL = 128, INSIDE = 256,  // fixed
  CHAN_W = 512, CHAN_U = 1024, POOL = 2048, WHEEL = 4096, CHANNEL = CHAN_W | CHAN_U;

class Heap {
  constructor() { this.a = []; }
  push(v, k1, k2) {
    const a = this.a; let i = a.length; a.push([v, k1, k2]);
    while (i) { const p = (i - 1) >> 1; if (!less(a[i], a[p])) break; [a[i], a[p]] = [a[p], a[i]]; i = p; }
  }
  pop() {
    const a = this.a, top = a[0], end = a.pop();
    if (a.length) {
      a[0] = end; let i = 0;
      for (;;) { let m = i, l = 2 * i + 1; if (l < a.length && less(a[l], a[m])) m = l; l++; if (l < a.length && less(a[l], a[m])) m = l; if (m === i) break; [a[i], a[m]] = [a[m], a[i]]; i = m; }
    }
    return top[0];
  }
}
const less = (x, y) => x[1] < y[1] || (x[1] === y[1] && x[2] < y[2]);

export class Room {
  constructor(job) {
    const j = this.job = { solve: true, max: 3000000, weight: 1, oil: 0, glue: 0, gale: 0, ...job };
    const H = this.H = j.rows.length, W = this.W = j.rows[0].length;
    this.off = [-W, W, -1, 1];
    const fix = this.fix = new Uint16Array(W * H), cells = new Uint8Array(W * H);
    this.emit = []; this.plates = []; this.switches = [];
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const c = y * W + x, ch = j.rows[y][x];
      if (ch === "o") fix[c] |= BOULDER;
      if (!x || !y || x === W - 1 || y === H - 1) continue;
      fix[c] |= INSIDE | FREE;
      if (ch === "b" || ch === "P" || ch === "S" || ch === "a" || "EFG".includes(ch)) cells[c] = BOX;
      if (ch === "w" || ch === "E") fix[c] |= CHAN_W;
      if (ch === "u" || ch === "F") fix[c] |= CHAN_U;
      if (ch === "~" || ch === "G") fix[c] |= POOL;
      if (ch === "V" || (ch === "U" && j.handle)) { fix[c] |= WHEEL; this.wheel = true; }
      if (ch === "m" || ch === "M") cells[c] = METAL;
      if (ch === "p" || ch === "P") { fix[c] |= PLATE; this.plates.push(c); }
      if (ch === "s" || ch === "S" || ch === "M") { fix[c] |= SWITCH; this.switches.push(c); }
      if (ch === "i") fix[c] |= ICE;
      if (ch === "a" || ch === "A") fix[c] |= ARCH;  // A: an arch with no crate on it
      if (ch === "g") fix[c] |= GATE;
      if (ch === "h") cells[c] = PIT;
      if (ch === "D") cells[c] = DEEP;
      if (ch === "L") cells[c] = LOG;
      if (!".@TbPSampsMigAhDLwu~EFG".includes(ch)) fix[c] &= ~FREE;
      if (ch === "#") fix[c] |= WALL;
      if (ch === "z") this.emit.push([c, 0]);
    }
    for (const e of this.emit) {
      const sides = [0, 1, 2, 3].filter(d => !(fix[e[0] + this.off[d]] & INSIDE) || fix[e[0] + this.off[d]] & WALL);
      if (sides.length !== 1) throw new Error(`${j.id}: the laser at ${e[0] % W},${(e[0] / W) | 0} needs exactly one wall side`);
      e[1] = sides[0] ^ 1;
    }
    this.start = { cells, player: j.spawn[1] * W + j.spawn[0], glue: j.glue, gale: j.gale, oil: j.oil, smashed: false, turned: false, fused: [],
      pieces: (j.pieces ?? []).map(([x, y, o]) => [y * W + x, o === "V" ? W : 1]) };  // [first cell, step to the second]
    this.prune = j.solve && !j.glue && !j.magnet;
    this.dist = this.prune ? this.plates.map(p => this.pushesTo(p)) : [];
  }

  // Fewest pushes a lone crate needs from each cell to a plate (generous, so nothing winnable is dropped).
  pushesTo(plate) {
    const { fix, off, job } = this, n = fix.length, open = c => fix[c] & FREE && !(this.start.cells[c] & DEEP);
    if (!this.back) {
      this.back = Array.from({ length: n }, () => []);
      for (let c = 0; c < n; c++) if (fix[c] & FREE) for (let d = 0; d < 4; d++) {
        if (!job.gale && !(fix[c - off[d]] & FREE)) continue;
        for (let t = c + off[d]; open(t); t += off[d]) { this.back[t].push(c); if (!job.oil && !(fix[t] & ICE)) break; }
      }
    }
    const dist = new Int32Array(n).fill(999), q = [plate]; dist[plate] = 0;
    for (let i = 0; i < q.length; i++) for (const c of this.back[q[i]]) if (dist[c] === 999) { dist[c] = dist[q[i]] + 1; q.push(c); }
    return dist;
  }

  // Pushes still needed at least, or -1 when too few crates can still get to a plate.
  bound(s) {
    if (!this.prune) return 0;
    const best = this.dist.map(() => 999); let live = 0;
    for (let c = 0; c < s.cells.length; c++) {
      if (!(s.cells[c] & (BOX | METAL))) continue;
      const stuck = s.cells[c] & METAL && !this.job.repulsor;  // a Repulsor Badge moves metal the way a push moves wood
      let ok = false;
      for (let i = 0; i < best.length; i++) { const v = stuck && this.plates[i] !== c ? 999 : this.dist[i][c]; if (v < 999) ok = true; if (v < best[i]) best[i] = v; }
      if (ok) live++;
    }
    return live < this.plates.length ? -1 : best.reduce((a, b) => a + b, 0);
  }

  solved(s) { return this.plates.length > 0 && this.plates.every(p => s.cells[p] & (BOX | METAL)); }
  held(s) { return this.switches.every(p => s.cells[p] & BOX); }

  // What stays the same while the player walks: open gates, the lit beam, and the cells of log pieces and fused crates.
  context(s) {
    const c = { open: this.solved(s), lit: this.emit.length > 0 && !this.switches.some(p => s.cells[p] & (BOX | METAL)), beam: null, pc: null, fu: null };
    if (this.emit.length) {
      c.beam = new Set();
      for (const [cell, dir] of this.emit)
        for (let n = cell + this.off[dir]; this.base(c, n) && !(s.cells[n] & DEEP) && !(this.fix[n] & ARCH); n += this.off[dir]) c.beam.add(n);
    }
    if (s.pieces.length) c.pc = new Set(s.pieces.flatMap(([a, k]) => [a, a + k]));
    if (s.fused.length) c.fu = new Set(s.fused.flatMap(([a, k]) => [a, a + k]));
    return c;
  }

  base(c, n) { return this.fix[n] & FREE && (c.open || !(this.fix[n] & GATE)); }                       // not solid
  wet(s, n) { return (this.fix[n] & (POOL | (s.turned ? CHAN_U : CHAN_W))) !== 0; }
  walk(s, c, n) {
    if (this.wet(s, n)) return (s.cells[n] & (BOX | METAL)) !== 0;  // a floating crate is a stepping stone
    return this.base(c, n) && !(this.fix[n] & ARCH) && !(s.cells[n] & ~OIL) && !c.pc?.has(n);
  }
  plain(s, c, n) { return (this.fix[n] & ~INSIDE) === FREE && !s.cells[n] && !c.pc?.has(n); }

  flood(s, c = this.context(s)) {
    const seen = new Uint8Array(s.cells.length), todo = [s.player]; let min = s.player; seen[s.player] = 1;
    while (todo.length) {
      const p = todo.pop(); if (p < min) min = p;
      for (const o of this.off) if (!seen[p + o] && this.walk(s, c, p + o)) { seen[p + o] = 1; todo.push(p + o); }
    }
    seen.min = min;
    return seen;
  }

  copy(s, player) { return { ...s, cells: s.cells.slice(), player }; }
  slick(s, n) { return this.fix[n] & ICE || s.cells[n] & OIL; }

  // A lone wooden crate goes one step from `at` (and slides on over ice). Returns the event, or null when blocked.
  moveCrate(s, c, at, d) {
    const o = this.off[d], cells = s.cells; let to = at + o;
    if (!this.base(c, to) || cells[to] & (BOX | METAL) || (c.lit && c.beam.has(to))) return null;
    if (cells[to] & DEEP) { cells[at] &= ~BOX; return "lost"; }
    if (cells[to] & PIT) { cells[at] &= ~BOX; cells[to] &= ~PIT; return "fill"; }
    let ev = c.beam?.has(to) ? "beam_pass" : this.wet(s, to) ? "float" : "push";
    if (c.pc?.has(to)) { ev = this.movePiece(s, c, to, d, at); if (!ev) return null; }
    else if (cells[to] & LOG) {
      if (d < 2 || !this.plain(s, c, to + o)) return null;
      cells[to] &= ~LOG; cells[to + o] |= LOG; ev = "roll";
    } else {
      const from = to;
      while (this.slick(s, to) && this.base(c, to + o) && !(this.fix[to + o] & ARCH) && !(cells[to + o] & ~OIL) && !c.pc?.has(to + o)) to += o;
      if (to !== from) ev = "slide";
    }
    cells[at] &= ~BOX; cells[to] |= BOX;
    return ev;
  }

  movePiece(s, c, cell, d, pusher) {
    const o = this.off[d], cells = s.cells, k = s.pieces.findIndex(([a, t]) => a === cell || a + t === cell), [a, t] = s.pieces[k];
    const own = [a, a + t], to = [a + o, a + t + o], fresh = to.filter(n => !own.includes(n)), others = s.pieces.filter((_, i) => i !== k);
    for (const n of fresh)
      if (!(this.fix[n] & FREE) || this.fix[n] & (GATE | ARCH) || cells[n] & (LOG | METAL | DEEP) || (cells[n] & BOX && n !== pusher) || c.pc.has(n)) return null;
    if (to.every(n => cells[n] & PIT)) { for (const n of to) cells[n] &= ~PIT; s.pieces = others; return "fall"; }
    for (const n of fresh) if (cells[n] & (PIT | OIL) || this.fix[n] & (PLATE | ICE | SWITCH)) return null;
    s.pieces = [...others, [a + o, t]].sort((p, q) => p[0] - q[0]);
    return "roll";
  }

  moveFused(s, c, cell, d) {
    const o = this.off[d], cells = s.cells, k = s.fused.findIndex(([a, t]) => a === cell || a + t === cell), others = s.fused.filter((_, i) => i !== k);
    let [a, t] = s.fused[k], ev = null;
    for (;;) {
      const own = [a, a + t], to = [a + o, a + t + o];
      if (own.includes(s.player)) break;  // nobody pushes the raft they stand on
      const bad = to.some(n => !own.includes(n) && (!this.base(c, n) || this.fix[n] & ARCH || cells[n] & (LOG | BOX | METAL | (ev ? PIT | DEEP : 0)) || c.pc?.has(n) || (c.lit && !ev && c.beam.has(n))));
      if (bad) break;
      for (const n of own) cells[n] &= ~BOX;
      if (!ev && to.every(n => cells[n] & (PIT | DEEP))) {
        ev = to.some(n => cells[n] & DEEP) ? "bridge" : "fill";
        for (const n of to) cells[n] &= ~(PIT | DEEP);
        s.fused = others; return ev;
      }
      for (const n of to) cells[n] |= BOX;
      ev = ev ? "slide" : "push"; a += o;
      if (!to.some(n => this.slick(s, n))) break;
    }
    if (ev) s.fused = [...others, [a, t]].sort((p, q) => p[0] - q[0]);
    return ev;
  }

  // One key press that is more than a step, from s.player facing d. Changes s; returns the event, or null when nothing happens.
  act(s, c, key, d) {
    const { fix, off, job } = this, cells = s.cells, o = off[d], n = s.player + o, n2 = n + o;
    if (key === "U") {
      if (!(fix[n] & WHEEL) || fix[s.player] & CHANNEL) return null;
      s.turned = !s.turned; return "turn";
    }
    if (key === "m") {
      let ev = null;
      if (c.pc?.has(n)) { ev = this.movePiece(s, c, n, d, -1); if (ev) s.player = n; return ev; }
      if (!(cells[n] & BOX) || !this.base(c, n) || this.wet(s, n)) return null;
      ev = c.fu?.has(n) ? this.moveFused(s, c, n, d) : this.moveCrate(s, c, n, d);
      if (ev && !(fix[n] & ARCH)) s.player = n;
      return ev;
    }
    if (key === "6" || key === "7") {
      const from = key === "6" ? n2 : n, to = key === "6" ? n : n2;
      if (!(cells[from] & METAL) || cells[to] & (BOX | METAL)) return null;
      if (key === "7" && fix[to] & BOULDER) { cells[from] &= ~METAL; s.smashed = true; return "smash"; }
      if (cells[to] & PIT) { cells[from] &= ~METAL; cells[to] &= ~PIT; return "fill"; }
      if (!this.base(c, to) || fix[to] & ARCH || cells[to] & (DEEP | LOG) || c.pc?.has(to)) return null;
      cells[from] &= ~METAL; cells[to] |= METAL;
      return key === "6" ? "pull" : "repel";
    }
    if (key === "8") {
      if (s.oil < 1 || !this.plain(s, c, n)) return null;
      cells[n] |= OIL; s.oil--; return "oil";
    }
    if (key === "9") {
      if (s.glue < 1 || !(cells[n] & BOX) || !(cells[n2] & BOX) || c.fu?.has(n) || c.fu?.has(n2) || (fix[n] | fix[n2]) & ARCH) return null;
      s.glue--; s.fused = [...s.fused, [Math.min(n, n2), Math.abs(o)]].sort((p, q) => p[0] - q[0]);
      return "glue";
    }
    if (s.gale < 1) return null;
    for (let at = n; ; at += o) {
      if (!(fix[at] & FREE) || fix[at] & (GATE | ARCH) || cells[at] & METAL || c.fu?.has(at) || c.pc?.has(at)) return null;
      if (!(cells[at] & (BOX | LOG))) continue;
      const to = at + o;
      if (at === n || fix[to] & (GATE | ARCH) || cells[to] & LOG || c.pc?.has(to)) return null;
      if (cells[at] & BOX) { if (!this.moveCrate(s, c, at, d)) return null; }
      else { if (!this.plain(s, c, to)) return null; cells[at] &= ~LOG; cells[to] |= LOG; }
      s.gale--; return "gust";
    }
  }

  key(s, min) {
    let k = String.fromCharCode(min + 1, s.glue + 8 * s.gale + 64 * s.oil + (s.smashed ? 4096 : 0) + (s.turned ? 8192 : 0));
    for (let c = 0; c < s.cells.length; c++) if (s.cells[c]) k += String.fromCharCode(c | s.cells[c] << 8);
    for (const [a, t] of s.fused) k += String.fromCharCode(a, t, 1);
    for (const [a, t] of s.pieces) k += String.fromCharCode(a, t, 2);
    return k;
  }

  goal(s, seen) {
    const j = this.job;
    return (!j.solve || this.solved(s)) && (!j.smash || s.smashed) && (j.reach ?? []).every(([x, y]) => seen[y * this.W + x]);
  }

  solve() {
    const { job, W, off } = this, out = { id: job.id, solved: false, limit: false, states: 0, actions: 0, path: null, final: null, events: null };
    const tools = (job.magnet ? "6" : "") + (job.repulsor ? "7" : "") + (job.oil ? "8" : "") + (job.glue ? "9" : "") + (job.gale ? "0" : "");
    const first = this.start, nodes = [{ s: first, from: -1, cost: 0, cell: 0, key: "", d: -1 }], known = new Set([this.key(first, this.flood(first).min)]);
    const open = new Heap(); open.push(0, 0, 0);
    const add = (t, from, cell, key, d) => {
      const h = this.bound(t); if (h < 0) return;
      const id = this.key(t, this.flood(t).min); if (known.has(id)) return;
      known.add(id); const cost = nodes[from].cost + 1;
      open.push(nodes.length, cost + job.weight * h, h); nodes.push({ s: t, from, cost, cell, key, d });
    };
    while (open.a.length) {
      const i = open.pop(), node = nodes[i], s = node.s, c = this.context(s), seen = this.flood(s, c);
      if (this.goal(s, seen)) { this.trace(out, nodes, i); break; }
      if (nodes.length > job.max) { out.limit = true; break; }
      for (let cell = W; cell < s.cells.length - W; cell++) if (seen[cell]) for (let d = 0; d < 4; d++) {
        const n = cell + off[d];
        if (s.cells[n] & BOX || c.pc?.has(n)) { const t = this.copy(s, cell); if (this.act(t, c, "m", d)) add(t, i, cell, "m", d); }
        if (this.fix[n] & WHEEL) { const t = this.copy(s, cell); if (this.act(t, c, "U", d)) add(t, i, cell, "U", d); }
        // the player can face d here if something stops the step, after walking in from behind, or if already facing it
        if (!tools || (this.walk(s, c, n) && !seen[cell - off[d]] && !(cell === s.player && node.d === d))) continue;
        for (const k of tools) { const t = this.copy(s, cell); if (this.act(t, c, k, d)) add(t, i, cell, k, d); }
      }
    }
    out.states = nodes.length;
    return out;
  }

  // Shortest key presses from one cell to another, ending with the wanted facing (need -1: any).
  walkTo(s, facing, to, need) {
    const c = this.context(s), start = s.player * 4 + facing, prev = new Map([[start, null]]), q = [start];
    for (let i = 0; i < q.length; i++) {
      const p = q[i] >> 2, f = q[i] & 3;
      if (p === to && (need < 0 || f === need)) {
        let keys = ""; for (let at = q[i]; prev.get(at) !== null; at = prev.get(at)) keys = DIRS[at & 3] + keys;
        return [keys, f];
      }
      for (let d = 0; d < 4; d++) {
        const n = p + this.off[d]; let nx = p * 4 + d;
        if (this.walk(s, c, n)) nx = n * 4 + d;
        else if (!(this.fix[n] & INSIDE) || this.act(this.copy(s, p), c, "m", d)) continue;  // no door steps, no stray pushes
        if (!prev.has(nx)) { prev.set(nx, q[i]); q.push(nx); }
      }
    }
    throw new Error(`${this.job.id}: no walk to cell ${to % this.W},${(to / this.W) | 0} facing ${need}`);
  }

  trace(out, nodes, i) {
    const chain = []; for (let k = i; k > 0; k = nodes[k].from) chain.unshift(nodes[k]);
    let s = this.copy(this.start, this.start.player), facing = 3, path = "", keys, last = -1; out.events = {}; out.switches = 0;
    for (const { cell, key, d } of chain) {
      out.turns ??= 0; if (key === "U") out.turns++;
      [keys, facing] = this.walkTo(s, facing, cell, key === "m" ? -1 : d); path += keys; s.player = cell;
      const ev = this.act(s, this.context(s), key, d); out.events[ev] = (out.events[ev] ?? 0) + 1; out.actions++;
      if (cell + this.off[d] !== last) out.switches++;
      path += key === "m" ? DIRS[d] : key; facing = d; last = cell + 2 * this.off[d];
      if (this.job.hold && this.held(s)) break;
    }
    if (this.job.reach && !this.job.hold) { const [x, y] = this.job.reach[0]; [keys] = this.walkTo(s, facing, y * this.W + x, -1); path += keys; s.player = y * this.W + x; }
    out.path = path; out.solved = true; out.turned = s.turned; out.final = this.show(s);
  }

  show(s) {
    const pc = new Set(s.pieces.flatMap(([a, t]) => [a, a + t])), { fix } = this;
    return this.job.rows.map((row, y) => [...row].map((ch, x) => {
      const c = y * this.W + x, v = s.cells[c];
      if (c === s.player) return "@";
      if (v & METAL) return "m";
      const water = fix[c] & POOL ? "~G" : fix[c] & CHANNEL ? (this.wet(s, c) ? "wE" : "uF") : "";
      if (water) return water[v & BOX ? 1 : 0];
      if (v & BOX) return fix[c] & ARCH ? "a" : fix[c] & PLATE ? "P" : fix[c] & SWITCH ? "S" : "b";
      if (pc.has(c)) return "T";
      if (v & LOG) return "L";
      if (v & OIL) return "i";
      if (fix[c] & ARCH) return "A";
      if ("bmTL@".includes(ch)) return ".";
      if (ch === "P") return "p";
      if (ch === "S" || ch === "M") return "s";
      if (ch === "h") return v & PIT ? "h" : ".";
      if (ch === "D") return v & DEEP ? "D" : "j";
      return ch;
    }).join(""));
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url) && process.argv[2] === "solve") {
  const jobs = JSON.parse(readFileSync(0, "utf8"));
  process.stdout.write(JSON.stringify(jobs.map(j => new Room(j).solve())));
}
