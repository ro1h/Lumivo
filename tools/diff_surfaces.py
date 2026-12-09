"""Build the switch list: find every file that differs between the custom and author builds.

Usage:
    python tools/diff_surfaces.py --author <author package> --custom <build dir> --package <program package>

Output: the list of files the switch scripts must cover, plus the state of the .orig / .p5 backups.
This is a required upgrade step: new files (new shaders, DLLs or folders added by the author) are found too.
"""
import argparse
import hashlib
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

# Paths to compare (relative to the package root); glob patterns allowed
WATCH = [
    "lumivo_qml_ui.exe",
    "shaders/**/*.dxil",
    "shaders/**/*.cso",
    "qml/**/*.qml",
    "qml/**/*.js",
    "runtime/config/**/*",
]


def sha(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for c in iter(lambda: f.read(1 << 20), b""):
            h.update(c)
    return h.hexdigest()


def collect(root: Path) -> dict[str, Path]:
    """Collect every watched file under root -> {relative path: absolute path}"""
    out = {}
    for pattern in WATCH:
        for p in root.glob(pattern):
            if p.is_file():
                out[str(p.relative_to(root)).replace("\\", "/")] = p
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--author", required=True, help="Author's original package folder")
    ap.add_argument("--custom", required=True, help="This repository's build folder (with the custom output)")
    ap.add_argument("--package", required=True, help="Program package folder actually in use")
    args = ap.parse_args()

    author = Path(args.author).resolve()
    custom = Path(args.custom).resolve()
    pkg = Path(args.package).resolve()

    a_files = collect(author)
    c_files = collect(custom)

    print("=" * 70)
    print("Switch list: custom build vs author build")
    print("=" * 70)
    print(f"Author  : {author}  ({len(a_files)} watched files)")
    print(f"Build   : {custom}  ({len(c_files)} watched files)")
    print(f"Package : {pkg}")
    print()

    all_paths = sorted(set(a_files) | set(c_files))
    different = []
    only_author = []
    only_custom = []

    for rel in all_paths:
        in_a = rel in a_files
        in_c = rel in c_files
        if in_a and in_c:
            if sha(a_files[rel]) != sha(c_files[rel]):
                different.append(rel)
        elif in_a:
            only_author.append(rel)
        else:
            only_custom.append(rel)

    print(f"[A] Content differs, must be switched: {len(different)}")
    for r in different:
        print(f"     {r}")

    print(f"\n[B] Only in the author package: {len(only_author)}")
    for r in only_author[:20]:
        print(f"     {r}")
    if len(only_author) > 20:
        print(f"     ... {len(only_author) - 20} more")

    print(f"\n[C] Only in the custom build: {len(only_custom)}")
    for r in only_custom[:20]:
        print(f"     {r}")
    if len(only_custom) > 20:
        print(f"     ... {len(only_custom) - 20} more")

    print()
    print("=" * 70)
    print("Result")
    print("=" * 70)
    total = len(different) + len(only_author) + len(only_custom)
    if total == 0:
        print("  Both builds are identical; no switch script is needed.")
        return 0

    print(f"  {len(different)} files need switching (content differs).")
    print(f"  Also {len(only_author)} only in the author build and {len(only_custom)} only in the custom build.")
    print()
    print("  ⚠ The switch scripts must cover every file in [A].")
    print("  ⚠ [B] and [C] usually need no switching, but check they do not cause a version mix")
    print("     (for example, a new author shader referenced by the custom exe must be handled too).")

    # Check that the package has .orig / .p5 backups for these files
    print()
    print("=" * 70)
    print("Backup state in the package")
    print("=" * 70)
    missing = []
    for r in different:
        base = pkg / r
        for suffix in (".orig", ".p5"):
            bak = base.with_name(base.name + suffix)
            if not bak.exists():
                missing.append(f"{r}{suffix}")
    if missing:
        print(f"  {len(missing)} backups missing (the switch scripts will fail):")
        for m in missing[:15]:
            print(f"     {m}")
    else:
        print("  Every differing file has .orig / .p5 backups ✓")

    return 0


if __name__ == "__main__":
    sys.exit(main())
