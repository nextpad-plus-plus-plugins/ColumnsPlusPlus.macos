// Columns++ for Notepad++ — macOS port.
// Regex.h — a thin NSRegularExpression (ICU) wrapper standing in for the Windows
// plugin's Boost.Regex + Unicode Character Database engine.
//
// The Windows Columns++ ships a full Boost.Regex build with custom Unicode traits.
// Here we back the regex Align/Sort (and, going forward, Search) with Foundation's
// NSRegularExpression, which — unlike the previous std::regex — supports named
// groups, look-behind and \p{…} Unicode property classes, and matches on Unicode
// code points (not UTF-8 bytes) so a match never lands mid-character on CJK text.
// The public interface is unchanged, so callers are untouched. (Not brought over
// from Boost/UCD: \X grapheme clusters and matching within invalid UTF-8.)
//
// NOTE: this header uses Objective-C types, so it may only be #included from
// Objective-C++ (.mm) translation units — which is the case for this plugin.

#pragma once

#import <Foundation/Foundation.h>
#include <string>

class SimpleRegex {
    NSRegularExpression  *_re      = nil;
    NSTextCheckingResult *_m       = nil;   // last successful match
    NSString             *_subject = nil;   // subject of the last match (kept alive)
    bool                  _ok      = false;
    std::string           _err;

    // UTF-16 location within `s` → UTF-8 byte offset (matches the old
    // std::smatch::position(), which returned a byte offset into the subject).
    static intptr_t byteOffset(NSString *s, NSUInteger loc) {
        if (loc == NSNotFound) return -1;
        if (loc > s.length) loc = s.length;
        return (intptr_t)[[s substringToIndex:loc] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    }

public:
    // compile — returns "" on success, or an error message (Windows API: rx.find()
    // returns an error wstring, empty on success).
    std::string compile(const std::string& pattern, bool matchCase) {
        @autoreleasepool {
            _re = nil; _m = nil; _subject = nil;
            NSString *p = [NSString stringWithUTF8String:pattern.c_str()];
            if (!p) { _ok = false; _err = "Invalid regular expression: not valid UTF-8"; return _err; }
            NSRegularExpressionOptions opt = matchCase ? 0 : NSRegularExpressionCaseInsensitive;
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
    bool can_search() const { return _ok; }

    // search — run against a subject; remember the match for str()/position().
    bool search(const std::string& subject) {
        _m = nil; _subject = nil;
        if (!_ok || !_re) return false;
        @autoreleasepool {
            NSString *s = [NSString stringWithUTF8String:subject.c_str()];
            if (!s) return false;
            NSTextCheckingResult *m =
                [_re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
            if (!m) return false;
            _m = m; _subject = s;   // strong members retain past the pool drain
            return true;
        }
    }
    size_t size() const { return _m ? (size_t)_m.numberOfRanges : 0; }
    size_t mark_count() const { return _re ? (size_t)_re.numberOfCaptureGroups : 0; }

    std::string str(int group) const {
        if (!_m || group < 0 || (NSUInteger)group >= _m.numberOfRanges) return "";
        NSRange r = [_m rangeAtIndex:(NSUInteger)group];
        if (r.location == NSNotFound) return "";
        const char *c = [_subject substringWithRange:r].UTF8String;
        return c ? std::string(c) : std::string();
    }
    // position of a group within the last searched subject (byte offset), or -1.
    intptr_t position(int group) const {
        if (!_m || group < 0 || (NSUInteger)group >= _m.numberOfRanges) return -1;
        NSRange r = [_m rangeAtIndex:(NSUInteger)group];
        if (r.location == NSNotFound) return -1;
        return byteOffset(_subject, r.location);
    }
};
