// DCTLsearch: a magnifying glass on the "DCTL List" row of Resolve's DCTL effect; it opens a window with the folders,
// the DCTLs and a search field, and chooses the one clicked. Runs inside Resolve (tried on 21.2.2 Studio only).
// Loaded through Resolve's own Lua (load.py). The window is plain AppKit; Resolve's controls are Qt 5.15.2.
// Like Unbound (github.com/wolfgangw/Unbound), it lets Qt tell it when something changed, and looks one turn later.
#import <AppKit/AppKit.h>
#include <QtCore/QCoreApplication>
#include <QtCore/QEvent>
#include <QtCore/QPointer>
#include <QtGui/QKeyEvent>
#include <QtGui/QMouseEvent>
#include <QtWidgets/QApplication>
#include <QtWidgets/QComboBox>
#include <QtWidgets/QPushButton>
#include <algorithm>
#include <dlfcn.h>
#include <map>
#include <new>
#include <set>
#include <string>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>
#include <vector>

// Objective-C class names are one set for the whole process: each build has its own, so a newer one can be loaded.
#define CAT2(a, b) a##_##b
#define CAT(a, b) CAT2(a, b)
#define DSPanel CAT(DSPanel, BUILD)
#define DSSearch CAT(DSSearch, BUILD)
#define DSRow CAT(DSRow, BUILD)
#define DSCell CAT(DSCell, BUILD)
#define DSFill CAT(DSFill, BUILD)
#define STR2(x) #x
#define STR(x) STR2(x)

namespace {
using Kept = QPointer<QObject>;

std::string utf8(const QString &q) { return q.toStdString(); }
std::string name(const QObject *o) { return utf8(o->objectName()); }
std::string cls(const QObject *o) { return o->metaObject()->className(); }
void key(QObject *o, int code) {
    for (auto type : {QEvent::KeyPress, QEvent::KeyRelease}) { QKeyEvent e(type, code, Qt::NoModifier); QCoreApplication::sendEvent(o, &e); } }
void mouse(QWidget *o, QEvent::Type type) {
    QMouseEvent e(type, QPointF(o->width() / 2.0, o->height() / 2.0), Qt::LeftButton,
        type == QEvent::MouseButtonRelease ? Qt::NoButton : Qt::LeftButton, Qt::NoModifier);
    QCoreApplication::sendEvent(o, &e); }

// "" when the drop-down shows item `to`, else why not. Moved with its own keys, as a person would.
std::string choose(const Kept &kept, int to) {
    if (!kept) return "the DCTL menu is gone";
    auto combo = static_cast<QComboBox *>(kept.data());
    if (to < 0 || to >= combo->count()) return "item not in the list";
    int go = to - combo->currentIndex(); if (!go) return "";
    mouse(combo, QEvent::MouseButtonPress); if (kept) mouse(combo, QEvent::MouseButtonRelease);
    QObject *box = nullptr; QWidget *view = nullptr;
    if (kept) for (auto k : combo->children()) if (cls(k) == "QComboBoxPrivateContainer") box = k;
    if (box) for (auto k : box->children()) if (cls(k) == "QComboBoxListView") view = static_cast<QWidget *>(k);
    if (!view) return "the DCTL menu did not open";
    for (int i = 0; i < std::abs(go) && kept; i++) key(view, go > 0 ? Qt::Key_Down : Qt::Key_Up);
    if (kept) key(view, Qt::Key_Return);
    return kept && combo->currentIndex() == to ? "" : "Resolve did not take the item"; }

struct Entry { int index; std::string name, folder, rel; };   // rel: the path below the LUT folder
std::vector<Entry> entries;                 // as in the drop-down, without NONE
std::vector<std::string> folders;           // "" first = all, then the favourites
const std::string FAVOURITES = "\x01";       // stands for them among the folders
std::set<std::string> favourites;           // by rel; one a line in a text file
NSString *favouritesFile() { return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/DCTLsearch/favourites.txt"]; }
void readFavourites() {
    favourites.clear();
    NSString *text = [NSString stringWithContentsOfFile:favouritesFile() encoding:NSUTF8StringEncoding error:nil];
    for (NSString *l in [text componentsSeparatedByString:@"\n"]) if (l.length) favourites.insert(l.UTF8String); }
void writeFavourites() {
    NSMutableString *text = [NSMutableString string];
    for (auto &f : favourites) [text appendFormat:@"%@\n", @(f.c_str())];
    [NSFileManager.defaultManager createDirectoryAtPath:favouritesFile().stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [text writeToFile:favouritesFile() atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
std::vector<int> shown;                     // indices into entries
Kept target;                                // the drop-down the window was opened for

// The names come from Resolve's drop-down (it is what gets chosen); the folders from the LUT folder on disk,
// which Resolve lists sorted by path: two files with the same name are told apart by that order.
void readEntries() {
    NSString *root = @"/Library/Application Support/Blackmagic Design/DaVinci Resolve/LUT";
    std::vector<std::string> paths;
    for (NSString *p in [NSFileManager.defaultManager enumeratorAtPath:root]) {
        NSString *ext = p.pathExtension.lowercaseString;
        if (([ext isEqual:@"dctl"] || [ext isEqual:@"dctle"]) && ![p.lastPathComponent hasPrefix:@"."]) paths.push_back(p.UTF8String); }
    std::sort(paths.begin(), paths.end());
    std::map<std::string, std::vector<std::string>> where;
    for (auto &p : paths) { NSString *s = @(p.c_str());
        where[s.lastPathComponent.stringByDeletingPathExtension.UTF8String].push_back(p); }
    entries.clear(); folders = {"", FAVOURITES};
    if (!target) return;
    auto combo = static_cast<QComboBox *>(target.data()); std::map<std::string, size_t> used;
    for (int i = 0; i < combo->count(); i++) {
        auto n = utf8(combo->itemText(i)); if (i == 0 && n == "NONE") continue;
        auto &list = where[n]; size_t at = used[n]++;
        std::string rel = at < list.size() ? list[at] : n, folder = at < list.size() ? @(rel.c_str()).stringByDeletingLastPathComponent.UTF8String : "Other";
        NSString *f = @(folder.c_str()); if ([f isEqual:@"DCTLs"]) f = @""; else if ([f hasPrefix:@"DCTLs/"]) f = [f substringFromIndex:6];
        folder = f.length ? f.UTF8String : "(root)";
        entries.push_back({i, n, folder, rel});
        if (std::find(folders.begin() + 1, folders.end(), folder) == folders.end()) folders.push_back(folder); }
    std::sort(folders.begin() + 2, folders.end(), [](const std::string &a, const std::string &b) {
        return [@(a.c_str()) localizedStandardCompare:@(b.c_str())] == NSOrderedAscending; }); }
}

static NSColor *grey(int r, int g, int b) { return [NSColor colorWithSRGBRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:1]; }

@interface DSPanel : NSPanel
@end
@implementation DSPanel
- (BOOL)canBecomeKeyWindow { return YES; }
// Resolve's menu has shortcuts of single letters: here they must be typed, not obeyed.
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    NSEventModifierFlags m = e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl);
    if (!m) { [self.firstResponder keyDown:e]; return YES; }
    NSString *c = e.charactersIgnoringModifiers.lowercaseString;
    if ([c isEqual:@"d"]) { [NSApp sendAction:NSSelectorFromString(@"favouriteSelected:") to:self.delegate from:self]; return YES; }
    SEL a = [c isEqual:@"v"] ? @selector(paste:) : [c isEqual:@"c"] ? @selector(copy:) : [c isEqual:@"x"] ? @selector(cut:) : [c isEqual:@"a"] ? @selector(selectAll:) : nil;
    if (a) { [NSApp sendAction:a to:nil from:self]; return YES; }
    if ([c isEqual:@"w"]) [self orderOut:nil];
    return YES; }
- (void)cancelOperation:(id)sender { [self orderOut:nil]; }
@end

@interface DSFill : NSView
@property NSColor *color;
@end
@implementation DSFill
- (void)drawRect:(NSRect)r { [_color setFill]; NSRectFill(self.bounds); }
@end

// The selection as a rounded bar, in Resolve's quiet greys.
@interface DSRow : NSTableRowView
@end
@implementation DSRow
- (void)drawSelectionInRect:(NSRect)r {
    [grey(70, 70, 78) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 8, 1) xRadius:6 yRadius:6] fill]; }
- (NSBackgroundStyle)interiorBackgroundStyle { return NSBackgroundStyleNormal; }
@end

// icon · name · a quiet note at the right
@interface DSCell : NSTableCellView
@property NSImageView *icon; @property NSTextField *title, *note; @property NSButton *star; @property NSLayoutConstraint *indent;
@end
@implementation DSCell
- (instancetype)init {
    self = [super init];
    _icon = [NSImageView new]; _title = [NSTextField labelWithString:@""]; _note = [NSTextField labelWithString:@""];
    _title.font = [NSFont systemFontOfSize:13]; _title.lineBreakMode = NSLineBreakByTruncatingTail;
    _note.font = [NSFont systemFontOfSize:11]; _note.textColor = NSColor.tertiaryLabelColor; _note.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _note.alignment = NSTextAlignmentRight;
    [_title setContentCompressionResistancePriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    [_note setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    _star = [NSButton new]; _star.bordered = NO; _star.imagePosition = NSImageOnly; _star.refusesFirstResponder = YES;
    for (NSView *v in @[_icon, _title, _note, _star]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v];
        [v.centerYAnchor constraintEqualToAnchor:self.centerYAnchor].active = YES; }
    _indent = [_icon.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:8];
    [NSLayoutConstraint activateConstraints:@[_indent, [_icon.widthAnchor constraintEqualToConstant:18],
        [_title.leadingAnchor constraintEqualToAnchor:_icon.trailingAnchor constant:8],
        [_note.leadingAnchor constraintGreaterThanOrEqualToAnchor:_title.trailingAnchor constant:12],
        [_note.trailingAnchor constraintEqualToAnchor:_star.leadingAnchor constant:-8], [_star.widthAnchor constraintEqualToConstant:18],
        [_star.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14]]];
    return self; }
@end

@interface DSSearch : NSObject <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>
@property DSPanel *panel; @property NSSearchField *field; @property NSTableView *left, *right; @property NSTextField *heading, *status;
@end
@implementation DSSearch
- (NSScrollView *)list:(NSTableView *)t rows:(CGFloat)height {
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"c"]; [t addTableColumn:col];
    t.headerView = nil; t.dataSource = self; t.delegate = self; t.rowHeight = height; t.target = self;
    t.intercellSpacing = NSMakeSize(0, 2); t.backgroundColor = NSColor.clearColor; t.style = NSTableViewStyleFullWidth;
    t.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle; t.focusRingType = NSFocusRingTypeNone;
    NSScrollView *s = [NSScrollView new]; s.documentView = t; s.hasVerticalScroller = YES; s.drawsBackground = NO;
    s.scrollerStyle = NSScrollerStyleOverlay; s.automaticallyAdjustsContentInsets = NO; return s; }
- (instancetype)init {
    self = [super init];
    _panel = [[DSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 780, 520)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    _panel.title = @"DCTLsearch"; _panel.titleVisibility = NSWindowTitleHidden; _panel.titlebarAppearsTransparent = YES;
    _panel.movableByWindowBackground = YES; _panel.releasedWhenClosed = NO; _panel.level = NSFloatingWindowLevel; _panel.hidesOnDeactivate = YES;
    _panel.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]; _panel.minSize = NSMakeSize(560, 320);
    [_panel standardWindowButton:NSWindowMiniaturizeButton].hidden = YES; [_panel standardWindowButton:NSWindowZoomButton].hidden = YES;
    DSFill *v = [DSFill new]; v.color = grey(31, 31, 36); _panel.contentView = v;
    DSFill *side = [DSFill new]; side.color = grey(41, 41, 46);
    DSFill *line = [DSFill new]; line.color = grey(16, 16, 19);
    _left = [NSTableView new]; _right = [NSTableView new]; _panel.delegate = (id<NSWindowDelegate>)self;
    NSScrollView *l = [self list:_left rows:28], *r = [self list:_right rows:30];
    _right.action = @selector(pick);
    NSTextField *caption = [NSTextField labelWithString:@"Folders"];
    caption.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold]; caption.textColor = NSColor.tertiaryLabelColor;
    _heading = [NSTextField labelWithString:@""]; _heading.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
    _heading.lineBreakMode = NSLineBreakByTruncatingTail;
    [_heading setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    _field = [NSSearchField new]; _field.placeholderString = @"Search"; _field.delegate = self; _field.controlSize = NSControlSizeLarge;
    _status = [NSTextField labelWithString:@""]; _status.textColor = NSColor.tertiaryLabelColor; _status.font = [NSFont systemFontOfSize:11];
    for (NSView *s in @[side, line, caption, l, _heading, _field, r, _status]) { s.translatesAutoresizingMaskIntoConstraints = NO; [v addSubview:s]; }
    NSDictionary *d = NSDictionaryOfVariableBindings(side, line, caption, l, _heading, _field, r, _status);
    for (NSString *f in @[@"H:|[side(220)][line(1)][r]|", @"H:|[l(220)]", @"H:|-18-[caption]", @"H:[line]-18-[_heading]-12-[_field(230)]-12-|",
                          @"H:[line]-18-[_status]-12-|", @"V:|[side]|", @"V:|[line]|", @"V:|-44-[caption]-6-[l]-8-|", @"V:|-12-[_field]-10-[r]-4-[_status]-8-|"])
        [v addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:f options:0 metrics:nil views:d]];
    [_heading.centerYAnchor constraintEqualToAnchor:_field.centerYAnchor].active = YES;
    return self; }
- (void)open {
    readEntries(); readFavourites(); _field.stringValue = @""; [_left reloadData];
    [_left selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO]; [_left scrollRowToVisible:0]; [self filter]; [_right scrollRowToVisible:0];
    NSWindow *main = NSApp.mainWindow;
    if (!_panel.visible) { if (main) { NSRect m = main.frame, p = _panel.frame; [_panel setFrameOrigin:NSMakePoint(NSMidX(m) - p.size.width / 2, NSMidY(m) - p.size.height / 2)]; } else [_panel center]; }
    [_panel makeKeyAndOrderFront:nil]; [_panel makeFirstResponder:_field]; }
- (void)filter {
    NSInteger f = _left.selectedRow; std::string folder = f > 0 && f < (NSInteger)folders.size() ? folders[f] : "";
    NSArray *words = [_field.stringValue componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    shown.clear();
    for (size_t i = 0; i < entries.size(); i++) {
        auto &e = entries[i];
        if (folder == FAVOURITES) { if (!favourites.count(e.rel)) continue; }
        else if (!folder.empty() && e.folder != folder && e.folder.rfind(folder + "/", 0) != 0) continue;   // with its subfolders
        NSString *text = [NSString stringWithFormat:@"%@ %@", @(e.name.c_str()), @(e.folder.c_str())];
        BOOL all = YES; for (NSString *w in words) if (w.length && ![text localizedStandardContainsString:w]) all = NO;
        if (all) shown.push_back(int(i)); }
    [_right deselectAll:nil]; [_right reloadData];
    if (_field.stringValue.length && !shown.empty()) [_right selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    _heading.stringValue = folder.empty() ? @"All DCTLs" : folder == FAVOURITES ? @"Favourites" : @(folder.c_str()).lastPathComponent;
    _status.stringValue = [NSString stringWithFormat:@"%zu DCTLs   ·   ↩ apply   ·   ⌘D favourite   ·   esc close", shown.size()]; }
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return t == _left ? folders.size() : shown.size(); }
- (NSTableRowView *)tableView:(NSTableView *)t rowViewForRow:(NSInteger)row { return [DSRow new]; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    DSCell *cell = [t makeViewWithIdentifier:@"cell" owner:self];
    if (!cell) { cell = [DSCell new]; cell.identifier = @"cell"; }
    NSString *symbol, *title, *note = @""; NSColor *tint = NSColor.secondaryLabelColor, *ink = NSColor.labelColor; CGFloat indent = 8;
    if (t == _left) {
        indent = 16;
        if (!row) { symbol = @"square.grid.2x2"; title = @"All"; }
        else if (folders[row] == FAVOURITES) { symbol = @"star.fill"; title = @"Favourites"; }
        else {
            symbol = @"folder"; title = @(folders[row].c_str());
            // A subfolder of a folder that is listed too: its own name, set in.
            std::string parent = folders[row];
            for (auto cut = parent.rfind('/'); cut != std::string::npos; cut = parent.rfind('/')) { parent.resize(cut);
                if (std::find(folders.begin() + 1, folders.end(), parent) != folders.end()) { title = @(folders[row].substr(cut + 1).c_str()); indent = 34; break; } } }
        tint = row == 1 ? grey(232, 184, 72) : grey(130, 170, 230); }
    else {
        auto &e = entries[shown[row]]; indent = 18;
        BOOL current = target && static_cast<QComboBox *>(target.data())->currentIndex() == e.index;
        symbol = current ? @"checkmark" : @"camera.filters"; title = @(e.name.c_str());
        if (current) tint = grey(232, 92, 82);
        if ([title hasPrefix:@"=="]) ink = NSColor.secondaryLabelColor;
        if (_left.selectedRow <= 1 || _field.stringValue.length) note = @(e.folder.c_str()); }
    cell.icon.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    cell.icon.contentTintColor = tint; cell.title.stringValue = title; cell.title.textColor = ink; cell.note.stringValue = note;
    cell.indent.constant = indent; cell.toolTip = title;
    cell.star.hidden = t == _left;
    if (t != _left) {
        BOOL starred = favourites.count(entries[shown[row]].rel);
        cell.star.image = [NSImage imageWithSystemSymbolName:starred ? @"star.fill" : @"star" accessibilityDescription:@"Favourite"];
        cell.star.contentTintColor = starred ? grey(232, 184, 72) : NSColor.tertiaryLabelColor;
        cell.star.toolTip = starred ? @"Remove from Favourites" : @"Add to Favourites";
        cell.star.target = self; cell.star.action = @selector(star:); }
    return cell; }
- (void)tableViewSelectionDidChange:(NSNotification *)n { if (n.object == _left) { [self filter]; [_right scrollRowToVisible:0]; } }
- (void)controlTextDidChange:(NSNotification *)n { [self filter]; }
// From the search field: arrows move in the list, Return takes, Esc closes.
- (BOOL)control:(NSControl *)c textView:(NSTextView *)v doCommandBySelector:(SEL)command {
    if (command == @selector(moveDown:) || command == @selector(moveUp:)) {
        if (shown.empty()) return YES;
        NSInteger row = _right.selectedRow + (command == @selector(moveDown:) ? 1 : -1);
        row = std::max<NSInteger>(0, std::min<NSInteger>(row, shown.size() - 1));
        [_right selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO]; [_right scrollRowToVisible:row]; return YES; }
    if (command == @selector(insertNewline:)) { [self take:_right.selectedRow]; return YES; }
    if (command == @selector(cancelOperation:)) { [_panel orderOut:nil]; return YES; }
    return NO; }
- (void)star:(NSButton *)sender { [self toggle:[_right rowForView:sender]]; }
- (void)toggle:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)shown.size()) return;
    auto rel = entries[shown[row]].rel;
    if (!favourites.erase(rel)) favourites.insert(rel);
    writeFavourites();
    // The list stays where it is; only in the favourites does a row leave it.
    if (_left.selectedRow == 1) [self filter];
    else [_right reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:row] columnIndexes:[NSIndexSet indexSetWithIndex:0]]; }
- (void)favouriteSelected:(id)sender { [self toggle:_right.selectedRow]; }
- (void)pick { [self take:_right.clickedRow]; }
- (void)take:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)shown.size()) return;
    int index = entries[shown[row]].index;
    [_panel orderOut:nil]; [NSApp.mainWindow makeKeyWindow];
    dispatch_async(dispatch_get_main_queue(), ^{
        auto problem = choose(target, index);
        if (!problem.empty()) { NSAlert *a = [NSAlert new]; a.messageText = @"DCTLsearch"; a.informativeText = @(problem.c_str()); [a runModal]; } }); }
@end

namespace {
DSSearch *window;
struct Lens { Kept button, combo; };
std::vector<Lens> lenses;
std::string lensName = std::string("dctlsearch_lens_") + STR(BUILD), iconFile;

// The magnifying glass, drawn once to a file for Qt.
bool drawIcon() {
    NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:40 pixelsHigh:40 bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState]; NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:r];
    [[NSColor colorWithDeviceWhite:0.51 alpha:1] setStroke];
    NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(8, 12, 20, 20)]; ring.lineWidth = 4; [ring stroke];
    NSBezierPath *handle = [NSBezierPath bezierPath];
    [handle moveToPoint:NSMakePoint(25.5, 14.5)]; [handle lineToPoint:NSMakePoint(32.5, 7.5)];
    handle.lineWidth = 5; handle.lineCapStyle = NSLineCapStyleRound; [handle stroke];
    [NSGraphicsContext restoreGraphicsState];
    iconFile = std::string("/tmp/dctlsearch-lens-") + std::to_string(getuid()) + ".png";
    return [[r representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(iconFile.c_str()) atomically:YES]; }

// In the column of the keyframe diamonds of the rows below, on the line of the drop-down, never over it. Every row has
// the same group at its right (previous, diamond, next, reset); the diamond's middle is 16 points from its left edge.
void place(const Lens &l) {
    if (!l.button || !l.combo) return;
    auto row = static_cast<QWidget *>(l.button->parent()); auto combo = static_cast<QWidget *>(l.combo.data());
    int left = row->mapToGlobal({0, 0}).x(), x = combo->mapToGlobal({combo->width(), 0}).x() - left + 2,
        y = combo->mapToGlobal({0, combo->height() / 2}).y() - row->mapToGlobal({0, 0}).y() - 10;
    for (auto k : row->children()) if (name(k) == "UiKeyframeWidgetContainer")
        x = std::max(x, static_cast<QWidget *>(k)->mapToGlobal({16, 0}).x() - left - 10);
    auto button = static_cast<QWidget *>(l.button.data());
    if (button->pos() != QPoint(x, y)) button->move(x, y); }

// Resolve runs the event loop also from inside its own work (loading a project, building a panel): then our turn comes
// with widgets half made. That is where the first version crashed. Such turns are let go.
bool resolveBusy() {
    if (QApplication::activeModalWidget()) return true;
    for (NSNumber *address in NSThread.callStackReturnAddresses) {
        Dl_info at{};
        if (dladdr(reinterpret_cast<void *>(address.unsignedLongValue), &at) && at.dli_sname && strstr(at.dli_sname, "QMetaObject8activate")) return true; }
    return false; }

void open(const Kept &combo) { target = combo; if (!window) window = [DSSearch new]; [window open]; }

std::map<QObject *, Kept> candidates;   // rows seen once: the lens goes on at the next look, if they are still there
int passes = 0, busyTurns = 0;
bool queued = false;
QObject *watcher = nullptr;
void look();
void schedule(int milliseconds) {
    if (queued) return;
    queued = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, milliseconds * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ @autoreleasepool { look(); } }); }

// A lens on a DCTL row that has none yet.
void attach(QWidget *row) {
    QWidget *combo = nullptr;
    for (auto k : row->children()) {
        if (cls(k) == "BmdDavUI::UiElidedComboBox") combo = static_cast<QWidget *>(k);
        if (name(k) == lensName) return; }
    if (!combo || !row->isVisible() || combo->width() <= 0) return;
    auto seen = candidates.find(row);
    if (seen == candidates.end() || !seen->second) { candidates[row] = row; schedule(100); return; }
    candidates.erase(row);
    auto b = new QPushButton(row);
    b->setObjectName(QString::fromStdString(lensName)); b->setToolTip("Search DCTLs"); b->setFocusPolicy(Qt::NoFocus); b->setFixedSize(20, 20);
    b->setStyleSheet(QString::fromStdString("QPushButton { border: none; background: transparent; padding: 0; image: url(" + iconFile + "); }"));
    Kept chosen = combo;
    QObject::connect(b, &QPushButton::clicked, watcher, [chosen] {   // the window opens once the click is over
        Kept c = chosen; dispatch_async(dispatch_get_main_queue(), ^{ @autoreleasepool { open(c); } }); });
    lenses.push_back({Kept(b), chosen}); place(lenses.back()); b->show(); }

void look() {
    queued = false; passes++;
    // A newer build took over: this one takes its buttons away and stops watching.
    const char *current = getenv("DCTLSEARCH_BUILD");
    if (!current || strcmp(current, STR(BUILD))) {
        delete watcher; watcher = nullptr;
        for (auto &l : lenses) if (l.button) l.button->deleteLater();
        lenses.clear(); [window.panel orderOut:nil]; return; }
    if (resolveBusy()) { busyTurns++; candidates.clear(); schedule(100); return; }
    lenses.erase(std::remove_if(lenses.begin(), lenses.end(), [](const Lens &l) { return !l.button; }), lenses.end());
    for (auto w : QApplication::allWidgets()) if (name(w) == "DCTL" && cls(w) == "UiOFXPluginParamOptionWidget") attach(w);
    for (auto &l : lenses) place(l); }

// Qt calls this for every event of the application: only note that something appeared or moved.
class Watcher : public QObject {
public:
    bool eventFilter(QObject *o, QEvent *e) override {
        switch (e->type()) {
            case QEvent::Show: case QEvent::ChildPolished: case QEvent::LayoutRequest: case QEvent::Resize:
                if (o->isWidgetType() && !o->objectName().startsWith("dctlsearch_")) schedule(50);
                break;
            default: break; }
        return false; } };

void start() {
    if (!qApp) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ start(); }); return; }
    if (!drawIcon()) return;
    watcher = new Watcher; qApp->installEventFilter(watcher); schedule(0); }

// For the tests only (no socket when the path is empty).
std::string answer(const std::string &request) {
    auto tab = request.find('\t'); auto verb = request.substr(0, tab), arg = tab == std::string::npos ? "" : request.substr(tab + 1);
    if (verb == "state") return "ok passes=" + std::to_string(passes) + " busy=" + std::to_string(busyTurns) + " lenses=" + std::to_string(lenses.size()) + " open=" + std::to_string(window.panel.visible)
        + " entries=" + std::to_string(entries.size()) + " folders=" + std::to_string(folders.size()) + " shown=" + std::to_string(shown.size())
        + " first=" + (shown.empty() ? "" : entries[shown[0]].folder + "/" + entries[shown[0]].name);
    if (verb == "click") { if (lenses.empty()) return "error no lens";   // as a click on the lens
        static_cast<QPushButton *>(lenses.back().button.data())->click(); return "ok"; }
    if (!window.panel.visible) return "error window closed";
    if (verb == "type") {   // key presses through the application, as from the keyboard
        NSString *s = @(arg.c_str());
        for (NSUInteger i = 0; i < s.length; i++) { NSString *c = [s substringWithRange:NSMakeRange(i, 1)];
            unsigned short code = [c isEqual:@"\r"] ? 36 : [c isEqual:@"\x1b"] ? 53 : 0;
            [NSApp sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime
                windowNumber:window.panel.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code]]; }
        return "ok"; }
    if (verb == "star") { [window toggle:atoi(arg.c_str())]; return "ok favourites=" + std::to_string(favourites.size()); }
    if (verb == "folder") { NSInteger i = atoi(arg.c_str()); [window.left selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO]; return "ok"; }
    if (verb == "shot") { NSView *v = window.panel.contentView; NSBitmapImageRep *r = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
        [v cacheDisplayInRect:v.bounds toBitmapImageRep:r];
        return [[r representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(arg.c_str()) atomically:YES] ? "ok" : "error"; }
    return "error request"; }

void serve(int fd) {
    static dispatch_source_t source; source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, fd, 0, dispatch_queue_create("dctlsearch", DISPATCH_QUEUE_SERIAL));
    dispatch_source_set_event_handler(source, ^{
        char b[2048]; sockaddr_un from{}; socklen_t size = sizeof from;
        ssize_t n = recvfrom(fd, b, sizeof b, MSG_DONTWAIT, reinterpret_cast<sockaddr *>(&from), &size);
        if (n <= 0) return;
        std::string request(b, n);
        dispatch_async(dispatch_get_main_queue(), ^{ @autoreleasepool {
            auto reply = answer(request);
            sendto(fd, reply.data(), reply.size(), MSG_DONTWAIT, reinterpret_cast<const sockaddr *>(&from), size); } }); });
    dispatch_resume(source); }
}

// 1 = started · 2 = already running · negative = not this Resolve
extern "C" __attribute__((visibility("default"))) int DCTLsearchAppStart(const char *testSocket) {
    if (strcmp(qVersion(), "5.15.2")) return -2;
    static bool started = false;
    const char *current = getenv("DCTLSEARCH_BUILD");
    if (started && current && !strcmp(current, STR(BUILD))) return 2;
    Dl_info own{};
    if (!dladdr(reinterpret_cast<void *>(&DCTLsearchAppStart), &own) || !dlopen(own.dli_fname, RTLD_NOW | RTLD_LOCAL)) return -3;   // never unloaded
    std::string path = testSocket ? testSocket : "";
    started = true; setenv("DCTLSEARCH_BUILD", STR(BUILD), 1);
    // Widgets only on Resolve's main thread, and not from inside the script that loaded us.
    dispatch_async(dispatch_get_main_queue(), ^{ @autoreleasepool { start(); } });
    if (!path.empty()) {
        sockaddr_un a{}; a.sun_family = AF_UNIX; int fd;
        if (path.size() >= sizeof a.sun_path || (fd = socket(AF_UNIX, SOCK_DGRAM, 0)) < 0) return -4;
        strcpy(a.sun_path, path.c_str()); unlink(path.c_str());
        if (bind(fd, reinterpret_cast<sockaddr *>(&a), sizeof a) < 0) return -5;
        chmod(path.c_str(), 0600); serve(fd); }
    return 1; }
