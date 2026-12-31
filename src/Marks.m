// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Shows "삭제됨" next to messages that were deleted for everyone but kept here, "가려짐" next to those the host hid, and "수정 전" next to edited ones. Only message numbers are stored, never text or names.
#import "KT.h"
#import <dlfcn.h>
#import <fcntl.h>
#import <sys/stat.h>
// Library/NewTalk/deleted.ids: 8 bytes per message, as many as there are. A deletion only adds 8 bytes at the end.
static NSMutableSet<NSNumber *> *gIDs; static int gFile = -1;   // guarded by @synchronized(gIDs)
static NSHashTable<UITableViewCell *> *gCells;  // main thread only
static const void *kLog = &kLog, *kBadge = &kBadge, *kEdits = &kEdits, *kAuthor = &kAuthor;
static BOOL gBlind;   // the file could not be read yet; inside @synchronized(gIDs)
static NSString *const kIDs = @"deleted.ids";
static int64_t gRowLog, gRowAuthor; static NSArray *gRowEdits;   // the message the table is building a cell for (main thread)
static void openFile(void) { if (gFile >= 0) close(gFile); gFile = open([KTFolder() stringByAppendingPathComponent:kIDs].fileSystemRepresentation, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600); }
static void addFrom(NSData *d, NSMutableSet *m) { const char *p = d.bytes; for (NSUInteger i = 0; i < d.length / 8; i++) { int64_t v; memcpy(&v, p + i * 8, 8); if (v > 0) [m addObject:@(v)]; } }
static BOOL see(void) {   // inside @synchronized(gIDs)
    if (!gBlind) return YES; KTFound how; NSData *d = KTReadData(kIDs, &how); if (how == KTShut) return NO;
    if (how == KTBroken) KTDamaged(kIDs, @"삭제된 메시지 표시: 복구하지 못해 새로 기록합니다. 유지된 메시지는 그대로 있지만 '삭제됨' 표시는 사라집니다."); addFrom(d, gIDs); gBlind = NO; return YES;
}
static BOOL rewrite(void) {   // inside @synchronized(gIDs)
    if (!see()) return NO;   // never over what has not been read
    NSMutableArray *a = [gIDs.allObjects mutableCopy]; [a sortUsingSelector:@selector(compare:)]; NSMutableData *d = [NSMutableData dataWithCapacity:a.count * 8]; for (NSNumber *n in a) { int64_t v = n.longLongValue; [d appendBytes:&v length:8]; }
    BOOL ok = KTWriteData(kIDs, d); openFile(); return ok;   // it is another file now
}
static BOOL add(const void *p, size_t n) { static BOOL behind; BOOL ok = KTEncrypting() || gBlind || behind ? rewrite() : write(gFile, p, n) == (ssize_t)n; behind = !ok; return ok; }   // the new ones are in gIDs already. What could not be written, or only in part, is made good the next time
static void load(void) {
    NSString *f = [KTFolder() stringByAppendingPathComponent:kIDs]; if (![NSFileManager.defaultManager fileExistsAtPath:f]) [NSFileManager.defaultManager createFileAtPath:f contents:nil attributes:@{NSFileProtectionKey: NSFileProtectionNone}];
    if (!gIDs) gIDs = [NSMutableSet set]; @synchronized (gIDs) { gBlind = YES; BOOL more = gIDs.count > 0; struct stat s; if (see() && (more || (!KTEncrypting() && !stat(f.fileSystemRepresentation, &s) && s.st_size % 8))) rewrite(); else openFile(); }   // more: came in before it could be read. A cut-off last entry is dropped
}
void KTMarksReload(void) { KTHiddenReload(); load(); KTRefreshMarks(); }
BOOL KTMarksRewrite(void) { @synchronized (gIDs) { return rewrite(); } }

// ChatMessage.record is a Swift existential whose first word is the record object. Compare its class before reading anything from it.
static int64_t logID(void *msg, int64_t *author) {   // 0 = not a message the server knows
    static Class base; static ptrdiff_t rec = -1; static struct { Class c; ptrdiff_t o, u; } k[6]; static int n; static dispatch_once_t t;
    dispatch_once(&t, ^{
        base = objc_getClass("_TtC11TalkAppBase11ChatMessage"); Ivar r = base ? class_getInstanceVariable(base, "record") : NULL; if (r) rec = ivar_getOffset(r);
        const char *names[] = {"_TtC11TalkAppBase13MessageRecord", "_TtC11TalkAppBase21OpenChatMessageRecord", "_TtC11TalkAppBase28OpenChatSendingMessageRecord", "_TtC11TalkAppBase21ViewOnlyMessageRecord", "_TtC11TalkAppBase17TempMessageRecord"};
        for (int i = 0; i < 5; i++) { Class c = objc_getClass(names[i]); Ivar v = c ? class_getInstanceVariable(c, "serverLogID") : NULL; Ivar u = c ? class_getInstanceVariable(c, "userID") : NULL; if (v && u) { k[n].c = c; k[n].u = ivar_getOffset(u); k[n++].o = ivar_getOffset(v); } }
        KTLog(@"MARK record=%td classes=%d", rec, n);
    });
    if (!msg || rec <= 0) return 0;
    Class c = object_getClass((__bridge id)msg); while (c && c != base) c = class_getSuperclass(c);
    if (!c) return 0;
    void *r = *(void **)((char *)msg + rec); if (!r) return 0;
    Class rc = object_getClass((__bridge id)r);
    for (int i = 0; i < n; i++) if (rc == k[i].c) { char *p = (char *)r + k[i].o, *u = (char *)r + k[i].u; *author = u[8] ? 0 : *(int64_t *)u; return p[8] ? 0 : *(int64_t *)p; }   // Int64?: value, then 1 = nil
    static BOOL once; if (!once) { once = YES; KTLog(@"MARK unknown record class"); }
    return 0;
}
int64_t KTLogID(void *msg) { int64_t a; return logID(msg, &a); }
int64_t KTAuthorOf(void *msg) { int64_t a = 0; logID(msg, &a); return a; }
BOOL KTIsGone(int64_t l) { if (l <= 0) return NO; @synchronized (gIDs) { return [gIDs containsObject:@(l)]; } }
// 1 = my own message, 0 = somebody else's, -1 = not known.
int KTIsMe(int64_t user) {
    static BOOL (*me)(int64_t, BOOL); static dispatch_once_t t; dispatch_once(&t, ^{ me = dlsym(RTLD_DEFAULT, "$s14TalkSharedBase16MyProfileIDCacheO15isCurrentUserIDySbs5Int64VSgFZ"); KTLog(@"MARK me=%d", me != NULL); });
    return user && me ? me(user, NO) : -1;
}
// Only when the author is not known: my own messages have the bubble on the right of the time label, so something sizeable starts right after it.
static BOOL bubbleOnRight(UIView *v, UIView *stack, CGRect f, UIView *in) {
    if (v == stack || v.hidden) return NO;
    CGRect r = [v convertRect:v.bounds toView:in];
    if (r.size.height >= 20 && fabs(r.origin.x - CGRectGetMaxX(f)) <= 14) return YES;
    for (UIView *x in v.subviews) if (bubbleOnRight(x, stack, f, in)) return YES;
    return NO;
}
// Same color as the time label, which the app already picks to suit the room's background.
static UIColor *timeColor(UIView *v) {
    if ([v isKindOfClass:UILabel.class] && [((UILabel *)v).text containsString:@":"]) return ((UILabel *)v).textColor;
    for (UIView *x in v.subviews) { UIColor *c = timeColor(x); if (c) return c; } return nil;
}
@interface KTEditButton : UIButton @end
@implementation KTEditButton
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e { return CGRectContainsPoint(CGRectInset(self.bounds, -10, -8), p); }
@end
int64_t KTLogOf(UITableViewCell *c) { return [objc_getAssociatedObject(c, kLog) longLongValue]; }
static void mark(UITableViewCell *cell) {
    KTPickLine(cell, KTLogOf(cell));
    NSNumber *l = objc_getAssociatedObject(cell, kLog); NSArray *edits = KTOn(KTShowEdits) ? objc_getAssociatedObject(cell, kEdits) : nil; int64_t by = 0; BOOL gone = l && KTIsGone(l.longLongValue), hid = gone && KTHiddenBy(l.longLongValue, &by);
    gone = gone && (KTOn(KTMark) || (hid && KTOn(KTKeepHidden)));
    [(UIView *)objc_getAssociatedObject(cell, kBadge) removeFromSuperview]; objc_setAssociatedObject(cell, kBadge, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gone && !edits.count) return;
    // Rows without a bubble status (the app's own "삭제된 메시지입니다") already say it, so they get no mark.
    UIView *in = cell.contentView, *stack = KTStatusStacks(in).firstObject;
    if (!stack) return;
    CGRect f = [stack convertRect:stack.bounds toView:in]; int me = KTIsMe([objc_getAssociatedObject(cell, kAuthor) longLongValue]); BOOL mine = me < 0 ? bubbleOnRight(in, stack, f, in) : me;   // reactions change what is next to the time, so do not judge by that
    UIColor *color = timeColor(stack) ?: UIColor.secondaryLabelColor; UIFont *font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    UIStackView *b = [UIStackView new]; b.axis = UILayoutConstraintAxisVertical; b.alignment = mine ? UIStackViewAlignmentTrailing : UIStackViewAlignmentLeading;
    b.translatesAutoresizingMaskIntoConstraints = NO; [in addSubview:b]; objc_setAssociatedObject(cell, kBadge, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    void (^link)(NSString *, NSString *, void (^)(UIView *)) = ^(NSString *t, NSString *says, void (^f)(UIView *)) {
        KTEditButton *x = [KTEditButton buttonWithType:UIButtonTypeCustom]; __weak UIView *w = in; x.accessibilityLabel = says; [x.heightAnchor constraintEqualToConstant:ceil(font.lineHeight)].active = YES;
        [x setAttributedTitle:[[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: color, NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)}] forState:UIControlStateNormal];
        [x addAction:[UIAction actionWithHandler:^(UIAction *a) { if (w) f(w); }] forControlEvents:UIControlEventTouchUpInside]; [b addArrangedSubview:x]; };
    if (hid && gone && by > 0) link(@"가려짐", @"가린 사람 보기", ^(UIView *v) { KTShowPerson(v, by, @"%@님이 가린 메시지입니다"); });
    else if (gone) { UILabel *t = [UILabel new]; t.text = hid ? @"가려짐" : @"삭제됨"; t.font = font; t.textColor = color; [b addArrangedSubview:t]; }
    if (edits.count) link(@"수정 전", @"수정 전 내용 보기", ^(UIView *v) { KTShowHistory(v, edits); });
    // Beside the bubble, right above the time and unread count.
    [NSLayoutConstraint activateConstraints:@[[b.bottomAnchor constraintEqualToAnchor:stack.topAnchor], mine ? [b.trailingAnchor constraintEqualToAnchor:stack.trailingAnchor] : [b.leadingAnchor constraintEqualToAnchor:stack.leadingAnchor]]];
}
void KTRefreshMarks(void) { for (UITableViewCell *c in gCells) if (c.window) mark(c); }
void KTKeepGone(int64_t log) {
    @autoreleasepool {
        if (log <= 0) return;
        @synchronized (gIDs) {
            NSNumber *n = @(log); if ([gIDs containsObject:n]) return;
            [gIDs addObject:n]; BOOL ok = add(&log, 8); KTLog(@"MARK recorded total=%lu saved=%d", (unsigned long)gIDs.count, ok);
        }
        dispatch_async(dispatch_get_main_queue(), ^{ KTRefreshMarks(); KTGoneChanged(); });
    }
}
static void onRow(void *msg) {   // logID is 0 unless this is a ChatMessage with a known record, so nothing else reaches the decoder
    if (!NSThread.isMainThread) return;
    gRowLog = logID(msg, &gRowAuthor); gRowEdits = gRowLog > 0 ? KTHistory(msg) : nil;
}
static UITableViewCell *(*o_cell)(id, SEL, UITableView *, NSIndexPath *);
static UITableViewCell *n_cell(id self, SEL s, UITableView *t, NSIndexPath *p) {
    gRowLog = 0; gRowAuthor = 0; gRowEdits = nil; UITableViewCell *c = o_cell(self, s, t, p); int64_t l = gRowLog; NSArray *e = gRowEdits; int64_t au = gRowAuthor; KTSetReaders(c, l, au); KTSetJoined(c, l); gRowLog = 0; gRowAuthor = 0; gRowEdits = nil;
    if (c) { objc_setAssociatedObject(c, kLog, l > 0 ? @(l) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); objc_setAssociatedObject(c, kAuthor, @(au), OBJC_ASSOCIATION_RETAIN_NONATOMIC); objc_setAssociatedObject(c, kEdits, e, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [gCells addObject:c]; }
    return c;
}
static void (*o_show)(id, SEL, UITableView *, UITableViewCell *, NSIndexPath *);
static void n_show(id self, SEL s, UITableView *t, UITableViewCell *c, NSIndexPath *p) {
    o_show(self, s, t, c, p); mark(c); KTNeedCount(self, t); KTFullCounts(c); if (KTOn(KTLogging)) KTCheckCount(c);
    if (objc_getAssociatedObject(c, kBadge)) { __weak UITableViewCell *w = c; dispatch_async(dispatch_get_main_queue(), ^{ UITableViewCell *x = w; if (x) mark(x); }); }   // again once laid out
}
NSData *KTGoneOut(void) { NSMutableData *d = [NSMutableData data]; @synchronized (gIDs) { if (!see()) return nil; for (NSNumber *n in gIDs) { int64_t v = n.longLongValue; [d appendBytes:&v length:8]; } } return d; }
int64_t KTGoneIn(NSData *d) {   // adds the ones not here yet; -1 = could not be saved
    NSMutableData *new = [NSMutableData data]; const uint8_t *p = d.bytes; BOOL ok = YES;
    @synchronized (gIDs) {
        for (NSUInteger i = 0; i + 8 <= d.length; i += 8) { int64_t v; memcpy(&v, p + i, 8); if (v <= 0 || [gIDs containsObject:@(v)]) continue; [gIDs addObject:@(v)]; [new appendBytes:&v length:8]; }
        if (new.length) ok = add(new.bytes, new.length);
    }
    return ok ? (int64_t)new.length / 8 : -1;
}
BOOL KTForgetGone(NSArray<NSNumber *> *logs) {   // any thread
    @synchronized (gIDs) {
        see(); NSUInteger was = gIDs.count; for (NSNumber *n in logs) [gIDs removeObject:n]; if (gIDs.count == was) return NO;
        BOOL ok = rewrite();
        KTForgetHidden(logs); KTLog(@"MARK forgotten=%lu left=%lu saved=%d", (unsigned long)(was - gIDs.count), (unsigned long)gIDs.count, ok);
    }
    dispatch_async(dispatch_get_main_queue(), ^{ KTRefreshMarks(); KTGoneChanged(); }); return YES;
}
NSUInteger KTMarkCount(void) { @synchronized (gIDs) { return gIDs.count; } }
void KTInstallMarks(void) {
    load(); KTInstallHidden(); gCells = [NSHashTable weakObjectsHashTable];
    Class k = objc_getClass("_TtC9KakaoTalk27ChattingTableViewController"); unsigned n = 0; Method *ms = k ? class_copyMethodList(k, &n) : NULL; int ok = 0;
    for (unsigned i = 0; i < n; i++) {
        if (method_getName(ms[i]) == @selector(tableView:cellForRowAtIndexPath:)) { o_cell = (void *)method_setImplementation(ms[i], (IMP)n_cell); ok++; }
        if (method_getName(ms[i]) == @selector(tableView:willDisplayCell:forRowAtIndexPath:)) { o_show = (void *)method_setImplementation(ms[i], (IMP)n_show); ok++; }
    }
    free(ms); KTSetCallback(KTSiteRow, (void *)onRow);
    KTLog(@"MARK installed %d/2 ids=%lu file=%d", ok, (unsigned long)gIDs.count, gFile >= 0);
}
