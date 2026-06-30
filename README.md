# Columns++ for Notepad++ — macOS port

A macOS port of [Columns++ for Notepad++](https://github.com/Coises/ColumnsPlusPlus)
by Randall Joseph Fellmy (Coises), built for the macOS port of Notepad++
(Nextpad++). Columns++ provides features for working with text and data arranged
in columns: **elastic tabstops**, column alignment, sorting, numeric calculation
and separated-values conversion.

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
| **Align left / right / numeric** | ✅ |
| **Align…** (first/last/regex, margin) | ✅ (regex via `std::regex`) |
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

## What is deferred (and why)

Three commands open an informational notice instead of acting, because they depend
on heavyweight subsystems that are out of scope for this column-editing-core port:

* **Search…** (find/replace within a region) — the Windows build bundles a full
  **Boost.Regex + Unicode Character Database** engine (code-point classes beyond
  the BMP, grapheme clusters `\X`, invalid-UTF-8 matching). That is megabytes of
  vendored sources. Use Notepad++'s own Find/Replace "In selection" with a
  rectangular selection meanwhile.
* **Calculate…** (evaluate a per-row formula) — depends on the **ExprTk**
  expression-evaluation library (plus Boost.Regex). *Add numbers* and *Average
  numbers*, which do not need ExprTk, are fully available.
* **Timestamps…** / **Time formats…** — depend on `std::chrono::utc_clock` and the
  IANA time-zone database (`tzdb`), which is not consistently available in the
  macOS toolchain used here. (The number parser still recognises colon-separated
  times for *Align numeric* and *Add/Average numbers*.)

The regex modes of **Align…** and **Sort…** use `std::regex` (ECMAScript) over the
UTF-8 bytes. Ordinary patterns work; full Unicode property classes / `\X` /
beyond-BMP escapes are not supported by `std::regex` and would need the
Boost/UCD engine.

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
capped at 16 entries). The Search / Timestamps / Update sections written by the
Windows build are preserved on round-trip.

## Build

```sh
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
```

Produces a universal (`arm64;x86_64`) `ColumnsPlusPlus.dylib` (deployment target
macOS 11). Install at
`~/Library/Application Support/Nextpad++/plugins/ColumnsPlusPlus/ColumnsPlusPlus.dylib`.
