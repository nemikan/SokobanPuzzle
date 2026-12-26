using System.Text.Json;

// Fills the numbered zones of a template with crates, plates and walls, and climbs toward deeper puzzles.
public class Put { public string ch { get; set; } public string zone { get; set; } public int n { get; set; } }
public class Spec
{
    public Job job { get; set; }              // rows hold digits for zone cells
    public Put[] put { get; set; }
    public int[][] before { get; set; }       // cells the player can walk to from the start
    public int[][] after { get; set; }        // and after the solution
    public Job[] fail { get; set; }           // same room with these settings must have no solution (rows are filled in)
    public string[] drop { get; set; }        // each string: these characters turned into floor (or wall if it starts with '#') must have no solution
    public int max_actions { get; set; } = 40;
    public int seconds { get; set; } = 60;
    public int seed { get; set; } = 1;
    public string[] init { get; set; }        // a filled-in room to start climbing from
    public bool json { get; set; }
    public int show { get; set; } = 3;
}

static class Generator
{
    public static void Run(string text)
    {
        var sp = JsonSerializer.Deserialize<Spec>(text);
        var t = sp.job.rows; int W = t[0].Length;
        var zones = new Dictionary<char, List<int>>();
        for (int y = 0; y < t.Length; y++) for (int x = 0; x < W; x++) if (char.IsDigit(t[y][x])) { if (!zones.TryGetValue(t[y][x], out var l)) zones[t[y][x]] = l = new(); l.Add(y * W + x); }
        var slots = sp.put.SelectMany(p => Enumerable.Repeat(p, p.n)).ToArray();
        var until = DateTime.UtcNow.AddSeconds(sp.seconds);
        var best = new List<(double score, Result r, string[] rows)>(); int tried = 0, ok = 0;
        // a few low-priority threads, so the computer stays responsive
        Parallel.For(0, 4, new ParallelOptions { MaxDegreeOfParallelism = 4 }, w => { var rng = new Random(sp.seed * 100 + w); while (DateTime.UtcNow < until)
        {
            var cur = new int[slots.Length]; double cs = -1; int stale = 0; (double, Result, string[]) top = default;
            for (int i = 0; i < cur.Length; i++) cur[i] = Pick(rng, slots[i], cur, i);
            if (sp.init != null)
            {
                var used = new HashSet<int>();
                for (int i = 0; i < cur.Length; i++)
                    foreach (char z in slots[i].zone)
                        if (zones[z].FirstOrDefault(c => !used.Contains(c) && sp.init[c / W][c % W] == slots[i].ch[0], -1) is int c0 && c0 >= 0) { cur[i] = c0; used.Add(c0); break; }
                var r0 = Fill(cur); var (s0, q0) = Score(r0, -1); if (s0 > 0) { cs = s0; top = (s0, q0, r0); }
                if (w == 0 && best.Count == 0) Console.WriteLine($"start: score {s0:0.0} actions {q0?.actions} moves {q0?.moves} states {q0?.states}");
            }
            while (stale < 250 && DateTime.UtcNow < until)
            {
                var nx = (int[])cur.Clone();
                for (int k = rng.Next(1, 4); k > 0; k--) { int i = rng.Next(nx.Length); nx[i] = Pick(rng, slots[i], nx, i); }
                var rows = Fill(nx); Interlocked.Increment(ref tried);
                var (score, r) = Score(rows, cs);
                if (score > cs || (score == cs && score > 0)) { if (score > cs) stale = 0; cs = score; cur = nx; top = (score, r, rows); Interlocked.Increment(ref ok); } else stale++;
            }
            if (top.Item3 != null && cs > 0) lock (best) best.Add(top);
        } });
        if (sp.json)
        {
            Console.WriteLine(JsonSerializer.Serialize(best.OrderByDescending(b => b.score).Take(sp.show).Select(b => new { b.score, b.r.actions, b.r.switches, b.r.states, b.r.events, b.rows })));
            return;
        }
        Console.WriteLine($"tried {tried}, improved {ok}, climbs {best.Count}");
        foreach (var (s, r, rows) in best.OrderByDescending(b => b.score).Take(sp.show))
            Console.WriteLine($"score {s:0.0} actions {r.actions} switches {r.switches} moves {r.moves} states {r.states} {JsonSerializer.Serialize(r.events)}\n{string.Join("\n", rows)}\n{r.path}\n");

        int Pick(Random rng, Put p, int[] taken, int self)
        {
            if (p.ch != "b" && p.ch != "p" && p.ch != "s" && p.ch != "z" && rng.Next(3) == 0) return -1;  // walls, ice and pits may be left out
            for (int k = 0; ; k++) { var z = zones[p.zone[rng.Next(p.zone.Length)]]; int c = z[rng.Next(z.Count)]; bool used = false; for (int i = 0; i < taken.Length; i++) if (i != self && taken[i] == c) used = true; if (!used || k > 200) return c; }
        }
        string[] Fill(int[] at)
        {
            var g = t.Select(r => r.ToCharArray()).ToArray();
            foreach (var row in g) for (int x = 0; x < W; x++) if (char.IsDigit(row[x])) row[x] = '.';
            for (int i = 0; i < at.Length; i++) if (at[i] >= 0 && g[at[i] / W][at[i] % W] == '.') g[at[i] / W][at[i] % W] = slots[i].ch[0];
            return g.Select(r => new string(r)).ToArray();
        }
        Job With(Job j, string[] rows) => new Job { id = "g", rows = rows, spawn = sp.job.spawn, pieces = sp.job.pieces, glue = j.glue, gale = j.gale, oil = j.oil, magnet = j.magnet, repulsor = j.repulsor, solve = j.solve, smash = j.smash, reach = j.reach, max = j.max, weight = j.weight };
        (double, Result) Score(string[] rows, double need)
        {
            Room room;
            try { room = new Room(With(sp.job, rows)); } catch (Exception) { return (-1, null); }
            int want = sp.put.Where(p => p.ch == "p").Sum(p => p.n);
            if (rows.Sum(r => r.Count(c => c == 'p')) < want) return (-1, null);
            if (sp.before != null) { var reg = room.Flood(room.Start, out _); if (sp.before.Any(b => !reg.Get(b[1] * W + b[0]))) return (-1, null); }
            var r = room.Solve();
            if (!r.solved || r.actions > sp.max_actions) return (-1, r);
            double s = r.actions + 3 * r.switches + Math.Log2(r.states);
            if (s < need) return (s, r);
            if (sp.after != null)
            {
                var end = With(sp.job, r.final.Select(x => x.Replace('j', '.')).ToArray());
                for (int y = 0; y < rows.Length; y++) { int x = r.final[y].IndexOf('@'); if (x >= 0) end.spawn = new[] { x, y }; }
                var er = new Room(end); var reg = er.Flood(er.Start, out _);
                if (sp.after.Any(b => !reg.Get(b[1] * W + b[0]))) return (-1, null);
            }
            foreach (var f in sp.fail ?? Array.Empty<Job>()) { var q = new Room(With(f, rows)).Solve(); if (q.solved || q.limit) return (-1, null); }
            foreach (var d in sp.drop ?? Array.Empty<string>())
            {
                char to = d[0] == '#' ? '#' : '.';
                var alt = rows.Select(x => new string(x.Select((c, i) => i > 0 && i < W - 1 && c != '#' && d.Contains(c) ? to : c).ToArray())).ToArray();
                var q = new Room(With(sp.job, alt)).Solve(); if (q.solved || q.limit) return (-1, null);
            }
            return (s, r);
        }
    }
}
