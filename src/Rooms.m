// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Settings of single rooms, from a long press on the eye button: hide reads here or not, whatever the general switch says, and lock sending.
// Kept in the settings file under "rooms": the room's number -> what differs from the general settings.
#import "KT.h"
static NSDictionary<NSString *, NSDictionary *> *gRooms; static NSObject *gLock;   // never changed in place
static NSDictionary *of(int64_t room) { @synchronized (gLock) { NSDictionary *d = room ? gRooms[@(room).stringValue] : nil; return [d isKindOfClass:NSDictionary.class] ? d : nil; } }
void KTLoadRooms(void) { if (!gLock) gLock = [NSObject new]; NSDictionary *d = KTGet(@"rooms"); @synchronized (gLock) { gRooms = [d isKindOfClass:NSDictionary.class] ? d.copy : @{}; } }
static void set(int64_t room, NSString *key, id value) {
    if (!room) return;
    @synchronized (gLock) {
        NSMutableDictionary *all = [gRooms mutableCopy], *one = [(of(room) ?: @{}) mutableCopy]; NSString *k = @(room).stringValue; one[key] = value; all[k] = one.count ? one.copy : nil; gRooms = all.copy;
        KTPut(@"rooms", gRooms.count ? gRooms : nil);
    }
    KTLog(@"ROOM setting changed rooms=%lu", (unsigned long)KTRoomSettings());
}
int KTRoomHide(int64_t room) { NSNumber *n = of(room)[@"hide"]; return [n isKindOfClass:NSNumber.class] ? n.boolValue : -1; }   // 1, 0, or -1 = as everywhere
void KTSetRoomHide(int64_t room, int hide) { set(room, @"hide", hide < 0 ? nil : @(hide != 0)); }
BOOL KTHides(int64_t room) { int h = KTRoomHide(room); return h < 0 ? KTOn(KTRead) : h; }   // any thread
BOOL KTNoSend(int64_t room) { NSNumber *n = of(room)[@"noSend"]; return [n isKindOfClass:NSNumber.class] && n.boolValue; }
void KTSetNoSend(int64_t room, BOOL on) { set(room, @"noSend", on ? @YES : nil); KTLockChanged(); }
NSArray<NSNumber *> *KTLockedRooms(void) { NSDictionary *d; @synchronized (gLock) { d = gRooms; } NSMutableArray *a = [NSMutableArray array]; for (NSString *k in d) if (KTNoSend(k.longLongValue)) [a addObject:@(k.longLongValue)]; return a; }
NSArray<NSNumber *> *KTOwnRooms(void) { NSDictionary *d; @synchronized (gLock) { d = gRooms; } NSMutableArray *a = [NSMutableArray array]; for (NSString *k in [d.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) [a addObject:@(k.longLongValue)]; return a; }
NSUInteger KTRoomSettings(void) { @synchronized (gLock) { return gRooms.count; } }
void KTForgetRooms(void) { @synchronized (gLock) { gRooms = @{}; KTPut(@"rooms", nil); } KTLockChanged(); KTEyeChanged(); KTRecount(); }

// Sending locked: the input bar is covered, in the room and in its comments. Text, emoticons, pictures, files and voice all start there.
static NSHashTable<UIViewController *> *gShown; static _Atomic int64_t gHere; static _Atomic double gSince;   // the room looked at last, also when its comments are open, and since when
static id chatOf(UIViewController *v) { Ivar i = v ? class_getInstanceVariable(object_getClass(v), "chat") : NULL; id c = i ? (__bridge id)*(void **)((char *)(__bridge void *)v + ivar_getOffset(i)) : nil; return [c isKindOfClass:objc_getClass("Chat")] ? c : nil; }
int64_t KTIDOf(id chat) { return chat ? ((int64_t (*)(id, SEL))objc_msgSend)(chat, sel_registerName("id")) : 0; }
int64_t KTHere(void) { return gHere; }
@interface KTCover : UIControl @end
@implementation KTCover
- (void)layoutSubviews { [super layoutSubviews]; UIView *s = self.superview; if (s && s.subviews.lastObject != self) [s bringSubviewToFront:self]; }
@end
static UIView *barOf(UIViewController *v) {
    Ivar i = class_getInstanceVariable(object_getClass(v), "inputController"); id in = i ? object_getIvar(v, i) : nil; Class k = objc_getClass("_TtC9KakaoTalk19ChatInputController"); if (![in isKindOfClass:k]) return nil;
    for (NSString *n in @[@"inputBar", @"inputBaseContainerView"]) { Ivar b = class_getInstanceVariable(k, n.UTF8String); id x = b ? object_getIvar(in, b) : nil; if ([x isKindOfClass:UIView.class] && ((UIView *)x).window) return x; }   // the bar itself: another bar takes its place while messages are being selected
    return nil;
}
static void cover(UIViewController *v) {
    static const void *kCover = &kCover; UIView *bar = barOf(v); int64_t room = KTIDOf(chatOf(v)); BOOL lock = KTNoSend(room); KTCover *c = objc_getAssociatedObject(v, kCover);
    if (!lock || !bar) { if (!lock && c) { [c removeFromSuperview]; objc_setAssociatedObject(v, kCover, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } return; }
    [v.view endEditing:YES]; if (c.superview == bar) { [bar bringSubviewToFront:c]; return; }
    [c removeFromSuperview];
    UIView *box = bar; for (UIView *y in bar.subviews) if ([KTClass(y) hasSuffix:@"DynamicFloatingContainerView"]) box = y;   // the round field; the app keeps its own content on top inside it, so lie over it, not in it
    c = [[KTCover alloc] initWithFrame:bar.bounds]; c.layer.cornerRadius = box.layer.cornerRadius; c.layer.cornerCurve = box.layer.cornerCurve; c.backgroundColor = UIColor.secondarySystemBackgroundColor; c.clipsToBounds = YES; c.accessibilityLabel = @"메시지 전송이 차단된 채팅방"; c.isAccessibilityElement = YES;
    UILabel *t = [[UILabel alloc] initWithFrame:c.bounds]; t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; t.text = @"메시지 전송이 차단된 채팅방입니다"; t.textAlignment = NSTextAlignmentCenter; t.font = [UIFont systemFontOfSize:14]; t.textColor = UIColor.secondaryLabelColor; t.adjustsFontSizeToFitWidth = YES; t.minimumScaleFactor = .7; [c addSubview:t];
    __weak UIViewController *w = v;
    [c addAction:[UIAction actionWithHandler:^(UIAction *a) {
        UIAlertController *q = [UIAlertController alertControllerWithTitle:@"메시지 전송 차단을 해제하시겠습니까?" message:@"이 채팅방에서 메시지를 다시 보낼 수 있습니다." preferredStyle:UIAlertControllerStyleAlert];
        [q addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; [q addAction:[UIAlertAction actionWithTitle:@"해제" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { KTSetNoSend(room, NO); }]];
        [w presentViewController:q animated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:c]; c.translatesAutoresizingMaskIntoConstraints = NO; [NSLayoutConstraint activateConstraints:@[[c.topAnchor constraintEqualToAnchor:box.topAnchor], [c.bottomAnchor constraintEqualToAnchor:box.bottomAnchor], [c.leadingAnchor constraintEqualToAnchor:box.leadingAnchor], [c.trailingAnchor constraintEqualToAnchor:box.trailingAnchor]]]; objc_setAssociatedObject(v, kCover, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC); KTLog(@"ROOM input covered %.0fx%.0f", bar.bounds.size.width, bar.bounds.size.height);
}
void KTLockChanged(void) { for (UIViewController *v in gShown.allObjects) if (v.viewIfLoaded.window) cover(v); }
void KTRoomShown(UIViewController *v) {   // a room or its comments appeared
    if (!gShown) gShown = [NSHashTable weakObjectsHashTable]; [gShown addObject:v]; int64_t r = KTIDOf(chatOf(v)); if (r != gHere) { gSince = CFAbsoluteTimeGetCurrent(); gHere = r; } cover(v);
    __weak UIViewController *w = v; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 600 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ UIViewController *s = w; if (s.viewIfLoaded.window) cover(s); });   // the bar can come later
}
static BOOL (*o_drop)(id, SEL, id, id);
static BOOL n_drop(id self, SEL c, id i, id s) { return !KTNoSend(KTIDOf(chatOf(self))) && o_drop(self, c, i, s); }
// The menu of a long press on the eye button. Made anew each time it opens.
static UIAction *item(NSString *t, NSString *sub, BOOL on, void (^f)(void)) { UIAction *a = [UIAction actionWithTitle:t image:nil identifier:nil handler:^(UIAction *x) { if (f) f(); }]; a.subtitle = sub; if (!f) a.attributes = UIMenuElementAttributesDisabled; a.state = on ? UIMenuElementStateOn : UIMenuElementStateOff; return a; }
NSArray<UIMenuElement *> *KTRoomChoices(int own, BOOL hides, BOOL lock, void (^set)(int), void (^pick)(void), void (^report)(void), void (^shut)(void)) {   // also of the room to try it in (Intro.m)
    UIAction *(^read)(NSString *, NSString *, int) = ^(NSString *t, NSString *sub, int to) { return item(t, sub, own == to, ^{ set(to); }); };
    UIMenu *a = [UIMenu menuWithTitle:@"이 채팅방의 읽음 설정" image:nil identifier:nil options:UIMenuOptionsDisplayInline | UIMenuOptionsSingleSelection children:@[
        read(@"기본 설정 따르기", KTOn(KTRead) ? @"현재 기본값: 읽음 숨기기" : @"현재 기본값: 읽음 보내기", -1), read(@"항상 숨기기", nil, 1), read(@"항상 보내기", @"읽음을 숨긴 상태로 확인한 메시지도 읽음 처리됩니다", 0)]];
    NSMutableArray *more = [NSMutableArray array]; if (hides) [more addObject:item(@"특정 메시지까지 읽음 보내기", @"선택한 메시지까지만 읽음 처리합니다", NO, pick)];
    [more addObject:item(@"대화 분석", @"메시지 수, 시간대, 자주 쓴 단어", NO, report)];
    UIMenu *c = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:more];
    UIMenu *b = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[item(@"메시지 전송 차단", @"알림 답장 및 메시지 전달도 차단합니다", lock, shut)]];
    return @[a, c, b];
}
NSArray<UIMenuElement *> *KTRoomItems(UIViewController *v) {
    int64_t room = KTIDOf(KTRoomOf(v)); if (!room) return @[]; BOOL lock = KTNoSend(room); __weak UIViewController *w = v;
    return KTRoomChoices(KTRoomHide(room), KTHides(room), lock, ^(int to) { KTSetRoomHide(room, to); KTEyeChanged(); KTRecount(); }, ^{ UIViewController *s = w; if (s) KTPickReadIn(s); },
        ^{ [w presentViewController:[[UINavigationController alloc] initWithRootViewController:KTMakeReport(room)] animated:YES completion:nil]; }, ^{ KTSetNoSend(room, !lock); });
}
UIMenu *KTRoomMenu(UIViewController *v) { __weak UIViewController *w = v; return [UIMenu menuWithChildren:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^done)(NSArray<UIMenuElement *> *)) { UIViewController *s = w; done(s ? KTRoomItems(s) : @[]); }]]]; }
// Asked by the patched code, any thread. 1 = hold the read back.
static int holdReply(void *x) {   // the app says "read" only for a message in the room on screen, but the request does not name it; just after a change of rooms it may still be about the one before
    int64_t r = gHere; return r && CFAbsoluteTimeGetCurrent() - gSince > 2 ? KTHides(r) : KTOn(KTRead) || KTRoomSettings();
}
static int holdRefresh(int64_t room) { return KTHides(room); }
static int holdLaunch(void *chat) {   // owned by the function we make it leave
    id c = (__bridge id)chat; if (!c) return 0; BOOL is = [c isKindOfClass:objc_getClass("Chat")]; if (!is) { static BOOL once; if (!once) { once = YES; KTLog(@"ROOM launch sync: not a room"); } }
    BOOL h = is ? KTHides(KTIDOf(c)) : KTOn(KTRead); if (h) CFRelease(chat); return h;
}
void KTInstallRooms(void) {
    KTSetCallback(KTSiteReply, (void *)holdReply); KTSetCallback(KTSiteRefresh, (void *)holdRefresh); KTSetCallback(KTSiteLaunchBadge, (void *)holdLaunch);
    KTLog(@"ROOM installed %d/1 rooms=%lu", KTHook("_TtC9KakaoTalk26BaseChattingViewController", "dropInteraction:canHandleSession:", (IMP)n_drop, (void **)&o_drop), (unsigned long)KTRoomSettings()); }
