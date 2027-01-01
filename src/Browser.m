// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Opens ordinary web links in the default browser instead of the in-app one.
// Kakao's own pages stay in the app: they rely on the app's login and native features.
#import "KT.h"
#import <WebKit/WebKit.h>
static const void *kShown = &kShown, *kClose = &kClose;
static Class gVC;
static BOOL isKakao(NSString *h) {
    h = h.lowercaseString;
    for (NSString *d in @[@"kakao.com", @"kakao.co.kr", @"kakaocorp.com", @"kakaopay.com", @"kakaobank.com", @"kakaocdn.net", @"kakaogames.com", @"kakaomobility.com",
                          @"kakaoenterprise.com", @"kko.to", @"daum.net", @"daumcdn.net", @"melon.com"])
        if ([h isEqualToString:d] || [h hasSuffix:[@"." stringByAppendingString:d]]) return YES;
    return NO;
}
static void closeVC(UIViewController *v) {
    SEL c = sel_registerName("onCloseAction:");
    if ([v respondsToSelector:c]) ((void (*)(id, SEL, id))objc_msgSend)(v, c, nil);
    __weak UIViewController *w = v;   // the app's own close did not work: dismiss it directly
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        UIViewController *s = w; if (!s.viewIfLoaded.window) return;
        if (s.navigationController.viewControllers.count > 1) [s.navigationController popViewControllerAnimated:NO];
        else [s.presentingViewController dismissViewControllerAnimated:NO completion:nil];
        KTLog(@"BROWSER closed by fallback");
    });
}
static void (*o_appear)(id, SEL, BOOL);
static void n_appear(UIViewController *self, SEL c, BOOL a) {
    o_appear(self, c, a);
    objc_setAssociatedObject(self, kShown, @YES, OBJC_ASSOCIATION_RETAIN);
    if (objc_getAssociatedObject(self, kClose)) { objc_setAssociatedObject(self, kClose, nil, OBJC_ASSOCIATION_RETAIN); closeVC(self); }
}
static id (*o_load)(id, SEL, NSURLRequest *);
static id n_load(WKWebView *self, SEL c, NSURLRequest *r) {
    UIResponder *p = self; while (p && ![p isKindOfClass:UIViewController.class]) p = p.nextResponder;
    UIViewController *v = (id)p; NSURL *u = r.URL; NSString *m = r.HTTPMethod ?: @"GET";
    BOOL first = !self.backForwardList.currentItem, web = [u.scheme isEqualToString:@"http"] || [u.scheme isEqualToString:@"https"];
    if (!KTOn(KTBrowser) || object_getClass(v) != gVC || !first || !web || ![m isEqualToString:@"GET"] || !u.host || isKakao(u.host)) return o_load(self, c, r);
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:^(BOOL ok) {
        KTLog(@"BROWSER external ok=%d", ok);
        if (!ok) { o_load(self, c, r); return; }
        if (objc_getAssociatedObject(v, kShown)) closeVC(v); else objc_setAssociatedObject(v, kClose, @YES, OBJC_ASSOCIATION_RETAIN);
    }];
    return nil;
}
void KTInstallBrowser(void) {
    gVC = objc_getClass("_TtC9KakaoTalk25KAOInAppWebViewController");
    unsigned n = 0; Method *ms = gVC ? class_copyMethodList(gVC, &n) : NULL; BOOL ok = NO;
    for (unsigned i = 0; i < n; i++) if (method_getName(ms[i]) == @selector(viewDidAppear:)) { o_appear = (void *)method_setImplementation(ms[i], (IMP)n_appear); ok = YES; }
    free(ms);
    if (ok) o_load = (void *)method_setImplementation(class_getInstanceMethod(WKWebView.class, @selector(loadRequest:)), (IMP)n_load);
    KTLog(@"BROWSER installed %d", ok);
}
