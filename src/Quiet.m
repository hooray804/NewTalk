// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "오류 보고 차단": the app sends crashes, errors and how fast it runs to its maker through Sentry. Everything of that starts in one place.
// Not started, the library drops what it is given; reports left from an earlier launch are not sent either.
#import "KT.h"
static void (*o_start)(id, SEL, id); static BOOL gStarted;
static void n_start(id c, SEL s, id options) { if (KTOn(KTNoSentry)) { KTLog(@"SENTRY not started"); return; } gStarted = YES; o_start(c, s, options); KTLog(@"SENTRY started"); }
void KTQuietChanged(void) {   // switched on while it runs: end it now
    Class k = objc_getClass("SentrySDKInternal"); SEL s = sel_registerName("close"); if (!KTOn(KTNoSentry) || !gStarted || ![k respondsToSelector:s]) return; gStarted = NO; ((void (*)(id, SEL))objc_msgSend)(k, s); KTLog(@"SENTRY ended");
}
void KTInstallQuiet(void) {
    Class k = objc_getClass("SentrySDKInternal"); Method m = k ? class_getClassMethod(k, sel_registerName("startWithOptions:")) : NULL; if (m) o_start = (void *)method_setImplementation(m, (IMP)n_start); KTLog(@"SENTRY installed %d/1", m != NULL);
}
