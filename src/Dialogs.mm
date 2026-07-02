// Columns++ for Notepad++ — macOS port.
// Dialogs.mm — programmatic AppKit reimplementations of the Win32 dialogs that the
// ported commands use, plus shared NSAlert helpers. Every Columns++ subsystem is
// ported (Search in region, Calculate and Timestamps included).
//
// Ported dialogs (same fields as the Windows resources):
//   * Align           (IDD_ALIGN)               — runAlignDialog
//   * Column Sort     (IDD_SORT)                — runSortDialog
//   * Conversion      (IDD_CSV)                 — runCsvDialog
//   * Calculation results (IDD_CALCULATION_RESULTS) — runCalculationResultsDialog
//   * Options         (IDD_OPTIONS)             — showOptionsDialog
//   * Elastic profile (IDD_ELASTIC_TABSTOPS_PROFILE) — showElasticProfile
//   * About           (IDD_ABOUT)               — showAboutDialog
//
// DEFERRED (documented, NSAlert-noticed): Search, Calculate, Timestamps, Time
// formats — these depend on the Boost.Regex+UCD engine, the ExprTk expression
// library, and std::chrono::utc_clock/tzdb respectively, which are not brought
// across in this column-editing-core port.

#include "CppData.h"
#import <Cocoa/Cocoa.h>

#include <algorithm>
#include <functional>
#include "RegularExpression.h"

// ---------------------------------------------------------------------------
// Shared NSAlert helpers (declared in CppData.h).
// ---------------------------------------------------------------------------
void cppAlert(const std::string& title, const std::string& message) {
    @autoreleasepool {
        NSAlert* a = [[NSAlert alloc] init];
        a.alertStyle = NSAlertStyleInformational;
        a.messageText = [NSString stringWithUTF8String:title.c_str()];
        a.informativeText = [NSString stringWithUTF8String:message.c_str()];
        [a addButtonWithTitle:@"OK"];
        [a runModal];
    }
}

bool cppConfirm(const std::string& title, const std::string& message) {
    @autoreleasepool {
        NSAlert* a = [[NSAlert alloc] init];
        a.alertStyle = NSAlertStyleInformational;
        a.messageText = [NSString stringWithUTF8String:title.c_str()];
        a.informativeText = [NSString stringWithUTF8String:message.c_str()];
        [a addButtonWithTitle:@"OK"];
        [a addButtonWithTitle:@"Cancel"];
        return [a runModal] == NSAlertFirstButtonReturn;
    }
}

// ---------------------------------------------------------------------------
// Small AppKit builder helpers.
// ---------------------------------------------------------------------------
namespace {

NSTextField* label(NSView* v, NSString* s, CGFloat x, CGFloat y, CGFloat w) {
    NSTextField* t = [NSTextField labelWithString:s];
    t.frame = NSMakeRect(x, y, w, 18);
    [v addSubview:t];
    return t;
}
NSButton* checkbox(NSView* v, NSString* s, CGFloat x, CGFloat y, CGFloat w, bool on) {
    NSButton* b = [NSButton checkboxWithTitle:s target:nil action:nil];
    b.frame = NSMakeRect(x, y, w, 18);
    b.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    [v addSubview:b];
    return b;
}
NSButton* radio(NSView* v, NSString* s, CGFloat x, CGFloat y, CGFloat w) {
    NSButton* b = [NSButton radioButtonWithTitle:s target:nil action:nil];
    b.frame = NSMakeRect(x, y, w, 18);
    [v addSubview:b];
    return b;
}
NSTextField* editField(NSView* v, NSString* s, CGFloat x, CGFloat y, CGFloat w) {
    NSTextField* t = [[NSTextField alloc] initWithFrame:NSMakeRect(x, y, w, 22)];
    t.stringValue = s ?: @"";
    [v addSubview:t];
    return t;
}
NSComboBox* combo(NSView* v, const std::vector<std::string>& items, CGFloat x, CGFloat y, CGFloat w) {
    NSComboBox* c = [[NSComboBox alloc] initWithFrame:NSMakeRect(x, y, w, 24)];
    c.editable = YES;
    for (auto it = items.rbegin(); it != items.rend(); ++it) [c addItemWithObjectValue:[NSString stringWithUTF8String:it->c_str()]];
    if (!items.empty()) c.stringValue = [NSString stringWithUTF8String:items.back().c_str()];
    [v addSubview:c];
    return c;
}

// Run a modal window; returns the integer the controller stored (1 = OK, 0 = cancel).
NSWindow* makeModalWindow(NSString* title, CGFloat w, CGFloat h) {
    NSWindow* win = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, w, h)
        styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
          backing:NSBackingStoreBuffered defer:NO];
    win.title = title;
    win.releasedWhenClosed = NO;
    return win;
}

void pushHistory(std::vector<std::string>& h, const std::string& s) {
    if (s.empty()) return;
    for (auto it = h.begin(); it != h.end(); )
        if (*it == s) it = h.erase(it); else ++it;
    h.push_back(s);
}

} // namespace

// ===========================================================================
// ALIGN dialog (IDD_ALIGN)
// ===========================================================================
@interface CppAlignController : NSObject
@property(nonatomic) NSComboBox* alignBy;
@property(nonatomic) NSButton* rFirst; @property(nonatomic) NSButton* rLast; @property(nonatomic) NSButton* rRegex;
@property(nonatomic) NSButton* matchCase;
@property(nonatomic) NSTextField* margin;
@property(nonatomic) NSButton* mLeft; @property(nonatomic) NSButton* mRight;
@property(nonatomic) NSWindow* win;
@property(nonatomic) BOOL cancelled;
@end
@implementation CppAlignController
- (void)ok:(id)s { self.cancelled = NO;  [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
- (void)pickFirst:(id)s {} - (void)pickLast:(id)s {} - (void)pickRegex:(id)s {}
@end

bool runAlignDialog(ColumnsPlusPlusData& data) {
    @autoreleasepool {
        CppAlignController* c = [[CppAlignController alloc] init];
        NSWindow* win = makeModalWindow(@"Align", 360, 200);
        c.win = win;
        NSView* v = win.contentView;
        CGFloat H = 200;
        label(v, @"Align by:", 16, H - 34, 80);
        c.alignBy = combo(v, data.align.history, 96, H - 38, 248);

        c.rFirst = radio(v, @"First", 16, H - 70, 90);
        c.rLast  = radio(v, @"Last",  110, H - 70, 90);
        c.rRegex = radio(v, @"Regular expression", 200, H - 70, 150);
        (data.align.alignOn == AlignSettings::Last ? c.rLast : data.align.alignOn == AlignSettings::Regex ? c.rRegex : c.rFirst).state = NSControlStateValueOn;

        c.matchCase = checkbox(v, @"Match case", 16, H - 98, 160, data.align.matchCase);

        label(v, @"Margin:", 16, H - 130, 60);
        c.margin = editField(v, [NSString stringWithFormat:@"%d", data.align.margin], 76, H - 132, 50);
        c.mLeft  = radio(v, @"Left",  140, H - 130, 70);
        c.mRight = radio(v, @"Right", 210, H - 130, 70);
        (data.align.marginRight ? c.mRight : c.mLeft).state = NSControlStateValueOn;

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(360 - 96 - 90, 14, 90, 30); ok.keyEquivalent = @"\r";
        [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(360 - 96, 14, 90, 30); cancel.keyEquivalent = @"\033";
        [v addSubview:cancel];

        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.cancelled) return true;

        std::string s = c.alignBy.stringValue.UTF8String;
        if (s.empty()) { cppAlert("Align", "Enter something to align."); return true; }
        data.align.matchCase   = c.matchCase.state == NSControlStateValueOn;
        data.align.marginRight = c.mRight.state == NSControlStateValueOn;
        data.align.alignOn     = c.rLast.state == NSControlStateValueOn ? AlignSettings::Last
                               : c.rRegex.state == NSControlStateValueOn ? AlignSettings::Regex : AlignSettings::First;
        data.align.margin      = std::max(0, std::min(99, c.margin.intValue));
        pushHistory(data.align.history, s);
        return false;
    }
}

// ===========================================================================
// SORT dialog (IDD_SORT)
// ===========================================================================
@interface CppSortController : NSObject
@property(nonatomic) NSButton* wholeLines; @property(nonatomic) NSButton* withinSel;
@property(nonatomic) NSButton* asc; @property(nonatomic) NSButton* desc;
@property(nonatomic) NSButton* tBin; @property(nonatomic) NSButton* tLoc; @property(nonatomic) NSButton* tNum; @property(nonatomic) NSButton* tWid;
@property(nonatomic) NSButton* kEntire; @property(nonatomic) NSButton* kIgnore; @property(nonatomic) NSButton* kTabbed; @property(nonatomic) NSButton* kRegex;
@property(nonatomic) NSComboBox* findWhat; @property(nonatomic) NSButton* matchCase; @property(nonatomic) NSButton* useKey; @property(nonatomic) NSComboBox* keys;
@property(nonatomic) NSPopUpButton* locale;
@property(nonatomic) NSButton* caseSensitive; @property(nonatomic) NSButton* digitsNum; @property(nonatomic) NSButton* ignDia; @property(nonatomic) NSButton* ignSym;
@property(nonatomic) BOOL cancelled;
@end
@implementation CppSortController
- (void)ok:(id)s { self.cancelled = NO; [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
@end

bool runSortDialog(ColumnsPlusPlusData& data) {
    @autoreleasepool {
        CppSortController* c = [[CppSortController alloc] init];
        NSWindow* win = makeModalWindow(@"Column Sort", 430, 380);
        NSView* v = win.contentView;
        CGFloat H = 380;
        CGFloat y = H - 30;

        label(v, @"What to sort:", 16, y, 120);
        c.wholeLines = radio(v, @"Whole lines", 140, y, 130);
        c.withinSel  = radio(v, @"Selected text only", 270, y, 150);
        (data.sort.sortColumnSelectionOnly ? c.withinSel : c.wholeLines).state = NSControlStateValueOn;
        y -= 28;

        label(v, @"Direction:", 16, y, 120);
        c.asc  = radio(v, @"Ascending", 140, y, 110);
        c.desc = radio(v, @"Descending", 270, y, 130);
        (data.sort.sortDescending ? c.desc : c.asc).state = NSControlStateValueOn;
        y -= 28;

        label(v, @"Sort type:", 16, y, 120);
        c.tBin = radio(v, @"Binary", 140, y, 80);
        c.tLoc = radio(v, @"Locale", 210, y, 80);
        c.tNum = radio(v, @"Numeric", 280, y, 80);
        c.tWid = radio(v, @"Width", 360, y, 60);
        (data.sort.sortType == SortSettings::Locale ? c.tLoc : data.sort.sortType == SortSettings::Numeric ? c.tNum
            : data.sort.sortType == SortSettings::Width ? c.tWid : c.tBin).state = NSControlStateValueOn;
        y -= 28;

        label(v, @"Sort key:", 16, y, 120);
        c.kEntire = radio(v, @"Entire column", 140, y, 130);
        c.kIgnore = radio(v, @"Ignore blanks/tabs", 270, y, 150);
        (data.sort.keyType == SortSettings::IgnoreBlanks ? c.kIgnore : c.kEntire).state = NSControlStateValueOn;
        y -= 24;
        c.kTabbed = radio(v, @"Tabbed", 140, y, 130);
        c.kRegex  = radio(v, @"Regular expression", 270, y, 150);
        if (data.sort.keyType == SortSettings::Tabbed) c.kTabbed.state = NSControlStateValueOn;
        else if (data.sort.keyType == SortSettings::Regex) c.kRegex.state = NSControlStateValueOn;
        y -= 30;

        label(v, @"Find what:", 16, y, 80);
        c.findWhat = combo(v, data.sort.regexHistory, 96, y - 4, 318);
        y -= 30;
        c.matchCase = checkbox(v, @"Match case", 96, y, 130, data.sort.regexMatchCase);
        c.useKey    = checkbox(v, @"Specify keys using capture groups", 230, y, 200, data.sort.regexUseKey);
        y -= 28;
        label(v, @"Keys:", 16, y, 80);
        c.keys = combo(v, data.sort.keygroupHistory, 96, y - 4, 318);
        c.keys.toolTip = @"e.g.: 2,1d,3an  —  a/d = asc/desc, b/l/n/w = type override";
        y -= 34;

        label(v, @"Locale:", 16, y, 60);
        c.locale = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(76, y - 4, 338, 26)];
        [c.locale addItemWithTitle:@"(current locale)"];
        for (NSString* lid in [NSLocale availableLocaleIdentifiers]) {
            NSString* disp = [[NSLocale currentLocale] localizedStringForLocaleIdentifier:lid];
            [c.locale addItemWithTitle:[NSString stringWithFormat:@"%@  —  %@", lid, disp ?: lid]];
            [c.locale itemAtIndex:c.locale.numberOfItems - 1].representedObject = lid;
        }
        if (!data.sort.localeName.empty()) {
            NSString* want = [NSString stringWithUTF8String:data.sort.localeName.c_str()];
            for (NSMenuItem* it in c.locale.itemArray)
                if ([it.representedObject isEqualToString:want]) { [c.locale selectItem:it]; break; }
        }
        [v addSubview:c.locale];
        y -= 28;

        c.caseSensitive = checkbox(v, @"Case sensitive", 16, y, 130, data.sort.localeCaseSensitive);
        c.digitsNum     = checkbox(v, @"Digits as numbers", 150, y, 150, data.sort.localeDigitsAsNumbers);
        y -= 22;
        c.ignDia        = checkbox(v, @"Ignore diacritics", 16, y, 130, data.sort.localeIgnoreDiacritics);
        c.ignSym        = checkbox(v, @"Ignore symbols", 150, y, 150, data.sort.localeIgnoreSymbols);

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(430 - 96 - 90, 12, 90, 30); ok.keyEquivalent = @"\r";
        [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(430 - 96, 12, 90, 30); cancel.keyEquivalent = @"\033";
        [v addSubview:cancel];

        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.cancelled) return true;

        data.sort.sortColumnSelectionOnly = c.withinSel.state == NSControlStateValueOn;
        data.sort.sortDescending = c.desc.state == NSControlStateValueOn;
        data.sort.sortType = c.tLoc.state == NSControlStateValueOn ? SortSettings::Locale
                           : c.tNum.state == NSControlStateValueOn ? SortSettings::Numeric
                           : c.tWid.state == NSControlStateValueOn ? SortSettings::Width : SortSettings::Binary;
        data.sort.keyType = c.kIgnore.state == NSControlStateValueOn ? SortSettings::IgnoreBlanks
                          : c.kTabbed.state == NSControlStateValueOn ? SortSettings::Tabbed
                          : c.kRegex.state == NSControlStateValueOn ? SortSettings::Regex : SortSettings::EntireColumn;
        data.sort.regexMatchCase = c.matchCase.state == NSControlStateValueOn;
        data.sort.regexUseKey = c.useKey.state == NSControlStateValueOn;
        data.sort.localeCaseSensitive = c.caseSensitive.state == NSControlStateValueOn;
        data.sort.localeDigitsAsNumbers = c.digitsNum.state == NSControlStateValueOn;
        data.sort.localeIgnoreDiacritics = c.ignDia.state == NSControlStateValueOn;
        data.sort.localeIgnoreSymbols = c.ignSym.state == NSControlStateValueOn;
        NSMenuItem* sel = c.locale.selectedItem;
        data.sort.localeName = sel.representedObject ? std::string([(NSString*)sel.representedObject UTF8String]) : "";
        if (data.sort.keyType == SortSettings::Regex) {
            std::string fw = c.findWhat.stringValue.UTF8String;
            if (!fw.empty()) pushHistory(data.sort.regexHistory, fw);
        }
        std::string ks = c.keys.stringValue.UTF8String;
        if ((data.sort.keyType == SortSettings::Tabbed || data.sort.regexUseKey) && !ks.empty())
            pushHistory(data.sort.keygroupHistory, ks);
        return false;
    }
}

// ===========================================================================
// CSV / conversion dialog (IDD_CSV)
// ===========================================================================
@interface CppCsvController : NSObject
@property(nonatomic) NSButton* rComma; @property(nonatomic) NSButton* rSemi; @property(nonatomic) NSButton* rPipe; @property(nonatomic) NSButton* rOther;
@property(nonatomic) NSTextField* sep;
@property(nonatomic) NSButton* quote; @property(nonatomic) NSButton* apostrophe; @property(nonatomic) NSButton* escape; @property(nonatomic) NSTextField* escapeChar;
@property(nonatomic) NSButton* preserve; @property(nonatomic) NSButton* keepSep;
@property(nonatomic) NSButton* rTNR; @property(nonatomic) NSButton* rURL; @property(nonatomic) NSButton* rReplace;
@property(nonatomic) NSTextField* tnr; @property(nonatomic) NSTextField* url;
@property(nonatomic) NSTextField* repTab; @property(nonatomic) NSTextField* repLF; @property(nonatomic) NSTextField* repCR;
@property(nonatomic) BOOL cancelled;
@end
@implementation CppCsvController
- (void)ok:(id)s { self.cancelled = NO; [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
@end

bool runCsvDialog(ColumnsPlusPlusData& data) {
    @autoreleasepool {
        CppCsvController* c = [[CppCsvController alloc] init];
        NSWindow* win = makeModalWindow(@"Conversion settings", 420, 360);
        NSView* v = win.contentView;
        CGFloat H = 360;
        CGFloat y = H - 30;

        label(v, @"Column separator:", 16, y, 140);
        c.rComma = radio(v, @"Comma", 16, y - 24, 90);
        c.rSemi  = radio(v, @"Semicolon", 110, y - 24, 100);
        c.rPipe  = radio(v, @"Vertical line", 214, y - 24, 110);
        c.rOther = radio(v, @"Other:", 16, y - 46, 70);
        c.sep = editField(v, [NSString stringWithFormat:@"%c", data.csv.separator], 90, y - 48, 40);
        (data.csv.separator == ',' ? c.rComma : data.csv.separator == ';' ? c.rSemi : data.csv.separator == '|' ? c.rPipe : c.rOther).state = NSControlStateValueOn;
        y -= 78;

        label(v, @"Separated values syntax:", 16, y, 200);
        c.quote      = checkbox(v, @"Quote", 16, y - 22, 80, data.csv.quote);
        c.apostrophe = checkbox(v, @"Apostrophe", 100, y - 22, 110, data.csv.apostrophe);
        c.escape     = checkbox(v, @"Escape char:", 214, y - 22, 110, data.csv.escape);
        c.escapeChar = editField(v, [NSString stringWithFormat:@"%c", data.csv.escapeChar], 326, y - 24, 40);
        y -= 50;

        c.preserve = checkbox(v, @"Preserve quotes/escapes/blanks when converting to tabbed", 16, y, 380, data.csv.preserveQuotes);
        y -= 22;
        c.keepSep  = checkbox(v, @"Keep separator character when converting to tabbed", 16, y, 380, data.csv.keepSeparator);
        y -= 30;

        label(v, @"Tab/newline/return handling:", 16, y, 240);
        c.rTNR = radio(v, @"Backslash (\\t \\n \\r):", 16, y - 22, 160);
        c.tnr  = editField(v, [NSString stringWithFormat:@"%c", data.csv.encodeTNR], 180, y - 24, 40);
        c.rURL = radio(v, @"URL (%09 %0A %0D):", 230, y - 22, 170);
        c.url  = editField(v, [NSString stringWithFormat:@"%c", data.csv.encodeURL], 372, y - 24, 36);
        c.rReplace = radio(v, @"Replace:", 16, y - 46, 90);
        label(v, @"Tab:", 110, y - 46, 30);
        c.repTab = editField(v, [NSString stringWithUTF8String:data.csv.replaceTab.c_str()], 142, y - 48, 70);
        label(v, @"LF:", 220, y - 46, 26);
        c.repLF  = editField(v, [NSString stringWithUTF8String:data.csv.replaceLF.c_str()], 246, y - 48, 70);
        label(v, @"CR:", 322, y - 46, 26);
        c.repCR  = editField(v, [NSString stringWithUTF8String:data.csv.replaceCR.c_str()], 348, y - 48, 60);
        (data.csv.encodingStyle == CsvSettings::TNR ? c.rTNR : data.csv.encodingStyle == CsvSettings::URL ? c.rURL : c.rReplace).state = NSControlStateValueOn;

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(420 - 96 - 90, 12, 90, 30); ok.keyEquivalent = @"\r";
        [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(420 - 96, 12, 90, 30); cancel.keyEquivalent = @"\033";
        [v addSubview:cancel];

        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.cancelled) return true;

        std::string sep = c.sep.stringValue.UTF8String;
        if (c.rComma.state == NSControlStateValueOn) sep = ",";
        else if (c.rSemi.state == NSControlStateValueOn) sep = ";";
        else if (c.rPipe.state == NSControlStateValueOn) sep = "|";
        if (sep.empty() || sep[0] == '\n' || sep[0] == '\r') { cppAlert("Conversion settings", "The column separator must be a single character."); return true; }
        data.csv.separator = sep[0];
        data.csv.quote = c.quote.state == NSControlStateValueOn;
        data.csv.apostrophe = c.apostrophe.state == NSControlStateValueOn;
        data.csv.escape = c.escape.state == NSControlStateValueOn;
        if (data.csv.escape) { std::string e = c.escapeChar.stringValue.UTF8String; if (!e.empty()) data.csv.escapeChar = e[0]; }
        data.csv.preserveQuotes = c.preserve.state == NSControlStateValueOn;
        data.csv.keepSeparator = c.keepSep.state == NSControlStateValueOn;
        data.csv.encodingStyle = c.rTNR.state == NSControlStateValueOn ? CsvSettings::TNR
                               : c.rURL.state == NSControlStateValueOn ? CsvSettings::URL : CsvSettings::Replace;
        { std::string e = c.tnr.stringValue.UTF8String; if (!e.empty()) data.csv.encodeTNR = e[0]; }
        { std::string e = c.url.stringValue.UTF8String; if (!e.empty()) data.csv.encodeURL = e[0]; }
        data.csv.replaceTab = c.repTab.stringValue.UTF8String;
        data.csv.replaceLF  = c.repLF.stringValue.UTF8String;
        data.csv.replaceCR  = c.repCR.stringValue.UTF8String;
        return false;
    }
}

// ===========================================================================
// CALCULATION RESULTS dialog (IDD_CALCULATION_RESULTS) — Add / Average numbers
// ===========================================================================
@interface CppCalcResController : NSObject
@property(nonatomic) NSTextField* results;
@property(nonatomic) NSButton* tNone; @property(nonatomic) NSButton* tComma; @property(nonatomic) NSButton* tApos; @property(nonatomic) NSButton* tBlank;
@property(nonatomic) NSButton* autoDec; @property(nonatomic) NSTextField* places; @property(nonatomic) NSButton* suppress;
@property(nonatomic) NSButton* insert;
@property(nonatomic) BOOL cancelled;
@property(nonatomic, assign) ColumnsPlusPlusData* data;
@property(nonatomic, assign) const std::vector<double>* values;
@property(nonatomic, assign) std::vector<NumericFormat>* autoFormats;
@property(nonatomic) std::string* copyOut;
- (void)render;
@end
@implementation CppCalcResController
- (void)ok:(id)s { self.cancelled = NO; [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
- (void)changed:(id)s { [self render]; }
- (void)render {
    ColumnsPlusPlusData& d = *self.data;
    std::string separator = d.calc.thousands == CalculateSettings::None ? ""
        : self.tApos.state == NSControlStateValueOn ? "'"
        : self.tBlank.state == NSControlStateValueOn ? " "
        : (d.settings.decimalSeparatorIsComma ? "." : ",");
    if (self.tNone.state == NSControlStateValueOn) separator = "";
    bool autoDecimals = self.autoDec.state == NSControlStateValueOn;
    std::string show, copy;
    for (size_t i = 0; i < self.values->size(); ++i) {
        NumericFormat format = (*self.autoFormats)[i];
        format.thousands = separator;
        if (!autoDecimals) { format.maxDec = std::max(0, self.places.intValue); format.minDec = self.suppress.state == NSControlStateValueOn ? -1 : format.maxDec; }
        std::string s = d.formatNumber((*self.values)[i], format);
        if (!show.empty() && !s.empty()) show += "  |  ";
        show += s;
        if (i > 0) copy += '\t';
        copy += s;
    }
    self.results.stringValue = [NSString stringWithUTF8String:show.c_str()];
    *self.copyOut = copy;
}
@end

bool runCalculationResultsDialog(ColumnsPlusPlusData& data,
                                 const std::vector<double>& values,
                                 std::vector<NumericFormat>& autoFormats,
                                 bool isMean, int columns, int numbers, bool hasSpace,
                                 std::string& copyResults) {
    @autoreleasepool {
        CppCalcResController* c = [[CppCalcResController alloc] init];
        c.data = &data; c.values = &values; c.autoFormats = &autoFormats; c.copyOut = &copyResults;
        NSWindow* win = makeModalWindow(@"Calculation results", 380, 280);
        NSView* v = win.contentView;
        CGFloat H = 280;

        NSString* msg = [NSString stringWithFormat:@"%@ of %d value%s%@",
                         isMean ? @"Mean" : @"Sum", numbers, numbers == 1 ? "" : "s",
                         columns > 1 ? [NSString stringWithFormat:@" in %d columns", columns] : @""];
        label(v, msg, 16, H - 30, 340);

        c.results = [[NSTextField alloc] initWithFrame:NSMakeRect(16, H - 64, 348, 26)];
        c.results.editable = NO; c.results.bezeled = YES; c.results.font = [NSFont userFixedPitchFontOfSize:0];
        [v addSubview:c.results];

        label(v, @"Thousands separator:", 16, H - 92, 180);
        c.tNone  = radio(v, @"None", 16, H - 114, 70);
        c.tComma = radio(v, data.settings.decimalSeparatorIsComma ? @"Period" : @"Comma", 90, H - 114, 90);
        c.tApos  = radio(v, @"Apostrophe", 180, H - 114, 110);
        c.tBlank = radio(v, @"Blank", 290, H - 114, 70);
        (data.calc.thousands == CalculateSettings::Apostrophe ? c.tApos : data.calc.thousands == CalculateSettings::Blank ? c.tBlank
            : data.calc.thousands == CalculateSettings::Comma ? c.tComma : c.tNone).state = NSControlStateValueOn;
        for (NSButton* b in @[c.tNone, c.tComma, c.tApos, c.tBlank]) { b.target = c; b.action = @selector(changed:); }

        c.autoDec = checkbox(v, @"Automatic decimal places", 16, H - 142, 200, data.calc.autoDecimals);
        c.autoDec.target = c; c.autoDec.action = @selector(changed:);
        label(v, @"Decimal places:", 16, H - 168, 110);
        c.places = editField(v, [NSString stringWithFormat:@"%d", data.calc.decimalPlaces], 126, H - 170, 50);
        c.places.target = c; c.places.action = @selector(changed:);
        c.suppress = checkbox(v, @"Suppress trailing zeros", 190, H - 168, 180, !data.calc.decimalsFixed);
        c.suppress.target = c; c.suppress.action = @selector(changed:);

        c.insert = checkbox(v, hasSpace ? @"Insert results in the last line" : @"Insert a line and add results",
                            16, H - 200, 340, hasSpace ? data.calc.insert : data.calc.addLine);

        NSButton* ok = [NSButton buttonWithTitle:@"Copy && Insert" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(380 - 130 - 90, 12, 130, 30); ok.keyEquivalent = @"\r";
        [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(380 - 96, 12, 90, 30); cancel.keyEquivalent = @"\033";
        [v addSubview:cancel];

        [c render];
        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];

        // Persist the chosen formatting prefs.
        data.calc.thousands = c.tApos.state == NSControlStateValueOn ? CalculateSettings::Apostrophe
                            : c.tBlank.state == NSControlStateValueOn ? CalculateSettings::Blank
                            : c.tComma.state == NSControlStateValueOn ? CalculateSettings::Comma : CalculateSettings::None;
        data.calc.autoDecimals = c.autoDec.state == NSControlStateValueOn;
        data.calc.decimalPlaces = std::max(0, std::min(16, c.places.intValue));
        data.calc.decimalsFixed = c.suppress.state != NSControlStateValueOn;
        if (hasSpace) data.calc.insert = c.insert.state == NSControlStateValueOn;
        else          data.calc.addLine = c.insert.state == NSControlStateValueOn;

        if (c.cancelled) return false;
        // Copy to clipboard (the Windows OK action does this).
        @autoreleasepool {
            NSPasteboard* pb = [NSPasteboard generalPasteboard];
            [pb clearContents];
            [pb setString:[NSString stringWithUTF8String:copyResults.c_str()] forType:NSPasteboardTypeString];
        }
        return true;
    }
}

// ===========================================================================
// OPTIONS dialog (IDD_OPTIONS) — only the options the ported features honour.
// ===========================================================================
@interface CppOptionsController : NSObject
@property(nonatomic) NSButton* menubar; @property(nonatomic) NSButton* replaceStays;
@property(nonatomic) NSButton* extSingle; @property(nonatomic) NSButton* extRows; @property(nonatomic) NSButton* extZero;
@property(nonatomic) NSButton* decComma;
@property(nonatomic) BOOL cancelled;
@end
@implementation CppOptionsController
- (void)ok:(id)s { self.cancelled = NO; [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
@end

void ColumnsPlusPlusData::showOptionsDialog() {
    @autoreleasepool {
        CppOptionsController* c = [[CppOptionsController alloc] init];
        NSWindow* win = makeModalWindow(@"Columns++ Options", 460, 240);
        NSView* v = win.contentView;
        CGFloat H = 240;
        c.menubar      = checkbox(v, @"Show Columns++ on the main menu bar (preserved; menu placement is fixed on macOS)", 16, H - 36, 430, showOnMenuBar);
        c.menubar.enabled = NO;
        c.replaceStays = checkbox(v, @"Replace: don't move to the following occurrence", 16, H - 62, 430, replaceStaysPut);
        label(v, @"Automatically extend selections to form rectangles:", 16, H - 92, 430);
        c.extSingle = checkbox(v, @"Selections on one line extend downward to the last line", 30, H - 116, 410, extendSingleLine);
        c.extRows   = checkbox(v, @"Full row selections are replaced by the enclosing rectangle", 30, H - 138, 410, extendFullLines);
        c.extZero   = checkbox(v, @"Zero-width selections extend right to the end of the longest line", 30, H - 160, 410, extendZeroWidth);
        c.decComma  = checkbox(v, @"Decimal separator is comma", 16, H - 188, 430, settings.decimalSeparatorIsComma);

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(460 - 96 - 90, 12, 90, 30); ok.keyEquivalent = @"\r";
        [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(460 - 96, 12, 90, 30); cancel.keyEquivalent = @"\033";
        [v addSubview:cancel];

        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.cancelled) return;
        replaceStaysPut  = c.replaceStays.state == NSControlStateValueOn;
        extendSingleLine = c.extSingle.state == NSControlStateValueOn;
        extendFullLines  = c.extRows.state == NSControlStateValueOn;
        extendZeroWidth  = c.extZero.state == NSControlStateValueOn;
        bool wantComma = c.decComma.state == NSControlStateValueOn;
        if (wantComma != settings.decimalSeparatorIsComma) {
            updateActiveScintilla();
            DocumentData* ddp = getDocument();
            ddp->settings.decimalSeparatorIsComma = settings.decimalSeparatorIsComma = wantComma;
            npp(NPPM_SETMENUITEMCHECK, (uintptr_t)decimalSeparatorMenuItem, settings.decimalSeparatorIsComma);
        }
        saveConfiguration();
    }
}

// ===========================================================================
// ELASTIC PROFILE dialog (IDD_ELASTIC_TABSTOPS_PROFILE) — profile editor.
// Edits the active document's elastic settings + the disable thresholds, plus
// lets the user pick a saved profile. The full Save/Rename/Delete/per-extension
// management of the Windows dialog is condensed to: choose a saved profile to
// load, edit fields, and apply to the active document.
// ===========================================================================
@interface CppProfileController : NSObject
@property(nonatomic) NSPopUpButton* profileSel;
@property(nonatomic) NSButton* leading; @property(nonatomic) NSButton* lineUp; @property(nonatomic) NSButton* eolTab; @property(nonatomic) NSButton* overrideTab;
@property(nonatomic) NSTextField* tabSize; @property(nonatomic) NSTextField* minSpace;
@property(nonatomic) NSButton* mYes; @property(nonatomic) NSButton* mNo; @property(nonatomic) NSButton* mBest; @property(nonatomic) NSButton* noMnemonics;
@property(nonatomic) NSButton* disSize; @property(nonatomic) NSTextField* disSizeVal;
@property(nonatomic) NSButton* disLines; @property(nonatomic) NSTextField* disLinesVal;
@property(nonatomic) BOOL cancelled;
@property(nonatomic, assign) ColumnsPlusPlusData* data;
- (void)loadProfile:(id)s;
@end
@implementation CppProfileController
- (void)ok:(id)s { self.cancelled = NO; [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
- (void)loadProfile:(id)s {
    NSString* name = self.profileSel.titleOfSelectedItem;
    if (!name || [name isEqualToString:@"(current settings)"]) return;
    auto it = self.data->profiles.find(std::string(name.UTF8String));
    if (it == self.data->profiles.end()) return;
    const ElasticTabsProfile& p = it->second;
    self.leading.state = p.leadingTabsIndent ? NSControlStateValueOn : NSControlStateValueOff;
    self.lineUp.state  = p.lineUpAll ? NSControlStateValueOn : NSControlStateValueOff;
    self.eolTab.state  = p.treatEolAsTab ? NSControlStateValueOn : NSControlStateValueOff;
    self.overrideTab.state = p.overrideTabSize ? NSControlStateValueOn : NSControlStateValueOff;
    self.tabSize.intValue = p.minimumOrLeadingTabSize;
    self.minSpace.intValue = p.minimumSpaceBetweenColumns;
    (p.monospace == ElasticTabsProfile::MonospaceAlways ? self.mYes : p.monospace == ElasticTabsProfile::MonospaceNever ? self.mNo : self.mBest).state = NSControlStateValueOn;
    self.noMnemonics.state = p.monospaceNoMnemonics ? NSControlStateValueOn : NSControlStateValueOff;
}
@end

void ColumnsPlusPlusData::showElasticProfile() {
    @autoreleasepool {
        updateActiveScintilla();
        CppProfileController* c = [[CppProfileController alloc] init];
        c.data = this;
        NSWindow* win = makeModalWindow(@"Elastic tabstops profile", 460, 360);
        NSView* v = win.contentView;
        CGFloat H = 360;
        CGFloat y = H - 32;

        label(v, @"Profile:", 16, y, 60);
        c.profileSel = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(76, y - 4, 250, 26)];
        [c.profileSel addItemWithTitle:@"(current settings)"];
        for (auto& kv : profiles) [c.profileSel addItemWithTitle:[NSString stringWithUTF8String:kv.first.c_str()]];
        c.profileSel.target = c; c.profileSel.action = @selector(loadProfile:);
        [v addSubview:c.profileSel];
        y -= 36;

        c.leading = checkbox(v, @"Use leading tabs for indentation only (don't make them elastic)", 16, y, 430, settings.leadingTabsIndent); y -= 24;
        c.lineUp  = checkbox(v, @"Line up elastic tabstops throughout the entire document", 16, y, 430, settings.lineUpAll); y -= 24;
        c.eolTab  = checkbox(v, @"Don't allow text following the last tab on a line to span columns", 16, y, 430, settings.treatEolAsTab); y -= 24;
        c.overrideTab = checkbox(v, @"Override default/language tab size:", 16, y, 280, settings.overrideTabSize);
        c.tabSize = editField(v, [NSString stringWithFormat:@"%d", settings.minimumOrLeadingTabSize], 300, y - 2, 50); y -= 28;
        label(v, @"Minimum space between elastic columns:", 16, y, 280);
        c.minSpace = editField(v, [NSString stringWithFormat:@"%d", settings.minimumSpaceBetweenColumns], 300, y - 2, 50); y -= 30;

        label(v, @"Monospaced font optimization:", 16, y, 230);
        c.mYes = radio(v, @"Yes", 240, y, 60);
        c.mNo  = radio(v, @"No", 300, y, 60);
        c.mBest = radio(v, @"Best estimate", 360, y, 100);
        (settings.monospace == ElasticTabsProfile::MonospaceAlways ? c.mYes : settings.monospace == ElasticTabsProfile::MonospaceNever ? c.mNo : c.mBest).state = NSControlStateValueOn;
        y -= 24;
        c.noMnemonics = checkbox(v, @"Don't expand mnemonics for non-printing characters when monospaced", 16, y, 430, settings.monospaceNoMnemonics);
        y -= 30;

        label(v, @"Disable elastic tabstops (all profiles):", 16, y, 280); y -= 24;
        c.disSize = checkbox(v, @"when opening files over", 30, y, 170, disableOverSize > 0);
        c.disSizeVal = editField(v, [NSString stringWithFormat:@"%d", abs(disableOverSize)], 200, y - 2, 60);
        label(v, @"KB", 264, y, 30); y -= 24;
        c.disLines = checkbox(v, @"when opening files over", 30, y, 170, disableOverLines > 0);
        c.disLinesVal = editField(v, [NSString stringWithFormat:@"%d", abs(disableOverLines)], 200, y - 2, 60);
        label(v, @"lines", 264, y, 40);

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(460 - 96 - 90, 12, 90, 30); ok.keyEquivalent = @"\r";
        [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(460 - 96, 12, 90, 30); cancel.keyEquivalent = @"\033";
        [v addSubview:cancel];

        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.cancelled) return;

        settings.leadingTabsIndent = c.leading.state == NSControlStateValueOn;
        settings.lineUpAll = c.lineUp.state == NSControlStateValueOn;
        settings.treatEolAsTab = c.eolTab.state == NSControlStateValueOn;
        settings.overrideTabSize = c.overrideTab.state == NSControlStateValueOn;
        settings.minimumOrLeadingTabSize = std::max(1, std::min(999, c.tabSize.intValue));
        settings.minimumSpaceBetweenColumns = std::max(1, std::min(999, c.minSpace.intValue));
        settings.monospace = c.mYes.state == NSControlStateValueOn ? ElasticTabsProfile::MonospaceAlways
                           : c.mNo.state == NSControlStateValueOn ? ElasticTabsProfile::MonospaceNever : ElasticTabsProfile::MonospaceBest;
        settings.monospaceNoMnemonics = c.noMnemonics.state == NSControlStateValueOn;
        int sizeVal = std::max(1, c.disSizeVal.intValue);
        int lineVal = std::max(1, c.disLinesVal.intValue);
        disableOverSize  = c.disSize.state == NSControlStateValueOn ? sizeVal : -sizeVal;
        disableOverLines = c.disLines.state == NSControlStateValueOn ? lineVal : -lineVal;

        DocumentData* ddp = getDocument();
        ddp->settings = settings;
        if (settings.elasticEnabled) {
            if (settings.overrideTabSize) SetTabWidth(settings.minimumOrLeadingTabSize);
            analyzeTabstops(*ddp);
            setTabstops(*ddp);
        }
        saveConfiguration();
    }
}

// ===========================================================================
// ABOUT dialog (IDD_ABOUT)
// ===========================================================================
void ColumnsPlusPlusData::showAboutDialog() {
    @autoreleasepool {
        NSAlert* a = [[NSAlert alloc] init];
        a.alertStyle = NSAlertStyleInformational;
        a.messageText = @"Columns++ for Notepad++ (macOS port)";
        a.informativeText =
            @"Columns++ offers features for working with text and data arranged in "
             "columns: elastic tabstops, column alignment, sorting, search and replace "
             "within a region, per-row expression Calculate, timestamp ⇄ date/time "
             "conversion, Add/Average numbers and separated-values conversion.\n\n"
             "Original Windows plugin © 2023–2026 Randall Joseph Fellmy (coises.com), "
             "GNU GPL v3+.\n\n"
             "macOS port by Andrey Letov — the complete feature set, universal "
             "(Apple Silicon + Intel), built on the Scintilla SCI_* interface.";
        [a addButtonWithTitle:@"OK"];
        [a addButtonWithTitle:@"Help (web)"];
        [a addButtonWithTitle:@"Notepad++ macOS"];
        NSModalResponse r = [a runModal];
        if (r == NSAlertSecondButtonReturn)
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://coises.github.io/ColumnsPlusPlus/help.htm"]];
        else if (r == NSAlertThirdButtonReturn)
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://github.com/nextpad-plus-plus/nextpad-plus-plus-macos"]];
    }
}

// ===========================================================================
// SEARCH — modeless find/replace panel (IDD_SEARCH). showSearchDialog() lives in
// Search.mm; this drives the engine (searchFind/Replace/ReplaceAll/Count) and is
// wired back through searchData.setMessage / syncFindButton. The controller is
// retained via searchData.dialog and released in windowWillClose:.
// ===========================================================================
void updateSearchRegion(ColumnsPlusPlusData& data, bool modify, bool remove);   // Search.mm

@interface CppSearchController : NSObject <NSWindowDelegate>
@property(nonatomic) NSWindow* panel;
@property(nonatomic) NSComboBox* findCombo;  @property(nonatomic) NSComboBox* replaceCombo;
@property(nonatomic) NSButton* rNormal; @property(nonatomic) NSButton* rExtended; @property(nonatomic) NSButton* rRegex;
@property(nonatomic) NSButton* matchCase; @property(nonatomic) NSButton* wholeWord; @property(nonatomic) NSButton* backward;
@property(nonatomic) NSButton* autoSet; @property(nonatomic) NSButton* autoClearSel; @property(nonatomic) NSButton* autoClearInd;
@property(nonatomic) NSButton* findButton;
@property(nonatomic) NSTextField* message;
@property(nonatomic, assign) ColumnsPlusPlusData* data;
@end

@implementation CppSearchController

- (std::string)findText    { const char* c = self.findCombo.stringValue.UTF8String;    return c ? c : ""; }
- (std::string)replaceText { const char* c = self.replaceCombo.stringValue.UTF8String; return c ? c : ""; }
- (void)setMsg:(const std::string&)s { self.message.stringValue = [NSString stringWithUTF8String:s.c_str()] ?: @""; }

- (void)syncSettings {
    ColumnsPlusPlusData& d = *self.data;
    d.searchData.mode = self.rRegex.state == NSControlStateValueOn ? SearchData::Regex
                      : self.rExtended.state == NSControlStateValueOn ? SearchData::Extended : SearchData::Normal;
    d.searchData.backward           = self.backward.state     == NSControlStateValueOn;
    d.searchData.wholeWord          = self.wholeWord.state    == NSControlStateValueOn;
    d.searchData.matchCase          = self.matchCase.state    == NSControlStateValueOn;
    d.searchData.autoSetSelection   = self.autoSet.state      == NSControlStateValueOn;
    d.searchData.autoClearSelection = self.autoClearSel.state == NSControlStateValueOn;
    d.searchData.autoClear          = self.autoClearInd.state == NSControlStateValueOn;
}

- (BOOL)validateFind {
    std::string f = [self findText];
    if (f.empty()) { [self setMsg:"Enter something to find."]; return NO; }
    if (self.data->searchData.mode == SearchData::Regex) {
        RegularExpression rx;
        std::string e = rx.find(f, self.data->searchData.matchCase);
        if (!e.empty()) { [self setMsg:e]; return NO; }
    }
    return YES;
}

- (void)refreshCombo:(NSComboBox*)c with:(const std::vector<std::string>&)h {
    NSString* cur = c.stringValue;
    [c removeAllItems];
    for (auto it = h.rbegin(); it != h.rend(); ++it) [c addItemWithObjectValue:[NSString stringWithUTF8String:it->c_str()]];
    c.stringValue = cur;
}
- (void)pushFind    { pushHistory(self.data->searchData.findHistory,    [self findText]);    [self refreshCombo:self.findCombo    with:self.data->searchData.findHistory]; }
- (void)pushReplace { pushHistory(self.data->searchData.replaceHistory, [self replaceText]); [self refreshCombo:self.replaceCombo with:self.data->searchData.replaceHistory]; }

- (void)syncFindButton {
    ColumnsPlusPlusData& d = *self.data;
    bool backward = d.searchData.mode != SearchData::Regex && d.searchData.backward;
    if (d.getSearchRegionStatus() == ColumnsPlusPlusData::SearchRegionNotReady || d.searchData.wrap)
         self.findButton.title = backward ? @"Find Last"     : @"Find First";
    else self.findButton.title = backward ? @"Find Previous" : @"Find Next";
}

- (void)find:(id)s       { [self syncSettings]; if (![self validateFind]) return; [self pushFind]; self.data->searchFind();  [self syncFindButton]; }
- (void)count:(id)s      { [self syncSettings]; if (![self validateFind]) return; [self pushFind]; self.data->searchCount(false, false, false); [self syncFindButton]; }
- (void)selectAll:(id)s  { [self syncSettings]; if (![self validateFind]) return; [self pushFind]; self.data->searchCount(true, false, false);  [self syncFindButton]; }
- (void)replace:(id)s    { [self syncSettings]; if (![self validateFind]) return; [self pushFind]; [self pushReplace]; self.data->searchReplace();            [self syncFindButton]; }
- (void)replaceAll:(id)s { [self syncSettings]; if (![self validateFind]) return; [self pushFind]; [self pushReplace]; self.data->searchReplaceAll(false, false); [self syncFindButton]; }
- (void)setRegion:(id)s    { [self syncSettings]; updateSearchRegion(*self.data, false, false); [self syncFindButton]; }
- (void)addRegion:(id)s    { [self syncSettings]; updateSearchRegion(*self.data, true,  false); [self syncFindButton]; }
- (void)removeRegion:(id)s { [self syncSettings]; updateSearchRegion(*self.data, true,  true);  [self syncFindButton]; }
- (void)clearInd:(id)s   { self.data->SetIndicatorCurrent(self.data->searchData.indicator); self.data->IndicatorClearRange(0, self.data->Length()); [self syncFindButton]; }
- (void)modeOrOption:(id)s { [self syncSettings]; [self syncFindButton]; }
- (void)closePanel:(id)s { [self.panel close]; }

- (void)windowWillClose:(NSNotification*)n {
    CppSearchController* keepAlive = self; (void)keepAlive;   // survive the release below
    ColumnsPlusPlusData* d = self.data;
    if (d) {
        [self syncSettings];
        void* held = d->searchData.dialog;
        d->searchData.dialog         = nullptr;
        d->searchData.setMessage     = nullptr;
        d->searchData.syncFindButton = nullptr;
        if (held) CFBridgingRelease(held);   // release the retain taken in runSearchPanel
    }
}
@end

static NSButton* panelButton(NSView* v, NSString* title, CGFloat x, CGFloat y, CGFloat w, CGFloat h, id target, SEL action) {
    NSButton* b = [NSButton buttonWithTitle:title target:target action:action];
    b.frame = NSMakeRect(x, y, w, h);
    [v addSubview:b];
    return b;
}

void runSearchPanel(ColumnsPlusPlusData& data) {
    CppSearchController* c = [[CppSearchController alloc] init];
    c.data = &data;
    NSWindow* win = makeModalWindow(@"Columns++ — Search in region", 580, 340);
    win.delegate = c;
    c.panel = win;
    NSView* v = win.contentView;
    CGFloat H = 340;

    label(v, @"Find what:", 16, H - 32, 74);
    c.findCombo = combo(v, data.searchData.findHistory, 92, H - 36, 300);
    label(v, @"Replace with:", 16, H - 64, 96);
    c.replaceCombo = combo(v, data.searchData.replaceHistory, 112, H - 68, 280);

    c.rNormal   = radio(v, @"Normal",             16,  H - 98, 84);
    c.rExtended = radio(v, @"Extended",           104, H - 98, 92);
    c.rRegex    = radio(v, @"Regular expression",  200, H - 98, 160);
    (data.searchData.mode == SearchData::Regex ? c.rRegex
      : data.searchData.mode == SearchData::Extended ? c.rExtended : c.rNormal).state = NSControlStateValueOn;
    for (NSButton* r in @[c.rNormal, c.rExtended, c.rRegex]) { r.target = c; r.action = @selector(modeOrOption:); }

    c.matchCase = checkbox(v, @"Match case",  16,  H - 126, 110, data.searchData.matchCase);
    c.wholeWord = checkbox(v, @"Whole word",  132, H - 126, 110, data.searchData.wholeWord);
    c.backward  = checkbox(v, @"Backward",    248, H - 126, 110, data.searchData.backward);
    for (NSButton* b in @[c.matchCase, c.wholeWord, c.backward]) { b.target = c; b.action = @selector(modeOrOption:); }

    label(v, @"Region:", 16, H - 158, 60);
    panelButton(v, @"Set",       72,  H - 162, 62, 26, c, @selector(setRegion:));
    panelButton(v, @"Add",       136, H - 162, 58, 26, c, @selector(addRegion:));
    panelButton(v, @"Remove",    196, H - 162, 78, 26, c, @selector(removeRegion:));
    panelButton(v, @"Clear ind.", 276, H - 162, 96, 26, c, @selector(clearInd:));

    c.autoSet      = checkbox(v, @"Auto-set region from selection",  16, H - 192, 300, data.searchData.autoSetSelection);
    c.autoClearSel = checkbox(v, @"Auto-clear selection after marking", 16, H - 214, 320, data.searchData.autoClearSelection);
    c.autoClearInd = checkbox(v, @"Auto-clear indicator on new search", 16, H - 236, 320, data.searchData.autoClear);
    for (NSButton* b in @[c.autoSet, c.autoClearSel, c.autoClearInd]) { b.target = c; b.action = @selector(modeOrOption:); }

    c.message = label(v, @"", 16, 18, 400);

    c.findButton = panelButton(v, @"Find First", 430, H - 44, 132, 30, c, @selector(find:));
    c.findButton.keyEquivalent = @"\r";
    panelButton(v, @"Count",       430, H - 82,  132, 28, c, @selector(count:));
    panelButton(v, @"Select All",  430, H - 118, 132, 28, c, @selector(selectAll:));
    panelButton(v, @"Replace",     430, H - 154, 132, 28, c, @selector(replace:));
    panelButton(v, @"Replace All", 430, H - 190, 132, 28, c, @selector(replaceAll:));
    NSButton* close = panelButton(v, @"Close", 430, 14, 132, 30, c, @selector(closePanel:));
    close.keyEquivalent = @"\033";

    __weak CppSearchController* wc = c;
    data.searchData.setMessage     = [wc](const std::string& s) { if (wc) [wc setMsg:s]; };
    data.searchData.syncFindButton = [wc]() { if (wc) [wc syncFindButton]; };
    data.searchData.dialog = (__bridge_retained void*)c;   // retain; released in windowWillClose:

    [c syncFindButton];
    [win center];
    [win makeKeyAndOrderFront:nil];
}

void focusSearchPanel(void* controller) {
    if (!controller) return;
    CppSearchController* c = (__bridge CppSearchController*)controller;
    [c.panel makeKeyAndOrderFront:nil];
}

// ColumnsPlusPlusData::calculate() is implemented in Calculate.mm. Its input
// dialog (IDD_CALCULATE) is runCalculateDialog below.
@interface CppCalcController : NSObject
@property(nonatomic) NSComboBox* formula;  @property(nonatomic) NSComboBox* regex;
@property(nonatomic) NSButton* matchCase;  @property(nonatomic) NSButton* skipUnmatched;
@property(nonatomic) NSButton* thNone; @property(nonatomic) NSButton* thComma;
@property(nonatomic) NSButton* thApos; @property(nonatomic) NSButton* thBlank;
@property(nonatomic) NSTextField* places; @property(nonatomic) NSButton* suppress;
@property(nonatomic) NSButton* formatAsTime; @property(nonatomic) NSButton* tabbed;
@property(nonatomic) NSButton* aligned; @property(nonatomic) NSButton* left;
@property(nonatomic, assign) ColumnsPlusPlusData* data;
@property(nonatomic) BOOL cancelled;
@end
@implementation CppCalcController
- (void)ok:(id)s { self.cancelled = NO;  [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
- (void)pick:(id)s {}
- (void)timeFormats:(id)s { if (self.data) self.data->showTimeFormatsDialog(); }
@end

bool runCalculateDialog(ColumnsPlusPlusData& data,
                        const std::function<std::string(const std::string&, const std::string&)>& validate) {
    @autoreleasepool {
        CppCalcController* c = [[CppCalcController alloc] init];
        c.data = &data;
        NSWindow* win = makeModalWindow(@"Calculate", 440, 344);
        NSView* v = win.contentView;
        CGFloat H = 344;
        label(v, @"Formula:", 16, H - 32, 70);
        c.formula = combo(v, data.calc.formulaHistory, 90, H - 36, 334);
        label(v, @"Regex (optional):", 16, H - 66, 120);
        c.regex = combo(v, data.calc.regexHistory, 138, H - 70, 286);
        c.matchCase     = checkbox(v, @"Match case", 16, H - 98, 120, data.calc.matchCase);
        c.skipUnmatched = checkbox(v, @"Skip unmatched lines", 160, H - 98, 200, data.calc.skipUnmatched);

        label(v, @"Thousands:", 16, H - 132, 90);
        c.thNone  = radio(v, @"None", 110, H - 132, 70);
        c.thComma = radio(v, data.settings.decimalSeparatorIsComma ? @"Period" : @"Comma", 180, H - 132, 90);
        c.thApos  = radio(v, @"Apostrophe", 268, H - 132, 100);
        c.thBlank = radio(v, @"Blank", 368, H - 132, 60);
        for (NSButton* r in @[c.thNone, c.thComma, c.thApos, c.thBlank]) { r.target = c; r.action = @selector(pick:); }
        (data.calc.thousands == CalculateSettings::Comma ? c.thComma
         : data.calc.thousands == CalculateSettings::Apostrophe ? c.thApos
         : data.calc.thousands == CalculateSettings::Blank ? c.thBlank : c.thNone).state = NSControlStateValueOn;

        label(v, @"Decimal places:", 16, H - 166, 110);
        c.places = editField(v, [NSString stringWithFormat:@"%d", data.calc.decimalPlaces], 126, H - 168, 44);
        c.suppress = checkbox(v, @"Suppress trailing zeros", 190, H - 166, 200, !data.calc.decimalsFixed);

        c.formatAsTime = checkbox(v, @"Format as time", 16, H - 198, 150, data.calc.formatAsTime);
        NSButton* tf = [NSButton buttonWithTitle:@"Time formats…" target:c action:@selector(timeFormats:)];
        tf.frame = NSMakeRect(172, H - 202, 130, 26); [v addSubview:tf];

        c.tabbed  = checkbox(v, @"Tabbed", 16, H - 230, 90, data.calc.tabbed);
        c.aligned = checkbox(v, @"Aligned", 110, H - 230, 90, data.calc.aligned);
        c.left    = checkbox(v, @"Insert at left", 206, H - 230, 130, data.calc.left);

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(440 - 96 - 90, 14, 90, 30); ok.keyEquivalent = @"\r"; [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(440 - 96, 14, 90, 30); cancel.keyEquivalent = @"\033"; [v addSubview:cancel];

        [win center];
        while (true) {
            c.cancelled = YES;
            [NSApp runModalForWindow:win];
            if (c.cancelled) { [win orderOut:nil]; return true; }
            const char* fp = c.formula.stringValue.UTF8String;
            const char* rp = c.regex.stringValue.UTF8String;
            std::string formula = fp ? fp : "";
            std::string regex   = rp ? rp : "";
            data.calc.matchCase = c.matchCase.state == NSControlStateValueOn;
            std::string err = validate(formula, regex);
            if (!err.empty()) { cppAlert("Calculate", err); continue; }
            pushHistory(data.calc.formulaHistory, formula);
            pushHistory(data.calc.regexHistory, regex);
            data.calc.skipUnmatched = c.skipUnmatched.state == NSControlStateValueOn;
            data.calc.thousands = c.thComma.state == NSControlStateValueOn ? CalculateSettings::Comma
                                : c.thApos.state  == NSControlStateValueOn ? CalculateSettings::Apostrophe
                                : c.thBlank.state == NSControlStateValueOn ? CalculateSettings::Blank
                                                                          : CalculateSettings::None;
            data.calc.decimalPlaces = std::max(0, std::min(16, (int)c.places.intValue));
            data.calc.decimalsFixed = c.suppress.state != NSControlStateValueOn;
            data.calc.formatAsTime  = c.formatAsTime.state == NSControlStateValueOn;
            data.calc.tabbed        = c.tabbed.state == NSControlStateValueOn;
            data.calc.aligned       = c.aligned.state == NSControlStateValueOn;
            data.calc.left          = c.left.state == NSControlStateValueOn;
            [win orderOut:nil];
            return false;
        }
    }
}

// ===========================================================================
// TIMESTAMPS dialogs (IDD_TIMESTAMP / IDD_TIME_FORMATS). convertTimestamps() +
// showTimeFormatsDialog() live in Timestamps.mm; these collect settings and
// return the action (TS_TO_DATETIME / TS_TO_COUNTER / 0 = cancel).
// ===========================================================================
enum { TS_CANCEL = 0, TS_TO_DATETIME = 1, TS_TO_COUNTER = 2 };

namespace {
NSPopUpButton* popup(NSView* v, NSArray<NSString*>* items, NSInteger sel, CGFloat x, CGFloat y, CGFloat w) {
    NSPopUpButton* p = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x, y, w, 26) pullsDown:NO];
    [p addItemsWithTitles:items];
    if (sel >= 0 && sel < (NSInteger)items.count) [p selectItemAtIndex:sel];
    [v addSubview:p];
    return p;
}
// popup index ↔ CounterType (idx 0..4 = Unix/File/Ex00/Ex04/custom)
int counterIdx(TimestampSettings::CounterType t) {
    switch (t) { case TimestampSettings::CounterType::Unix: return 0; case TimestampSettings::CounterType::File: return 1;
                 case TimestampSettings::CounterType::Ex00: return 2; case TimestampSettings::CounterType::Ex04: return 3; default: return 4; }
}
TimestampSettings::CounterType counterType(NSInteger i) {
    switch (i) { case 0: return TimestampSettings::CounterType::Unix; case 1: return TimestampSettings::CounterType::File;
                 case 2: return TimestampSettings::CounterType::Ex00; case 3: return TimestampSettings::CounterType::Ex04; default: return TimestampSettings::CounterType::custom; }
}
int priorityIdx(TimestampSettings::DatePriority p) {
    switch (p) { case TimestampSettings::DatePriority::ymd: return 0; case TimestampSettings::DatePriority::mdy: return 1;
                 case TimestampSettings::DatePriority::dmy: return 2; default: return 3; }
}
TimestampSettings::DatePriority priorityType(NSInteger i) {
    switch (i) { case 0: return TimestampSettings::DatePriority::ymd; case 1: return TimestampSettings::DatePriority::mdy;
                 case 2: return TimestampSettings::DatePriority::dmy; default: return TimestampSettings::DatePriority::custom; }
}
int formatIdx(TimestampSettings::DateFormat f) {
    switch (f) { case TimestampSettings::DateFormat::iso8601: return 0; case TimestampSettings::DateFormat::localeShort: return 1;
                 case TimestampSettings::DateFormat::localeLong: return 2; default: return 3; }
}
TimestampSettings::DateFormat formatType(NSInteger i) {
    switch (i) { case 0: return TimestampSettings::DateFormat::iso8601; case 1: return TimestampSettings::DateFormat::localeShort;
                 case 2: return TimestampSettings::DateFormat::localeLong; default: return TimestampSettings::DateFormat::custom; }
}
NSComboBox* zoneCombo(NSView* v, const std::vector<std::string>& zones, const std::string& sel, CGFloat x, CGFloat y, CGFloat w) {
    NSComboBox* c = [[NSComboBox alloc] initWithFrame:NSMakeRect(x, y, w, 24)];
    c.editable = YES;
    for (const auto& z : zones) [c addItemWithObjectValue:[NSString stringWithUTF8String:z.c_str()]];
    if (!sel.empty()) c.stringValue = [NSString stringWithUTF8String:sel.c_str()];
    [v addSubview:c];
    return c;
}
} // namespace

@interface CppTsController : NSObject
@property(nonatomic) NSButton* fromCounterEnable;  @property(nonatomic) NSPopUpButton* fromCounterType;
@property(nonatomic) NSButton* fromDatetimeEnable; @property(nonatomic) NSPopUpButton* datePriority;
@property(nonatomic) NSTextField* yearLimit;       @property(nonatomic) NSTextField* parsePattern;
@property(nonatomic) NSButton* tzEnable;           @property(nonatomic) NSComboBox* locale;
@property(nonatomic) NSComboBox* fromZone;         @property(nonatomic) NSComboBox* toZone;
@property(nonatomic) NSPopUpButton* toCounterType; @property(nonatomic) NSPopUpButton* dateFormat;
@property(nonatomic) NSTextField* picture;         @property(nonatomic) NSButton* overwrite;
@property(nonatomic) NSWindow* win;                @property(nonatomic) int action;
@property(nonatomic, assign) ColumnsPlusPlusData* data;
@end
@implementation CppTsController
- (void)toDatetime:(id)s { self.action = TS_TO_DATETIME; [NSApp stopModal]; }
- (void)toCounter:(id)s  { self.action = TS_TO_COUNTER;  [NSApp stopModal]; }
- (void)cancel:(id)s     { self.action = TS_CANCEL;      [NSApp stopModal]; }
- (void)timeFormats:(id)s { if (self.data) self.data->showTimeFormatsDialog(); }
@end

int runTimestampsDialog(ColumnsPlusPlusData& data,
                        const std::vector<std::string>& locales, const std::vector<std::string>& zones) {
    @autoreleasepool {
        TimestampSettings& ts = data.timestamps;
        CppTsController* c = [[CppTsController alloc] init];
        c.data = &data;
        NSWindow* win = makeModalWindow(@"Columns++ — Timestamps", 600, 476);
        c.win = win;
        NSView* v = win.contentView;
        CGFloat H = 476;
        NSArray* counters = @[@"Unix (seconds, 1970)", @"Windows FILETIME (1601)", @"Excel 1900", @"Excel 1904", @"Custom"];

        c.fromCounterEnable = checkbox(v, @"Source may be a counter:", 16, H - 34, 200, ts.enableFromCounter);
        c.fromCounterType   = popup(v, counters, counterIdx(ts.fromCounter.type), 224, H - 38, 220);

        c.fromDatetimeEnable = checkbox(v, @"Source may be a date/time:", 16, H - 68, 200, ts.enableFromDatetime);
        c.datePriority = popup(v, @[@"Year-Month-Day", @"Month-Day-Year", @"Day-Month-Year", @"Custom pattern"], priorityIdx(ts.datePriority), 224, H - 72, 220);
        label(v, @"2-digit year ≤", 16, H - 100, 100);
        c.yearLimit = editField(v, [NSString stringWithFormat:@"%d", ts.twoDigitYearLimit], 118, H - 102, 60);
        label(v, @"Custom parse pattern (regex, named groups y M d H m s t Z):", 16, H - 128, 380);
        c.parsePattern = editField(v, ts.dateParse.empty() ? @"" : [NSString stringWithUTF8String:ts.dateParse.back().c_str()], 16, H - 152, 568);

        c.tzEnable = checkbox(v, @"Apply time zone & locale:", 16, H - 186, 220, ts.enableTzAndLocale);
        label(v, @"Locale:", 16, H - 214, 60);
        c.locale = combo(v, locales, 74, H - 218, 510);
        if (!ts.localeName.empty()) c.locale.stringValue = [NSString stringWithUTF8String:ts.localeName.c_str()];
        label(v, @"From zone:", 16, H - 246, 80);
        c.fromZone = zoneCombo(v, zones, ts.fromZone, 96, H - 250, 200);
        label(v, @"To zone:", 310, H - 246, 70);
        c.toZone = zoneCombo(v, zones, ts.toZone, 380, H - 250, 204);

        label(v, @"To counter type:", 16, H - 284, 120);
        c.toCounterType = popup(v, counters, counterIdx(ts.toCounter.type), 140, H - 288, 220);

        label(v, @"To date/time format:", 16, H - 320, 140);
        c.dateFormat = popup(v, @[@"ISO 8601", @"Locale short", @"Locale long", @"Custom picture"], formatIdx(ts.dateFormat), 160, H - 324, 200);
        label(v, @"Custom picture (yyyy MM NN dd DD HH hh mm ss T t Z; 'literal'):", 16, H - 352, 420);
        c.picture = editField(v, ts.datePicture.empty() ? @"yyyy-MM-dd'T'HH:mm:ss.sssZ" : [NSString stringWithUTF8String:ts.datePicture.back().c_str()], 16, H - 376, 568);

        c.overwrite = checkbox(v, @"Overwrite source (replace in place instead of adding a column)", 16, H - 406, 480, ts.overwrite);

        NSButton* toDt = [NSButton buttonWithTitle:@"To Date/Time" target:c action:@selector(toDatetime:)];
        toDt.frame = NSMakeRect(16, 14, 130, 30); toDt.keyEquivalent = @"\r"; [v addSubview:toDt];
        NSButton* toCt = [NSButton buttonWithTitle:@"To Counter" target:c action:@selector(toCounter:)];
        toCt.frame = NSMakeRect(154, 14, 120, 30); [v addSubview:toCt];
        NSButton* tf = [NSButton buttonWithTitle:@"Time formats…" target:c action:@selector(timeFormats:)];
        tf.frame = NSMakeRect(330, 14, 130, 30); [v addSubview:tf];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(494, 14, 90, 30); cancel.keyEquivalent = @"\033"; [v addSubview:cancel];

        [win center];
        c.action = TS_CANCEL;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.action == TS_CANCEL) return 0;

        ts.enableFromCounter  = c.fromCounterEnable.state == NSControlStateValueOn;
        ts.fromCounter.type   = counterType(c.fromCounterType.indexOfSelectedItem);
        ts.enableFromDatetime = c.fromDatetimeEnable.state == NSControlStateValueOn;
        ts.datePriority       = priorityType(c.datePriority.indexOfSelectedItem);
        ts.twoDigitYearLimit  = std::max(0, std::min(9999, (int)c.yearLimit.intValue));
        ts.enableTzAndLocale  = c.tzEnable.state == NSControlStateValueOn;
        {
            std::string loc = c.locale.stringValue.UTF8String ?: "";
            size_t dash = loc.find("  -  "); if (dash != std::string::npos) loc = loc.substr(0, dash);
            ts.localeName = loc;
        }
        ts.fromZone = c.fromZone.stringValue.UTF8String ?: "";
        ts.toZone   = c.toZone.stringValue.UTF8String ?: "";
        ts.toCounter.type = counterType(c.toCounterType.indexOfSelectedItem);
        ts.dateFormat = formatType(c.dateFormat.indexOfSelectedItem);
        if (ts.datePriority == TimestampSettings::DatePriority::custom) {
            std::string p = c.parsePattern.stringValue.UTF8String ?: "";
            if (!p.empty()) pushHistory(ts.dateParse, p);
        }
        if (ts.dateFormat == TimestampSettings::DateFormat::custom) {
            std::string p = c.picture.stringValue.UTF8String ?: "";
            if (!p.empty()) pushHistory(ts.datePicture, p);
        }
        ts.overwrite = c.overwrite.state == NSControlStateValueOn;
        return c.action;
    }
}

@interface CppTimeFmtController : NSObject
@property(nonatomic) NSPopUpButton* scalar; @property(nonatomic) NSPopUpButton* partial;
@property(nonatomic) NSButton* e0; @property(nonatomic) NSButton* e1; @property(nonatomic) NSButton* e2; @property(nonatomic) NSButton* e3;
@property(nonatomic) BOOL cancelled;
@end
@implementation CppTimeFmtController
- (void)ok:(id)s { self.cancelled = NO; [NSApp stopModal]; }
- (void)cancel:(id)s { self.cancelled = YES; [NSApp stopModal]; }
@end

void runTimeFormatsDialog(ColumnsPlusPlusData& data) {
    @autoreleasepool {
        CppTimeFmtController* c = [[CppTimeFmtController alloc] init];
        NSWindow* win = makeModalWindow(@"Columns++ — Time formats", 440, 250);
        NSView* v = win.contentView;
        CGFloat H = 250;
        label(v, @"A scalar (unformatted) time is measured in:", 16, H - 34, 320);
        c.scalar = popup(v, @[@"days", @"hours", @"minutes", @"seconds"], data.timeScalarUnit, 16, H - 62, 200);
        label(v, @"A time with one colon is interpreted as:", 16, H - 98, 320);
        c.partial = popup(v, @[@"days:hours (…:minutes for two colons)", @"hours:minutes (…:minutes for two)",
                                @"hours:minutes (…:seconds for two)", @"minutes:seconds (hours:… for two)"], data.timePartialRule, 16, H - 126, 400);
        label(v, @"Recognise these colon-separated forms:", 16, H - 162, 320);
        c.e0 = checkbox(v, @"1 segment", 16,  H - 186, 100, data.timeFormatEnable & 1);
        c.e1 = checkbox(v, @"2 segments", 120, H - 186, 110, data.timeFormatEnable & 2);
        c.e2 = checkbox(v, @"3 segments", 234, H - 186, 110, data.timeFormatEnable & 4);
        c.e3 = checkbox(v, @"4 segments", 16,  H - 210, 110, data.timeFormatEnable & 8);

        NSButton* ok = [NSButton buttonWithTitle:@"OK" target:c action:@selector(ok:)];
        ok.frame = NSMakeRect(440 - 96 - 90, 14, 90, 30); ok.keyEquivalent = @"\r"; [v addSubview:ok];
        NSButton* cancel = [NSButton buttonWithTitle:@"Cancel" target:c action:@selector(cancel:)];
        cancel.frame = NSMakeRect(440 - 96, 14, 90, 30); cancel.keyEquivalent = @"\033"; [v addSubview:cancel];

        [win center];
        c.cancelled = YES;
        [NSApp runModalForWindow:win];
        [win orderOut:nil];
        if (c.cancelled) return;
        data.timeScalarUnit  = (int)c.scalar.indexOfSelectedItem;
        data.timePartialRule = (int)c.partial.indexOfSelectedItem;
        data.timeFormatEnable = (c.e0.state == NSControlStateValueOn ? 1 : 0) | (c.e1.state == NSControlStateValueOn ? 2 : 0)
                              | (c.e2.state == NSControlStateValueOn ? 4 : 0) | (c.e3.state == NSControlStateValueOn ? 8 : 0);
    }
}
