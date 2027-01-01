// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Short notices, in KakaoTalk's own toast: TalkDesignSystemBase.ToastView.toast(_:duration:delay:location:endEditing:).
#import "KT.h"
#import <dlfcn.h>
typedef struct { uint64_t a, b; } Str;
static Str (*gMake)(void *) __attribute__((swiftcall)); static void (*gDrop)(uint64_t);
typedef void (*ToastFn)(uint64_t, uint64_t, double, double, uint8_t, bool, __attribute__((swift_context)) const void *cls) __attribute__((swiftcall));
static BOOL ready(void) {
    static dispatch_once_t t; dispatch_once(&t, ^{ gMake = dlsym(RTLD_DEFAULT, "$sSS10FoundationE36_unconditionallyBridgeFromObjectiveCySSSo8NSStringCSgFZ"); gDrop = dlsym(RTLD_DEFAULT, "swift_bridgeObjectRelease"); }); return gMake && gDrop;
}
BOOL KTSwiftString(NSString *s, uint64_t out[2]) {   // owned: give it back with KTDropString
    if (!ready()) return NO; Str r = gMake((__bridge void *)s); out[0] = r.a; out[1] = r.b; return YES;
}
void KTDropString(uint64_t s[2]) { if (ready()) gDrop(s[1]); }
void KTSay(NSString *t) {   // main thread
    static ToastFn f; static dispatch_once_t once; dispatch_once(&once, ^{ f = (ToastFn)dlsym(RTLD_DEFAULT, "$s20TalkDesignSystemBase9ToastViewC5toast_8duration5delay8location10endEditingySSSg_S2dAA0E17VerticalAlignmentOSbtFZ"); KTLog(@"NOTICE toast=%d", f != NULL); });
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, t); uint64_t s[2]; const void *k = (__bridge const void *)objc_getClass("_TtC20TalkDesignSystemBase9ToastView");
    if (f && k && KTSwiftString(t, s)) { f(s[0], s[1], 2.0, 0, 1, false, k); KTDropString(s); return; }
    UIViewController *v = KTTop(); if (!v || [v isKindOfClass:UIAlertController.class]) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:nil preferredStyle:UIAlertControllerStyleAlert]; [a addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:nil]]; [v presentViewController:a animated:YES completion:nil];
}
