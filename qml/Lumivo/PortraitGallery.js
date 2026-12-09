.pragma library

var files = ["dawn-ridge.jpg","blue-hour.jpg","tidal-light.jpg","desert-dusk.jpg"]

var translations = {
    "zh-CN": { // Simplified Chinese (CJK text written as \u escapes)
        "title": "\u4e24\u4fa7\u80cc\u666f",
        "black": "Blacks",
        "builtin": "Built-in",
        "custom": "Custom",
        "slideshow": "\u5e7b\u706f\u7247",
        "interval": "\u6bcf 20 \u79d2\u968f\u673a\u66f4\u6362\u5de6\u53f3\u4e24\u4fa7\u7684\u7ad6\u56fe\u3002",
        "preview": "\u5de6\u53f3\u9884\u89c8",
        "select": "\u70b9\u51fb\u5de6\u56fe\u6216\u53f3\u56fe\uff0c\u4e3a\u8fd9\u4e00\u4fa7\u9009\u56fe\u3002",
        "left": "\u5de6\u4fa7",
        "right": "\u53f3\u4fa7",
        "brightness": "\u80cc\u666f\u56fe\u4eae\u5ea6",
        "images": "Image"
    },
    "zh-TW": { // Traditional Chinese
        "title": "\u5169\u5074\u80cc\u666f",
        "black": "Blacks",
        "builtin": "\u5167\u5efa",
        "custom": "\u81ea\u8a02",
        "slideshow": "\u6295\u5f71\u7247",
        "interval": "\u6bcf 20 \u79d2\u96a8\u6a5f\u66f4\u63db\u5de6\u53f3\u5169\u5074\u7684\u76f4\u5f0f\u5716\u7247\u3002",
        "preview": "\u5de6\u53f3\u9810\u89bd",
        "select": "\u9ede\u9078\u5de6\u5716\u6216\u53f3\u5716\uff0c\u70ba\u8a72\u5074\u9078\u5716\u3002",
        "left": "\u5de6\u5074",
        "right": "\u53f3\u5074",
        "brightness": "\u80cc\u666f\u5716\u4eae\u5ea6",
        "images": "\u5716\u7247"
    },
    "en": {
        "title": "Side backgrounds",
        "black": "Black",
        "builtin": "Built-in",
        "custom": "Custom",
        "slideshow": "Slideshow",
        "interval": "Both sides change to random portraits every 20 seconds.",
        "preview": "Side previews",
        "select": "Select a preview to choose the image for that side.",
        "left": "Left",
        "right": "Right",
        "brightness": "Background brightness",
        "images": "Images"
    },
    "ko": { // Korean
        "title": "\uce21\uba74 \ubc30\uacbd",
        "black": "\uac80\uc815",
        "builtin": "\uae30\ubcf8 \uc774\ubbf8\uc9c0",
        "custom": "\uc0ac\uc6a9\uc790 \uc9c0\uc815",
        "slideshow": "\uc2ac\ub77c\uc774\ub4dc \uc1fc",
        "interval": "20\ucd08\ub9c8\ub2e4 \uc591\ucabd \uc138\ub85c \uc774\ubbf8\uc9c0\uac00 \ubb34\uc791\uc704\ub85c \ubc14\ub01d\ub2c8\ub2e4.",
        "preview": "\uc88c\uc6b0 \ubbf8\ub9ac\ubcf4\uae30",
        "select": "\ubbf8\ub9ac\ubcf4\uae30\ub97c \ub20c\ub7ec \ud574\ub2f9 \uce21\uba74\uc758 \uc774\ubbf8\uc9c0\ub97c \uc120\ud0dd\ud569\ub2c8\ub2e4.",
        "left": "\uc67c\ucabd",
        "right": "\uc624\ub978\ucabd",
        "brightness": "\ubc30\uacbd \ubc1d\uae30",
        "images": "\uc774\ubbf8\uc9c0"
    },
    "ja": { // Japanese
        "title": "\u5de6\u53f3\u306e\u80cc\u666f",
        "black": "\u9ed2",
        "builtin": "\u5185\u8535",
        "custom": "\u30ab\u30b9\u30bf\u30e0",
        "slideshow": "\u30b9\u30e9\u30a4\u30c9\u30b7\u30e7\u30fc",
        "interval": "20 \u79d2\u3054\u3068\u306b\u5de6\u53f3\u306e\u7e26\u9577\u753b\u50cf\u3092\u30e9\u30f3\u30c0\u30e0\u306b\u5207\u308a\u66ff\u3048\u307e\u3059\u3002",
        "preview": "\u30d7\u30ec\u30d3\u30e5\u30fc",
        "select": "\u5de6\u53f3\u306e\u30d7\u30ec\u30d3\u30e5\u30fc\u3092\u9078\u3093\u3067\u753b\u50cf\u3092\u5909\u66f4\u3057\u307e\u3059\u3002",
        "left": "\u5de6\u5074",
        "right": "\u53f3\u5074",
        "brightness": "\u80cc\u666f\u306e\u660e\u308b\u3055",
        "images": "\u753b\u50cf"
    }
}

function words(locale) {
    return translations[locale] || translations[locale.split("-")[0]] || translations["zh-CN"]
}
