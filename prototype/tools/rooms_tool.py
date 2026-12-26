"""Runs the fast room solver (tools/room_solver.mjs) with Node.js, which has to be installed."""
import json
import subprocess
from pathlib import Path

SOLVER = Path(__file__).resolve().parent / "room_solver.mjs"
LOW = getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)


def solve_jobs(jobs, timeout=600):
    """jobs: a list of dicts (described at the top of room_solver.mjs). Returns one result dict per job."""
    out = subprocess.run(["node", "--max-old-space-size=3000", str(SOLVER), "solve"], input=json.dumps(jobs), capture_output=True,
                         text=True, timeout=timeout, creationflags=LOW)
    if out.returncode:
        raise RuntimeError(out.stderr[-2000:])
    return json.loads(out.stdout)
