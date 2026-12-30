// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Some settings count only for what the app loads next. When one of them was changed and is not as it was at the start, leaving the settings
// asks whether to close the app. iOS has no way for an app to start itself again, so the user opens it.
#import "Page.h"
static const struct { KTFeature f; __unsafe_unretained NSString *name; } kLate[] = {{KTAds, @"광고 숨기기"}, {KTWebAds, @"광고 숨기기"}, {KTShortAds, @"광고 숨기기"}, {KTHideAI, @"친구 탭 AI"}, {KTHideRecommend, @"친구 탭 추천 친구"}, {KTFriendPosts, @"소식에 친구 게시물만 표시"},
    {KTHideShorts, @"오픈채팅 탭 숏폼"}, {KTHidePosts, @"오픈채팅 탭 커뮤니티"}, {KTHideGames, @"더보기 탭 게임"}, {KTNoSentry, @"오류 보고 차단"}};
static NSString *const kMenu = @"더보기 탭 메뉴";
static NSArray *kept(NSString *key) { id a = KTGet(key); return [a isKindOfClass:NSArray.class] ? a : @[]; }
static NSDictionary<NSString *, id> *state(void) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (size_t i = 0; i < sizeof kLate / sizeof *kLate; i++) d[kLate[i].name] = [d[kLate[i].name] ?: @"" stringByAppendingString:KTOn(kLate[i].f) ? @"1" : @"0"];
    d[kMenu] = @[kept(@"more.order"), [NSSet setWithArray:kept(@"more.hidden")]]; return d;
}
static NSArray<NSString *> *changed(NSDictionary *from, NSDictionary *to) {
    NSMutableArray *o = [NSMutableArray array]; for (size_t i = 0; i < sizeof kLate / sizeof *kLate; i++) { NSString *n = kLate[i].name; if (![o containsObject:n] && ![from[n] isEqual:to[n]]) [o addObject:n]; }
    if (![from[kMenu] isEqual:to[kMenu]]) [o addObject:kMenu]; return o;
}

void KTWhenQuiet(int seconds, UIViewController *(^make)(void), void (^gaveUp)(void)) {   // main thread: not over another alert, nor while screens change
    UIViewController *v = KTTop(); BOOL quiet = UIApplication.sharedApplication.applicationState == UIApplicationStateActive && v.viewIfLoaded.window && ![v isKindOfClass:UIAlertController.class] && !v.isBeingPresented && !v.isBeingDismissed && !v.transitionCoordinator;
    if (quiet) { UIViewController *a = make(); if (a) [v presentViewController:a animated:YES completion:nil]; return; } if (seconds <= 0) { if (gaveUp) gaveUp(); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ KTWhenQuiet(seconds - 1, make, gaveUp); });
}
void KTCloseApp(void) {   // main thread: to the home screen first, so that the app saves what it saves on leaving
    UIApplication *a = UIApplication.sharedApplication; [a beginBackgroundTaskWithExpirationHandler:^{ _exit(0); }]; KTStoreSave(); KTLog(@"RESTART closing");
    SEL s = sel_registerName("suspend"); if ([a respondsToSelector:s]) ((void (*)(id, SEL))objc_msgSend)(a, s);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ KTStoreSave(); KTOptionsLeft(); _exit(0); });
}

// Main thread. gStart: at the start of the app; gBefore: when the settings were opened; gAsking: the question is still waiting for a quiet screen
static NSDictionary *gStart, *gBefore; static BOOL gAsking; static NSHashTable<KTFrame *> *gOpen;
static void ask(void) {
    if (gAsking) return; gAsking = YES;
    KTWhenQuiet(30, ^UIViewController *{
        gAsking = NO; if (gOpen.allObjects.count) return nil;   // opened again meanwhile: asked when that is left
        NSDictionary *now = state(); NSArray *n = changed(gStart, now); BOOL more = gBefore && changed(gBefore, now).count; gBefore = nil; if (!n.count || !more) return nil; KTLog(@"RESTART asked for %lu", (unsigned long)n.count);
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"앱을 재시작해 주세요" message:[NSString stringWithFormat:@"%@ 설정은 앱을 재시작해야 모두 적용됩니다.\n\n종료한 뒤 앱을 직접 다시 열어 주세요. 종료하면 진행 중인 통화가 끊기고 메시지나 파일 전송이 중단되므로 모두 끝난 뒤에 종료하세요.", [n componentsJoinedByString:@", "]] preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"나중에" style:UIAlertActionStyleCancel handler:nil]]; UIAlertAction *go = [UIAlertAction actionWithTitle:@"지금 종료" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { KTCloseApp(); }]; [a addAction:go]; a.preferredAction = go; return a;
    }, ^{ gAsking = NO; });
}
@implementation KTFrame
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!gOpen) gOpen = [NSHashTable weakObjectsHashTable]; if (!gBefore) gBefore = state(); [gOpen addObject:self]; }
- (void)viewDidDisappear:(BOOL)a {   // also when something covers it; a turn later it is known whether it is gone
    [super viewDidDisappear:a]; dispatch_async(dispatch_get_main_queue(), ^{
        if (self.presentingViewController || self.viewIfLoaded.window || ![gOpen containsObject:self]) return; [gOpen removeObject:self]; if (self.closed) self.closed(); if (gOpen.allObjects.count) return;
        NSDictionary *now = state(); if (changed(gBefore, now).count && changed(gStart, now).count) ask(); else gBefore = nil; });
}
@end
void KTSwapSettings(void (^swap)(void)) {
    if (!gBefore) gBefore = state(); swap(); if (gOpen.allObjects.count) return;
    NSDictionary *now = state(); if (changed(gBefore, now).count && changed(gStart, now).count) dispatch_async(dispatch_get_main_queue(), ^{ ask(); }); else if (!gAsking) gBefore = nil;
}
void KTInstallRestart(void) { gStart = state(); }
