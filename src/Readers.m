// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "읽은 사람": tapping the time or number beside a message lists who has read it and when (see Reads.m); in a one-to-one room beside my own messages.
// Uses what the app already has: activeMemberIDs[i] has read everything up to readMarks[i]. Nothing is requested, and only counts are logged.
#import "Page.h"
static const void *kTap = &kTap, *kMessage = &kMessage;
static id get(id o, const char *sel) { SEL s = sel_registerName(sel); return [o respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(o, s) : nil; }
static int64_t num(id o, const char *sel) { SEL s = sel_registerName(sel); return [o respondsToSelector:s] ? ((int64_t (*)(id, SEL))objc_msgSend)(o, s) : 0; }
static BOOL yes(id o, const char *sel) { SEL s = sel_registerName(sel); return [o respondsToSelector:s] && ((BOOL (*)(id, SEL))objc_msgSend)(o, s); }
static void gather(UIView *v, Class c, NSMutableArray *o) { if (c && [v isKindOfClass:c]) { [o addObject:v]; return; } for (UIView *x in v.subviews) gather(x, c, o); }
static BOOL hasTime(UIView *v) { if ([v isKindOfClass:UILabel.class] && [((UILabel *)v).text containsString:@":"]) return YES; for (UIView *x in v.subviews) if (hasTime(x)) return YES; return NO; }
// Photo and video rows have two: one beside the bubble and an empty one below it.
NSArray<UIView *> *KTStatusStacks(UIView *in) {
    NSMutableArray *a = [NSMutableArray array]; gather(in, objc_getClass("_TtC10ChatBubble21BubbleStatusStackView"), a);
    int (^rank)(UIView *) = ^(UIView *v) { return hasTime(v) ? 0 : v.bounds.size.width >= 1 && v.bounds.size.height >= 1 ? 1 : 2; };
    [a sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(UIView *x, UIView *y) { int i = rank(x), j = rank(y); return i < j ? NSOrderedAscending : i > j ? NSOrderedDescending : NSOrderedSame; }];
    return a;
}
static UIViewController *screen(UIView *v) {
    Class k = objc_getClass("_TtC9KakaoTalk26BaseChattingViewController");
    for (UIResponder *r = v; r && k; r = r.nextResponder) if ([r isKindOfClass:k]) return (UIViewController *)r;
    return nil;
}
static id room(UIView *v) {
    UIViewController *s = screen(v); Ivar i = s ? class_getInstanceVariable(objc_getClass("_TtC9KakaoTalk26BaseChattingViewController"), "chat") : NULL;
    id c = i ? (__bridge id)*(void **)((char *)(__bridge void *)s + ivar_getOffset(i)) : nil;
    return [c isKindOfClass:objc_getClass("Chat")] ? c : nil;
}
static BOOL isGroup(id chat) { return chat && !yes(chat, "isMemoChat") && [get(chat, "activeMemberIDs") count] >= 2; }
static BOOL canTell(id chat, int64_t author) { return isGroup(chat) || (chat && KTOn(KTReadTimes) && KTIsMe(author) == 1 && !yes(chat, "isMemoChat") && !yes(chat, "isPlusChat") && [get(chat, "activeMemberIDs") count] >= 1); }

static NSString *when(NSArray<NSNumber *> *a) {
    static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.dateStyle = NSDateFormatterShortStyle; f.timeStyle = NSDateFormatterShortStyle; f.doesRelativeDateFormatting = YES; }
    NSString *t = [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:a[0].doubleValue]]; return a[1].boolValue ? t : [t stringByAppendingString:@" 이전"];
}
static void show(UIView *from, int64_t log, int64_t author) {
    id chat = room(from); UIViewController *vc = screen(from); if (!chat || !vc) return;
    NSArray *ids = get(chat, "activeMemberIDs"), *marks = get(chat, "readMarks");
    if (!ids.count || ids.count != marks.count) {
        KTLog(@"READERS mismatch ids=%lu marks=%lu", (unsigned long)ids.count, (unsigned long)marks.count);
        KTSay(@"읽은 사람 정보가 아직 없습니다"); return;
    }
    NSMutableDictionary<NSNumber *, NSString *> *names = [NSMutableDictionary dictionary]; NSMutableSet *me = [NSMutableSet set];
    for (id people in @[get(chat, "members") ?: @[], get(chat, "users") ?: @[]]) for (id u in people) {   // friends' rooms, open chats
        NSNumber *n = @(num(u, "id")); NSString *t = get(u, "talkName"); if (![t isKindOfClass:NSString.class] || !t.length) t = get(u, "nickName");
        if ([t isKindOfClass:NSString.class] && t.length) names[n] = t;
        if (yes(u, "isMe")) [me addObject:n];
    }
    NSMutableArray *read = [NSMutableArray array], *unread = [NSMutableArray array]; int unnamed = 0;
    NSDictionary<NSNumber *, NSArray<NSNumber *> *> *at = KTOn(KTReadTimes) ? KTReadAt(KTIDOf(chat), ids, log) : nil;
    for (NSUInteger i = 0; i < ids.count; i++) {
        NSNumber *n = ids[i]; if (n.longLongValue == author || [me containsObject:n]) continue;
        NSString *t = names[n]; if (!t) unnamed++;
        BOOL has = [marks[i] longLongValue] >= log; [has ? read : unread addObject:has && at[n] ? @[t ?: @"(이름 없음)", when(at[n])] : @[t ?: @"(이름 없음)"]];
    }
    for (NSMutableArray *l in @[read, unread]) [l sortUsingComparator:^NSComparisonResult(NSArray *x, NSArray *y) { return [x[0] localizedStandardCompare:y[0]]; }];
    KTLog(@"READERS members=%lu read=%lu unread=%lu unnamed=%d me=%lu times=%lu", (unsigned long)ids.count, (unsigned long)read.count, (unsigned long)unread.count, unnamed, (unsigned long)me.count, (unsigned long)at.count);
    KTPage *c = [KTPage title:@"읽은 사람" build:^{
        NSArray *(^rows)(NSArray<NSArray<NSString *> *> *) = ^NSArray *(NSArray<NSArray<NSString *> *> *l) { NSMutableArray *a = [NSMutableArray array]; for (NSArray<NSString *> *x in l) { KTItem *i = KTRow(x[0], nil); NSString *t = x.count > 1 ? x[1] : @""; i.value = ^{ return t; }; [a addObject:i]; } return a.count ? a : @[KTRow(@"없음", nil)]; };
        return @[KTGroup([NSString stringWithFormat:@"읽음 %lu", (unsigned long)read.count], rows(read), KTOn(KTReadTimes) && at.count ? @"읽은 시각은 상대방이 읽을 때 앱이 연결되어 있던 경우에만 정확합니다. '이전' 표시는 연결이 끊긴 사이에 읽어 해당 시각 이전에 읽었다는 것만 확인된 경우입니다." : nil),
            KTGroup([NSString stringWithFormat:@"안 읽음 %lu", (unsigned long)unread.count], rows(unread), @"카카오톡이 마지막으로 수신한 정보 기준이며, 보낸 사람과 본인은 제외됩니다.")]; }];
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:c];
    n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent]; n.sheetPresentationController.prefersGrabberVisible = YES;
    [vc presentViewController:n animated:YES completion:nil];
}

@interface KTReadersTap : NSObject <UIGestureRecognizerDelegate> @end
@implementation KTReadersTap
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    NSArray<NSNumber *> *m = objc_getAssociatedObject(g.view, kMessage); if (!KTOn(KTReaders) || !m) return NO;
    for (UIView *v = t.view; v && v != g.view; v = v.superview) if ([v isKindOfClass:UIControl.class]) return NO;   // "수정 전" and the app's own buttons
    for (UIView *s in KTStatusStacks(g.view)) {
        CGRect r = [s convertRect:s.bounds toView:g.view]; if (s.hidden || r.size.width < 1 || r.size.height < 1) continue;
        if (CGRectContainsPoint(CGRectInset(r, -6, -8), [t locationInView:g.view])) return canTell(room(g.view), m[1].longLongValue);
    }
    return NO;
}
- (void)tap:(UITapGestureRecognizer *)g { NSArray<NSNumber *> *m = objc_getAssociatedObject(g.view, kMessage); if (m) show(g.view, m[0].longLongValue, m[1].longLongValue); }
@end
void KTSetReaders(UITableViewCell *cell, int64_t log, int64_t author) {   // main thread, for every row; log 0 = not a sent message
    static KTReadersTap *tap; if (!tap) tap = [KTReadersTap new];
    if (!cell) return;
    UIView *v = cell.contentView; objc_setAssociatedObject(v, kMessage, log > 0 ? @[@(log), @(author)] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (log <= 0 || objc_getAssociatedObject(v, kTap)) return;
    UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:tap action:@selector(tap:)]; g.delegate = tap;
    [v addGestureRecognizer:g]; objc_setAssociatedObject(v, kTap, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Diagnosis: is the number shown beside a message the one the room's read marks give? Logs counts only, and only when they differ.
static int shownCount(UIView *v) {
    if (v.hidden || v.alpha < 0.01) return -1;
    if ([v isKindOfClass:UILabel.class]) { NSString *t = ((UILabel *)v).text; if ([t isEqual:@"99+"]) return 99; if (t.length && [t rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) return t.intValue; }
    for (UIView *x in v.subviews) { int n = shownCount(x); if (n >= 0) return n; }
    return -1;
}
void KTCheckCount(UITableViewCell *cell) {
    static int logged; UIView *v = cell.contentView; NSArray<NSNumber *> *m = objc_getAssociatedObject(v, kMessage); if (!m || logged >= 80) return;
    __weak UITableViewCell *w = cell;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        UIView *c = w.contentView; if (!c.window || objc_getAssociatedObject(c, kMessage) != m) return;   // scrolled away or reused
        id chat = room(c); if (!isGroup(chat)) return;
        NSArray *ids = get(chat, "activeMemberIDs"), *marks = get(chat, "readMarks"); int calc = 0, zero = 0, shown = -1;
        for (NSUInteger i = 0; i < marks.count; i++) { int64_t k = [marks[i] longLongValue]; if (k == 0) zero++; if (k < m[0].longLongValue && !(i < ids.count && [ids[i] longLongValue] == m[1].longLongValue)) calc++; }
        NSArray *st = KTStatusStacks(c); for (UIView *s in st) if (shown < 0) shown = shownCount(s);
        if (MIN(calc, 99) == MIN(MAX(shown, 0), 99) && ids.count == marks.count) return;
        logged++; KTLog(@"COUNT members=%lu marks=%lu zero=%d calc=%d shown=%d stacks=%lu", (unsigned long)ids.count, (unsigned long)marks.count, zero, calc, shown, (unsigned long)st.count);
    });
}

// The app draws the unread numbers when a room's read marks change, which normally happens with the answer to entering the room. That
// request is held back while reading is hidden, so the numbers never appear. Ask the app to draw them from the marks it already has;
// nothing is sent. A row (again after scrolling back) is asked for at most 20 times per count, so one that stays without a number cannot cause a loop.
int KTUnreadBy(id chat, int64_t log, int64_t author) {
    NSArray *ids = get(chat, "activeMemberIDs"), *marks = get(chat, "readMarks"); int n = 0;
    for (NSUInteger i = 0; i < marks.count; i++) if ([marks[i] longLongValue] < log && !(i < ids.count && [ids[i] longLongValue] == author)) n++;
    return n + KTStillUnread(chat, log, author);
}
static int expected(id chat, NSArray<NSNumber *> *m) { return KTUnreadBy(chat, m[0].longLongValue, m[1].longLongValue); }
static __weak id gTable;
void KTRecount(void) {   // after the store has told the app's other threads
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ id t = gTable; if (t) ((void (*)(id, SEL))objc_msgSend)(t, sel_registerName("updateReadMarkCount")); });
}
static void draw(id table, UITableView *t, int tries) {
    static NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *asked; if (!asked) asked = [NSMutableDictionary dictionary];   // row -> times, last time
    if (!t.window) { if (tries < 5) { __weak id wt = table; __weak UITableView *wv = t; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ id a = wt; UITableView *b = wv; if (a && b) draw(a, b, tries + 1); }); } return; }
    int need = 0;
    for (UITableViewCell *c in t.visibleCells) {
        NSArray<NSNumber *> *m = objc_getAssociatedObject(c.contentView, kMessage); id chat = m ? room(c.contentView) : nil; if (!chat || yes(chat, "isMemoChat") || !KTHides(KTIDOf(chat))) continue;
        int n = expected(chat, m), shown = -1; if (n < 1) continue;
        for (UIView *s in KTStatusStacks(c.contentView)) if (shown < 0) shown = shownCount(s);
        if (shown >= 0) continue;
        NSString *k = [NSString stringWithFormat:@"%p %@ %d", table, m[0], n]; NSArray<NSNumber *> *a = asked[k]; double now = NSProcessInfo.processInfo.systemUptime;
        if (a && (a[0].intValue >= 20 || now - a[1].doubleValue < 1.5)) continue;
        if (asked.count > 4000) [asked removeAllObjects];
        asked[k] = @[@(a[0].intValue + 1), @(now)]; need++;
    }
    if (!need) return;
    ((void (*)(id, SEL))objc_msgSend)(table, sel_registerName("updateReadMarkCount")); KTLog(@"COUNT drawn rows=%d", need);
}
void KTNeedCount(id table, UITableView *t) {
    static const void *kWait = &kWait; BOOL can = [table respondsToSelector:sel_registerName("updateReadMarkCount")]; if (can) gTable = table;
    if ((!KTOn(KTRead) && !KTRoomSettings()) || !can || objc_getAssociatedObject(table, kWait)) return;
    objc_setAssociatedObject(table, kWait, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak id wt = table; __weak UITableView *wv = t;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        id a = wt; UITableView *b = wv; if (!a) return;
        objc_setAssociatedObject(a, kWait, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); if (b) draw(a, b, 0);
    });
}

// "99+": the app stops counting at 99. Where it shows that, put in the real number from the same read marks.
static const void *kFull = &kFull;
static UILabel *countLabel(UIView *v) {
    if ([v isKindOfClass:UILabel.class]) { UILabel *l = (UILabel *)v; NSString *t = l.text, *mine = objc_getAssociatedObject(l, kFull); return [t isEqual:@"99+"] || [t isEqual:@"99"] || (mine && [t isEqual:mine]) ? l : nil; }
    for (UIView *x in v.subviews) { UILabel *l = countLabel(x); if (l) return l; }
    return nil;
}
// The place for the number was measured for "99+". A wider one gets what it lacks, towards the side away from the bubble; letters are never made smaller.
static void widen(UILabel *l, UIView *stack) {
    CGRect f = l.frame, n = f; if (f.size.width <= 0) return;   // not laid out yet: that comes, and then this again
    n.size.width = MAX(f.size.width, ceil([l sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)].width));
    Ivar i = class_getInstanceVariable(object_getClass(stack), "rowAlignment"); BOOL right = i && *((uint8_t *)(__bridge void *)stack + ivar_getOffset(i)) == 1;   // beside my own messages it ends at the bubble
    if (right) n.origin.x = MIN(CGRectGetMaxX(f), CGRectGetMaxX([stack convertRect:stack.bounds toView:l.superview])) - n.size.width; CGFloat by = right ? n.origin.x - f.origin.x : CGRectGetMaxX(n) - CGRectGetMaxX(f); if (fabs(by) < 0.5) return;
    for (UIView *x in l.superview.subviews) { if (x == l) continue; CGRect g = x.frame; if (right ? CGRectGetMidX(g) < CGRectGetMidX(f) : CGRectGetMidX(g) > CGRectGetMidX(f)) { g.origin.x += by; x.frame = g; } }   // what stands in the same row makes room
    l.frame = n;
}
static void full(UIView *stack) {
    if (!KTOn(KTFullCount)) return;
    UILabel *l = countLabel(stack); if (!l) return;
    UIView *c = stack; NSArray<NSNumber *> *m = nil; while (c && !(m = objc_getAssociatedObject(c, kMessage))) c = c.superview;
    id chat = m ? room(c) : nil; if (!chat) return;
    int n = expected(chat, m); if (n < 100) return;
    NSString *t = @(n).stringValue; if ([l.text isEqual:t]) { widen(l, stack); return; }
    objc_setAssociatedObject(l, kFull, t, OBJC_ASSOCIATION_COPY_NONATOMIC); l.text = t; widen(l, stack);
    static int logged; if (logged++ < 20) KTLog(@"COUNT full shown=%d", n);
}
void KTFullCounts(UITableViewCell *cell) { for (UIView *s in KTStatusStacks(cell.contentView)) full(s); }
static void (*o_layout)(id, SEL);
static void n_layout(id self, SEL c) { o_layout(self, c); full(self); }
static void (*o_update)(id, SEL);
static void n_update(id self, SEL c) {   // the read marks changed: numbers already put in may have to go down
    o_update(self, c); SEL s = sel_registerName("chattingTableView"); UITableView *t = [self respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(self, s) : nil; if (![t isKindOfClass:UITableView.class]) return;
    __weak UITableView *w = t; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ for (UITableViewCell *x in w.visibleCells) KTFullCounts(x); });
}
void KTInstallCounts(void) {
    int ok = 0; Class a = objc_getClass("_TtC10ChatBubble21BubbleStatusStackView"), b = objc_getClass("_TtC9KakaoTalk27ChattingTableViewController");
    unsigned n = 0; Method *ms = a ? class_copyMethodList(a, &n) : NULL; for (unsigned i = 0; i < n; i++) if (method_getName(ms[i]) == @selector(layoutSubviews)) { o_layout = (void *)method_setImplementation(ms[i], (IMP)n_layout); ok++; } free(ms);
    Method m = b ? class_getInstanceMethod(b, sel_registerName("updateReadMarkCount")) : NULL; if (m) { o_update = (void *)method_setImplementation(m, (IMP)n_update); ok++; }
    KTLog(@"COUNT installed %d/2 table=%d", ok, b && class_getInstanceMethod(b, sel_registerName("chattingTableView")) != NULL);
}
