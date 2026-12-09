// SPDX-License-Identifier: GPL-3.0-only
#pragma once

namespace lumivo::ui::translationPrompt {
// Model instructions are independent of the interface language. They are written in Chinese on
// purpose (escaped here): "chinese" asks the model to translate the %1 dialogue in the user message
// into %2, keep names, places and numbers exact, and output only the Chinese translation of the
// current line; "previousChinese" introduces the earlier %1 dialogue as reference only; the last
// three are the language names "English", "Simplified Chinese" and "Traditional Chinese".
inline constexpr auto chinese = u"\u628A\u5F53\u524D\u7528\u6237\u6D88\u606F\u4E2D\u7684%1\u5BF9\u767D\u7FFB\u8BD1\u6210%2\u3002\u51C6\u786E\u4FDD\u7559\u4EBA\u540D\u3001\u5730\u70B9\u548C\u6570\u5B57\u3002\u53EA\u8F93\u51FA\u5F53\u524D\u8FD9\u53E5\u7684\u4E2D\u6587\u8BD1\u6587\u3002";
inline constexpr auto previousChinese = u"\n\u4EE5\u4E0B\u662F\u524D\u9762\u7684%1\u5BF9\u767D\uFF0C\u4EC5\u4F9B\u53C2\u8003\uFF1A\n%2";
inline constexpr auto english = u"\u82F1\u6587";
inline constexpr auto simplified = u"\u7B80\u4F53\u4E2D\u6587";
inline constexpr auto traditional = u"\u7E41\u9AD4\u4E2D\u6587";
}
