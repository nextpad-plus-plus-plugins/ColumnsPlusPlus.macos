# Columns++ for Notepad++ — macOS port

A macOS port of [Columns++ for Notepad++](https://github.com/Coises/ColumnsPlusPlus)
by Randall Joseph Fellmy (Coises), built for the macOS port of Notepad++
(Nextpad++). Columns++ provides features for working with text and data arranged
in columns: **elastic tabstops**, column alignment, sorting, search/replace within
a region, per-row **Calculate** expressions, **Timestamps** conversion, numeric
add/average and separated-values conversion.

Original Windows plugin © 2023–2026 Randall Joseph Fellmy, released under the GNU
GPL v3 (or, at your option, any later version). This port preserves that license
(see `LICENSE.txt`). The original README/changelog are kept as
`README.windows.md` / `CHANGELOG.windows.md`.

## What is ported

All column-editing goes through Scintilla's `SCI_*` interface via the host plugin
API (the current Scintilla view is resolved with `NPPM_GETCURRENTSCINTILLA`).

| Menu command | Status |
|---|---|
| **Elastic tabstops** (toggle) | ✅ full port of the analyze→layout-tree→`SCI_ADDTABSTOP`/`SCI_CLEARTABSTOPS` engine |
| **Profile…** | ✅ profile editor + disable-thresholds (load a saved profile, edit fields, apply) |
| **Search…** (find/replace in a rectangular or multiple-selection region) | ✅ modeless panel; Normal/Extended/Regex; regex-calculate substitutions; region indicators; config round-trip |
| **Calculate…** (per-row formula with cross-row references) | ✅ **ExprTk** engine (`col`/`reg`/`tab`/`last`); result inserted as an aligned column |
| **Timestamps…** (counter ⇄ date/time) | ✅ Unix/FILETIME/Excel 1900/1904; generic + pattern date parsers; locale & time-zone via `NSDateFormatter` + vendored Hinnant date/tz (OS tzdb) |
| **Time formats…** (scalar-unit / partial-rule / segment settings) | ✅ |
| **Align left / right / numeric** | ✅ |
| **Align…** (first/last/regex, margin) | ✅ (regex via `NSRegularExpression` / ICU) |
| **Sort ascending/descending (binary / locale / numeric)** | ✅ |
| **Sort…** (whole-line/column, binary/locale/numeric/width, entire-column/ignore-blanks/tabbed/regex keys, multi-key `2,1d,3an` specs, locale picker) | ✅ |
| **Add numbers… / Average numbers…** | ✅ (with the results dialog: thousands/decimals/time, copy-to-clipboard, insert) |
| **Convert tabs to spaces** | ✅ (tab-correct, pixel-accurate) |
| **Convert separated values to tabs… / tabs to separated values…** | ✅ (full CSV dialog: separator, quote/apostrophe/escape, backslash/URL/replace encodings, keep-separator, preserve-quotes) |
| **Decimal separator is comma** (toggle) | ✅ |
| **Select Up / Left / Right / Down / Enclose / Extend Selection** | ✅ |
| **Options…** | ✅ (the options the ported features honour) |
| **Help/About…** | ✅ |

The number parser/formatter (currency symbols, sign handling, thousands grouping,
colon-separated time values) is ported verbatim and unit-tested.

## Fidelity notes

Every Windows command is ported. A few subsystems are backed by different
macOS-native machinery, with the minor reductions noted below.

* **Regex** (Align / Sort / Search / Calculate) uses **`NSRegularExpression`
  (ICU)** in place of the Windows Boost.Regex + Unicode Character Database. Named
  groups `(?<x>…)`, look-behind and `\p{…}` Unicode property classes are supported,
  and matching is code-point-correct (never mid-character on CJK). Not carried
  over: grapheme-cluster `\X`, matching within invalid UTF-8, and — in replacement
  templates — Boost `format_all` conditionals `(?N:a:b)`. `$1` / `${name}` / `\1` /
  `\U…\E` / `` $` `` / `$'` all work.
* **Timestamps / Time formats** use the vendored **Howard Hinnant date/tz**
  library (`USE_OS_TZDB` — it reads macOS `/usr/share/zoneinfo` and `leapseconds`),
  because the toolchain's C++20 `std::chrono` tzdb / `utc_clock` is absent.
  Localised month / day / AM-PM names and locale-long/short formatting come from
  `NSDateFormatter` / `NSLocale`. Counters use an explicit 100 ns tick type (macOS
  `system_clock` is microseconds, not Windows' 100 ns). Not carried over: the live
  "example output" preview; the custom-counter (epoch/unit) editor UI (the four
  presets — Unix / FILETIME / Excel 1900 / 1904 — plus a stored custom value work);
  and Windows' region→city cascading time-zone picker (a single searchable zone
  combo is used instead).
* **Search** Replace-All runs synchronously (no cancellable progress dialog for a
  very large region); the match reveal uses a simpler viewport scroll than the
  Windows pixel-exact math.
* **Calculate** uses the vendored **ExprTk** expression-evaluation library, the
  same engine as the Windows build.

## Platform notes / host limitations

* **Locale sort** uses Foundation collation (`-[NSString compare:options:range:locale:]`)
  in place of the Windows `LCMapStringEx(LCMAP_SORTKEY)`. macOS ships ICU only as a
  private library with versioned symbols, so the supported Foundation API is used;
  the case / diacritics / numeric-digits / symbols flags map to
  `NSStringCompareOptions`.
* **No progress dialog** for slow elastic-tabstop layout (the Windows build paces
  one with `GetTickCount64`). The work runs synchronously; elastic tabstops is
  auto-disabled for files over 1000 KB / 5000 lines (the same default guard), which
  bounds the per-keystroke cost. These thresholds are editable in **Profile…**.
* **Mouse-drag rectangular selections** re-fit on the next `SCN_UPDATEUI` (the
  Windows build defers to mouse-button-up via `GetKeyState`, which a plugin can't
  poll on macOS). Keyboard selections are identical; a live drag settles on
  mouse-up.
* **"Show Columns++ on the menu bar"** is preserved in config but inert — menu
  placement is fixed on macOS (no `HMENU` surgery).
* The Windows rectangular-selection "numeric keypad" picker dialog is reimplemented
  as an `NSAlert` offering the same directions; the common auto-extend cases are
  unchanged.
* No toolbar icons (the Windows plugin ships none).

## Configuration

Settings persist to **`ColumnsPlusPlus.data`** in the plugin config dir
(`NPPM_GETPLUGINSCONFIGDIR`), in the **same on-disk format** as the Windows build
(UTF-8 BOM, `Notepad++ Columns++ Configuration 5 1` header, TAB-delimited
sections, `0`/`1` booleans, lowercase enum keywords, backslash-delimited history
capped at 16 entries). The LastSettings, Sort, Align, Calculate, Search, Timestamps,
Profile and Extensions sections are read and written; the Windows-only Update
(auto-updater) section is read but ignored.

## Build

```sh
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
```

Produces a universal (`arm64;x86_64`) `ColumnsPlusPlus.dylib` (deployment target
macOS 11). Install at
`~/Library/Application Support/Nextpad++/plugins/ColumnsPlusPlus/ColumnsPlusPlus.dylib`.
