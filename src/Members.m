// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Read numbers in an open room: follow read marks that move by themselves, and (counts only) log whether the member list has arrived.
#import "KT.h"
static id get(id o, const char *sel) { SEL s = sel_registerName(sel); return [o respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(o, s) : nil; }
static BOOL yes(id o, const char *sel) { SEL s = sel_registerName(sel); return [o respondsToSelector:s] && ((BOOL (*)(id, SEL))objc_msgSend)(o, s); }
static int count(id o) { SEL s = sel_registerName("activeMemberCount"); return [o respondsToSelector:s] ? ((int (*)(id, SEL))objc_msgSend)(o, s) : 0; }
static id room(UIViewController *v) {
    Class k = objc_getClass("_TtC9KakaoTalk26BaseChattingViewController"); if (!k || ![v isKindOfClass:k]) return nil;   // another screen has something else in that place
    Ivar i = class_getInstanceVariable(k, "chat");
    id c = i && v ? (__bridge id)*(void **)((char *)(__bridge void *)v + ivar_getOffset(i)) : nil; return [c isKindOfClass:objc_getClass("Chat")] ? c : nil;
}
static BOOL plainRoom(id chat) { return chat && !yes(chat, "isMemoChat") && !yes(chat, "isPlusChat") && !yes(chat, "isTemporary") && [get(chat, "activeMemberIDs") count] >= 1; }
id KTRoomOf(UIViewController *v) { return room(v); }
static void state(UIViewController *v, id chat) {
    int zero = 0; NSArray *m = get(chat, "readMarks"); for (NSNumber *n in m) if (n.longLongValue == 0) zero++;
    KTLog(@"MEMBERS room %@ count=%d ids=%lu marks=%lu zero=%d users=%lu", KTClass(v), count(chat), (unsigned long)[get(chat, "activeMemberIDs") count], (unsigned long)m.count, zero, (unsigned long)[get(chat, "members") count]);
}
static const void *kWatch = &kWatch;
static NSUInteger hashOf(id chat) { NSUInteger h = 0; for (NSNumber *n in get(chat, "readMarks")) h = h * 31 + n.unsignedLongLongValue; return h; }
static void redraw(UIViewController *v) {
    Class k = objc_getClass("_TtC9KakaoTalk27ChattingTableViewController"); SEL s = sel_registerName("updateReadMarkCount");
    for (UIViewController *c in v.childViewControllers) if (k && [c isKindOfClass:k] && [c respondsToSelector:s]) ((void (*)(id, SEL))objc_msgSend)(c, s);
}
// While a room is on screen (it starts again when the app comes back): did the read marks move by themselves (someone read)? Make sure the numbers follow.
static void watch(UIViewController *v, NSUInteger last) {
    __weak UIViewController *w = v;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        UIViewController *s = w; if (!s) return; if (!s.view.window || UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) { objc_setAssociatedObject(s, kWatch, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
        id c = room(s); NSUInteger h = KTHides(KTIDOf(c)) ? hashOf(c) : last; if (h != last) { static int logged; if (logged++ < 40) KTLog(@"MEMBERS marks moved"); redraw(s); }
        watch(s, h);
    });
}
void KTCheckMembers(UIViewController *v) {   // a room appeared
    static BOOL once; if (!once) { once = YES; [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { UIViewController *r = KTOpenRoom(); if (r) KTCheckMembers(r); }]; }
    __weak UIViewController *w = v;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        UIViewController *s = w; id chat = s ? room(s) : nil; if (!s.view.window || !plainRoom(chat)) return;
        if (KTOn(KTLogging)) state(s, chat);
        if (!objc_getAssociatedObject(s, kWatch)) { objc_setAssociatedObject(s, kWatch, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC); watch(s, hashOf(chat)); }
    });
}
