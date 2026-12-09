"""Keep i18n/catalog.json in step with the translatable strings in the sources.

usage: python -B scripts/i18n/extract.py [--check]

Catalog layout: {"entries": [...]}, one object per source string. English is the source
language and the lookup key: every entry has a non-empty "en" field, an optional "ctx"
(disambiguation; the runtime in src/ui/UiLanguage.cpp matches any context), "src" (where the
string was first seen) and one field per translation language in LANGS. Other fields (such as
"note") are kept as they are. std::format slots ({}, {:.1f}) and %1..%9 stay in the key; the
runtime matches them as patterns.

Sources scanned:
  * QML: the argument of every qsTr("...") / qsTr("...", "ctx") under qml/;
  * C++: tr("...") / tr("...", "ctx") and QCoreApplication::translate("Class", "...") in
    src/, apps/ and include/ (adjacent literals "a" "b" are joined, as the compiler does).
Engine and status messages shown through uiText() are plain literals that cannot be told
apart from other English text, so they are not collected; their catalog entries are kept.

Write mode (no arguments) never drops an entry or changes an existing translation: it keeps
every entry as it is, adds an entry with empty translations for each collected string the
catalog does not have yet, and writes the entries sorted by (en, ctx). It refuses to write
when the catalog itself is invalid (see below). The file's line endings are kept.

--check writes nothing. It exits 1 only for problems in the catalog itself, which are
deterministic and independent of the source scanning heuristics:
  * the file is missing, is not valid UTF-8 JSON or is not {"entries": [...]};
  * an entry is not an object, has no non-empty string "en", or has a non-string "ctx",
    "src" or translation field;
  * an entry still uses the retired Chinese layout ("zh" / "zh-TW" fields);
  * two entries share the same (en, ctx) key;
  * a translation's placeholders differ from its source ({} count or the %1..%9 set), which
    would break std::format / QString::arg at runtime.
Source strings missing from the catalog and empty translations are only listed as warnings
(exit 0), so a new string does not break unrelated CI jobs before it is translated.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / 'i18n/catalog.json'
SOURCE = 'en'
LANGS = ('ja', 'ko', 'es', 'fr', 'de', 'pt-BR', 'ru', 'tr')
RETIRED = ('zh', 'zh-TW')
ESC = {'n': '\n', 't': '\t', 'r': '\r', '"': '"', "'": "'", '\\': '\\', '0': '\0'}
SHOWN = 20


def unescape(body):
    out, i = [], 0
    while i < len(body):
        c = body[i]
        if c == '\\' and i + 1 < len(body):
            nxt = body[i + 1]
            if nxt == 'u' and i + 5 < len(body):
                out.append(chr(int(body[i + 2:i + 6], 16)))
                i += 6
                continue
            out.append(ESC.get(nxt, nxt))
            i += 2
            continue
        out.append(c)
        i += 1
    return ''.join(out)


def blank_comments(text):
    """Replace // and /* */ comments with spaces; keep string and character literals."""
    out, i, n = [], 0, len(text)
    while i < n:
        if text.startswith('//', i):
            j = text.find('\n', i)
            j = n if j < 0 else j
            out.append(' ' * (j - i))
            i = j
            continue
        if text.startswith('/*', i):
            j = text.find('*/', i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r'[^\n]', ' ', text[i:j]))
            i = j
            continue
        if text[i] in '"\'':
            q, j = text[i], i + 1
            while j < n and text[j] != q and text[j] != '\n':
                j += 2 if text[j] == '\\' else 1
            out.append(text[i:j + 1])
            i = j + 1
            continue
        out.append(text[i])
        i += 1
    return ''.join(out)


LITERAL = re.compile(r'\s*(?:u8|L)?"((?:[^"\\\n]|\\.)*)"')


def literal_run(text, pos):
    """Join adjacent string literals starting at pos. Returns (value, end) or (None, pos)."""
    parts = []
    while True:
        m = LITERAL.match(text, pos)
        if not m:
            break
        parts.append(unescape(m.group(1)))
        pos = m.end()
    return (''.join(parts), pos) if parts else (None, pos)


def call_strings(text, opener):
    """Yield (source, ctx) for every opener("source"[, "ctx"]) call with literal arguments."""
    for m in opener.finditer(text):
        value, end = literal_run(text, m.end())
        if value is None:
            continue
        ctx = ''
        comma = re.match(r'\s*,', text[end:])
        if comma:
            extra, _ = literal_run(text, end + comma.end())
            ctx = extra or ''
        yield value, ctx


QML_TR = re.compile(r'\bqsTr\s*\(')
CPP_TR = re.compile(r'(?<![\w.])(?:\w+::)?tr\s*\(')
CPP_TRANSLATE = re.compile(r'\btranslate\s*\(\s*"(?:[^"\\\n]|\\.)*"\s*,')


def collect():
    """Map (en, ctx) -> first source file that uses it."""
    found = {}

    def add(s, where, ctx=''):
        if s:
            found.setdefault((s, ctx), where)

    qml_root = ROOT / 'qml/Lumivo'
    for f in sorted((ROOT / 'qml').rglob('*.qml')):
        # Existing entries name QML sources relative to qml/Lumivo as "qml/<file>".
        rel = f.relative_to(qml_root if f.is_relative_to(qml_root) else ROOT / 'qml').as_posix()
        text = blank_comments(f.read_text(encoding='utf-8'))
        for s, ctx in call_strings(text, QML_TR):
            add(s, 'qml/' + rel, ctx)
    cpp = []
    for d in ('src', 'apps', 'include'):
        for pattern in ('*.cpp', '*.h', '*.hpp'):
            cpp += (ROOT / d).rglob(pattern)
    for f in sorted(set(cpp)):
        rel = f.relative_to(ROOT).as_posix()
        text = blank_comments(f.read_text(encoding='utf-8', errors='replace'))
        for opener in (CPP_TR, CPP_TRANSLATE):
            for s, ctx in call_strings(text, opener):
                add(s, rel, ctx)
    return found


def placeholders(s):
    return (len(re.findall(r'\{[^{}]*\}', s)), sorted(set(re.findall(r'%\d', s))))


def load_catalog():
    """Return (entries, newline, errors); errors are fatal catalog problems."""
    if not CATALOG.is_file():
        return [], '\n', [f'{CATALOG.relative_to(ROOT).as_posix()} does not exist']
    try:
        with CATALOG.open(encoding='utf-8', newline='') as stream:
            raw = stream.read()
        document = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        return [], '\n', [f'catalog is not valid UTF-8 JSON: {exc}']
    newline = '\r\n' if '\r\n' in raw else '\n'
    if not isinstance(document, dict) or not isinstance(document.get('entries'), list):
        return [], newline, ['catalog must be an object with an "entries" list']
    errors, seen = [], {}
    for i, e in enumerate(document['entries']):
        where = f'entry {i}'
        if not isinstance(e, dict):
            errors.append(f'{where}: not an object')
            continue
        if not isinstance(e.get(SOURCE), str) or not e[SOURCE]:
            errors.append(f'{where}: missing or empty "{SOURCE}"')
            continue
        where = f'entry {i} {e[SOURCE]!r}'
        retired = [k for k in RETIRED if k in e]
        if retired:
            errors.append(f'{where}: retired field(s) {", ".join(retired)}')
        for k in ('ctx', 'src', *LANGS):
            if k in e and not isinstance(e[k], str):
                errors.append(f'{where}: "{k}" must be a string')
        ctx = e.get('ctx', '')
        key = (e[SOURCE], ctx if isinstance(ctx, str) else '')
        if key in seen:
            errors.append(f'{where}: duplicate of entry {seen[key]}' + (f' (ctx={key[1]!r})' if key[1] else ''))
        else:
            seen[key] = i
        for lang in LANGS:
            t = e.get(lang)
            if isinstance(t, str) and t and placeholders(t) != placeholders(e[SOURCE]):
                errors.append(f'{where}: placeholder mismatch [{lang}] -> {t!r}')
    return document['entries'], newline, errors


def new_entry(key, src):
    en, ctx = key
    e = {SOURCE: en}
    if ctx:
        e['ctx'] = ctx
    e['src'] = src
    for lang in LANGS:
        e[lang] = ''
    return e


def main():
    # CI consoles may use a legacy code page; never fail while printing a translation.
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, 'reconfigure'):
            stream.reconfigure(encoding='utf-8', errors='backslashreplace')
    check = '--check' in sys.argv
    entries, newline, errors = load_catalog()
    for message in errors:
        print(f'error: {message}')
    if errors:
        print(f'catalog errors={len(errors)}; nothing written')
        sys.exit(1)
    found = collect()
    keys = {(e[SOURCE], e.get('ctx', '')) for e in entries}
    # The runtime ignores the context, so a string already present under another
    # context is shown translated and does not need a second entry.
    texts = {e[SOURCE] for e in entries}
    added = sorted(k for k in found if k not in keys and k[0] not in texts)
    not_collected = len(keys - set(found))
    missing = {lang: sum(1 for e in entries if not e.get(lang)) for lang in LANGS}
    print(f'entries={len(entries)} collected={len(found)} not_in_catalog={len(added)} '
          f'not_collected={not_collected} missing={missing}')
    if check:
        for en, ctx in added[:SHOWN]:
            print(f'warning: not in catalog: {en!r}' + (f' ctx={ctx!r}' if ctx else '')
                  + f' ({found[(en, ctx)]})')
        if len(added) > SHOWN:
            print(f'warning: ... {len(added) - SHOWN} more strings not in catalog')
        gaps = [(e, [lang for lang in LANGS if not e.get(lang)]) for e in entries]
        gaps = [(e, langs) for e, langs in gaps if langs]
        for e, langs in gaps[:SHOWN]:
            print(f'warning: missing {",".join(langs)}: {e[SOURCE]!r}')
        if len(gaps) > SHOWN:
            print(f'warning: ... {len(gaps) - SHOWN} more entries with missing translations')
        print('catalog OK')
        return
    merged = entries + [new_entry(k, found[k]) for k in added]
    merged.sort(key=lambda e: (e[SOURCE], e.get('ctx', '')))
    text = json.dumps({'entries': merged}, ensure_ascii=False, indent=1) + '\n'
    CATALOG.parent.mkdir(exist_ok=True)
    with CATALOG.open('w', encoding='utf-8', newline='') as stream:
        stream.write(text.replace('\n', newline))
    print(f'wrote {len(merged)} entries ({len(added)} added)')


if __name__ == '__main__':
    main()
