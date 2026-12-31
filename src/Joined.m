// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Open chats: a tap on "...님이 들어왔습니다", "...님이 부방장이 되었습니다" and the like opens that person's profile, as a tap on the picture beside a message does.
// Who it is stands in the notice itself; who removed somebody is the author of the notice. The person comes from the app's own store; nothing is requested, and no name or number is logged.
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
static NSDictionary *part(void *m, NSString *n) {   // JSON in the record of a message
    Ivar r = class_getInstanceVariable(objc_getClass("_TtC11TalkAppBase11ChatMessage"), "record"); if (!r) return nil; char *o = *(char **)((char *)m + ivar_getOffset(r));
    Ivar i = class_getInstanceVariable(object_getClass((__bridge id)(void *)o), n.UTF8String); uint64_t *s = i ? (uint64_t *)(o + ivar_getOffset(i)) : NULL; NSData *d = s && s[1] ? [KTText(s[0], s[1]) dataUsingEncoding:NSUTF8StringEncoding] : nil;
    NSDictionary *j = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil; return [j isKindOfClass:NSDictionary.class] ? j : nil;
}
static NSDictionary *notified(void *m) {   // what a notice says, nil = it is none
    if (KTLogID(m) <= 0) return nil; for (NSString *n in @[@"message", @"attachment"]) { NSDictionary *j = part(m, n); if ([j[@"feedType"] respondsToSelector:@selector(longLongValue)]) return j; } return nil;
}
// The notice is JSON: {"feedType": 4, "members": [{"userId": ..., "nickName": ...}]}, or "member" for a single one, or "prevHost" and "newHost".
static NSArray<NSDictionary *> *named(NSDictionary *j) {
    NSMutableArray *a = [NSMutableArray array], *all = [NSMutableArray array]; if ([j[@"members"] isKindOfClass:NSArray.class]) [all addObjectsFromArray:j[@"members"]]; else for (NSString *k in @[@"member", @"prevHost", @"newHost"]) if (j[k]) [all addObject:j[k]];
    for (id p in all) if ([p isKindOfClass:NSDictionary.class] && [p[@"userId"] respondsToSelector:@selector(longLongValue)] && [p[@"userId"] longLongValue] > 0) [a addObject:p]; return a;
}
static NSArray<NSDictionary *> *people(int64_t log, int64_t *kind, int64_t *author) {
    __block NSDictionary *j = nil; *kind = *author = 0; KTEachMessage([NSString stringWithFormat:@"serverLogId = %lld", log], YES, ^(void *m) { if (j || KTLogID(m) != log) return; j = notified(m); *author = KTAuthorOf(m); });
    *kind = [j[@"feedType"] longLongValue]; return named(j);
}
// "채팅방 관리자가 메시지를 가렸습니다" names in its attachment the notice that hid the message, whose author is who did it. 0 = not known, or not such a row.
static int64_t hider(int64_t log) {
    __block int64_t notice = 0, who = 0; Class hidden = objc_getClass("_TtC11TalkAppBase24OpenChatRewrittenMessage"); if (!hidden) return 0;
    KTEachMessage([NSString stringWithFormat:@"serverLogId = %lld", log], YES, ^(void *m) { if (KTLogID(m) != log || ![(__bridge id)m isKindOfClass:hidden]) return; id n = part(m, @"attachment")[@"rewriteLogId"]; if ([n respondsToSelector:@selector(longLongValue)]) notice = [n longLongValue]; });
    if (notice > 0) KTEachMessage([NSString stringWithFormat:@"serverLogId = %lld", notice], YES, ^(void *m) { if (KTLogID(m) == notice) who = KTAuthorOf(m); }); return who;
}
static id stored(NSManagedObject *chat, int64_t user) {   // an OpenLinkUser: also people who are not in the room any more
    static FindFn find; SEL link = sel_registerName("linkID"); if (user <= 0 || !KTSitesReady() || ![chat isKindOfClass:objc_getClass("OpenChat")] || ![chat respondsToSelector:link]) return nil;
    if (!find) find = (FindFn)dlsym(RTLD_DEFAULT, "$s14TalkSharedBase23OpenLinkUserDataServiceV5fetch6userID04linkK02inAA0deF0CSgs5Int64V_ALSo22NSManagedObjectContextCtFZ");
    void *u = find ? find(user, ((int64_t (*)(id, SEL))objc_msgSend)(chat, link), (__bridge void *)chat.managedObjectContext) : NULL; return u ? CFBridgingRelease(u) : nil;
}
NSString *KTPersonIn(id chat, int64_t user) {
    if (KTIsMe(user) == 1) return @"나"; id who = stored(chat, user); NSString *n = [who respondsToSelector:@selector(entity)] && [who entity].attributesByName[@"nickName"] ? [who valueForKey:@"nickName"] : nil; if ([n isKindOfClass:NSString.class] && n.length) return n;
    n = chat && user > 0 ? KTNameOf(chat, user) : nil; return [n isEqual:@"(이름 없음)"] ? nil : n;
}
static void openProfile(UIViewController *from, id t, int64_t user) {
    NSManagedObject *chat = room(from); if (!chat || !t || !KTSitesReady()) return;
    static ModelFn model; if (!model) model = (ModelFn)dlsym(RTLD_DEFAULT, "$s14TalkSharedBase12OpenLinkUserC13toDomainModelAA0adeF0CyF"); id who = model ? stored(chat, user) : nil;
    KTLog(@"JOINED found=%d", who != nil); if (!who) { KTSay(@"저장된 프로필 정보가 없습니다"); return; }
    void *m = model((__bridge void *)who); if (!m) return; ((ShowFn)((uintptr_t)KTAppHeader() + OFF_SHOW_PROFILE))(m, (__bridge void *)t); CFRelease(m);
}
void KTShowPerson(UIView *from, int64_t user, NSString *says) {
    UIViewController *s = screen(from); if (!s || s.presentedViewController) return; id t = table(from); NSString *n = KTPersonIn(KTRoomOf(s), user);
    UIAlertController *c = [UIAlertController alertControllerWithTitle:KTIsMe(user) == 1 ? [says stringByReplacingOccurrencesOfString:@"%@님이" withString:@"내가"] : [NSString stringWithFormat:says, n ?: @"(이름 없음)"] message:nil preferredStyle:UIAlertControllerStyleAlert]; __weak UIViewController *w = s; __weak id wt = t;
    if (room(s) && t) [c addAction:[UIAlertAction actionWithTitle:@"프로필 열기" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { UIViewController *v = w; id l = wt; if (v && l) openProfile(v, l, user); }]];
    [c addAction:[UIAlertAction actionWithTitle:@"닫기" style:UIAlertActionStyleCancel handler:nil]]; [s presentViewController:c animated:YES completion:nil];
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
    int64_t kind, author; NSArray<NSDictionary *> *a = people(self.log, &kind, &author); KTLog(@"JOINED kind=%lld people=%lu", kind, (unsigned long)a.count);
    if (!kind) { int64_t who = hider(self.log); if (who > 0) KTShowPerson(g.view, who, @"%@님이 가린 메시지입니다"); return; }
    if (kind != 1 && kind != 2 && kind != 4 && kind != 6 && kind != 11 && kind != 12 && kind != 15) return;   // invited, left, joined, removed, made a co-host, no longer one, another host. The app has actions of its own for others
    NSArray<NSString *> *as = kind == 15 && a.count == 2 ? @[@"이전 방장", @"새 방장"] : nil;
    if (kind == 6 && a.count == 1 && author > 0 && author != [a[0][@"userId"] longLongValue]) { a = @[@{@"userId": @(author), @"nickName": KTPersonIn(room(s), author) ?: @""}, a[0]]; as = @[@"내보낸 사람", @"내보내진 사람"]; }
    if (!a.count) { if (kind == 2 || kind == 4) KTSay(@"안내에 사용자 정보가 없습니다"); return; }
    if (a.count == 1) { openProfile(s, t, [a[0][@"userId"] longLongValue]); return; }
    UIAlertController *c = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet]; __weak UIViewController *w = s; __weak id wt = t;
    for (NSUInteger i = 0; i < a.count; i++) { NSDictionary *p = a[i]; int64_t u = [p[@"userId"] longLongValue]; NSString *n = [p[@"nickName"] isKindOfClass:NSString.class] && [p[@"nickName"] length] ? p[@"nickName"] : @"(이름 없음)"; if (as) n = [NSString stringWithFormat:@"%@: %@", as[i], n]; [c addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIViewController *v = w; id l = wt; if (v && l) openProfile(v, l, u); }]]; }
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
// "○○님을 내보냈습니다." becomes "△△님이 ○○님을 내보냈습니다.": called from the patched code with the text just made, which is owned.
typedef struct { uint64_t a, b; } Two;
static NSString *withKicker(NSString *t, void *m) {   // main thread; nil = as it is
    int64_t by = KTAuthorOf(m), of = [named(notified(m)).firstObject[@"userId"] longLongValue]; if (by <= 0 || by == of || !t.length) return nil; BOOL me = KTIsMe(by) == 1; static NSCache<NSString *, NSString *> *names; if (!names) names = [NSCache new];
    NSString *k = [NSString stringWithFormat:@"%lld %lld", KTChatOf(m), by], *n = me ? nil : [names objectForKey:k]; if (!me && !n) { n = KTPersonIn(KTChatWith(KTChatOf(m)), by); if (!n) return nil; [names setObject:n forKey:k]; }
    NSString *who = me ? @"내가" : [n stringByAppendingString:@"님이"], *staff = @"채팅방 관리자가 "; if ([t hasPrefix:staff]) t = [t substringFromIndex:staff.length]; return [t containsString:@"내보냈습니다"] ? [NSString stringWithFormat:@"%@ %@", who, t] : [NSString stringWithFormat:@"%@ (%@)", t, me ? @"나" : n];
}
static Two onKick(uint64_t a, uint64_t b, void *m) {
    Two was = {a, b}; if (!NSThread.isMainThread) return was;
    @autoreleasepool { NSString *t = withKicker(KTText(a, b), m); uint64_t s[2]; if (!t || !KTSwiftString(t, s)) return was; uint64_t old[2] = {a, b}; KTDropString(old); return (Two){s[0], s[1]}; }
}
void KTInstallJoined(void) { KTSetCallback(KTSiteKickText, (void *)onKick); }
