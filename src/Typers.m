// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "OOO 외 여러 명" is typing: a tap on that line lists them all. Who is typing is taken from the app's own list the moment it works out what to show
// (patch.py): numbers of persons and when each runs out. The names come from the room, nothing is requested, and nothing about it is logged or kept.
#import "Page.h"
#import "Collect.h"
static NSDictionary<NSNumber *, NSArray<NSNumber *> *> *gNow;   // room -> who; main thread
static __weak KTPage *gPage;
static ptrdiff_t place(const char *cls, const char *name) { Ivar i = class_getInstanceVariable(objc_getClass(cls), name); return i ? ivar_getOffset(i) : 0; }
// On the thread that owns `self` (TypingMembersStatusPublishUseCase). A Swift dictionary whose keys are Int64: count at 0x10, log2 of its places at 0x20,
// keys at 0x30, and from 0x40 on one bit for each place in use.
static void onTyping(void *a, void *b, char *self) {
    if (!KTOn(KTTypers)) return; static const char *me = "_TtC9KakaoTalk33TypingMembersStatusPublishUseCase", *asks = "_TtC9KakaoTalk25TypingMembersQueryUseCase";
    static ptrdiff_t list, query, room; static dispatch_once_t t; dispatch_once(&t, ^{ list = place(me, "activeUserToExpirationDict"); query = place(me, "queryUseCase"); room = place(asks, "chatID"); KTLog(@"TYPERS places=%d", list > 0 && query > 0 && room > 0); }); if (list <= 0 || query <= 0 || room <= 0) return;
    char *q = *(char **)(self + query), *d = *(char **)(self + list); if (!q || !d || (uintptr_t)d >> 62 || (uintptr_t)q & 7 || object_getClass((__bridge id)(void *)q) != objc_getClass(asks)) return;
    int64_t chat = *(int64_t *)(q + room), n = *(int64_t *)(d + 0x10); uint8_t scale = *(uint8_t *)(d + 0x20); if (chat <= 0 || n < 0 || scale > 20) return;
    @autoreleasepool {
        NSMutableArray<NSNumber *> *who = [NSMutableArray array]; const uint64_t *used = (const uint64_t *)(d + 0x40); const int64_t *key = *(const int64_t **)(d + 0x30);
        for (int64_t i = 0; n > 0 && key && i < 1ll << scale; i++) if (used[i >> 6] >> (i & 63) & 1) [who addObject:@(key[i])];
        dispatch_async(dispatch_get_main_queue(), ^{ NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary:gNow ?: @{}]; m[@(chat)] = who.count ? who : nil; gNow = m; KTPage *p = gPage; if (p.viewIfLoaded.window) [p again]; });
    }
}
static UIViewController *screen(UIView *v) { Class k = objc_getClass("_TtC9KakaoTalk26BaseChattingViewController"); for (UIResponder *r = v; r && k; r = r.nextResponder) if ([r isKindOfClass:k]) return (UIViewController *)r; return nil; }
static NSString *nameOf(id chat, int64_t user) { NSString *n = KTPersonIn(chat, user); return n.length ? n : KTNameOf(chat, user); }
@interface KTTypersTap : NSObject <UIGestureRecognizerDelegate> @end
@implementation KTTypersTap
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { id chat = KTRoomOf(screen(g.view)); return KTOn(KTTypers) && chat && gNow[@(KTIDOf(chat))].count > 1; }   // a single one is named there already
- (void)tap:(UITapGestureRecognizer *)g {
    UIViewController *s = screen(g.view); id chat = KTRoomOf(s); if (!chat || s.presentedViewController) return; NSNumber *room = @(KTIDOf(chat)); __weak id wc = chat;
    KTPage *p = [KTPage title:@"입력 중" build:^{
        NSMutableArray<KTItem *> *a = [NSMutableArray array]; id c = wc; for (NSNumber *u in c ? gNow[room] : nil) [a addObject:KTRow(nameOf(c, u.longLongValue), nil)]; [a sortUsingComparator:^NSComparisonResult(KTItem *x, KTItem *y) { return [x.title localizedStandardCompare:y.title]; }];
        return @[KTGroup(a.count ? [NSString stringWithFormat:@"%lu명", (unsigned long)a.count] : nil, a.count ? a : @[KTRow(@"입력 중인 사람이 없습니다", nil)], nil)]; }];
    gPage = p; UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:p]; n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent]; n.sheetPresentationController.prefersGrabberVisible = YES;
    [s presentViewController:n animated:YES completion:nil];
}
@end
void KTInstallTypers(void) {
    static KTTypersTap *tap; tap = [KTTypersTap new]; static const void *kTap = &kTap; KTSetCallback(KTSiteTypers, (void *)onTyping);
    KTOnScreen("_TtC9KakaoTalk26TypingMembersIndicatorView", ^(UIView *v) { if (objc_getAssociatedObject(v, kTap)) return; UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:tap action:@selector(tap:)]; g.delegate = tap; v.userInteractionEnabled = YES; [v addGestureRecognizer:g]; objc_setAssociatedObject(v, kTap, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC); });
}
