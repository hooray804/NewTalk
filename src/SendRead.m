// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "읽음 보내기": reports one room as read, only when asked, while reads are otherwise hidden.
#import "KT.h"
#import "Offsets.h"
#import <CoreData/CoreData.h>
#define CHATVC "_TtC9KakaoTalk26BaseChattingViewController"
static const void *kItem = &kItem;
// BaseChattingViewController.ensureChatOnRoomIfPossible(): the app's own "I entered this room" report. Swift method: self goes in x20.
typedef void (*SelfFn)(__attribute__((swift_context)) void *self) __attribute__((swiftcall));
static id controller(void) { Class k = objc_getClass("_TtC9KakaoTalk18ChatRoomController"); SEL s = sel_registerName("shared"); return [k respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(k, s) : nil; }
static int64_t onlineRoom(id c) { SEL s = sel_registerName("onlineChatRoomID"); return [c respondsToSelector:s] ? ((int64_t (*)(id, SEL))objc_msgSend)(c, s) : 0; }
// The app syncs messages right after it reports leaving a room, and that marks everything received until then as read.
static void leaveRoom(id c) { ((SelfFn)((uintptr_t)KTAppHeader() + OFF_LEAVE_ROOM))((__bridge void *)c); }
static volatile BOOL gAnswered;   // set while the app handles the server's answer
static void onAnswer(void *x) { gAnswered = YES; }
static BOOL enter(UIViewController *v, id c) {   // the app's own report
    Ivar need = class_getInstanceVariable(objc_getClass(CHATVC), "needsChatOnRoom"); if (!KTSitesReady() || !need || !c) return NO;
    if (onlineRoom(c) > 0) leaveRoom(c);   // still inside from when read hiding was off
    // The app clears this once it has reported the room; set it so a room that is already open can be reported again.
    *((uint8_t *)(__bridge void *)v + ivar_getOffset(need)) = 1;
    uint32_t a = KTPasses(KTSiteEnter), b = KTPasses(KTSiteEnterAll);
    gAnswered = NO;
    ((SelfFn)((uintptr_t)KTAppHeader() + OFF_ENTER_ROOM))((__bridge void *)v);
    BOOL ok = KTPasses(KTSiteEnter) > a && KTPasses(KTSiteEnterAll) > b;
    KTLog(@"SENDREAD gate1=%u gate2=%u ok=%d", KTPasses(KTSiteEnter) - a, KTPasses(KTSiteEnterAll) - b, ok); return ok;
}
// The one room whose sync may go out now; 0 = none. Every other room stays held back, whatever is on screen.
static _Atomic int64_t gAllow; static BOOL gLeft, gSending;   // gLeft: the user left the room (or the app) while we were at it
static int64_t idOf(id chat) { SEL s = sel_registerName("id"); return [chat respondsToSelector:s] ? ((int64_t (*)(id, SEL))objc_msgSend)(chat, s) : 0; }
// "읽음" chosen by the user outside the room: such a room's syncs go out for a minute, or until it is opened. Where the app's calls return to tells who made them.
static const uint32_t kAsked[] = OFF_ASKED;   // to SyncMessageManager: a room's menu, editing the list (two), open chats, archive, a chat's actions, AI summary
static const uint32_t kAskedAll[] = OFF_ASKED_ALL;   // straight to the sync: "모두 읽음" for the channels, in the list and on their own page
static NSMutableDictionary<NSManagedObjectID *, NSNumber *> *gAsked;   // room -> until when, below 0 once used; guarded by itself
static BOOL cameFrom(void **frame, const uint32_t *a, size_t n) { uintptr_t r = (uintptr_t)frame[1] - (uintptr_t)KTAppHeader(); for (size_t i = 0; i < n; i++) if (r == a[i]) return YES; return NO; }
static void allow(NSManagedObjectID *room) { double t = CFAbsoluteTimeGetCurrent(); if (room) @synchronized (gAsked) { for (id k in gAsked.allKeys) if (t > fabs([gAsked[k] doubleValue])) [gAsked removeObjectForKey:k]; gAsked[room] = @(t + 60); } }   // many rooms may be waiting
static void forbid(id chat) { NSManagedObjectID *k = [chat isKindOfClass:NSManagedObject.class] ? ((NSManagedObject *)chat).objectID : nil; if (k) @synchronized (gAsked) { [gAsked removeObjectForKey:k]; } }
static BOOL asked(NSManagedObjectID *room, int64_t n) {
    @synchronized (gAsked) {
        double t = [gAsked[room] doubleValue]; if (!t) return NO; if (CFAbsoluteTimeGetCurrent() > fabs(t)) { [gAsked removeObjectForKey:room]; return NO; }
        if (t > 0) { gAsked[room] = @(-t); KTUse(@"x:read", 1); if (!gSending) KTLimitRead(n, 0); } return YES;
    }
}
static void onAsked(void *room) { if (cameFrom(*(void ***)__builtin_frame_address(0), kAsked, sizeof kAsked / sizeof *kAsked)) allow((__bridge id)room); }   // any thread
static int holdSync(void *chat) {   // any thread, asked by the patched code before each sync. 1 = hold it back
    int64_t room = idOf((__bridge id)chat), only = gAllow; if (!(room ? KTHides(room) : KTOn(KTRead)) || (only && room == only)) return 0;
    NSManagedObjectID *k = room ? ((__bridge NSManagedObject *)chat).objectID : nil; if (!k) return 1;
    if (cameFrom(*(void ***)__builtin_frame_address(0), kAskedAll, sizeof kAskedAll / sizeof *kAskedAll)) allow(k);
    BOOL ok = asked(k, room); if (ok) KTLog(@"SENDREAD sync asked for in the list"); return !ok;
}
static void stopSending(void) { gAllow = 0; gLeft = YES; }
static void waitAnswer(int tries, void (^done)(BOOL)) {
    if (gLeft || gAnswered || tries >= 100) { done(gAnswered); return; }   // 5 s
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ waitAnswer(tries + 1, done); });
}
// Wait until a sync has gone out after `from` and no further page of it follows for a second. Nothing more may go out after that.
static void waitSync(double from, int tries, void (^done)(BOOL)) {
    double now = CFAbsoluteTimeGetCurrent(); BOOL sent = KTSyncSent > from;
    if (gLeft || (sent && now - KTSyncSent > 1) || (!sent && tries >= 30) || tries >= 160) { if (sent) gAllow = 0; done(sent); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ waitSync(from, tries + 1, done); });
}
static int64_t placeOf(id chat, const char *s) { return ((int64_t (*)(id, SEL))objc_msgSend)(chat, sel_registerName(s)); }
// was: how far it was read before the sync. The app moves that along with the sync, but its count is held then, so the count is made up for here.
static void readUpTo(id chat, int64_t was, int64_t upTo) {
    if (((int64_t (*)(id, SEL))objc_msgSend)(chat, sel_registerName("lastSeenMessageID")) > upTo) ((void (*)(id, SEL, int64_t))objc_msgSend)(chat, sel_registerName("setLastSeenMessageID:"), upTo);
    if (upTo >= placeOf(chat, "lastMessageID")) KTReadUpTo(chat, upTo, placeOf(chat, "unreadCount")); else if (upTo > was) KTReadUpTo(chat, upTo, KTCountOthers(idOf(chat), was, upTo)); }
// We are inside the room and the sync is held back. Let this room's sync through while leaving, which is when the app sends it; if it does
// not, while entering again. End inside the room, with the sync held back again. When the user leaves meanwhile, stop at once.
static _Atomic int64_t gUpTo, gUpRoom;   // nothing after this message in this room; 0 = no limit
void KTSendReadTo(UIViewController *v, int64_t upTo, void (^done)(int)) {
    id c = controller(); int64_t room = idOf(KTRoomOf(v));
    if (gSending || !KTSitesReady() || !c || !KTHides(room) || !room || !v.view.window) { done(0); return; }
    int64_t was = placeOf(KTRoomOf(v), "lastReadMessageID"); __block BOOL out = NO;   // out: the sync went, even if the room was left before the answer
    void (^end)(int) = ^(int r) { gAllow = 0; gSending = NO; gUpTo = 0; id chat = KTRoomOf(v); if (upTo && (r == 1 || (r == 3 && out))) readUpTo(chat, was, upTo); else if (!upTo && (r == 1 || r == 2)) KTNowRead(chat); done(r); };
    KTUse(@"x:read", 1); gSending = YES; gLeft = NO; double t = CFAbsoluteTimeGetCurrent(); KTLimitRead(room, upTo); gUpRoom = room; gUpTo = upTo; gAllow = room; if (onlineRoom(c) > 0) leaveRoom(c);
    waitSync(t, 0, ^(BOOL sent) {
        out = sent; KTLog(@"SENDREAD sync on leaving=%d left=%d", sent, gLeft);
        if (gLeft) { end(3); return; }   // the app enters again next time
        double t2 = CFAbsoluteTimeGetCurrent(); if (!enter(v, c)) { end(sent); return; }
        waitAnswer(0, ^(BOOL ok) {
            if (sent || !ok || gLeft) { end(gLeft ? 3 : sent); return; }
            waitSync(t2, 0, ^(BOOL sent2) { out = sent2; KTLog(@"SENDREAD sync on entering=%d left=%d", sent2, gLeft); end(gLeft ? 3 : sent2 ? 1 : 2); });
        });
    });
}
void KTSendRead(UIViewController *v, void (^done)(int)) { KTSendReadTo(v, 0, done); }
static const void *kOf = &kOf, *kButton = &kButton;
static void sendNow(UIViewController *v) {
    if (gSending) return; __weak UIViewController *w = v; UIButton *eye = objc_getAssociatedObject(v, kButton); eye.enabled = NO;
    KTSendRead(v, ^(int ok) { eye.enabled = YES; UIViewController *t = w; if (t.view.window && ok != 3) KTSay(ok == 2 ? @"보낼 읽음 표시가 없습니다" : ok ? @"읽음 표시를 보냈습니다" : @"전송에 실패했습니다. 네트워크 연결을 확인한 뒤 다시 시도해 주세요"); });
}
static UIButton *makeEye(UIViewController *v) {
    __weak UIViewController *w = v;
    UIButton *e = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"eye" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightRegular]] identifier:nil handler:^(UIAction *x) { UIViewController *s = w; if (s && KTHides(idOf(KTRoomOf(s)))) sendNow(s); }]];
    e.menu = KTRoomMenu(v); e.accessibilityHint = @"길게 누르면 이 채팅방의 설정을 변경할 수 있습니다"; [e.widthAnchor constraintEqualToConstant:40].active = YES;
    NSLayoutConstraint *h = [e.heightAnchor constraintEqualToConstant:36]; h.priority = UILayoutPriorityDefaultHigh; h.active = YES; return e;
}
// Reads hidden here: a tap sends them, a long press opens the room's settings. Reads not hidden: paler, and a tap opens the settings too.
static void dress(UIViewController *v) {
    UIButton *e = objc_getAssociatedObject(v, kButton); BOOL h = KTHides(idOf(KTRoomOf(v)));
    e.showsMenuAsPrimaryAction = !h; e.tintColor = h ? UIColor.labelColor : UIColor.tertiaryLabelColor; e.accessibilityLabel = h ? @"읽음 보내기" : @"이 채팅방 설정";
}
static void refresh(UIViewController *v) {
    UIBarButtonItem *b = objc_getAssociatedObject(v, kItem);
    SEL normal = sel_registerName("isNormalNavigationBar");
    if ([v respondsToSelector:normal] && !((BOOL (*)(id, SEL))objc_msgSend)(v, normal)) return;
    BOOL want = KTOn(KTReadButton) && KTSitesReady();
    NSArray<UIBarButtonItem *> *now = v.navigationItem.rightBarButtonItems ?: @[];
    UIBarButtonItem *of = b ? objc_getAssociatedObject(b, kOf) : nil;   // the app's item that ours stands in for, if any
    if (!want) {
        if (b && [now containsObject:b]) { NSMutableArray *m = [now mutableCopy]; if (of) [m replaceObjectAtIndex:[m indexOfObject:b] withObject:of]; else [m removeObject:b]; v.navigationItem.rightBarButtonItems = m; }
        return;
    }
    if (![now containsObject:b]) {
        // The app's buttons are one group, 40 points each, and the bar puts extra room before the next item. So put our button and the app's
        // group side by side in one item. When there is no such group, use an item of its own.
        UIBarButtonItem *last = now.lastObject; UIView *group = last.customView;
        UIView *old = objc_getAssociatedObject(v, kButton); UIButton *eye = (id)old ?: makeEye(v);
        objc_setAssociatedObject(v, kButton, eye, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [eye removeFromSuperview];
        if (group && [KTClass(group) hasSuffix:@"NavigationButtonContainer"]) {
            UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[eye, group]]; st.alignment = UIStackViewAlignmentFill;
            b = [[UIBarButtonItem alloc] initWithCustomView:st]; objc_setAssociatedObject(b, kOf, last, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSMutableArray *m = [now mutableCopy]; m[m.count - 1] = b; now = m;
        } else { b = [[UIBarButtonItem alloc] initWithCustomView:eye]; now = [now arrayByAddingObject:b]; }
        objc_setAssociatedObject(v, kItem, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC); v.navigationItem.rightBarButtonItems = now;
    }
    dress(v);
    __weak UIViewController *w = v; objc_setAssociatedObject(v.navigationItem, kItem, ^{ UIViewController *s = w; if (s) refresh(s); }, OBJC_ASSOCIATION_COPY_NONATOMIC);
}
// The app sets its own buttons again later (a room's menu loads after the screen appears), which drops ours. Put it back, except while
// the bar is in another mode (searching, selecting messages) or has no buttons.
static BOOL gBusy;
static const void *kAlways = &kAlways;
void KTKeepButtons(UINavigationItem *n, void (^again)(void)) { objc_setAssociatedObject(n, kItem, again, OBJC_ASSOCIATION_COPY_NONATOMIC); objc_setAssociatedObject(n, kAlways, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
static void putBack(UINavigationItem *n) {
    void (^again)(void) = objc_getAssociatedObject(n, kItem); if (!again || gBusy || !NSThread.isMainThread || (!n.rightBarButtonItems.count && !objc_getAssociatedObject(n, kAlways))) return;
    gBusy = YES; NSArray *a = n.rightBarButtonItems; again(); gBusy = NO;
    if (![n.rightBarButtonItems isEqualToArray:a]) KTLog(@"SENDREAD button put back items=%lu", (unsigned long)n.rightBarButtonItems.count);
}
static void (*o_i1)(id, SEL, id), (*o_i2)(id, SEL, id, BOOL), (*o_i3)(id, SEL, id), (*o_i4)(id, SEL, id, BOOL);
static void n_i1(id s, SEL c, id i) { o_i1(s, c, i); putBack(s); }
static void n_i2(id s, SEL c, id i, BOOL a) { o_i2(s, c, i, a); putBack(s); }
static void n_i3(id s, SEL c, id i) { o_i3(s, c, i); putBack(s); }
static void n_i4(id s, SEL c, id i, BOOL a) { o_i4(s, c, i, a); putBack(s); }
// Coming back from a room's menu, the app places the title while the buttons are still moving in, and not again once they stand still. In open chats, which
// make their title anew then, it stayed in the middle, across the buttons. So as long as the buttons move, have the title placed again.
@interface KTTitlePlacer : NSObject @end
@implementation KTTitlePlacer { __weak UIViewController *_room; __weak UIView *_title; CADisplayLink *_link; CGRect _was; CFTimeInterval _till; }
- (void)follow:(UIViewController *)v {
    _room = v; _title = nil; _till = CACurrentMediaTime() + 1.5; if (_link) return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step)]; [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)step {
    UIViewController *v = _room; UIBarButtonItem *b = v ? objc_getAssociatedObject(v, kItem) : nil; UIView *t = v.navigationItem.titleView, *c = b.customView;
    if (!b || CACurrentMediaTime() > _till) { [_link invalidate]; _link = nil; return; }
    CGRect r = c.window && t.window ? [c convertRect:c.bounds toView:nil] : CGRectNull; if (CGRectIsNull(r) || (t == _title && CGRectEqualToRect(r, _was))) return;
    _was = r; _title = t; [t setNeedsLayout];
}
@end
static void placeTitle(UIViewController *v) { static KTTitlePlacer *p; if (!p) p = [KTTitlePlacer new]; if (objc_getAssociatedObject(v, kItem)) [p follow:v]; }
// "공감·메시지 전송 시 읽음 보내기": a reaction or a message shows the other side that the room was seen anyway, so report it as read too. Only the room on screen.
static __weak UIViewController *gRoom;
UIViewController *KTOpenRoom(void) { return gRoom; }
void KTEyeChanged(void) { UIViewController *v = gRoom; if (v.viewIfLoaded) refresh(v); }
static void reacted(int64_t room) {   // any thread
    if (!KTOn(KTReactRead) || !KTHides(room)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{   // the reaction goes out first
        UIViewController *v = gRoom; if (gSending || !v.view.window || idOf(KTRoomOf(v)) != room) { KTLog(@"REACT skipped sending=%d", gSending); return; }
        UIButton *eye = objc_getAssociatedObject(v, kButton); eye.enabled = NO; __weak UIViewController *w = v;
        KTSendRead(v, ^(int r) { eye.enabled = YES; KTLog(@"REACT read result=%d", r); UIViewController *t = w; if (!r && t.view.window && !t.presentedViewController) KTSay(@"읽음 표시를 보내지 못했습니다"); });
    });
}
static void onReact(int64_t room, int64_t log, uint64_t what) { if ((what & 0xff) != 2) reacted(room); }   // 2 = taken back
static void onReactOld(uint64_t what, int64_t room, uint64_t x) { if (what & 0xff) reacted(room); }        // 0 = taken back
// A message goes out. Each request that sends one says with "noSeen" whether the room counts as read by that. The app leaves it off, and the server
// then marks everything before the message as read. patch.py asks here while the request is written: the answer is the value to send.
// When reads are to follow, the app's own value goes out, and once it has gone the room is shown as read here too.
static volatile double gWrote;   // when a request with a message last went out
static __weak NSManagedObjectContext *gContext; static NSEntityDescription *gEntity;   // of the rooms, once one has been open
static id chatWith(int64_t room) {   // main thread
    id c = KTRoomOf(gRoom); if (c && idOf(c) == room) return c;
    NSManagedObjectContext *x = gContext; NSDictionary *a = gEntity.attributesByName; NSString *key = a[@"id"] ? @"id" : a[@"chatID"] ? @"chatID" : nil; if (!key || !x) return nil;   // forwarded to another room, or answered from a notification
    NSFetchRequest *q = [NSFetchRequest fetchRequestWithEntityName:gEntity.name]; q.predicate = [NSPredicate predicateWithFormat:@"%K == %lld", key, room]; q.fetchLimit = 1;
    return [x executeFetchRequest:q error:nil].firstObject;
}
static void follow(int64_t room, double t, int64_t last, int64_t count, int tries) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 800 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (gWrote < t) { if (tries < 5) follow(room, t, last, count, tries + 1); else KTLog(@"SENDREAD message did not go out"); return; }
        id c = chatWith(room); if (c) KTReadUpTo(c, last, count); KTLog(@"SENDREAD read with a message found=%d", c != nil);
    });
}
static int64_t going(int64_t room, int64_t noSeen, int32_t scope) {   // any thread
    if (!KTHides(room)) return noSeen;
    if (!KTOn(KTReactRead)) return 1;
    if (noSeen || !(scope & 1) || !KTOn(KTKeepUnread)) return noSeen;   // scope without 1: a comment that does not show in the room
    double t = CFAbsoluteTimeGetCurrent();
    dispatch_async(dispatch_get_main_queue(), ^{ id c = chatWith(room); if (c) follow(room, t, ((int64_t (*)(id, SEL))objc_msgSend)(c, sel_registerName("lastMessageID")), ((int64_t (*)(id, SEL))objc_msgSend)(c, sel_registerName("unreadCount")), 0); });
    return 0;
}
#define I64(o) (*(const int64_t *)(r + (o)))
#define I32(o) (*(const int32_t *)(r + (o)))
static int64_t onWrite(const uint8_t *r) { return going(I64(OFF_WRITE_ROOM), r[OFF_WRITE_NOSEEN], I32(OFF_WRITE_SCOPE)); }
static int64_t onForward(const uint8_t *r) { return going(I64(OFF_FORWARD_ROOM), r[OFF_FORWARD_NOSEEN], 1); }
static int64_t onMedia(const uint8_t *r) { return going(I64(OFF_MEDIA_ROOM), r[OFF_MEDIA_NOSEEN], I32(OFF_MEDIA_SCOPE)); }
static int64_t onSecret(const uint8_t *r) { return going(I64(OFF_SECRET_ROOM), r[OFF_SECRET_NOSEEN], 1); }
static int64_t onPost(const uint8_t *r) { return going(I64(OFF_POST_ROOM), r[OFF_POST_NOSEEN], I32(OFF_POST_SCOPE)); }
static uint32_t onQuick(const uint8_t *r, uint64_t ordinary) { return !ordinary || (KTHides(I64(OFF_QUICK_ROOM)) && !KTOn(KTReactRead)); }   // the app says "noSeen" only for a comment
static int64_t (*const kGoing[])(const uint8_t *) = {onWrite, onForward, onMedia, onSecret, onPost};   // KTSiteWrite and after
static BOOL carries(const char *s) { static const char *const k[] = {"WRITE", "WRITEMEDIA", "FORWARD", "SWRITE", "POST"}; for (int i = 0; i < 5; i++) if (!strcmp(s, k[i])) return YES; return NO; }
static void (*o_will)(id, SEL, BOOL), (*o_did)(id, SEL, BOOL), (*o_gone)(id, SEL, BOOL), (*o_normal)(id, SEL);
static void n_gone(id self, SEL c, BOOL a) { stopSending(); KTPickOver(self); o_gone(self, c, a); }   // before the app reports leaving, which syncs
static void n_will(id self, SEL c, BOOL a) { forbid(KTRoomOf(self)); o_will(self, c, a); refresh(self); placeTitle(self); }
static void n_did(id self, SEL c, BOOL a) { o_did(self, c, a); gRoom = self; NSManagedObject *o = KTRoomOf(self); if (o) { gContext = o.managedObjectContext; gEntity = o.entity; } KTSettle(o); KTRoomShown(self); refresh(self); placeTitle(self); KTCheckMembers(self); KTLog(@"SENDREAD button items=%lu nav=%d", (unsigned long)((UIViewController *)self).navigationItem.rightBarButtonItems.count, ((UIViewController *)self).navigationController.navigationBarHidden); }
static void n_normal(id self, SEL c) { o_normal(self, c); refresh(self); }
// The command name of every request the app sends: counted, and asked whether it may go (see Gate.m). LocoPacket.header.method is a Swift String at +0x20. (26.11.2)
volatile double KTSyncSent;
int KTPacket(const uint8_t *p, void *session) {   // any thread. 1 = do not send it
    if (!p) return 0;
    uint8_t s[17]; memcpy(s, p + OFF_PACKET_METHOD, 16); int n = (s[15] >> 4) == 0xE ? s[15] & 15 : 0; s[n] = 0;
    for (int i = 0; i < n; i++) if ((s[i] < 'A' || s[i] > 'Z') && s[i] != '_') n = 0;
    if (n && !strcmp((char *)s, "PING")) return 0; if (n) KTUse([@"s:" stringByAppendingString:@((char *)s)], 1);
    if (n && KTHoldPacket(p, (char *)s, session)) return 1;
    int64_t upTo = gUpTo; if (n && upTo && !strcmp((char *)s, "SYNCMSG") && KTLimitSync(p, session, gUpRoom, upTo) == 2) return 1;
    if (n && !strcmp((char *)s, "SYNCMSG")) KTSyncSent = CFAbsoluteTimeGetCurrent();
    if (n && carries((char *)s)) gWrote = CFAbsoluteTimeGetCurrent();
    if (KTOn(KTLogging)) KTLog(@"SEND %s", n ? (char *)s : "?");
    return 0;
}
void KTInstallSendRead(void) {
    gAsked = [NSMutableDictionary dictionary]; KTSetCallback(KTSiteSyncMessages, (void *)holdSync); KTSetCallback(KTSiteSyncAsked, (void *)onAsked); KTSetCallback(KTSiteQuickReply, (void *)onQuick);
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { stopSending(); }];
    KTSetCallback(KTSiteReact, (void *)onReact); KTSetCallback(KTSiteReactOld, (void *)onReactOld);
    KTSetCallback(KTSitePacket, (void *)KTPacket); for (int i = 0; i < 5; i++) KTSetCallback(KTSiteWrite + i, (void *)kGoing[i]);
    KTSetCallback(KTSiteAnswer, (void *)onAnswer);
    struct { SEL s; IMP n; void **o; } g[] = {{@selector(setRightBarButtonItems:), (IMP)n_i1, (void **)&o_i1}, {@selector(setRightBarButtonItems:animated:), (IMP)n_i2, (void **)&o_i2}, {@selector(setRightBarButtonItem:), (IMP)n_i3, (void **)&o_i3}, {@selector(setRightBarButtonItem:animated:), (IMP)n_i4, (void **)&o_i4}};
    for (int i = 0; i < 4; i++) { Method m = class_getInstanceMethod(UINavigationItem.class, g[i].s); if (m) *g[i].o = (void *)method_setImplementation(m, g[i].n); }
    Class k = objc_getClass(CHATVC); unsigned n = 0; Method *ms = k ? class_copyMethodList(k, &n) : NULL; int ok = 0;
    struct { SEL s; IMP n; void **o; } h[] = {{@selector(viewWillAppear:), (IMP)n_will, (void **)&o_will}, {@selector(viewDidAppear:), (IMP)n_did, (void **)&o_did}, {@selector(viewWillDisappear:), (IMP)n_gone, (void **)&o_gone}, {sel_registerName("setNavigationBarToNormalMode"), (IMP)n_normal, (void **)&o_normal}};
    for (unsigned i = 0; i < n; i++) for (int j = 0; j < 4; j++) if (method_getName(ms[i]) == h[j].s) { *h[j].o = (void *)method_setImplementation(ms[i], h[j].n); ok++; }
    free(ms); KTLog(@"SENDREAD installed %d/4 flag=%d", ok, class_getInstanceVariable(k, "needsChatOnRoom") != NULL);
}
