# Run every profile on each model: profiles in order per model, models side by side.
import subprocess, sys, pathlib, concurrent.futures as cf
here = pathlib.Path(__file__).parent
models, tag = sys.argv[1].split(","), sys.argv[2]
def run(model):
    lines = []
    for pid in ["p1", "p2", "p3", "p4", "p5", "p6"]:
        r = subprocess.run([sys.executable, "-I", str(here / "gen.py"), model, pid, tag], capture_output=True, text=True)
        lines.append(f"[{model}] " + (r.stdout.strip().splitlines() or ["(no output)"])[-1] + (f" ERR {r.stderr.strip().splitlines()[-1]}" if r.returncode else ""))
    return "\n".join(lines)
with cf.ThreadPoolExecutor(len(models)) as ex:
    for out in ex.map(run, models): print(out, flush=True)
