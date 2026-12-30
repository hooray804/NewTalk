// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// iOS stops an app that asks about Siri without the permission for it in its signature, and KakaoTalk asks when its Siri switch is tapped or Siri
// opens it. An app signed by someone else rarely has that permission. Only then: answer "restricted", as iOS does where Siri is not allowed; the
// app has a way on from there. With the permission nothing is changed.
#import "KT.h"
enum { Restricted = 1 };   // INSiriAuthorizationStatus
static BOOL may(void) {   // read when first asked: the signature is large
    static BOOL y; static dispatch_once_t t; dispatch_once(&t, ^{ y = [KTPermissions()[@"com.apple.developer.siri"] isEqual:@YES]; KTLog(@"SIRI asked, permission=%d", y); }); return y;
}
static NSInteger (*o_status)(id, SEL);
static NSInteger n_status(id s, SEL c) { return may() ? o_status(s, c) : Restricted; }
static void (*o_request)(id, SEL, void (^)(NSInteger));
static void n_request(id s, SEL c, void (^done)(NSInteger)) {
    if (may()) { o_request(s, c, done); return; }
    if (done) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ done(Restricted); });   // later and off the main thread, as iOS answers
}
void KTInstallSiri(void) {
    Class k = objc_getClass("INPreferences"); int ok = 0;
    Method a = class_getClassMethod(k, @selector(siriAuthorizationStatus)), b = class_getClassMethod(k, @selector(requestSiriAuthorization:));
    if (a) { o_status = (void *)method_setImplementation(a, (IMP)n_status); ok++; }
    if (b) { o_request = (void *)method_setImplementation(b, (IMP)n_request); ok++; }
    KTLog(@"SIRI installed %d/2", ok);
}
