// Fast search over one room's crate puzzle. It follows the rules of zone.gd (the game is the authority; the
// selftest replays every solution found here through the game). A search node is the crates plus the area the
// player can walk, so walking costs nothing and a solution is shortest in actions (pushes and tool uses).
//
// Path letters: N S W E are key presses (a press into something solid only turns the player), and digits are the
// tool keys of the game: 6 Magnet Glove, 7 Repulsor Badge, 8 Oil Dispenser, 9 Glue Pot, 0 Gale Rune.

public struct B256 : IEquatable<B256>
{
    public ulong A, B, C, D;
    public bool Get(int i) => i >= 0 && ((i < 128 ? (i < 64 ? A : B) : (i < 192 ? C : D)) >> (i & 63) & 1) != 0;
    public void Set(int i)
    {
        ulong m = 1UL << (i & 63);
        if (i < 64) A |= m; else if (i < 128) B |= m; else if (i < 192) C |= m; else D |= m;
    }
    public void Clr(int i)
    {
        ulong m = ~(1UL << (i & 63));
        if (i < 64) A &= m; else if (i < 128) B &= m; else if (i < 192) C &= m; else D &= m;
    }
    public bool Any(in B256 o) => ((A & o.A) | (B & o.B) | (C & o.C) | (D & o.D)) != 0;
    public bool Contains(in B256 o) => (o.A & ~A) == 0 && (o.B & ~B) == 0 && (o.C & ~C) == 0 && (o.D & ~D) == 0;
    public int Count() => System.Numerics.BitOperations.PopCount(A) + System.Numerics.BitOperations.PopCount(B)
        + System.Numerics.BitOperations.PopCount(C) + System.Numerics.BitOperations.PopCount(D);
    public bool Equals(B256 o) => A == o.A && B == o.B && C == o.C && D == o.D;
    public IEnumerable<int> Cells() { for (int i = 0; i < 256; i++) if (Get(i)) yield return i; }
}

public class Job
{
    public string id { get; set; }
    public string[] rows { get; set; }
    public int[] spawn { get; set; }
    public System.Text.Json.JsonElement[][] pieces { get; set; }
    public int glue { get; set; }
    public int gale { get; set; }
    public int oil { get; set; }
    public bool magnet { get; set; }
    public bool repulsor { get; set; }
    // goal: "solve" (every plate holds a crate), "smash" (a metal crate broke a boulder), and cells the player must
    // be able to walk to, at the same time
    public bool solve { get; set; } = true;
    public bool smash { get; set; }
    public bool hold { get; set; }      // stop the solution as soon as a crate sits on every switch
    public int[][] reach { get; set; }
    public int max { get; set; } = 3000000;
    public int weight { get; set; } = 1;  // 1 gives the fewest actions; more is faster but the solution may be longer
}

public class Result
{
    public string id { get; set; }
    public bool solved { get; set; }
    public bool limit { get; set; }     // the search gave up, so "not solved" proves nothing
    public int states { get; set; }
    public int actions { get; set; }
    public int moves { get; set; }
    public int switches { get; set; }   // how often the solution changes to another crate
    public string path { get; set; }
    public string[] final { get; set; } // the room after the solution
    public Dictionary<string, int> events { get; set; }
}

public struct State
{
    public B256 Box, Metal, Pits, Deep, Logs, Oil;
    public ushort[] Fused;  // anchor | 0x100 for vertical
    public ushort[] Pieces;
    public byte Glue, Gale, OilN;
    public bool Smashed;
    public int Player;
}

public class Room
{
    public int W, H, Spawn;
    public int[] Off = new int[4];
    public const string Dirs = "NSWE";
    public B256 Interior, Wall, Plates, Switches, Ice, Arch, Gates, Beam0, Boulder, Free;
    public List<(int cell, int dir)> Emit = new();
    public State Start;
    public Job J;
    int nPlates;
    B256 live;
    bool prune;
    readonly int[] stack = new int[256];

    static readonly ushort[] None = Array.Empty<ushort>();

    public Room(Job j)
    {
        J = j; H = j.rows.Length; W = j.rows[0].Length;
        Off[0] = -W; Off[1] = W; Off[2] = -1; Off[3] = 1;
        var s = new State { Fused = None, Pieces = None, Glue = (byte)j.glue, Gale = (byte)j.gale, OilN = (byte)j.oil };
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++)
        {
            int c = y * W + x; char ch = j.rows[y][x];
            if (ch == 'o') Boulder.Set(c);
            if (x == 0 || y == 0 || x == W - 1 || y == H - 1) continue;
            Interior.Set(c);
            bool free = true;
            switch (ch)
            {
                case '.': case '@': case 'T': break;
                case 'b': s.Box.Set(c); break;
                case 'B' when false: break;
                case 'm': s.Metal.Set(c); break;
                case 'p': Plates.Set(c); break;
                case 'P': Plates.Set(c); s.Box.Set(c); break;      // a crate that starts on a plate (generator only)
                case 's': Switches.Set(c); break;
                case 'S': Switches.Set(c); s.Box.Set(c); break;    // a crate on a switch
                case 'M': Switches.Set(c); s.Metal.Set(c); break;  // a crate that cannot move, on a switch
                case 'i': Ice.Set(c); break;
                case 'h': s.Pits.Set(c); break;
                case 'D': s.Deep.Set(c); break;
                case 'L': s.Logs.Set(c); break;
                case 'a': Arch.Set(c); s.Box.Set(c); break;
                case 'g': Gates.Set(c); break;
                case 'z': free = false; Emit.Add((c, 0)); break;
                default: free = false; if (ch == '#') Wall.Set(c); break;
            }
            if (free) Free.Set(c);
        }
        for (int e = 0; e < Emit.Count; e++)
        {
            int c = Emit[e].cell, n = 0, dir = -1;
            for (int d = 0; d < 4; d++) { int o = c + Off[d]; if (!Interior.Get(o) || Wall.Get(o)) { n++; dir = d; } }
            if (n != 1) throw new Exception($"{j.id}: laser at {c % W},{c / W} needs exactly one wall side, has {n}");
            Emit[e] = (c, dir ^ 1);
        }
        if (j.pieces != null && j.pieces.Length > 0)
            s.Pieces = j.pieces.Select(p => (ushort)(p[1].GetInt32() * W + p[0].GetInt32() | (p[2].GetString() == "V" ? 0x100 : 0))).OrderBy(p => p).ToArray();
        Spawn = j.spawn[1] * W + j.spawn[0];
        s.Player = Spawn;
        Start = s;
        nPlates = Plates.Count();
        prune = j.solve && j.glue == 0 && !(j.magnet || j.repulsor);
        if (prune) FindLive();
    }

    // Cells from which a lone crate could ever get to a plate (a generous reading, so nothing winnable is dropped).
    void FindLive()
    {
        var to = new List<int>[W * H];
        for (int c = 0; c < W * H; c++) to[c] = new List<int>();
        for (int c = 0; c < W * H; c++)
        {
            if (!Free.Get(c)) continue;
            for (int d = 0; d < 4; d++)
            {
                int behind = c - Off[d], n = c + Off[d];
                if (J.gale == 0 && !Free.Get(behind)) continue;
                if (!Free.Get(n) || Start.Deep.Get(n)) continue;
                to[n].Add(c);
                while (J.oil > 0 || Ice.Get(n)) { n += Off[d]; if (!Free.Get(n) || Start.Deep.Get(n)) break; to[n].Add(c); }
            }
        }
        foreach (int p in Plates.Cells())
        {
            var dist = new int[W * H]; Array.Fill(dist, 999); dist[p] = 0; live.Set(p);
            var q = new Queue<int>(); q.Enqueue(p);
            while (q.Count > 0) { int n = q.Dequeue(); foreach (int c in to[n]) if (dist[c] == 999) { dist[c] = dist[n] + 1; live.Set(c); q.Enqueue(c); } }
            plateDist.Add(dist);
        }
    }

    readonly List<int[]> plateDist = new();
    // Pushes still needed at least: every plate needs a crate that gets there.
    int Bound(in State s)
    {
        int sum = 0;
        foreach (var dist in plateDist)
        {
            int best = 999;
            for (int part = 0; part < 4; part++)
            {
                ulong v = part == 0 ? s.Box.A : part == 1 ? s.Box.B : part == 2 ? s.Box.C : s.Box.D;
                while (v != 0) { int c = part * 64 + System.Numerics.BitOperations.TrailingZeroCount(v); v &= v - 1; if (dist[c] < best) best = dist[c]; }
            }
            sum += best;
        }
        return sum;
    }

    public bool Dead(in State s)
    {
        if (!prune) return false;
        var b = s.Box; b.A &= live.A; b.B &= live.B; b.C &= live.C; b.D &= live.D;
        return b.Count() + s.Metal.Count() < nPlates;
    }

    static int Second(int f, int w) => (f & 0xff) + ((f & 0x100) != 0 ? w : 1);
    B256 Cover(ushort[] list) { B256 m = default; foreach (var f in list) { m.Set(f & 0xff); m.Set(Second(f, W)); } return m; }

    public bool Solved(in State s)
    {
        if (nPlates == 0) return false;
        var all = s.Box; all.A |= s.Metal.A; all.B |= s.Metal.B; all.C |= s.Metal.C; all.D |= s.Metal.D;
        return all.Contains(Plates);
    }

    // context that does not change while the player walks
    struct Ctx { public bool Open, Lit; public B256 Beam, Pc, Fu; }

    Ctx MakeCtx(in State s)
    {
        var c = new Ctx { Open = Solved(s) };
        if (s.Pieces.Length > 0) c.Pc = Cover(s.Pieces);
        if (s.Fused.Length > 0) c.Fu = Cover(s.Fused);
        c.Lit = Emit.Count > 0 && !Switches.Any(s.Box) && !Switches.Any(s.Metal);
        if (c.Lit)
            foreach (var (cell, dir) in Emit)
            {
                int n = cell + Off[dir];
                while (Free.Get(n) && !(Gates.Get(n) && !c.Open) && !s.Deep.Get(n) && !Arch.Get(n)) { c.Beam.Set(n); n += Off[dir]; }
            }
        return c;
    }

    bool Base(in Ctx c, int n) => Free.Get(n) && (c.Open || !Gates.Get(n));                    // not solid
    bool Walk(in State s, in Ctx c, int n) => Base(c, n) && !Arch.Get(n) && !s.Box.Get(n) && !s.Metal.Get(n)
        && !s.Pits.Get(n) && !s.Deep.Get(n) && !s.Logs.Get(n) && !c.Pc.Get(n);

    public B256 Flood(in State s, out int min)
    {
        var c = MakeCtx(s);
        return Flood(s, c, out min);
    }

    B256 Flood(in State s, in Ctx c, out int min)
    {
        B256 seen = default; int sp = 0; min = s.Player;
        seen.Set(s.Player); stack[sp++] = s.Player;
        while (sp > 0)
        {
            int p = stack[--sp]; if (p < min) min = p;
            for (int d = 0; d < 4; d++) { int n = p + Off[d]; if (!seen.Get(n) && Walk(s, c, n)) { seen.Set(n); stack[sp++] = n; } }
        }
        return seen;
    }

    int Slide(in State s, in Ctx c, int n, int off)
    {
        while (Ice.Get(n) || s.Oil.Get(n))
        {
            int m = n + off;
            if (!Base(c, m) || Arch.Get(m) || s.Pits.Get(m) || s.Deep.Get(m) || s.Logs.Get(m) || c.Pc.Get(m) || s.Box.Get(m) || s.Metal.Get(m)) break;
            n = m;
        }
        return n;
    }

    // Moves a lone wooden crate from `at` one step. The caller places the player. Returns null when it is blocked.
    string MoveCrate(ref State s, in Ctx c, int at, int d)
    {
        int off = Off[d], to = at + off;
        if (!Base(c, to) || s.Box.Get(to) || s.Metal.Get(to)) return null;
        if (c.Lit && c.Beam.Get(to)) return null;
        string ev = Emit.Count > 0 && !c.Lit && WouldBeam(s, c, to) ? "beam_pass" : "push";
        if (s.Deep.Get(to)) { s.Box.Clr(at); return "lost"; }
        if (s.Pits.Get(to)) { s.Box.Clr(at); s.Pits.Clr(to); return "fill"; }
        if (c.Pc.Get(to))
        {
            string r = MovePiece(ref s, c, to, d, at);
            if (r == null) return null;
            s.Box.Clr(at); s.Box.Set(to); return r;
        }
        if (s.Logs.Get(to))
        {
            int far = to + off;
            if (d < 2 || !Plain(s, c, far)) return null;
            s.Logs.Clr(to); s.Logs.Set(far); s.Box.Clr(at); s.Box.Set(to); return "roll";
        }
        s.Box.Clr(at);
        int end = Slide(s, c, to, off);
        s.Box.Set(end);
        return end != to ? "slide" : ev;
    }

    bool WouldBeam(in State s, in Ctx c, int to)
    {
        foreach (var (cell, dir) in Emit) { int n = cell + Off[dir]; while (Free.Get(n) && !(Gates.Get(n) && !c.Open)) { if (n == to) return true; n += Off[dir]; } }
        return false;
    }

    bool Plain(in State s, in Ctx c, int n) => Free.Get(n) && !Gates.Get(n) && !Arch.Get(n) && !Plates.Get(n) && !Switches.Get(n)
        && !Ice.Get(n) && !s.Oil.Get(n) && !s.Pits.Get(n) && !s.Deep.Get(n) && !s.Logs.Get(n) && !c.Pc.Get(n) && !s.Box.Get(n) && !s.Metal.Get(n);

    string MovePiece(ref State s, in Ctx c, int cell, int d, int pusher)
    {
        int off = Off[d], k = Array.FindIndex(s.Pieces, p => (p & 0xff) == cell || Second(p, W) == cell);
        int a = s.Pieces[k] & 0xff, b = Second(s.Pieces[k], W), na = a + off, nb = b + off;
        bool fa = na != a && na != b, fb = nb != a && nb != b;
        foreach (var (n, fresh) in new[] { (na, fa), (nb, fb) })
        {
            if (!fresh) continue;
            if (!Free.Get(n) || Gates.Get(n) || Arch.Get(n) || s.Logs.Get(n) || (n != pusher && s.Box.Get(n)) || s.Metal.Get(n) || c.Pc.Get(n) || s.Deep.Get(n)) return null;
        }
        if (s.Pits.Get(na) && s.Pits.Get(nb))
        {
            s.Pits.Clr(na); s.Pits.Clr(nb);
            s.Pieces = s.Pieces.Where((_, i) => i != k).ToArray();
            return "fall";
        }
        foreach (var (n, fresh) in new[] { (na, fa), (nb, fb) })
            if (fresh && (s.Pits.Get(n) || Plates.Get(n) || Ice.Get(n) || s.Oil.Get(n) || Switches.Get(n))) return null;
        var np = (ushort[])s.Pieces.Clone(); np[k] = (ushort)(na | (s.Pieces[k] & 0x100)); Array.Sort(np);
        s.Pieces = np;
        return "roll";
    }

    string MoveFused(ref State s, in Ctx c, int cell, int d)
    {
        int off = Off[d], k = Array.FindIndex(s.Fused, p => (p & 0xff) == cell || Second(p, W) == cell);
        int vert = s.Fused[k] & 0x100, a = s.Fused[k] & 0xff, b = Second(s.Fused[k], W);
        bool first = true; string ev = "push";
        while (true)
        {
            int na = a + off, nb = b + off;
            foreach (int n in new[] { na, nb })
            {
                if (n == a || n == b) continue;
                bool bad = !Base(c, n) || Arch.Get(n) || s.Logs.Get(n) || c.Pc.Get(n) || s.Box.Get(n) || s.Metal.Get(n) || (c.Lit && first && c.Beam.Get(n));
                if (!first) bad |= s.Pits.Get(n) || s.Deep.Get(n);
                if (bad) return first ? null : ev;
            }
            s.Box.Clr(a); s.Box.Clr(b);
            bool ga = s.Pits.Get(na) || s.Deep.Get(na), gb = s.Pits.Get(nb) || s.Deep.Get(nb);
            if (first && ga && gb)
            {
                ev = s.Deep.Get(na) || s.Deep.Get(nb) ? "bridge" : "fill";
                s.Pits.Clr(na); s.Pits.Clr(nb); s.Deep.Clr(na); s.Deep.Clr(nb);
                s.Fused = s.Fused.Where((_, i) => i != k).ToArray();
                return ev;
            }
            a = na; b = nb; s.Box.Set(a); s.Box.Set(b);
            var nf = (ushort[])s.Fused.Clone(); nf[k] = (ushort)(a | vert); s.Fused = nf;
            first = false;
            if (!(Ice.Get(a) || s.Oil.Get(a) || Ice.Get(b) || s.Oil.Get(b))) { Array.Sort(s.Fused); return ev; }
            ev = "slide";
        }
    }

    // One key press that is not plain walking. s.Player must stand at the cell. Returns the event, or null when nothing happens.
    public string Act(ref State s, in B256 _, char key, int d)
    {
        var c = MakeCtx(s);
        int p = s.Player, off = Off[d], n = p + off, n2 = n + off;
        switch (key)
        {
            case 'm':
                if (!Interior.Get(n)) return null;
                if (c.Pc.Get(n)) { var r = MovePiece(ref s, c, n, d, -1); if (r != null) s.Player = n; return r; }
                if (!s.Box.Get(n) || !Base(c, n)) return null;
                var e = c.Fu.Get(n) ? MoveFused(ref s, c, n, d) : MoveCrate(ref s, c, n, d);
                if (e != null && !Arch.Get(n)) s.Player = n;
                return e;
            case '6':
                if (!J.magnet || !s.Metal.Get(n2)) return null;
                return Lode(ref s, c, n2, n, false);
            case '7':
                if (!J.repulsor || !s.Metal.Get(n)) return null;
                return Lode(ref s, c, n, n2, true);
            case '8':
                if (s.OilN < 1 || !(Free.Get(n) && Plain(s, c, n))) return null;
                s.Oil.Set(n); s.OilN--; return "oil";
            case '9':
                if (s.Glue < 1 || !s.Box.Get(n) || !s.Box.Get(n2) || c.Fu.Get(n) || c.Fu.Get(n2)) return null;
                if (Arch.Get(n) || Arch.Get(n2)) return null;
                s.Glue--;
                s.Fused = s.Fused.Append((ushort)(Math.Min(n, n2) | (d < 2 ? 0x100 : 0))).OrderBy(x => x).ToArray();
                return "glue";
            case '0':
                if (s.Gale < 1) return null;
                for (int k = 1, at = n; ; k++, at += off)
                {
                    if (!Interior.Get(at) || !Free.Get(at) || Gates.Get(at) || Arch.Get(at) || s.Metal.Get(at) || c.Fu.Get(at) || c.Pc.Get(at)) return null;
                    if (s.Box.Get(at))
                    {
                        if (k < 2) return null;
                        int to = at + off;
                        if (!Interior.Get(to) || Gates.Get(to) || Arch.Get(to) || s.Logs.Get(to) || c.Pc.Get(to)) return null;
                        if (MoveCrate(ref s, c, at, d) == null) return null;
                        s.Gale--; return "gust";
                    }
                    if (s.Logs.Get(at))
                    {
                        if (k < 2 || !Plain(s, c, at + off)) return null;
                        s.Logs.Clr(at); s.Logs.Set(at + off); s.Gale--; return "gust";
                    }
                }
        }
        return null;
    }

    string Lode(ref State s, in Ctx c, int from, int to, bool repulse)
    {
        if (s.Box.Get(to) || s.Metal.Get(to)) return null;
        if (repulse && Boulder.Get(to)) { s.Metal.Clr(from); s.Smashed = true; return "smash"; }
        if (s.Pits.Get(to)) { s.Metal.Clr(from); s.Pits.Clr(to); return "fill"; }
        if (!Base(c, to) || Arch.Get(to) || s.Deep.Get(to) || s.Logs.Get(to) || c.Pc.Get(to)) return null;
        s.Metal.Clr(from); s.Metal.Set(to); return repulse ? "repel" : "pull";
    }

    // ---- search ----

    static (ulong, ulong) Hash(byte[] k, int n)
    {
        var h = System.IO.Hashing128.Of(k, n);
        return h;
    }

    readonly byte[] kb = new byte[512];
    static int Put(byte[] b, int n, in B256 m)
    {
        for (int part = 0; part < 4; part++)
        {
            ulong v = part == 0 ? m.A : part == 1 ? m.B : part == 2 ? m.C : m.D;
            while (v != 0) { b[n++] = (byte)(part * 64 + System.Numerics.BitOperations.TrailingZeroCount(v)); v &= v - 1; }
        }
        b[n++] = 255;
        return n;
    }

    (ulong, ulong) Key(in State s, int min)
    {
        int n = 0; kb[n++] = (byte)min; kb[n++] = s.Glue; kb[n++] = s.Gale; kb[n++] = s.OilN; kb[n++] = s.Smashed ? (byte)1 : (byte)0;
        n = Put(kb, n, s.Box); n = Put(kb, n, s.Metal); n = Put(kb, n, s.Pits); n = Put(kb, n, s.Deep); n = Put(kb, n, s.Logs); n = Put(kb, n, s.Oil);
        foreach (var f in s.Fused) { kb[n++] = (byte)f; kb[n++] = (byte)(f >> 8); }
        kb[n++] = 254;
        foreach (var f in s.Pieces) { kb[n++] = (byte)f; kb[n++] = (byte)(f >> 8); }
        return Hash(kb, n);
    }

    public bool Goal(in State s, in B256 region)
    {
        if (J.solve && !Solved(s)) return false;
        if (J.smash && !s.Smashed) return false;
        if (J.reach != null) foreach (var r in J.reach) if (!region.Get(r[1] * W + r[0])) return false;
        return true;
    }

    // from: a node, the cell the player walks to, the key and direction used there
    readonly struct Link { public readonly int From; public readonly byte Cell, Dir; public readonly char Key; public Link(int f, int c, char k, int d) { From = f; Cell = (byte)c; Key = k; Dir = (byte)d; } }

    public Result Solve()
    {
        var seen = new HashSet<(ulong, ulong)>();
        var nodes = new List<State>(); var links = new List<Link>();
        string tools = (J.magnet ? "6" : "") + (J.repulsor ? "7" : "") + (J.oil > 0 ? "8" : "") + (J.glue > 0 ? "9" : "") + (J.gale > 0 ? "0" : "");
        Flood(Start, out int m0);
        seen.Add(Key(Start, m0)); nodes.Add(Start); links.Add(new Link(-1, 0, ' ', 0));
        var res = new Result { id = J.id };
        var open = new PriorityQueue<int, (int, int)>(); var cost = new List<int> { 0 };
        open.Enqueue(0, (0, 0));
        while (open.Count > 0)
        {
            int i = open.Dequeue();
            var s = nodes[i];
            var ctx = MakeCtx(s);
            var region = Flood(s, ctx, out _);
            if (Goal(s, region)) { Trace(res, nodes, links, i); res.states = nodes.Count; return res; }
            if (nodes.Count > J.max) { res.limit = true; break; }
            for (int cell = W; cell < W * H - W; cell++)
            {
                if (!region.Get(cell)) continue;
                for (int d = 0; d < 4; d++)
                {
                    int n = cell + Off[d];
                    if (s.Box.Get(n) || ctx.Pc.Get(n))
                    {
                        var t = s; t.Player = cell;
                        if (Act(ref t, region, 'm', d) != null) Add(t, i, cell, 'm', d);
                    }
                    if (tools.Length == 0) continue;
                    // the player can face d here if something solid stops the step, or after walking in from behind
                    if (Walk(s, ctx, n) && !region.Get(cell - Off[d]) && !(cell == s.Player && i > 0 && links[i].Dir == d)) continue;
                    foreach (char k in tools)
                    {
                        var t = s; t.Player = cell;
                        if (Act(ref t, region, k, d) != null) Add(t, i, cell, k, d);
                    }
                }
            }
        }
        res.states = nodes.Count;
        return res;

        void Add(in State t, int from, int cell, char k, int d)
        {
            if (Dead(t)) return;
            Flood(t, out int min);
            if (seen.Add(Key(t, min))) { int g = cost[from] + 1, h = Bound(t); open.Enqueue(nodes.Count, (g + J.weight * h, h)); cost.Add(g); nodes.Add(t); links.Add(new Link(from, cell, k, d)); }
        }
    }

    // Shortest walk between two cells for a state, with the wanted facing at the end when a tool is used there.
    string WalkTo(in State s, int from, int facing, int to, int need, out int endFacing)
    {
        var ctx = MakeCtx(s);
        var prev = new Dictionary<(int, int), ((int, int), char)>();
        var q = new Queue<(int, int)>(); var st = (from, facing); q.Enqueue(st); prev[st] = (st, ' ');
        while (q.Count > 0)
        {
            var cur = q.Dequeue(); var (p, f) = cur;
            if (p == to && (need < 0 || f == need))
            {
                var sb = new System.Text.StringBuilder(); endFacing = f;
                while (prev[cur].Item2 != ' ') { sb.Insert(0, prev[cur].Item2); cur = prev[cur].Item1; }
                return sb.ToString();
            }
            for (int d = 0; d < 4; d++)
            {
                int n = p + Off[d]; (int, int) nx;
                if (Walk(s, ctx, n)) nx = (n, d);
                else { var t = s; t.Player = p; if (Act(ref t, default, 'm', d) != null) continue; if (!Interior.Get(n) && (J.reach != null)) { } nx = (p, d); }
                if (prev.ContainsKey(nx)) continue;
                prev[nx] = (cur, Dirs[d]); q.Enqueue(nx);
            }
        }
        throw new Exception($"{J.id}: no walk from {from % W},{from / W} to {to % W},{to / W} facing {need}");
    }

    void Trace(Result res, List<State> nodes, List<Link> links, int i)
    {
        var chain = new List<int>(); for (int k = i; k > 0; k = links[k].From) chain.Add(k); chain.Reverse();
        var sb = new System.Text.StringBuilder(); res.events = new();
        var s = Start; int facing = 3; int last = -1;
        foreach (int k in chain)
        {
            var l = links[k];
            sb.Append(WalkTo(s, s.Player, facing, l.Cell, l.Key == 'm' ? -1 : l.Dir, out facing));
            s.Player = l.Cell;
            int target = l.Cell + Off[l.Dir]; if (target != last) res.switches++;
            string ev = Act(ref s, default, l.Key, l.Dir);
            res.events[ev] = res.events.GetValueOrDefault(ev) + 1;
            sb.Append(l.Key == 'm' ? Dirs[l.Dir] : l.Key); facing = l.Dir; last = target + Off[l.Dir];
            if (J.hold && s.Box.Contains(Switches)) break;
        }
        if (J.reach != null) foreach (var r in J.reach.Take(1)) { sb.Append(WalkTo(s, s.Player, facing, r[1] * W + r[0], -1, out facing)); s.Player = r[1] * W + r[0]; }
        res.path = sb.ToString(); res.moves = res.path.Length; res.actions = chain.Count; res.solved = true;
        res.final = Show(s);
    }

    public string[] Show(State s)
    {
        var pc = Cover(s.Pieces);
        return Enumerable.Range(0, H).Select(y => new string(Enumerable.Range(0, W).Select(x =>
        {
            int c = y * W + x; char ch = J.rows[y][x];
            if (c == s.Player) return '@';
            if (s.Metal.Get(c)) return 'm';
            if (s.Box.Get(c)) return Plates.Get(c) ? 'P' : Switches.Get(c) ? 'S' : 'b';
            if (pc.Get(c)) return 'T';
            if (s.Logs.Get(c)) return 'L';
            if (s.Oil.Get(c)) return 'i';
            if (ch is 'b' or 'm' or 'T' or 'L' or 'a' or '@') return '.';
            if (ch == 'P') return 'p';
            if (ch is 'S' or 'M') return 's';
            if (ch == 'h') return s.Pits.Get(c) ? 'h' : '.';
            if (ch == 'D') return s.Deep.Get(c) ? 'D' : 'j';
            return ch;
        }).ToArray())).ToArray();
    }

    // Cells a crate could ever be pushed to (generous), used to warn about crates on door steps.
    public bool[] CrateCells()
    {
        var hit = new bool[W * H]; var q = new Queue<int>();
        foreach (int c in Start.Box.Cells()) { hit[c] = true; q.Enqueue(c); }
        while (q.Count > 0)
        {
            int c = q.Dequeue();
            for (int d = 0; d < 4; d++) { int n = c + Off[d]; if (Free.Get(c - Off[d]) && Free.Get(n) && !hit[n]) { hit[n] = true; q.Enqueue(n); } }
        }
        return hit;
    }
}
