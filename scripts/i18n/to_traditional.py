"""Fill the zh-TW column of i18n/catalog.json from the Simplified source.

usage: python -B scripts/i18n/to_traditional.py [--all]

Taiwan wording first (Taiwan terms for words such as video, graphics card, default ...),
then Windows' own Simplified -> Traditional character mapping (LCMapStringEx,
LCMAP_TRADITIONAL_CHINESE). Only empty zh-TW cells are filled unless --all is given, so
hand corrections stay.

Note: the catalog is now keyed by English ("en") and Chinese is no longer a UI language, so
this script only applies to the earlier zh / zh-TW catalog layout. The term tables below are
Chinese text by design and are written with \\u escapes.
"""
import ctypes
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / 'i18n/catalog.json'

# Simplified phrase -> Taiwan phrase (already Traditional). Longest first when applied.
TERMS = {
    '\u8d85\u5206\u8fa8\u7387': '\u8d85\u89e3\u6790\u5ea6', '\u8d85\u5206': '\u8d85\u89e3\u6790', '\u5206\u8fa8\u7387': '\u89e3\u6790\u5ea6',
    '\u5c4f\u5e55\u6355\u83b7': '\u87a2\u5e55\u64f7\u53d6', '\u5168\u5c4f': '\u5168\u87a2\u5e55', '\u5c4f\u5e55': '\u87a2\u5e55', '\u5f55\u5c4f\u8f6f\u4ef6': '\u87a2\u5e55\u9304\u5f71\u8edf\u9ad4', '\u5f55\u5c4f': '\u87a2\u5e55\u9304\u5f71',
    '\u91c7\u96c6\u5361': '\u64f7\u53d6\u5361', '\u91c7\u96c6': '\u64f7\u53d6', '\u6355\u83b7': '\u64f7\u53d6',
    '\u89c6\u9891': '\u5f71\u7247', '\u97f3\u9891': '\u97f3\u8a0a', '\u663e\u5361': '\u986f\u793a\u5361', '\u663e\u5b58': '\u986f\u793a\u8a18\u61b6\u9ad4', '\u5185\u5b58': '\u8a18\u61b6\u9ad4',
    '\u9ed8\u8ba4': '\u9810\u8a2d', '\u8bbe\u7f6e': '\u8a2d\u5b9a', '\u6587\u4ef6\u5939': '\u8cc7\u6599\u593e', '\u6587\u4ef6\u540d': '\u6a94\u540d', '\u6587\u4ef6': '\u6a94\u6848',
    '\u8f6f\u4ef6': '\u8edf\u9ad4', '\u786c\u4ef6': '\u786c\u9ad4', '\u7f51\u7edc': '\u7db2\u8def', '\u5c40\u57df\u7f51': '\u5340\u57df\u7db2\u8def', '\u4ee5\u592a\u7f51': '\u4e59\u592a\u7db2\u8def',
    '\u9f20\u6807': '\u6ed1\u9f20', '\u952e\u76d8': '\u9375\u76e4', '\u5feb\u6377\u952e': '\u5feb\u901f\u9375', '\u624b\u67c4': '\u624b\u628a', '\u89e6\u6478\u677f': '\u89f8\u63a7\u677f',
    '\u8d28\u91cf': '\u54c1\u8cea', '\u753b\u8d28': '\u756b\u8cea', '\u4fe1\u606f': '\u8cc7\u8a0a', '\u52a0\u8f7d': '\u8f09\u5165', '\u4fdd\u5b58': '\u5132\u5b58', '\u6253\u5f00': '\u958b\u555f',
    '\u652f\u6301': '\u652f\u63f4', '\u8fd0\u884c\u5e93': '\u57f7\u884c\u5eab', '\u8fd0\u884c': '\u57f7\u884c', '\u4f18\u5316': '\u6700\u4f73\u5316', '\u754c\u9762': '\u4ecb\u9762', '\u63d2\u4ef6': '\u5916\u639b',
    '\u9a71\u52a8\u7a0b\u5e8f': '\u9a45\u52d5\u7a0b\u5f0f', '\u670d\u52a1\u5668': '\u4f3a\u670d\u5668', '\u8d26\u53f7': '\u5e33\u865f', '\u9000\u51fa\u767b\u5f55': '\u767b\u51fa', '\u767b\u5f55': '\u767b\u5165',
    '\u5237\u65b0\u7387': '\u66f4\u65b0\u7387', '\u7a0b\u5e8f': '\u7a0b\u5f0f', '\u6570\u636e': '\u8cc7\u6599', '\u521b\u5efa': '\u5efa\u7acb', '\u8bbe\u5907': '\u88dd\u7f6e', '\u7528\u6237': '\u4f7f\u7528\u8005',
    '\u9009\u9879': '\u9078\u9805', '\u6a21\u677f': '\u7bc4\u672c', '\u7f13\u5b58': '\u5feb\u53d6', '\u7ebf\u7a0b': '\u57f7\u884c\u7dd2', '\u8fdb\u7a0b': '\u8655\u7406\u7a0b\u5e8f', '\u56fe\u6807': '\u5716\u793a',
    '\u6587\u672c': '\u6587\u5b57', '\u526a\u8d34\u677f': '\u526a\u8cbc\u7c3f', '\u7c98\u8d34': '\u8cbc\u4e0a', '\u5b9e\u65f6': '\u5373\u6642', '\u6fc0\u6d3b': '\u555f\u7528', '\u7981\u7528': '\u505c\u7528',
    '\u5378\u8f7d': '\u89e3\u9664\u5b89\u88dd', '\u5bfc\u51fa': '\u532f\u51fa', '\u5bfc\u5165': '\u532f\u5165', '\u83dc\u5355': '\u9078\u55ae', '\u7a97\u53e3': '\u8996\u7a97', '\u94fe\u63a5': '\u9023\u7d50',
    '\u5b57\u4f53': '\u5b57\u578b', '\u5149\u6807': '\u6e38\u6a19', '\u7801\u7387': '\u4f4d\u5143\u7387', '\u6bd4\u7279\u7387': '\u4f4d\u5143\u7387', '\u961f\u5217': '\u4f47\u5217', '\u62d6\u52a8': '\u62d6\u66f3',
    '\u6eda\u52a8': '\u6372\u52d5', '\u5168\u5c40': '\u5168\u57df', '\u5185\u7f6e': '\u5167\u5efa', '\u81ea\u5e26': '\u5167\u5efa', '\u7740\u8272\u5668': '\u8457\u8272\u5668', '\u786c\u4ef6\u52a0\u901f': '\u786c\u9ad4\u52a0\u901f',
    '\u914d\u7f6e': '\u8a2d\u5b9a', '\u5bbd\u5e26': '\u5bec\u983b', '\u56de\u8f66': 'Enter',
    # One-to-many characters Windows' mapping leaves alone or gets wrong.
    '\u590d\u5236': '\u8907\u88fd', '\u91cd\u590d': '\u91cd\u8907', '\u590d\u6742': '\u8907\u96dc', '\u56de\u590d': '\u56de\u8986', '\u5408\u5e76': '\u5408\u4f75', '\u65e5\u5fd7': '\u65e5\u8a8c',
    '\u6807\u5fd7': '\u6a19\u8a8c', '\u6e38\u620f': '\u904a\u6232', '\u6e38\u73a9': '\u904a\u73a9', '\u5173\u7cfb': '\u95dc\u4fc2', '\u8054\u7cfb': '\u806f\u7e6b', '\u6807\u7b7e': '\u6a19\u7c64',
    '\u6821\u51c6': '\u6821\u6e96', '\u4e3a\u51c6': '\u70ba\u6e96', '\u91c7\u6837': '\u53d6\u6a23', '\u9879\u76ee': '\u5c08\u6848', '\u8017\u5c3d': '\u8017\u76e1', '\u53d1\u5e03': '\u767c\u4f48', '\u6307\u9488': '\u6307\u6a19', '\u517c\u5bb9': '\u76f8\u5bb9',
}
# After the mapping: characters it leaves Simplified, and its U+81FA where Taiwan writes U+53F0.
AFTER = {'\u540e': '\u5f8c', '\u91cc': '\u88e1', '\u5e76': '\u4e26', '\u4e8e': '\u65bc', '\u8303': '\u7bc4', '\u4f59': '\u9918', '\u4e48': '\u9ebc', '\u51e0': '\u5e7e',
         '\u51b2': '\u885d', '\u6c96': '\u885d', '\u677e': '\u9b06', '\u81fa': '\u53f0'}

LCMAP_TRADITIONAL_CHINESE = 0x04000000
_kernel = ctypes.windll.kernel32


def to_traditional(text):
    for simplified in sorted(TERMS, key=len, reverse=True):
        text = text.replace(simplified, TERMS[simplified])
    size = _kernel.LCMapStringEx('zh-CN', LCMAP_TRADITIONAL_CHINESE, text, len(text), None, 0, None, None, None)
    buf = ctypes.create_unicode_buffer(size + 1)
    _kernel.LCMapStringEx('zh-CN', LCMAP_TRADITIONAL_CHINESE, text, len(text), buf, size, None, None, None)
    out = buf.value[:size]
    return ''.join(AFTER.get(ch, ch) for ch in out)


def main():
    data = json.loads(CATALOG.read_text(encoding='utf-8'))
    filled = 0
    for e in data['entries']:
        if e.get('zh-TW') and '--all' not in sys.argv:
            continue
        e['zh-TW'] = to_traditional(e['zh'])
        filled += 1
    CATALOG.write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    print('zh-TW filled', filled)


if __name__ == '__main__':
    main()
