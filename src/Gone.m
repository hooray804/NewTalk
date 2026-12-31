// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// No reactions, replies or comments on a message that was deleted for everyone and is only kept here: the others would see that it is still read.
// patch.py asks holdGone() where a reaction or a swipe/menu reply starts; the methods below are the other ways in.
#import "KT.h"
#import <dlfcn.h>
#define INPUT "_TtC9KakaoTalk19ChatInputController"
#define THREAD "_TtC9KakaoTalk24BaseThreadViewController"
UIViewController *KTTop(void) {
    UIWindow *w = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) w = ((UIWindowScene *)s).keyWindow ?: w;
    UIViewController *v = w.rootViewController; while (v.presentedViewController && !v.presentedViewController.isBeingDismissed) v = v.presentedViewController; return v;
}
static void say(NSString *t) {
    static double last; double now = CFAbsoluteTimeGetCurrent(); if (now - last < 1.5) return; last = now;   // one tap can come through here twice
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ KTSay(t); });   // after a menu has closed
}
static BOOL hold(int64_t log) { if (!KTOn(KTBlockGone) || !KTIsGone(log)) return NO; int64_t who; BOOL hid = KTHiddenBy(log, &who); KTLog(@"GONE held back"); dispatch_async(dispatch_get_main_queue(), ^{ say(hid ? @"가려진 메시지이므로 보내지 않았습니다" : @"삭제된 메시지이므로 보내지 않았습니다"); }); return YES; }
static BOOL locked(void) { if (!KTNoSend(KTHere())) return NO; KTLog(@"ROOM held back"); dispatch_async(dispatch_get_main_queue(), ^{ say(@"메시지 전송이 차단된 채팅방입니다"); }); return YES; }
static int holdGone(void *msg) { return hold(KTLogID(msg)); }   // 1 = leave the function
static int holdReaction(void *msg) { return locked() || holdGone(msg); }
// Reply mode and comment mode. Remember what it is for: the message may be deleted while the reply is being written.
static const void *kFor = &kFor;
static void (*o_reply)(id, SEL, id), (*o_quick)(id, SEL, id), (*o_send)(id, SEL, id, id), (*o_key)(id, SEL);
static BOOL begin(id self, id msg) { int64_t l = KTLogID((__bridge void *)msg); if (hold(l)) return NO; objc_setAssociatedObject(self, kFor, @(l), OBJC_ASSOCIATION_RETAIN_NONATOMIC); return YES; }
static void n_reply(id self, SEL c, id m) { if (begin(self, m)) o_reply(self, c, m); }
static void n_quick(id self, SEL c, id m) { if (begin(self, m)) o_quick(self, c, m); }
static BOOL holdSend(id self) {
    if (locked()) return YES;
    BOOL (*is)(id, SEL) = (void *)objc_msgSend; if (!is(self, sel_registerName("inputBarViewOnReplyMode")) && !is(self, sel_registerName("inputBarViewOnQuickThreadMode"))) return NO;
    return hold([objc_getAssociatedObject(self, kFor) longLongValue]);
}
static void n_send(id self, SEL c, id bar, id button) { if (!holdSend(self)) o_send(self, c, bar, button); }
static void n_key(id self, SEL c) { if (!holdSend(self)) o_key(self, c); }
// The comments of one message: their thread has that message's number. When it is gone, the input bar cannot be used.
static NSHashTable<UIViewController *> *gThreads; static const void *kShut = &kShut;
static void check(UIViewController *v) {
    Ivar t = class_getInstanceVariable(objc_getClass(THREAD), "threadID"), i = class_getInstanceVariable(objc_getClass(THREAD), "inputController"), b = class_getInstanceVariable(objc_getClass(INPUT), "inputBaseContainerView");
    if (!t || !i || !b) return;
    int64_t log = *(int64_t *)((char *)(__bridge void *)v + ivar_getOffset(t)); id in = object_getIvar(v, i); UIView *bar = in ? object_getIvar(in, b) : nil; if (![bar isKindOfClass:UIView.class]) return;
    BOOL gone = KTOn(KTBlockGone) && KTIsGone(log), was = objc_getAssociatedObject(bar, kShut) != nil; if (gone == was) return;
    objc_setAssociatedObject(bar, kShut, gone ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); bar.userInteractionEnabled = !gone; bar.alpha = gone ? 0.35 : 1; if (gone) [v.view endEditing:YES];
    KTLog(@"GONE comments shut=%d", gone);
}
// The message was deleted while a reply or comment to it was being written: close that mode the way its x button does, so that no emoticon or
// picture goes out as a reply either.
static void leaveReply(void) {
    UIViewController *v = KTOpenRoom(); Ivar i = class_getInstanceVariable(objc_getClass("_TtC9KakaoTalk26BaseChattingViewController"), "inputController"); id in = v && i ? object_getIvar(v, i) : nil;
    if (!KTOn(KTBlockGone) || !v.viewIfLoaded.window || !in || !KTIsGone([objc_getAssociatedObject(in, kFor) longLongValue])) return;
    static const char *const m[][2] = {{"inputBarViewOnReplyMode", "chatInputControllerDidTouchReplyCloseButtonTouched"}, {"inputBarViewOnQuickThreadMode", "chatInputControllerDidTouchQuickThreadCloseButtonTouched"}};
    for (int k = 0; k < 2; k++) {
        SEL on = sel_registerName(m[k][0]), x = sel_registerName(m[k][1]); if (![in respondsToSelector:on] || ![v respondsToSelector:x] || !((BOOL (*)(id, SEL))objc_msgSend)(in, on)) continue;
        ((void (*)(id, SEL))objc_msgSend)(v, x); KTLog(@"GONE reply closed, still on=%d", ((BOOL (*)(id, SEL))objc_msgSend)(in, on));
        KTSay(@"원본 메시지가 삭제되어 답장이 취소되었습니다");
    }
}
void KTGoneChanged(void) { leaveReply(); for (UIViewController *v in gThreads.allObjects) if (v.viewIfLoaded.window) check(v); }
static void (*o_seen)(id, SEL, BOOL);
static void n_seen(UIViewController *v, SEL c, BOOL a) { o_seen(v, c, a); [gThreads addObject:v]; check(v); KTRoomShown(v); }
void KTInstallGone(void) {
    for (int s = KTSiteReaction; s <= KTSiteComment; s++) KTSetCallback(s, s == KTSiteReaction ? (void *)holdReaction : (void *)holdGone);
    gThreads = [NSHashTable weakObjectsHashTable]; int ok = 0;
    struct { const char *k, *s; IMP n; void **o; } h[] = {{INPUT, "beginReplyMode:", (IMP)n_reply, (void **)&o_reply}, {INPUT, "beginQuickThreadMode:", (IMP)n_quick, (void **)&o_quick},
        {INPUT, "inputBarView:didTouchSendButton:", (IMP)n_send, (void **)&o_send}, {INPUT, "inputBarViewDidInputSendKeyCommand", (IMP)n_key, (void **)&o_key}, {THREAD, "viewDidAppear:", (IMP)n_seen, (void **)&o_seen}};
    for (int i = 0; i < 5; i++) ok += KTHook(h[i].k, h[i].s, h[i].n, h[i].o);
    KTLog(@"GONE installed %d/5", ok);
}
