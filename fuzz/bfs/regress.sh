# regress.sh <stock bfs_shell> <fixed bfs_shell>: run the fuzz script on a
# copy of each seed with both builds and show any difference in the output
cd ~/bfsfuzz
STOCK=$1 FIXED=$2 python3 - <<'PY'
import importlib.util, subprocess, shutil, os, re, difflib
spec = importlib.util.spec_from_file_location("bf", "bfsfuzz.py")
bf = importlib.util.module_from_spec(spec); spec.loader.exec_module(bf)
seeds = sorted(f for f in os.listdir("seeds") if f.endswith(".img"))
for seed in seeds:
    outs = []
    for b in (os.environ["STOCK"], os.environ["FIXED"]):
        shutil.copy("seeds/" + seed, "/tmp/regress.img")
        p = subprocess.run([b, "/tmp/regress.img"], input=bf.SCRIPT.encode(),
            capture_output=True, timeout=120,
            env=dict(os.environ, ASAN_OPTIONS="detect_leaks=0"))
        o = (p.stdout + p.stderr).decode(errors="replace")
        o = re.sub(r"\d{4}-\d\d-\d\d.*", "T", o)
        outs.append((p.returncode, o))
    same = outs[0] == outs[1]
    print(seed, "rc", outs[0][0], outs[1][0], "same" if same else "DIFF",
        "errors:", outs[1][1].count("rror"))
    if not same:
        print("".join(list(difflib.unified_diff(outs[0][1].splitlines(1),
            outs[1][1].splitlines(1)))[:30]))
PY
