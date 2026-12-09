#!/usr/bin/env python3
"""Generate the two-version switch scripts from the actual differences between the
author's original files and this repository's custom build output.

Why it is needed
----------------
The set of files the switch scripts replace **can change with every upstream release**:
this repository may have changed new shaders or added UI files, or an upstream change may
make a shader that used to be byte-identical differ. Copying the previous script misses
files, and a missed file means "two versions running mixed" (for example, after switching
to the author build, one shader is still the one we compiled).

So: compare file by file first, then generate the scripts from the result. Run this on
every upgrade.

Compared (recursive, including subfolders)
------------------------------------------
    lumivo_qml_ui.exe        <package>\\lumivo_qml_ui.exe    vs <build>\\lumivo_qml_ui.exe
    shaders\\**\\*.dxil     <package>\\shaders\\**          vs <build>\\shaders\\**
                            (includes shaders\\dis\\, 44 in total: 25 top level + 19 in dis)
    qml\\Lumivo\\**          <package>\\qml\\Lumivo\\**       vs <repo>\\qml\\Lumivo\\**

Byte-identical files are **not** part of the switch set (no need to switch them). For the
ones that differ: non-UI files are copied one by one with `copy` (backed up as `*.orig` /
`*.p5`); the UI is synced as a **whole folder** with `robocopy /MIR` (backed up as
`qml.orig\\Lumivo` / `qml.p5\\Lumivo`), because UI files reference each other and replacing
them one at a time makes no sense.

Usage
-----
    # Only show the differences and list the files that enter the switch set (changes nothing)
    python make_switch.py --package <package dir> --build <build dir> --repo <source dir>

    # Back up, generate the two .cmd files and make the custom build active
    python make_switch.py --package ... --build ... --repo ... --apply

Precondition: `--package` should currently hold the **author's original** build (just
overwritten by a new release). If it already holds the custom build the comparison is
meaningless; the tool detects this and warns.

The generated .cmd launchers and notes file are Chinese text by design; that text is written
below with \\u escapes.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import shutil
import sys

EOL = '\r\n'


def sha(path: str) -> str | None:
    try:
        with open(path, 'rb') as f:
            return hashlib.sha256(f.read()).hexdigest()
    except OSError:
        return None


def size(path: str) -> int:
    try:
        return os.path.getsize(path)
    except OSError:
        return 0


def walk_rel(root: str, exts: tuple[str, ...] | None = None) -> dict[str, str]:
    """Recursively map relative paths to absolute paths."""
    out: dict[str, str] = {}
    for dp, _dn, fn in os.walk(root):
        for f in fn:
            if exts and not f.lower().endswith(exts):
                continue
            p = os.path.join(dp, f)
            out[os.path.relpath(p, root)] = p
    return out


def collect_diff(package: str, build: str, repo: str):
    """Return (non-UI diffs, UI diffs, notes). Each diff is (relative path, author file, custom file)."""
    other: list[tuple[str, str, str]] = []
    qml: list[tuple[str, str, str]] = []
    notes: list[str] = []

    # --- Main program ---
    a = os.path.join(package, 'lumivo_qml_ui.exe')
    b = os.path.join(build, 'lumivo_qml_ui.exe')
    if not os.path.isfile(b):
        notes.append('★ lumivo_qml_ui.exe is missing from the build folder; build it first')
    elif not os.path.isfile(a):
        notes.append('★ lumivo_qml_ui.exe is missing from the package folder')
    elif sha(a) == sha(b):
        notes.append('★ The main program is byte-identical to the build output; check that the package folder holds the author build and that the build is correct')
    else:
        other.append(('lumivo_qml_ui.exe', a, b))

    # --- Shaders (recursive, including the dis\ subfolder) ---
    fa = walk_rel(os.path.join(package, 'shaders'), ('.dxil',))
    fb = walk_rel(os.path.join(build, 'shaders'), ('.dxil',))
    same = 0
    for rel in sorted(set(fa) | set(fb)):
        if rel not in fb:
            notes.append('★ Shader in the package but not in the build: shaders\\%s' % rel)
            continue
        if rel not in fa:
            notes.append('★ Shader in the build but not in the package: shaders\\%s' % rel)
            continue
        if sha(fa[rel]) != sha(fb[rel]):
            other.append((os.path.join('shaders', rel), fa[rel], fb[rel]))
        else:
            same += 1
    n_top = sum(1 for r in set(fa) & set(fb) if os.sep not in r)
    notes.append('Compared %d shaders (%d top level + %d in dis): %d identical, %d different'
                 % (len(set(fa) & set(fb)), n_top, len(set(fa) & set(fb)) - n_top,
                    same, len(other) - (1 if any(r[0] == 'lumivo_qml_ui.exe' for r in other) else 0)))

    # --- UI (whole-folder sync; only list the files that really differ) ---
    qa = os.path.join(package, 'qml', 'Lumivo')
    qb = os.path.join(repo, 'qml', 'Lumivo')
    if not os.path.isdir(qb):
        notes.append('★ qml\\Lumivo not found in the source repository')
    else:
        ga, gb = walk_rel(qa), walk_rel(qb)
        for rel in sorted(set(ga) | set(gb)):
            av, bv = ga.get(rel), gb.get(rel)
            if bv is None:
                notes.append('UI: missing from the custom build, removed from the author build on switch: %s' % rel)
                qml.append((rel, av or '', ''))
            elif av is None:
                notes.append('UI: added by the custom build: %s' % rel)
                qml.append((rel, '', bv))
            elif sha(av) != sha(bv):
                qml.append((rel, av, bv))
        notes.append('Compared %d UI files: %d different (synced as a whole folder on switch, not one by one)'
                     % (len(set(ga) | set(gb)), len(qml)))
    return other, qml, notes


def write_gbk_crlf(path: str, text: str) -> None:
    with open(path, 'wb') as f:
        f.write(text.replace('\n', EOL).encode('gbk'))


def write_utf8(path: str, text: str, bom: bool = False) -> None:
    enc = 'utf-8-sig' if bom else 'utf-8'
    with open(path, 'wb') as f:
        f.write(text.replace('\n', EOL).encode(enc))


def build_cmd(is_p5: bool, other: list[tuple[str, str, str]], qml_diff) -> str:
    # Chinese launcher text (GBK .cmd output) is written with \u escapes.
    suffix = '.p5' if is_p5 else '.orig'
    src_dir = 'qml.p5' if is_p5 else 'qml.orig'
    title = ('P5 / HDR \u5b9a\u5236\u7248\uff08\u672c\u4ed3\u5e93\u6784\u5efa\uff1aDolby Vision Profile 5 \u6b63\u786e\u8f6c\u6362\u3001HDR \u4eae\u5ea6\u66f2\u7ebf /'
             '\u4e03\u6863\u9884\u8bbe / \u5f3a\u5ea6 / \u663e\u793a\u5668\u5cf0\u503c / HDR10 \u5143\u6570\u636e\uff09' if is_p5 else
             '\u4f5c\u8005\u5b8c\u6574\u7248\uff08\u4f5c\u8005\u53d1\u884c\u7248\u539f\u6837\uff0c\u542b Remote Play / Moonlight / Xbox / FSR / XeSS\uff09')
    files = [rel for rel, _a, _b in other]

    L: list[str] = ['@echo off', 'chcp 936 >nul', 'setlocal', 'cd /d "%~dp0"', '',
                    'rem ============================================================',
                    'rem  ' + title,
                    'rem ============================================================', '',
                    'rem --- \u8fd0\u884c\u4e2d\u9884\u68c0\uff1a\u7a0b\u5e8f\u5728\u8dd1\u65f6\u4efb\u4f55\u66ff\u6362\u90fd\u53ef\u80fd\u53ea\u6210\u529f\u4e00\u534a\uff0c\u6240\u4ee5\u5148\u62e6\u4f4f ---',
                    'tasklist /fi "imagename eq lumivo_qml_ui.exe" 2>nul | find /i "lumivo_qml_ui.exe" >nul',
                    'if not errorlevel 1 (',
                    '  echo [\u9519\u8bef] Lumivo \u6b63\u5728\u8fd0\u884c\u3002\u8bf7\u5148\u5b8c\u5168\u9000\u51fa\u7a0b\u5e8f\u518d\u8fd0\u884c\u672c\u811a\u672c\uff0c',
                    '  echo        \u5426\u5219 exe\u3001\u7740\u8272\u5668\u3001\u754c\u9762\u53ef\u80fd\u53ea\u66ff\u6362\u4e00\u90e8\u5206\uff0c\u9020\u6210\u7248\u672c\u4e0d\u4e00\u81f4\u3002',
                    '  pause',
                    '  exit /b 1',
                    ')', '',
                    'rem --- \u5b58\u5728\u6027\u68c0\u67e5\uff08\u7f3a\u4e00\u4e2a\u90fd\u4e0d\u52a8\uff0c\u907f\u514d\u5207\u5230\u4e00\u534a\uff09 ---']
    for rel in files:
        L += ['if not exist "%s%s" (' % (rel, suffix),
              '  echo [\u9519\u8bef] \u627e\u4e0d\u5230 %s%s\uff0c\u65e0\u6cd5\u5207\u6362\u3002' % (rel, suffix),
              '  pause',
              '  exit /b 1',
              ')']
    L += ['if not exist "%s\\Lumivo" (' % src_dir,
          '  echo [\u9519\u8bef] \u627e\u4e0d\u5230 %s\\Lumivo \u6587\u4ef6\u5939\uff0c\u65e0\u6cd5\u5207\u6362\u3002' % src_dir,
          '  pause',
          '  exit /b 1',
          ')', '', 'rem --- \u66ff\u6362 ---']
    for rel in files:
        L.append('copy /y "%s%s" "%s" >nul 2>nul' % (rel, suffix, rel))
    L += ['if errorlevel 1 (',
          '  echo [\u9519\u8bef] \u6587\u4ef6\u66ff\u6362\u5931\u8d25\uff0c\u8bf7\u5148\u5b8c\u5168\u9000\u51fa Lumivo \u518d\u8fd0\u884c\u672c\u811a\u672c\u3002',
          '  pause',
          '  exit /b 1',
          ')',
          'rem \u754c\u9762\u6574\u76ee\u5f55\u540c\u6b65\uff08\u5b9a\u5236\u7248\u4e0e\u4f5c\u8005\u7248\u6709 %d \u4e2a\u6587\u4ef6\u4e0d\u540c\uff09' % len(qml_diff),
          'robocopy "%s\\Lumivo" "qml\\Lumivo" /MIR /NFL /NDL /NJH /NJS /NP >nul' % src_dir,
          'if errorlevel 8 (',
          '  echo [\u9519\u8bef] \u754c\u9762\u6587\u4ef6\u540c\u6b65\u5931\u8d25\uff0c\u8bf7\u5148\u5b8c\u5168\u9000\u51fa Lumivo \u518d\u8fd0\u884c\u672c\u811a\u672c\u3002',
          '  pause',
          '  exit /b 1',
          ')', '']
    L.append('echo \u5df2\u5207\u6362\u5230 ' + ('P5 / HDR \u5b9a\u5236\u7248\u3002' if is_p5 else '\u4f5c\u8005\u5b8c\u6574\u7248\u3002'))
    if is_p5:
        L += ['echo   * Dolby Vision Profile 5 \u6b63\u786e\u8f6c\u6362\uff08\u4e0d\u518d\u504f\u7eff\uff09',
              'echo   * HDR \u4eae\u5ea6\u66f2\u7ebf + \u4e03\u6863\u9884\u8bbe + \u5f3a\u5ea6 + \u663e\u793a\u5668\u5cf0\u503c + HDR10 \u5143\u6570\u636e',
              'echo   * \u9996\u9875\u6e05\u7a7a\u3001\u6784\u5efa\u9002\u914d\u7b49\u672c\u4ed3\u5e93\u5b9a\u5236']
    else:
        L += ['echo   \u6ce8\u610f\uff1a\u6b64\u7248\u672c\u4e0d\u542b Dolby Vision Profile 5 \u8f6c\u6362\uff0c\u64ad\u653e P5 \u7247\u6e90\u4f1a\u504f\u7eff\uff1b',
              'echo         \u4e5f\u6ca1\u6709 HDR \u4eae\u5ea6\u66f2\u7ebf\u7b49\u5b9a\u5236\u3002\u65e5\u5e38\u770b\u7247\u5efa\u8bae\u7528\u300c\u542f\u52a8-P5\u4fee\u590d\u7248.cmd\u300d\u3002']
    L += ['echo \u6b63\u5728\u542f\u52a8 Lumivo ...',
          # Each version must use its own data folder: this repository extended the chain session /
          # preset library with new fields and a new version number, so the upstream decoder cannot
          # read our files and reports the mode session as corrupt and refuses to overwrite it.
          # The data folder is the single root of all user state (sessions, UI preferences, preset
          # library), so isolating it is enough.
          'start "" "lumivo_qml_ui.exe" --data-dir "%%~dp0runtime_local\\user-data-2.0.0-%s" %%*'
          % ('p5' if is_p5 else 'author'),
          'exit /b 0', '']
    return '\n'.join(L)


def build_switch_doc(other, qml_diff, pkg_name: str) -> str:
    # Chinese notes file content, written with \u escapes.
    lines = [
        'Lumivo \u53cc\u7248\u672c\u5207\u6362\u8bf4\u660e\uff08%s + \u672c\u4ed3\u5e93\u5b9a\u5236\uff09' % pkg_name,
        '=' * 50,
        '',
        '\u4e24\u4efd .cmd \u7528\u6765\u5728\u540c\u4e00\u5957\u7a0b\u5e8f\u4e0a\u5207\u6362\u4e24\u4e2a\u7248\u672c\u3002**\u672c\u6587\u4ef6\u7531 tools/lumivo-switch/make_switch.py',
        '\u6309\u300c\u4f5c\u8005\u539f\u4ef6 vs \u5b9a\u5236\u6784\u5efa\u4ea7\u7269\u300d\u7684\u5b9e\u9645\u5dee\u5f02\u751f\u6210**\uff0c\u56e0\u6b64\u4e0b\u9762\u5217\u51fa\u7684\u5c31\u662f\u5168\u90e8\u4f1a\u88ab\u66ff\u6362\u7684\u6587\u4ef6\uff1b',
        '\u6ca1\u6709\u5217\u51fa\u7684\u6587\u4ef6\u4e24\u4e2a\u7248\u672c\u5b8c\u5168\u76f8\u540c\uff0c\u4e0d\u9700\u8981\u5207\u6362\uff08\u82e5\u67d0\u6b21\u5347\u7ea7\u540e\u7740\u8272\u5668\u5dee\u5f02\u53d8\u591a\uff0c\u811a\u672c\u4f1a\u81ea\u52a8\u591a\u51fa\u5bf9\u5e94\u884c\uff09\u3002',
        '',
        '\u4f1a\u88ab\u66ff\u6362\u7684\u6587\u4ef6\uff1a',
        '',
    ]
    for rel, a, b in other:
        lines.append('    %-34s \u4f5c\u8005 %9d B / \u5b9a\u5236 %9d B' % (rel, size(a), size(b)))
    lines.append('    %-34s %d \u4e2a\u6587\u4ef6\u4e0d\u540c\uff08\u6574\u76ee\u5f55\u540c\u6b65\uff09' % ('qml\\Lumivo\\', len(qml_diff)))
    lines += [
        '',
        '\u5907\u4efd\u547d\u540d\uff1a',
        '',
        '    *.orig          \u4f5c\u8005\u539f\u7248\uff08lumivo_qml_ui.exe.orig\u3001\u5404 .dxil.orig\uff09',
        '    *.p5            \u672c\u4ed3\u5e93\u5b9a\u5236\u7248\uff08lumivo_qml_ui.exe.p5\u3001\u5404 .dxil.p5\uff09',
        '    qml.orig\\Lumivo   \u4f5c\u8005\u539f\u7248\u754c\u9762',
        '    qml.p5\\Lumivo     \u672c\u4ed3\u5e93\u5b9a\u5236\u754c\u9762',
        '',
        '',
        '1) \u542f\u52a8-P5\u4fee\u590d\u7248.cmd      ← \u65e5\u5e38\u770b\u7247\u7528\u8fd9\u4e2a',
        '   ------------------------------------------------',
        '   \u672c\u4ed3\u5e93\u57fa\u4e8e\u4f5c\u8005\u53d1\u884c\u5305\u6e90\u7801\u6784\u5efa\u7684\u5b9a\u5236\u7248\uff0c\u5305\u542b\uff1a',
        '     * Dolby Vision Profile 5 \u6309 IPT-PQ-C2 \u6b63\u786e\u8f6c\u6362\uff08\u4e0d\u518d\u504f\u7eff\uff09',
        '     * HDR \u4eae\u5ea6\u66f2\u7ebf + \u4e03\u6863\u4e00\u952e\u9884\u8bbe + \u5f3a\u5ea6\u65cb\u94ae + \u663e\u793a\u5668\u5cf0\u503c',
        '     * HDR10 \u9759\u6001\u5143\u6570\u636e\uff08\u6bcd\u7248\u5cf0\u503c / MaxCLL / MaxFALL\uff09',
        '     * \u9996\u9875\u6e05\u7a7a\u3001\u6784\u5efa\u9002\u914d\u7b49\u672c\u4ed3\u5e93\u7684\u5176\u5b83\u5b9a\u5236',
        '',
        '   \u672c\u7248\u6309\u300c\u672c\u5730\u5df2\u6709 SDK\u300d\u6784\u5efa\uff1a\u542b NVIDIA NR(DLSSNR)\u3001DLSS SR\u3001DLSS FG\u3001NVOF\u3001VFG\uff1b',
        '   \u4e0d\u542b Remote Play / Moonlight / Xbox / FSR / XeSS\uff08\u672c\u5730\u6ca1\u6709\u5b83\u4eec\u7684\u4f9d\u8d56\u6e90\u7801\uff09\u3002',
        '   \u754c\u9762\u91cc PS5 / Xbox \u76f8\u5173\u5bf9\u8bdd\u6846\u4f1a\u56e0\u4e3a\u5bf9\u5e94\u529f\u80fd\u672a\u7f16\u8bd1\u800c\u663e\u793a\u5c5e\u6027\u7f3a\u5931\u63d0\u793a\uff0c\u5c5e\u65e2\u6709\u73b0\u8c61\u3002',
        '',
        '   VFG\uff08\u89c6\u9891\u63d2\u5e27\uff09\u8bf4\u660e\uff1a\u7f16\u8bd1\u671f\u5f00\u5173\uff0c\u9700\u8981 CUDA driver \u5f00\u53d1\u5934',
        '   \uff08CMake \u53d8\u91cf LUMIVO_CUDA_DRIVER_INCLUDE_DIR\uff0c\u6307\u5411\u542b cuda.h \u7684\u76ee\u5f55\uff09\u3002',
        '   \u5b9e\u6d4b\u5efa\u8bae\uff1aVFG \u500d\u6570\u7528 2X–4X\uff086X \u4f1a\u89e6\u53d1\u5927\u91cf\u65f6\u95f4\u7ebf\u91cd\u7f6e\uff09\uff1b\u8bca\u65ad\u63d2\u5e27\u5fc5\u987b\u7528\u5e26\u97f3\u8f68\u7d20\u6750\u3002',
        '',
        '',
        '2) \u542f\u52a8-\u4f5c\u8005\u5b8c\u6574\u7248.cmd    ← \u9700\u8981\u4e32\u6d41\u7b49\u529f\u80fd\u65f6\u7528',
        '   ------------------------------------------------',
        '   \u4f5c\u8005\u53d1\u884c\u7248\u539f\u6837\uff0c\u529f\u80fd\u9f50\u5168\uff08\u542b PS5 Remote Play / Moonlight / Xbox \u4e32\u6d41 / FSR / XeSS\uff09\u3002',
        '   \u4e0d\u542b\u672c\u4ed3\u5e93\u4efb\u4f55\u5b9a\u5236\uff1a\u6ca1\u6709 P5 \u8f6c\u6362\uff08\u64ad P5 \u4f1a\u504f\u7eff\uff09\u3001\u6ca1\u6709 HDR \u4eae\u5ea6\u66f2\u7ebf\u7b49\u3002',
        '',
        '',
        '3) \u4e24\u8005\u5173\u7cfb\uff08\u91cd\u8981\uff1a\u4e24\u4e2a\u7248\u672c\u5404\u7528\u81ea\u5df1\u7684\u6570\u636e\u76ee\u5f55\uff09',
        '   ------------------------------------------------',
        '   \u540c\u4e00\u5957\u7a0b\u5e8f\u76ee\u5f55\u3001\u540c\u4e00\u5957\u8fd0\u884c\u65f6\uff08runtime\\ \u4e0e runtime_local\\ \u5171\u7528\uff0c\u5207\u6362\u4e0d\u52a8\u5b83\u4eec\uff09\uff1b',
        '   \u4e24\u4e2a exe \u57fa\u4e8e\u4f5c\u8005\u540c\u4e00\u4efd\u6e90\u7801\u57fa\u7ebf\uff0c\u533a\u522b\u5728\u7f16\u8bd1\u9009\u9879\u4e0e\u672c\u4ed3\u5e93\u7684\u5b9a\u5236\u3002',
        '',
        '   \u8bbe\u7f6e\u4e0e\u4f1a\u8bdd**\u5206\u5f00\u5b58\u653e**\uff0c\u4e24\u4e2a\u811a\u672c\u5404\u81ea\u5e26 --data-dir \u6307\u5b9a\uff1a',
        '',
        '     \u672c\u4ed3\u5e93\u5b9a\u5236\u7248  runtime_local\\user-data-2.0.0-p5',
        '     \u4f5c\u8005\u5b8c\u6574\u7248    runtime_local\\user-data-2.0.0-author',
        '',
        '   \u4e3a\u4ec0\u4e48\u5fc5\u987b\u5206\u5f00\uff1a\u672c\u4ed3\u5e93\u7ed9\u94fe\u4f1a\u8bdd\uff08\u6a21\u5f0f\u4f1a\u8bdd\uff09\u548c\u9884\u8bbe\u5e93**\u6269\u5c55\u4e86\u5b57\u6bb5\u3001\u5360\u7528\u4e86\u65b0\u7684\u7248\u672c\u53f7**\uff0c',
        '   \u4e0a\u6e38\u7684\u89e3\u7801\u5668\u8bfb\u4e0d\u4e86\u6211\u4eec\u5199\u7684\u6587\u4ef6\u3002\u82e5\u4e24\u8005\u5171\u7528\u4e00\u4e2a\u76ee\u5f55\uff0c\u5207\u5230\u4f5c\u8005\u7248\u65f6\u4f1a\u8bfb\u5230\u6211\u4eec\u5199\u7684\u4f1a\u8bdd\uff0c',
        '   \u5b57\u6bb5\u9519\u4f4d\u5bfc\u81f4\u89e3\u6790\u5931\u8d25\uff0c\u4f5c\u8005\u7248\u4f1a\u5224\u5b9a\u6587\u4ef6\u635f\u574f\u5e76\u62d2\u7edd\u4fdd\u5b58\uff0c\u754c\u9762\u5f39\u51fa',
        '   \u300c\u5f53\u524d\u4fee\u6539\u5c1a\u672a\u4fdd\u5b58\uff1a\u6a21\u5f0f\u4f1a\u8bdd\u635f\u574f\uff0c\u5df2\u62d2\u7edd\u8986\u76d6\u539f\u6587\u4ef6\u300d\u3002\u5206\u5f00\u5b58\u653e\u540e\u4e92\u4e0d\u5e72\u6270\u3002',
        '   \u4ee3\u4ef7\u662f\u4e24\u4e2a\u7248\u672c\u7684\u8bbe\u7f6e\u5404\u81ea\u72ec\u7acb\uff08\u683c\u5f0f\u4e0d\u540c\uff0c\u672c\u6765\u4e5f\u65e0\u6cd5\u4e92\u901a\uff09\u3002',
        '   \u8bf7\u59cb\u7ec8\u7528\u8fd9\u4e24\u4e2a .cmd \u542f\u52a8 —— \u76f4\u63a5\u53cc\u51fb lumivo_qml_ui.exe \u4f1a\u7528\u56de\u5171\u7528\u7684\u9ed8\u8ba4\u76ee\u5f55\u3002',
        '',
        '',
        '4) \u51fa\u95ee\u9898\u65f6',
        '   ------------------------------------------------',
        '   * \u811a\u672c\u4f1a\u5148\u68c0\u67e5\u7a0b\u5e8f\u662f\u5426\u5728\u8fd0\u884c\uff1b\u82e5\u5728\u8fd0\u884c\u4f1a\u76f4\u63a5\u63d0\u793a\u5e76\u9000\u51fa\uff0c\u4e0d\u4f1a\u52a8\u4efb\u4f55\u6587\u4ef6\u3002',
        '     \u8fd9\u662f\u4e3a\u4e86\u907f\u514d\u53ea\u66ff\u6362\u4e00\u534a\uff08exe / \u7740\u8272\u5668 / \u754c\u9762\u4e0d\u5339\u914d\uff09\u3002\u8bf7\u5b8c\u5168\u9000\u51fa Lumivo \u540e\u518d\u8fd0\u884c\u3002',
        '   * \u82e5\u4ecd\u63d0\u793a\u300c\u65e0\u6cd5\u5199\u5165\u300d\uff0c\u7528\u4efb\u52a1\u7ba1\u7406\u5668\u7ed3\u675f lumivo_qml_ui.exe \u518d\u8bd5\u3002',
        '   * \u60f3\u77e5\u9053\u5f53\u524d\u662f\u54ea\u4e2a\u7248\u672c\uff1a\u770b lumivo_qml_ui.exe \u7684\u5927\u5c0f\uff08\u5b9a\u5236\u7248\u7ea6 5.6 MB\uff0c\u4f5c\u8005\u7248\u66f4\u5927\uff09\u3002',
        '   * \u60f3\u624b\u52a8\u8fd8\u539f\u4f5c\u8005\u539f\u7248\uff1a\u628a\u5404 *.orig \u590d\u5236\u56de\u539f\u540d\uff0c\u5e76\u7528 qml.orig\\Lumivo \u8986\u76d6 qml\\Lumivo\u3002',
        '',
        '',
        '\u6784\u5efa\u4fe1\u606f\u89c1\u540c\u76ee\u5f55\u300c\u672c\u673a\u6784\u5efa\u8bf4\u660e.txt\u300d\uff1b\u5b8c\u6574\u5b9a\u5236\u4e0e\u8e29\u5751\u8bb0\u5f55\u89c1\u6e90\u7801\u4ed3\u5e93 CUSTOM_LEDGER.md\u3002',
    ]
    return '\n'.join(lines) + '\n'


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--package', required=True)
    ap.add_argument('--build', required=True)
    ap.add_argument('--repo', required=True)
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--pkg-label', default='', help='Version label written into the notes file, e.g. "NVIDIA 2.0.4"')
    args = ap.parse_args()

    for label, p in (('package folder', args.package), ('build folder', args.build), ('source folder', args.repo)):
        if not os.path.isdir(p):
            print('Cannot find the %s: %s' % (label, p))
            return 2

    live = os.path.join(args.package, 'lumivo_qml_ui.exe')
    built = os.path.join(args.build, 'lumivo_qml_ui.exe')
    if os.path.isfile(live) and os.path.isfile(built) and sha(live) == sha(built):
        print('Note: the exe in the package folder already matches the build output (it looks like the custom build).')
        print('      If that is not expected, restore the author build from *.orig first, then run this tool again.')
        print()

    other, qml_diff, notes = collect_diff(args.package, args.build, args.repo)
    print('=' * 78)
    print('Comparison result')
    print('=' * 78)
    for n in notes:
        print('  ' + n)
    print()
    print('  Files in the switch set:')
    for rel, a, b in other:
        print('     %-38s author %9d B / custom %9d B' % (rel, size(a), size(b)))
    print('     %-38s %d files differ (whole-folder sync)' % ('qml\\Lumivo\\', len(qml_diff)))
    for rel, a, b in qml_diff:
        print('        %-32s author %7d / custom %7d' % (rel, size(a), size(b)))

    if not args.apply:
        print()
        print('(--apply not given; no files were changed)')
        return 0

    print()
    print('=' * 78)
    print('Backing up and generating scripts')
    print('=' * 78)
    for rel, a, b in other:
        if not (a and os.path.isfile(a) and os.path.isfile(b)):
            print('  ★ Skipped (missing file): %s' % rel)
            continue
        shutil.copy2(a, os.path.join(args.package, rel + '.orig'))
        shutil.copy2(b, os.path.join(args.package, rel + '.p5'))
        print('  %-38s -> .orig / .p5' % rel)

    qo = os.path.join(args.package, 'qml.orig', 'Lumivo')
    qp = os.path.join(args.package, 'qml.p5', 'Lumivo')
    for target, src in ((qo, os.path.join(args.package, 'qml', 'Lumivo')),
                        (qp, os.path.join(args.repo, 'qml', 'Lumivo'))):
        if os.path.isdir(target):
            shutil.rmtree(target)
        shutil.copytree(src, target)
        print('  %-38s -> %d files' % (os.path.relpath(target, args.package), len(os.listdir(target))))

    # Output file names and the default label are Chinese (escaped).
    write_gbk_crlf(os.path.join(args.package, '\u542f\u52a8-P5\u4fee\u590d\u7248.cmd'), build_cmd(True, other, qml_diff))
    write_gbk_crlf(os.path.join(args.package, '\u542f\u52a8-\u4f5c\u8005\u5b8c\u6574\u7248.cmd'), build_cmd(False, other, qml_diff))
    write_utf8(os.path.join(args.package, '\u7248\u672c\u5207\u6362\u8bf4\u660e.txt'),
               build_switch_doc(other, qml_diff, args.pkg_label or '\u4f5c\u8005\u53d1\u884c\u7248'), bom=True)
    print('  Generated the P5 launcher .cmd, the author launcher .cmd and the switch notes .txt')

    for rel, _a, b in other:
        if os.path.isfile(b):
            shutil.copy2(b, os.path.join(args.package, rel))
    if os.path.isdir(qp):
        shutil.rmtree(os.path.join(args.package, 'qml', 'Lumivo'))
        shutil.copytree(qp, os.path.join(args.package, 'qml', 'Lumivo'))
    print('  Active files set to the custom build')
    return 0


if __name__ == '__main__':
    sys.exit(main())
