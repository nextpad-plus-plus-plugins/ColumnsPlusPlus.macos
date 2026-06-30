// Columns++ for Notepad++ — macOS port.
// Dialogs.mm — programmatic AppKit reimplementations of the Win32 dialogs that the
// ported commands use, plus shared NSAlert helpers and the "deferred feature"
// notices for the advanced subsystems that are out of scope on this port.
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
             "columns, including elastic tabstops, column alignment, sorting, numeric "
             "calculations and separated-values conversion.\n\n"
             "Original Windows plugin © 2023–2026 Randall Joseph Fellmy (coises.com), "
             "GNU GPL v3+. macOS port carries the column-editing feature set across "
             "the Scintilla SCI_* interface.\n\n"
             "Note: the Search-in-region, Calculate (expression) and Timestamps "
             "features are not yet available on macOS.";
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
// DEFERRED subsystems — explain the limitation rather than silently doing nothing.
// ===========================================================================
void ColumnsPlusPlusData::showSearchDialog() {
    cppAlert("Columns++ — Search in region",
        "Find/Replace within a rectangular or multiple-selection region is not yet "
        "available in the macOS port. It depends on the Windows build's bundled "
        "Boost.Regex + Unicode Character Database engine (code-point classes, "
        "grapheme clusters, beyond-BMP escapes, invalid-UTF-8 matching), which is "
        "not carried across in this column-editing-core port.\n\n"
        "Use Notepad++'s own Find/Replace \"In selection\" with a rectangular "
        "selection for region-limited search in the meantime.");
}

void ColumnsPlusPlusData::calculate() {
    cppAlert("Columns++ — Calculate",
        "The Calculate command (evaluate an arithmetic/string formula per row, with "
        "cross-row references) is not yet available in the macOS port. It depends on "
        "the ExprTk expression-evaluation library and the Boost.Regex engine used by "
        "the Windows build.\n\n"
        "Add numbers and Average numbers (which do not need ExprTk) are available.");
}

void ColumnsPlusPlusData::convertTimestamps() {
    cppAlert("Columns++ — Timestamps",
        "Timestamp conversion is not yet available in the macOS port. It relies on "
        "std::chrono::utc_clock and the IANA time-zone database (tzdb) support, which "
        "is not consistently available in the macOS toolchain used to build this "
        "plugin.");
}

void ColumnsPlusPlusData::showTimeFormatsDialog() {
    cppAlert("Columns++ — Time formats",
        "The Time formats settings configure the (deferred) Calculate and Timestamps "
        "features, which are not yet available in the macOS port. The number "
        "parser/formatter still recognises colon-separated times for Align numeric "
        "and Add/Average numbers using the default interpretation "
        "(scalar = seconds; m:s / h:m:s).");
}
