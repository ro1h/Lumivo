"""Automatic checks before opening a PR: keep local-only content out of upstream.

Usage:
    python check_pr_ready.py <branch>

Checks:
    1. The branch starts from origin/main (not from custom)
    2. No local-only files are included
    3. The change size is reasonable
    4. No existing upstream features are deleted
    5. Commit messages are acceptable
"""
import re
import subprocess
import sys

# Windows consoles default to GBK; force UTF-8 so the report never dies on a symbol.
try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

# Local checkout path; the folder name is Chinese ("project"), written with escapes.
REPO = "D:\\\u9879\u76ee\\Lumivo-NV\\Lumivo"

# Files that are local only and must never go upstream
LOCAL_ONLY = {
    "CUSTOM_LEDGER.md",
    "docs/LumivoNV_LOCAL_BUILD_NOTES.md",
    "docs/DOVI_WORK_HANDOFF.md",
    "docs/DOVI_P5_VERIFICATION.md",
    "docs/DOLBY_BL_EL_COMPOSITING.md",
    "tools/lumivo-switch/make_switch.py",
    "tools/dovi_p5_probe/main.cpp",
    "tools/dovi_p5_probe/compare_raw.py",
}

# Local-only setting fields / switch names (warn when they appear in the diff)
LOCAL_MARKERS = [
    "doviP7Compose",
    "doviFollowAverage",
    "doviFollow",
]


def run(*args, check=False):
    p = subprocess.run(["git", *args], cwd=REPO, capture_output=True, text=True, errors="replace")
    if check and p.returncode != 0:
        print("  git failed:", p.stderr.strip()[:200])
        sys.exit(1)
    return p.stdout


def base_of(branch):
    """Find where this branch actually forked."""
    # Merge base with custom vs merge base with origin/main
    mb_custom = run("merge-base", "custom", branch).strip()
    mb_main = run("merge-base", "origin/main", branch).strip()
    return mb_custom, mb_main


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    branch = sys.argv[1]
    ok = True

    print(f"Checking branch: {branch}\n")

    # 1. Fork point
    mb_custom, mb_main = base_of(branch)
    main_head = run("rev-parse", "origin/main").strip()
    if mb_custom == mb_main:
        print("[1] [OK] Cleanly branched from upstream (no custom changes)")
    else:
        print("[1] [FAIL] Branch is based on custom and will carry local customisations!")
        print(f"     merge-base(custom)={mb_custom[:8]}  merge-base(origin/main)={mb_main[:8]}")
        ok = False

    # 2. Local-only files
    files = [l for l in run("diff", "--name-only", f"origin/main..{branch}").splitlines() if l]
    bad = [f for f in files if f in LOCAL_ONLY]
    if bad:
        print(f"[2] [FAIL] Includes local-only files: {', '.join(bad)}")
        ok = False
    else:
        print(f"[2] [OK] No local-only files ({len(files)} files in total)")

    # 3. Size
    stat = run("diff", "--shortstat", f"origin/main..{branch}").strip()
    print(f"[3] [INFO]  {stat}")
    m = re.search(r"(\d+) insertions", stat)
    ins = int(m.group(1)) if m else 0
    if ins > 800:
        print(f"     [WARN]  More than 800 lines changed; heavy to review. Consider splitting.")

    # 4. Deleted upstream features
    deleted = [l for l in run("diff", "--name-status", f"origin/main..{branch}").splitlines()
               if l.startswith("D\t")]
    if deleted:
        print(f"[4] [WARN]  Deletes upstream files: {', '.join(l.split(chr(9))[1] for l in deleted)}")
        print("     Removing upstream features needs explicit agreement from the author; otherwise do not submit.")

    # 5. Local-only names
    diff_text = run("diff", f"origin/main..{branch}")
    hits = [k for k in LOCAL_MARKERS if k in diff_text]
    if hits:
        print(f"[5] [WARN]  Local-only switches appear in the diff: {', '.join(hits)}")
        print("     Confirm these are not fields that exist only in your local build.")

    # 6. Commit messages
    subjects = [l for l in run("log", "--format=%s", f"origin/main..{branch}").splitlines() if l]
    # The last entry is a Chinese "tweaked it" subject (escaped).
    weak = [s for s in subjects if len(s) < 20 or s.lower() in ("fix", "update", "wip", "\u6539\u4e86\u4e00\u4e0b")]
    if weak:
        print(f"[6] [WARN]  Commit messages too short: {weak}")
    else:
        print(f"[6] [OK] {len(subjects)} commits, messages acceptable")

    print()
    if ok:
        print("Result: ready for a PR")
    else:
        print("Result: do not submit; fix the problems above first")
        sys.exit(1)


if __name__ == "__main__":
    main()
