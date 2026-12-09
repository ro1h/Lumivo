"""Package a Lumivo Windows build as a portable ZIP and an Inno Setup installer.

Produces, in --output:
    Lumivo-v<label>-Windows-x64-Portable.zip
    Lumivo-v<label>-Windows-x64-Setup.exe
    SHA256SUMS.txt

Layout (the portable layout v2 that apps/lumivo-portable/Launcher.cpp expects):
    Lumivo/
      Lumivo.exe                 launcher: the one entry point users start
      portable-package.txt       LUMIVO_PORTABLE_V1 / Universal
      current-version.txt        <version>\\n\\n
      portable-update-trust.json
      LICENSE, NOTICE.md, THIRD_PARTY_NOTICES.md, README.md
      app/
        lumivo_qml_ui.exe        the application
        lumivo_update_worker.exe
        package-manifest.json    version, gpuPackage, files (path, size, sha256)
        qml/, shaders/, virtualcam/, Qt + FFmpeg + runtime DLLs, licenses/

Public Lumivo packages carry no proprietary vendor runtimes (DLSS, XeSS, FidelityFX,
RTX Video, ...); see README "Known limitations".

Run in an MSVC x64 developer environment (vcvars64) so the VC++ runtime can be found:
    python scripts/release/package-windows.py --build <cmake-build-dir> --version 0.1.0 \
        --label 0.1.0-alpha --ffmpeg-root <vcpkg>/installed/x64-windows \
        --dovi-root <libdovi prefix> --qt-root <Qt>/6.8.3/msvc2022_64 --iscc <ISCC.exe> --output <dir>
"""
import argparse
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[2]
FLAVOR = "Universal"
PLAYER = "lumivo_qml_ui.exe"
FORBIDDEN = {"dxcompiler.dll", "dxil.dll", "d3dcompiler_47.dll"}


RUNTIME_DLLS = ("avcodec-*.dll", "avformat-*.dll", "avfilter-*.dll", "avutil-*.dll", "swresample-*.dll",
                "swscale-*.dll", "dav1d.dll", "z.dll", "libcrypto-3-x64.dll")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def copy(src, dst):
    dst = Path(dst)
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)


def vc_runtime_dir():
    redist = os.environ.get("VCToolsRedistDir")
    if redist and Path(redist, "x64", "Microsoft.VC143.CRT").is_dir():
        return Path(redist, "x64", "Microsoft.VC143.CRT")
    hits = sorted(glob.glob(r"C:\Program Files*\Microsoft Visual Studio\2022\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT"))
    if not hits:
        raise SystemExit("VC++ runtime not found: run inside a vcvars64 environment")
    return Path(hits[-1])


def stage_app(args, app):
    build = args.build
    copy(build / PLAYER, app / PLAYER)
    copy(build / "lumivo_update_worker.exe", app / "lumivo_update_worker.exe")
    shutil.copytree(build / "qml" / "Lumivo", app / "qml" / "Lumivo")
    shader_root = build / "shaders"
    for dxil in shader_root.rglob("*.dxil"):
        copy(dxil, app / "shaders" / dxil.relative_to(shader_root))
    for name in (r"virtualcam\lumivo-virtualcam64.dll", r"virtualcam\lumivo-camera-setup.exe",
                 r"virtualcam-x86\virtualcam\lumivo-virtualcam32.dll"):
        copy(build / name, app / "virtualcam" / Path(name).name)
    # Only the DLL closure Lumivo loads (dumpbin /dependents, plus avfilter, which
    # FFmpegDeinterlacer.cpp loads at run time). The vcpkg bin folder also holds
    # build-tool DLLs (pkgconf, fribidi, OpenSSL's libssl/legacy) that must not ship.
    ffmpeg_bin = args.ffmpeg_root / "bin"
    for pattern in RUNTIME_DLLS:
        matches = sorted(ffmpeg_bin.glob(pattern))
        if not matches:
            raise SystemExit(f"Runtime DLL {pattern} not found in {ffmpeg_bin}")
        for dll in matches:
            copy(dll, app / dll.name)
    for dll in sorted((args.dovi_root / "bin").glob("*.dll")):
        copy(dll, app / dll.name)

    # Qt: deploy against the app's own QML imports, without the old system D3D compiler.
    env = dict(os.environ)
    env["PATH"] = str(args.qt_root / "bin") + os.pathsep + env.get("SystemRoot", r"C:\Windows") + r"\System32"
    subprocess.run([str(args.qt_root / "bin" / "windeployqt.exe"), "--release", "--qmldir", str(ROOT / "qml"),
                    "--no-translations", "--no-system-d3d-compiler", "--no-system-dxc-compiler",
                    "--skip-plugin-types", "qmltooling,generic", str(app / PLAYER)],
                   check=True, env=env, stdout=subprocess.DEVNULL)
    for name in FORBIDDEN:
        if (app / name).exists():
            raise SystemExit(f"Forbidden compiler DLL deployed: {name}")
    for f in ("qml/QtCore/qmldir", "qml/QtQuick/Dialogs/qmldir"):
        if not (app / f).is_file():
            raise SystemExit(f"QML deployment is missing {f}")
    for dll in vc_runtime_dir().glob("*.dll"):
        copy(dll, app / dll.name)

    # Licences: the repository's, plus the libraries built from source for this package.
    lic = app / "licenses"
    shutil.copytree(ROOT / "licenses", lic)
    for name in ("LICENSE", "NOTICE.md", "THIRD_PARTY_NOTICES.md"):
        copy(ROOT / name, lic / name)
    share = args.ffmpeg_root / "share"
    for port, target in (("ffmpeg", "FFMPEG-COPYRIGHT.txt"), ("dav1d", "DAV1D-COPYRIGHT.txt"),
                         ("zlib", "ZLIB-COPYRIGHT.txt"), ("openssl", "OPENSSL-COPYRIGHT.txt")):
        if (share / port / "copyright").is_file():
            copy(share / port / "copyright", lic / target)
    libass = args.ffmpeg_root.parent / "x64-windows-static" / "share" / "libass" / "copyright"
    if libass.is_file():
        copy(libass, lic / "LIBASS-COPYRIGHT.txt")
    if args.dovi_license and args.dovi_license.is_file():
        copy(args.dovi_license, lic / "LIBDOVI-LICENSE.txt")

    files = []
    for path in sorted(p for p in app.rglob("*") if p.is_file()):
        rel = path.relative_to(app).as_posix()
        files.append(dict(path=rel, size=path.stat().st_size, sha256=sha256(path)))
    manifest = dict(version=args.version, label=args.label, gpuPackage=FLAVOR, files=files)
    (app / "package-manifest.json").write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8")
    return len(files)


def stage_root(args, root):
    copy(args.build / "lumivo_portable_launcher.exe", root / "Lumivo.exe")
    copy(args.build / "portable-update-trust.json", root / "portable-update-trust.json")
    (root / "portable-package.txt").write_bytes(f"LUMIVO_PORTABLE_V1\n{FLAVOR}\n".encode("ascii"))
    (root / "current-version.txt").write_bytes(f"{args.version}\n\n".encode("ascii"))
    for name in ("LICENSE", "NOTICE.md", "THIRD_PARTY_NOTICES.md", "README.md"):
        copy(ROOT / name, root / name)


def zip_dir(source, destination, top):
    with zipfile.ZipFile(destination, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for path in sorted(source.rglob("*")):
            if path.is_file():
                z.write(path, Path(top) / path.relative_to(source))


def installer_branding(directory):
    art = ROOT / "qml" / "Lumivo"
    panel = ImageOps.fit(Image.open(art / "backdrop-dusk-strong.png").convert("RGBA"), (492, 1050),
                         centering=(0.62, 0.52))
    word = Image.open(art / "wordmark-dusk.png").convert("RGBA")
    word.thumbnail((360, 360), Image.Resampling.LANCZOS)
    panel.alpha_composite(word, ((panel.width - word.width) // 2, 340))
    panel_path = directory / "brand-panel.png"
    panel.convert("RGB").save(panel_path)
    mark = Image.open(ROOT / "assets" / "brand" / "lumivo-mark-1024.png").convert("RGBA")
    mark.thumbnail((132, 132), Image.Resampling.LANCZOS)
    icon = Image.new("RGBA", (174, 174), (0, 0, 0, 0))
    icon.alpha_composite(mark, ((174 - mark.width) // 2, (174 - mark.height) // 2))
    icon_path = directory / "brand-icon.png"
    icon.save(icon_path)
    return panel_path, icon_path


def build_installer(args, root, work, name):
    panel, icon = installer_branding(work)
    (work / "lumivo-installation.txt").write_bytes(f"Lumivo.Win64.{FLAVOR}".encode("ascii"))
    lines = []

    def add(src, folder, dest_name=None):
        rename = f'; DestName: "{dest_name}"' if dest_name else ""
        lines.append(f'Source: "{src}"; DestDir: "{{app}}{folder}"{rename}; Flags: ignoreversion')

    for path in sorted(p for p in root.rglob("*") if p.is_file()):
        rel = path.relative_to(root)
        folder = "" if rel.parent == Path(".") else "\\" + str(rel.parent)
        add(path, folder)
    add(work / "lumivo-installation.txt", "")
    inno_license = Path(args.iscc).parent / "license.txt"
    if inno_license.is_file():
        add(inno_license, r"\app\licenses", "INNO-SETUP.txt")
    payload = work / "files.iss"
    payload.write_text("\n".join(lines) + "\n", encoding="utf-8-sig")
    out = work / "setup-out"
    out.mkdir()
    defines = dict(Flavor=FLAVOR, AppVersion=args.version, AppVersionLabel=args.label, OutputDir=out,
                   OutputName=name, PayloadList=payload, AppIcon=ROOT / "assets" / "lumivo.ico",
                   BrandBackground=ROOT / "qml" / "Lumivo" / "backdrop-dusk.png", BrandPanel=panel, BrandIcon=icon)
    cmd = [str(args.iscc), "/Qp"] + [f"/D{k}={str(v).replace('/', os.sep)}" for k, v in defines.items()]
    cmd.append(str(ROOT / "scripts" / "installer" / "Lumivo.iss"))
    subprocess.run(cmd, check=True, cwd=work)
    exe = out / (name + ".exe")
    if exe.read_bytes()[:2] != b"MZ":
        raise SystemExit("Inno Setup did not produce an installer")
    return exe


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--build", type=Path, required=True)
    p.add_argument("--version", required=True, help="numeric X.Y.Z")
    p.add_argument("--label", help="display version, e.g. 0.1.0-alpha (default: --version)")
    p.add_argument("--ffmpeg-root", type=Path, required=True)
    p.add_argument("--dovi-root", type=Path, required=True)
    p.add_argument("--dovi-license", type=Path)
    p.add_argument("--qt-root", type=Path, required=True)
    p.add_argument("--iscc", type=Path)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--no-installer", action="store_true")
    args = p.parse_args()
    args.label = args.label or args.version
    if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        p.error("--version must be X.Y.Z")
    # Release tags give <version>[-alpha|beta|rc[.N]]; branch builds in CI give
    # <version>-ci.<short sha> (windows-build.yml, "Resolve version").
    if not re.fullmatch(re.escape(args.version) + r"(-(alpha|beta|rc)(\.\d+)?|-ci\.[0-9a-f]{7,40})?", args.label):
        p.error("--label must be <version>, <version>-alpha|beta|rc[.N] or <version>-ci.<sha>")
    args.output.mkdir(parents=True, exist_ok=True)
    base = f"Lumivo-v{args.label}-Windows-x64"

    with tempfile.TemporaryDirectory(prefix="lumivo-pkg-") as tmp:
        work = Path(tmp)
        root = work / "Lumivo"
        count = stage_app(args, root / "app")
        stage_root(args, root)
        portable = args.output / f"{base}-Portable.zip"
        zip_dir(root, portable, "Lumivo")
        assets = [portable]
        if not args.no_installer:
            exe = build_installer(args, root, work, f"{base}-Setup")
            setup = args.output / exe.name
            shutil.move(exe, setup)
            assets.append(setup)
    sums = "".join(f"{sha256(a)}  {a.name}\n" for a in assets)
    (args.output / "SHA256SUMS.txt").write_text(sums, encoding="utf-8", newline="\n")
    print(json.dumps(dict(files=count, assets=[str(a) for a in assets]), indent=1))
    print(sums, end="")


if __name__ == "__main__":
    sys.exit(main())
