using System.Diagnostics;
using System.Text.Json;

// Usage: room_solver solve < jobs.json > results.json      a list of Job objects in, a list of Result objects out
//        room_solver gen spec.json                          see Generator.cs
try { Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.Idle; } catch { }
var text = args[0] == "gen" ? File.ReadAllText(args[1]) : Console.In.ReadToEnd();
if (args[0] == "gen") { Generator.Run(text); return 0; }
var jobs = JsonSerializer.Deserialize<Job[]>(text);
Console.WriteLine(JsonSerializer.Serialize(jobs.Select(j => new Room(j).Solve()).ToArray()));
return 0;
