// Columns++ for Notepad++ — macOS port.
// RegularExpression.h — NSRegularExpression (ICU) adapter matching the Windows
// RegularExpression interface (Search + Calculate rely on it). The Windows build
// uses Boost.Regex + a UTF-8 document iterator + boost::match_results::format with
// boost::format_all. Here:
//   * matching is ICU (named groups, look-behind, \p{…}, code-point correct);
//   * document-range search reads the Scintilla range text via a supplied reader
//     (keeps this header self-contained and unit-testable);
//   * format() implements the common Boost format_all replacement vocabulary:
//       $$        literal '$'          $&  / $0     whole match
//       $1..$99   numbered group       ${name}      named group
//       $`        text before match    $'           text after match
//       \1..\9    numbered group       \U \L \E     upper / lower / end case span
//       \n \r \t \\                    (case span applies until \E or end)
//     (Not carried over from format_all: conditional replacements (?N:a:b) and \X
//      grapheme escapes — rare; documented.)
//
// Byte offsets are UTF-8 (matching the plugin's Scintilla byte convention).
//
// NOTE: Objective-C types → include only from Objective-C++ (.mm).

#pragma once

#import <Foundation/Foundation.h>
#include <string>
#include <string_view>
#include <functional>
#include <cstdint>

class RegularExpression {

    NSRegularExpression  *_re      = nil;
    NSTextCheckingResult *_m       = nil;
    NSString             *_subject = nil;   // subject of the last match (kept alive)
    intptr_t              _base    = 0;     // doc-absolute byte offset of _subject[0]
    bool                  _ok      = false;
    std::string           _err;
    std::function<std::string(intptr_t,intptr_t)> _reader;   // document reader for search(from,to,start)

    static intptr_t byteOffset(NSString *s, NSUInteger loc) {
        if (loc == NSNotFound) return -1;
        if (loc > s.length) loc = s.length;
        return (intptr_t)[[s substringToIndex:loc] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    }
    NSRange rangeAt(int n) const {
        if (!_m || n < 0 || (NSUInteger)n >= _m.numberOfRanges) return NSMakeRange(NSNotFound, 0);
        return [_m rangeAtIndex:(NSUInteger)n];
    }
    NSRange rangeNamed(std::string_view name) const {
        if (!_m) return NSMakeRange(NSNotFound, 0);
        NSString *n = [[NSString alloc] initWithBytes:name.data() length:name.size()
                                             encoding:NSUTF8StringEncoding];
        return n ? [_m rangeWithName:n] : NSMakeRange(NSNotFound, 0);
    }
    static std::string utf8Of(NSString *sub) {
        const char *c = sub.UTF8String;
        return c ? std::string(c) : std::string();
    }

public:

    bool can_search() const { return _ok; }
    size_t size()       const { return _m ? (size_t)_m.numberOfRanges : 0; }
    size_t mark_count() const { return _re ? (size_t)_re.numberOfCaptureGroups : 0; }
    void   invalidate()       { _m = nil; _subject = nil; }

    // find — compile. Returns "" on success or an error message (Windows parity).
    std::string find(const std::string& pattern, bool caseSensitive) {
        @autoreleasepool {
            _re = nil; _m = nil; _subject = nil;
            NSString *p = [NSString stringWithUTF8String:pattern.c_str()];
            if (!p) { _ok = false; _err = "Invalid regular expression: not valid UTF-8"; return _err; }
            NSRegularExpressionOptions opt = caseSensitive ? 0 : NSRegularExpressionCaseInsensitive;
            NSError *e = nil;
            _re = [NSRegularExpression regularExpressionWithPattern:p options:opt error:&e];
            _ok = (_re != nil);
            if (_ok) _err.clear();
            else {
                const char *m = e.localizedDescription.UTF8String;
                _err = std::string("Invalid regular expression: ") + (m ? m : "invalid pattern");
            }
        }
        return _err;
    }

    // search a string starting at byte offset `from`.
    bool search(std::string_view s, size_t from = 0) {
        _m = nil; _subject = nil; _base = 0;
        if (!_ok || !_re) return false;
        @autoreleasepool {
            NSString *ns = [[NSString alloc] initWithBytes:s.data() length:s.size()
                                                  encoding:NSUTF8StringEncoding];
            if (!ns) return false;
            // byte offset `from` → UTF-16 location (snap to a lead byte first).
            size_t fb = from;
            while (fb > 0 && fb < s.size() && ((unsigned char)s[fb] & 0xC0) == 0x80) --fb;
            NSUInteger u16 = 0;
            if (fb > 0) {
                NSString *pre = [[NSString alloc] initWithBytes:s.data() length:fb
                                                       encoding:NSUTF8StringEncoding];
                u16 = pre ? pre.length : 0;
            }
            if (u16 > ns.length) u16 = ns.length;
            NSTextCheckingResult *m =
                [_re firstMatchInString:ns options:0 range:NSMakeRange(u16, ns.length - u16)];
            if (!m) return false;
            _m = m; _subject = ns; _base = 0;
            return true;
        }
    }

    // search a Scintilla document range [from,to), beginning at byte `start`.
    // `reader(a,b)` returns the UTF-8 text of document bytes [a,b).
    bool search(const std::function<std::string(intptr_t,intptr_t)>& reader,
                intptr_t from, intptr_t to, intptr_t start) {
        std::string text = reader(from, to);
        size_t off = (start > from) ? (size_t)(start - from) : 0;
        if (off > text.size()) off = text.size();
        if (!search(text, off)) return false;
        _base = from;   // positions become document-absolute
        return true;
    }

    // Set a persistent document reader so search(from,to,start) can be used — matches
    // the Windows RegularExpression(sci) ctor, which reads the document directly.
    void setReader(std::function<std::string(intptr_t,intptr_t)> r) { _reader = std::move(r); }

    bool search(intptr_t from, intptr_t to, intptr_t start) {
        return _reader ? search(_reader, from, to, start) : false;
    }

    // byte position of group n (document-absolute after a range search), or -1.
    intptr_t position(int n = 0) const {
        NSRange r = rangeAt(n);
        if (r.location == NSNotFound) return -1;
        return _base + byteOffset(_subject, r.location);
    }
    // byte length of group n.
    intptr_t length(int n = 0) const {
        NSRange r = rangeAt(n);
        if (r.location == NSNotFound) return 0;
        return byteOffset(_subject, r.location + r.length) - byteOffset(_subject, r.location);
    }
    std::string str(int n = 0) const {
        NSRange r = rangeAt(n);
        if (r.location == NSNotFound) return "";
        return utf8Of([_subject substringWithRange:r]);
    }
    std::string str(std::string_view name) const {
        NSRange r = rangeNamed(name);
        if (r.location == NSNotFound) return "";
        return utf8Of([_subject substringWithRange:r]);
    }

    // format — expand a replacement template against the last match (format_all subset).
    std::string format(const std::string& replacement) const {
        if (!_m || !_subject) return replacement;
        std::string out;
        // 0 = none, 1 = upper (\U), 2 = lower (\L); applies until \E.
        int caseMode = 0;
        auto append = [&](const std::string& piece) {
            if (caseMode == 0) { out += piece; return; }
            @autoreleasepool {
                NSString *s = [NSString stringWithUTF8String:piece.c_str()];
                if (!s) { out += piece; return; }
                s = (caseMode == 1) ? s.uppercaseString : s.lowercaseString;
                const char *c = s.UTF8String; if (c) out += c;
            }
        };
        auto groupText = [&](int n) -> std::string { return str(n); };
        const std::string& r = replacement;
        for (size_t i = 0; i < r.size(); ) {
            char c = r[i];
            if (c == '$' && i + 1 < r.size()) {
                char d = r[i + 1];
                if (d == '$') { append("$"); i += 2; continue; }
                if (d == '&' || d == '0') { append(groupText(0)); i += 2; continue; }
                if (d == '`') { // text before match
                    NSRange whole = _m.range;
                    append(utf8Of([_subject substringToIndex:whole.location])); i += 2; continue;
                }
                if (d == '\'') { // text after match
                    NSRange whole = _m.range;
                    append(utf8Of([_subject substringFromIndex:whole.location + whole.length])); i += 2; continue;
                }
                if (d == '{') { // ${name}
                    size_t e = r.find('}', i + 2);
                    if (e != std::string::npos) {
                        std::string name = r.substr(i + 2, e - (i + 2));
                        append(str(std::string_view(name))); i = e + 1; continue;
                    }
                }
                if (d >= '0' && d <= '9') { // $N or $NN
                    int n = d - '0'; size_t j = i + 2;
                    if (j < r.size() && r[j] >= '0' && r[j] <= '9') { int n2 = n * 10 + (r[j] - '0');
                        if ((size_t)n2 < size()) { n = n2; ++j; } }
                    append(groupText(n)); i = j; continue;
                }
                append("$"); ++i; continue;
            }
            if (c == '\\' && i + 1 < r.size()) {
                char d = r[i + 1];
                if (d == 'U') { caseMode = 1; i += 2; continue; }
                if (d == 'L') { caseMode = 2; i += 2; continue; }
                if (d == 'E') { caseMode = 0; i += 2; continue; }
                if (d == 'n') { append("\n"); i += 2; continue; }
                if (d == 'r') { append("\r"); i += 2; continue; }
                if (d == 't') { append("\t"); i += 2; continue; }
                if (d == '\\') { append("\\"); i += 2; continue; }
                if (d >= '0' && d <= '9') { append(groupText(d - '0')); i += 2; continue; }
                append(std::string(1, d)); i += 2; continue;
            }
            append(std::string(1, c)); ++i;
        }
        return out;
    }
};
