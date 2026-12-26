"""Runs the fast room solver (tools/room_solver, C#). Build it once with:
  dotnet build -c Release -o <temp>/room_solver prototype/tools/room_solver
"""
import json
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
EXE = Path(tempfile.gettempdir()) / "room_solver" / "room_solver.exe"


def build():
    newest = max(p.stat().st_mtime for p in (HERE / "room_solver").glob("*.cs"))
    if not EXE.exists() or EXE.with_suffix(".dll").stat().st_mtime < newest:
        subprocess.run(["dotnet", "build", "-c", "Release", "-v", "q", "-o", str(EXE.parent), str(HERE / "room_solver")],
                       check=True, stdout=subprocess.DEVNULL)


def solve_jobs(jobs, timeout=600):
    """jobs: a list of dicts (see Job in room_solver/Engine.cs). Returns one result dict per job."""
    build()
    out = subprocess.run([str(EXE), "solve"], input=json.dumps(jobs), capture_output=True, text=True, timeout=timeout)
    if out.returncode:
        raise RuntimeError(out.stderr[-2000:])
    return json.loads(out.stdout)
