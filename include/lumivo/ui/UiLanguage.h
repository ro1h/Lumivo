#pragma once
// Interface language (Settings > Interface language). English is the source language:
// every user-visible string in QML (qsTr) and C++ (tr) is written in it and is itself
// the lookup key. i18n/catalog.json, compiled into the executable, maps each source
// string to each supported locale; a missing entry shows the English source.
#include <QString>
#include <string>

namespace lumivo::ui::i18n {

// An explicit supported locale wins. Otherwise use the system language, falling back to English.
QString resolve(const QString& preference);
// Installs the translator for `code` on the application (en removes it).
// Returns false when the catalog has no column for it; the source text then shows.
bool apply(const QString& code);
QString current();

// Text that did not pass through tr()/qsTr(): engine status and error messages and
// fixed tables. Exact catalog match first, then the catalog's message patterns
// (std::format "{}" slots and "…:" prefixes with a fullwidth colon), then piece by piece across the fullwidth semicolon,
// "\n" and " · ". Text with no match comes back unchanged.
QString text(const QString& source);
QString text(const std::wstring& source);

} // namespace lumivo::ui::i18n
