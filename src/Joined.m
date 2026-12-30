// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Open chats: a tap on "...님이 들어왔습니다" or "...님이 나갔습니다" opens that person's profile, as a tap on the picture beside a message does.
// Who it is stands in the notice itself. The person comes from the app's own store; nothing is requested, and no name or number is logged.
#import "Page.h"
#import "Collect.h"
#import "Offsets.h"
#import <CoreData/CoreData.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
static const void *kTap = &kTap, *kLog = &kLog;
// OpenLinkUserDataService.fetch(userID:linkID:in:), OpenLinkUser.toDomainModel(), and what the app calls with the author of a message
typedef void *(*FindFn)(int64_t user, int64_t link, void *context) __attribute__((swiftcall));
typedef void *(*ModelFn)(__attribute__((swift_context)) void *user) __attribute__((swiftcall));
typedef void (*ShowFn)(void *model, __attribute__((swift_context)) void *table) __attribute__((swiftcall));
static id parent(UIView *v, const char *cls) { Class k = objc_getClass(cls); for (UIResponder *r = v; r && k; r = r.nextResponder) if ([r isKindOfClass:k]) return r; return nil; }
static UIViewController *screen(UIView *v) { return parent(v, "_TtC9KakaoTalk26BaseChattingViewController"); }
static id room(UIViewController *s) { id c = s ? KTRoomOf(s) : nil; return [c isKindOfClass:objc_getClass("OpenChat")] ? c : nil; }
static id table(UIView *v) {   // the object behind the list of messages
    Class k = objc_getClass("_TtC9KakaoTalk27ChattingTableViewController"); while (v && ![v isKindOfClass:UITableView.class]) v = v.superview;
    id d = ((UITableView *)v).delegate; return k && [d isKindOfClass:k] ? d : nil;
}
// The notice is JSON: {"feedType": 4, "members": [{"userId": ..., "nickName": ...}]}, or "member" for a single one.
static NSArray<NSDictionary *> *people(int64_t log, int64_t *kind) {
    __block NSArray *found = nil; *kind = 0; NSString *where = [NSString stringWithFormat:@"serverLogId = %lld", log];
    KTEachMessage(where, YES, ^(void *m) {
        Ivar r = class_getInstanceVariable(objc_getClass("_TtC11TalkAppBase11ChatMessage"), "record"); if (found || !r || KTLogID(m) != log) return; char *o = *(char **)((char *)m + ivar_getOffset(r));
        for (NSString *n in @[@"message", @"attachment"]) {
            Ivar i = class_getInstanceVariable(object_getClass((__bridge id)(void *)o), n.UTF8String); uint64_t *s = i ? (uint64_t *)(o + ivar_getOffset(i)) : NULL; NSData *d = s && s[1] ? [KTText(s[0], s[1]) dataUsingEncoding:NSUTF8StringEncoding] : nil;
            NSDictionary *j = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil; if (![j isKindOfClass:NSDictionary.class] || ![j[@"feedType"] respondsToSelector:@selector(longLongValue)]) continue; *kind = [j[@"feedType"] longLongValue];
            NSMutableArray *a = [NSMutableArray array]; for (id p in [j[@"members"] isKindOfClass:NSArray.class] ? j[@"members"] : j[@"member"] ? @[j[@"member"]] : @[]) if ([p isKindOfClass:NSDictionary.class] && [p[@"userId"] respondsToSelector:@selector(longLongValue)] && [p[@"userId"] longLongValue] > 0) [a addObject:p];
            if (a.count) { found = a; return; }
        }
    });
    return found;
}
static void openProfile(UIViewController *from, id t, int64_t user) {
    NSManagedObject *chat = room(from); SEL link = sel_registerName("linkID"); if (!chat || !t || !KTSitesReady() || ![chat respondsToSelector:link]) return;
    static FindFn find; static ModelFn model; if (!find) { find = (FindFn)dlsym(RTLD_DEFAULT, "$s14TalkSharedBase23OpenLinkUserDataServiceV5fetch6userID04linkK02inAA0deF0CSgs5Int64V_ALSo22NSManagedObjectContextCtFZ"); model = (ModelFn)dlsym(RTLD_DEFAULT, "$s14TalkSharedBase12OpenLinkUserC13toDomainModelAA0adeF0CyF"); }
    void *u = find && model ? find(user, ((int64_t (*)(id, SEL))objc_msgSend)(chat, link), (__bridge void *)chat.managedObjectContext) : NULL; id who = u ? CFBridgingRelease(u) : nil;
    KTLog(@"JOINED found=%d", who != nil); if (!who) { KTSay(@"저장된 프로필 정보가 없습니다"); return; }
    void *m = model((__bridge void *)who); if (!m) return; ((ShowFn)((uintptr_t)KTAppHeader() + OFF_SHOW_PROFILE))(m, (__bridge void *)t); CFRelease(m);
}
static UIView *inside(UIView *v, Class k) { if (k && [v isKindOfClass:k]) return v; for (UIView *x in v.subviews) { UIView *f = inside(x, k); if (f) return f; } return nil; }
static UIView *notice(UIView *v) { return inside(v, objc_getClass("_TtC10ChatBubble19FeedBubbleCellLabel")); }
static UIView *back(UIView *v) { return inside(v, objc_getClass("_TtC10ChatBubble14BackgroundView")); }   // a control under the text, which takes the touches on the notice
@interface KTJoinedTap : NSObject <UIGestureRecognizerDelegate> @property (nonatomic, weak) UIViewController *screen; @property (nonatomic, weak) id table; @property (nonatomic) int64_t log; @property (nonatomic) double last; @end
@implementation KTJoinedTap
// What was touched is noted here: in a busy room the row can show another message, or be gone, by the time the finger is lifted.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    UIView *v = g.view, *b; while (v && !objc_getAssociatedObject(v, kTap)) v = v.superview; NSNumber *log = v ? objc_getAssociatedObject(v, kLog) : nil; if (!log || !KTOn(KTJoined)) return NO;
    b = back(v); if ((b && [t.view isDescendantOfView:b]) != (g.view == b)) return NO;   // one of the two takes it
    UIView *n = notice(v); if (!n || n.hidden || !CGRectContainsPoint(CGRectInset(n.bounds, -12, -10), [t locationInView:n])) return NO;
    UIViewController *s = screen(g.view); SEL normal = sel_registerName("isNormalNavigationBar"); if (!room(s) || ([s respondsToSelector:normal] && !((BOOL (*)(id, SEL))objc_msgSend)(s, normal))) return NO;   // not while messages are being selected
    self.screen = s; self.table = table(g.view); self.log = log.longLongValue; return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return [o isKindOfClass:UITapGestureRecognizer.class]; }   // the app has taps of its own on a row and on the list
- (void)tap:(UITapGestureRecognizer *)g {
    UIViewController *s = self.screen; id t = self.table; double now = CACurrentMediaTime(); if (!s || !t || s.presentedViewController || now - self.last < 0.6) return; self.last = now;
    int64_t kind; NSArray<NSDictionary *> *a = people(self.log, &kind); KTLog(@"JOINED kind=%lld people=%lu", kind, (unsigned long)a.count);
    if (kind != 1 && kind != 2 && kind != 4 && kind != 6) return;   // invited, left, joined, removed. The app has actions of its own for others
    if (!a.count) { if (kind == 2 || kind == 4) KTSay(@"안내에 사용자 정보가 없습니다"); return; }
    if (a.count == 1) { openProfile(s, t, [a[0][@"userId"] longLongValue]); return; }
    UIAlertController *c = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet]; __weak UIViewController *w = s; __weak id wt = t;
    for (NSDictionary *p in a) { int64_t u = [p[@"userId"] longLongValue]; NSString *n = [p[@"nickName"] isKindOfClass:NSString.class] && [p[@"nickName"] length] ? p[@"nickName"] : @"(이름 없음)"; [c addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIViewController *v = w; id l = wt; if (v && l) openProfile(v, l, u); }]]; }
    [c addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; CGPoint at = [g locationInView:s.view]; c.popoverPresentationController.sourceView = s.view; c.popoverPresentationController.sourceRect = CGRectMake(at.x, at.y, 1, 1);
    [s presentViewController:c animated:YES completion:nil];
}
@end
void KTSetJoined(UITableViewCell *cell, int64_t log) {   // main thread, for every row; log 0 = not a sent message
    static KTJoinedTap *tap; if (!tap) tap = [KTJoinedTap new]; if (!cell || ![NSStringFromClass(cell.class) containsString:@"FeedBubbleCell"]) return;
    UIView *v = cell.contentView; objc_setAssociatedObject(v, kLog, log > 0 ? @(log) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); if (log <= 0 || objc_getAssociatedObject(v, kTap)) return;
    UIView *b = back(v); for (UIView *x in b ? @[v, b] : @[v]) { UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:tap action:@selector(tap:)]; g.delegate = tap; g.cancelsTouchesInView = NO; [x addGestureRecognizer:g]; }   // links in a notice keep working
    objc_setAssociatedObject(v, kTap, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
