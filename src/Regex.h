// Columns++ for Notepad++ — macOS port.
// Regex.h — a thin std::regex wrapper standing in for the Windows plugin's
// Boost.Regex + Unicode Character Database engine.
//
// The Windows Columns++ ships a full Boost.Regex build with custom Unicode
// traits (UCD tables, grapheme clusters, \X, code-point classes beyond the BMP,
// invalid-UTF-8 matching). That engine is megabytes of vendored sources and is
// only used by three subsystems: the Search dialog, Calculate, and the optional
// regex modes of Align/Sort. The Search and Calculate subsystems are deferred on
// this port (see Dialogs.mm). For the regex *Align* and regex *Sort* options we
// provide a std::regex (ECMAScript) engine operating on the UTF-8 bytes, which
// covers ordinary patterns. Documented limitation: full Unicode property classes,
// \X grapheme matching and beyond-BMP escapes are NOT supported here — those need
// the Boost/UCD engine, which is out of scope for the column-editing core.

#pragma once

#include <regex>
#include <string>

class SimpleRegex {
    std::regex  _re;
    std::smatch _m;
    bool        _ok = false;
    std::string _err;
public:
    // compile — returns "" on success, or an error message (Windows API: rx.find()
    // returns an error wstring, empty on success).
    std::string compile(const std::string& pattern, bool matchCase) {
        try {
            auto flags = std::regex::ECMAScript;
            if (!matchCase) flags |= std::regex::icase;
            _re = std::regex(pattern, flags);
            _ok = true;
            _err.clear();
        }
        catch (const std::regex_error& e) {
            _ok = false;
            _err = std::string("Invalid regular expression: ") + e.what();
        }
        return _err;
    }
    bool can_search() const { return _ok; }

    // search — run against a subject; remember the match for str()/position().
    bool search(const std::string& subject) {
        if (!_ok) return false;
        return std::regex_search(subject, _m, _re);
    }
    size_t size() const { return _m.size(); }
    size_t mark_count() const { return _re.mark_count(); }

    std::string str(int group) const {
        if (group < 0 || (size_t)group >= _m.size() || !_m[group].matched) return "";
        return _m[group].str();
    }
    // position of a group within the last searched subject (byte offset), or -1.
    intptr_t position(int group) const {
        if (group < 0 || (size_t)group >= _m.size() || !_m[group].matched) return -1;
        return (intptr_t)_m.position(group);
    }
};
