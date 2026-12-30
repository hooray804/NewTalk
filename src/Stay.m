// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "백그라운드 연결 유지", only when asked. A sideloaded app gets no push, and iOS puts it to sleep seconds after it leaves the screen. Playing
// silence, mixed with whatever else plays, keeps it awake, so its connection stays open and it shows its own notifications for new messages. A connection that breaks meanwhile is made again.
// It is mixed in, so it never shows as "now playing" and stops nobody else's music. Nothing here reads a message. It ends when the user closes the app from the app switcher, and it costs battery.
#import "KT.h"
#import "Offsets.h"
#import <AVFoundation/AVFoundation.h>
#import <Network/Network.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
static AVAudioPlayer *gPlayer; static NSTimer *gLook; static AVAudioSessionCategory gCat; static AVAudioSessionMode gMode; static AVAudioSessionCategoryOptions gOpt;   // main thread
static NSData *silence(void) {   // one second, 8 kHz, 16 bit, mono
    uint32_t n = 16000; NSMutableData *d = [NSMutableData dataWithLength:44 + n]; uint8_t *p = d.mutableBytes; uint32_t v; uint16_t h;
    memcpy(p, "RIFF", 4); v = 36 + n; memcpy(p + 4, &v, 4); memcpy(p + 8, "WAVEfmt ", 8); v = 16; memcpy(p + 16, &v, 4); h = 1; memcpy(p + 20, &h, 2); memcpy(p + 22, &h, 2);
    v = 8000; memcpy(p + 24, &v, 4); v = 16000; memcpy(p + 28, &v, 4); h = 2; memcpy(p + 32, &h, 2); h = 16; memcpy(p + 34, &h, 2); memcpy(p + 36, "data", 4); memcpy(p + 40, &n, 4); return d;
}
static void play(void) {
    if (gPlayer.playing) return;
    AVAudioSession *s = AVAudioSession.sharedInstance; if ([s.category isEqual:AVAudioSessionCategoryPlayAndRecord]) return;   // a call or a recording: that keeps the app awake by itself
    if (!gCat) { gCat = s.category; gMode = s.mode; gOpt = s.categoryOptions; }
    NSError *e = nil; BOOL a = [s setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:AVAudioSessionCategoryOptionMixWithOthers error:&e] && [s setActive:YES error:&e];
    if (!gPlayer) { gPlayer = [[AVAudioPlayer alloc] initWithData:silence() error:&e]; gPlayer.numberOfLoops = -1; }
    BOOL b = [gPlayer play]; KTLog(@"STAY session=%d playing=%d error=%ld", a, b, (long)e.code);
}
#define SELF __attribute__((swift_context)) void *
#define SWIFT __attribute__((swiftcall))
typedef void (*SelfFn)(SELF self) SWIFT;
typedef uint8_t (*StateFn)(SELF self) SWIFT;
typedef void (*DoneFn)(uint8_t result, SELF context) SWIFT;
typedef void (*LoginFn)(BOOL force, BOOL repeat, DoneFn done, void *context) SWIFT;
enum { kEvery = 170, kLook = 60, kSoon = 5, kLeast = 30, kMost = 300 };   // seconds
static double gPinged, gTried, gWait; static nw_path_monitor_t gPath; static BOOL gNet; static NSTimer *gNext;   // main thread
static uintptr_t at(uintptr_t off) { return (uintptr_t)KTAppHeader() + off; }
static void *shared(uintptr_t off) { void **p = KTSitesReady() ? ((void **(*)(void))at(off))() : NULL; return p ? *p : NULL; }
static BOOL linked(void) { void *c = shared(OFF_CLIENT); return c && ((StateFn)at(OFF_CLIENT_STATE))(c) == 2; }   // LocoClient: 0 = no connection, 1 = logging in, 2 = logged in
// LocoPingHelper.forcePing(): the app only asks whether its connection still stands while it is being used. Without an answer it drops the connection.
static void ping(void) {
    double now = CFAbsoluteTimeGetCurrent(); if (now - gPinged < kEvery) return; gPinged = now;
    void *one = shared(OFF_PING); if (one) ((SelfFn)at(OFF_PING_FORCE))(one), KTUse(@"x:ping", 1); KTLog(@"STAY pinged %d", one != NULL);
}
// LocoSessionStarter.start(): the app logs in again by itself only while it is on the screen. In the background it is asked for one attempt at a time.
static void login(BOOL repeat, DoneFn done) { ((LoginFn)at(OFF_LOGIN))(NO, repeat, done, NULL); }
// After a change of network in the background the app logs in as soon as it is opened. Over a login that already stands, that one would never end.
static void settle(void) {
    char *s = linked() ? shared(OFF_STRATEGY) : NULL; void *x = s ? *(void **)(s + OFF_STRATEGY_STATE) : NULL; Ivar i = x ? class_getInstanceVariable(object_getClass((__bridge id)x), "networkChangedOnBackground") : NULL;
    if (i) *((char *)x + ivar_getOffset(i)) = 0;
}
static SWIFT void answered(uint8_t r, SELF c) {   // 0 = logged in, 1 = logged in and there are new messages, 2 = failed or not allowed now, 3 = already logging in, 4 = was logged in, 5 = given up
    if (r < 2) settle();
    dispatch_async(dispatch_get_main_queue(), ^{ KTLog(@"STAY login result=%d", r); if (!gLook && r == 2) login(YES, NULL); });   // opened meanwhile: the app left the login to this attempt
}
static void soon(double wait);
static void relink(void) {
    double now = CFAbsoluteTimeGetCurrent(), left = gTried + MAX(gWait, kLeast) - now; if (!gLook || !gNet || !KTSitesReady() || linked()) return;
    if (left > 0) { soon(left); return; }   // not earlier, but not later either
    char *me = shared(OFF_ACCOUNT); if (me && me[OFF_ACCOUNT_REFUSED]) return;   // the server refused this account: not again before the user has opened the app
    gTried = now; gWait = MIN(MAX(gWait * 2, kLeast), kMost); KTUse(@"x:login", 1); login(NO, answered);
}
static void soon(double wait) { [gNext invalidate]; gNext = [NSTimer scheduledTimerWithTimeInterval:wait repeats:NO block:^(NSTimer *t) { gNext = nil; relink(); }]; }   // one at a time
static void begin(void) {   // when the app has really left the screen; not for the notification centre or a passing alert
    if (!KTOn(KTBackground) || gLook) return;
    gPinged = CFAbsoluteTimeGetCurrent(); gWait = 0; gNet = YES; play();
    gLook = [NSTimer scheduledTimerWithTimeInterval:kLook repeats:YES block:^(NSTimer *t) {
        play();   // a call or another app's sound can stop it
        if (linked()) gWait = 0, ping(); else relink(); }];
    gLook.tolerance = kLook / 4.0;
    gPath = nw_path_monitor_create(); nw_path_monitor_set_queue(gPath, dispatch_get_main_queue());
    nw_path_monitor_set_update_handler(gPath, ^(nw_path_t p) { gNet = nw_path_get_status(p) != nw_path_status_unsatisfied; gWait = 0; if (gNet) soon(kSoon); }); nw_path_monitor_start(gPath);
}
static void end(void) {
    if (gLook) settle(); if (gPath) nw_path_monitor_cancel(gPath); gPath = nil;
    [gNext invalidate]; gNext = nil; [gLook invalidate]; gLook = nil; if (!gPlayer) { gCat = nil; return; }
    [gPlayer stop]; gPlayer = nil; AVAudioSession *s = AVAudioSession.sharedInstance; AVAudioSessionCategory c = gCat; AVAudioSessionMode m = gMode; AVAudioSessionCategoryOptions o = gOpt; gCat = nil; KTLog(@"STAY ended");
    if (!c || ![s.category isEqual:AVAudioSessionCategoryPlayback]) return;   // the app has picked another since
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ if (gLook) return; [s setActive:NO error:NULL]; [s setCategory:c mode:m options:o error:NULL]; });   // can take a moment, so not while the screen comes up; not at all when the app has left again
}
void KTAskNotifications(void (^done)(BOOL ok)) {
    [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge completionHandler:^(BOOL ok, NSError *e) { dispatch_async(dispatch_get_main_queue(), ^{ done(ok); }); }];
}
static void (*o_add)(id, SEL, UNNotificationRequest *, id);
static void n_add(id c, SEL s, UNNotificationRequest *r, id d) { if (KTOn(KTLogging)) KTLog(@"STAY notification state=%ld", (long)UIApplication.sharedApplication.applicationState); o_add(c, s, r, d); }   // counted for diagnosis, nothing of it is read
void KTInstallStay(void) {
    NSNotificationCenter *n = NSNotificationCenter.defaultCenter; NSOperationQueue *q = NSOperationQueue.mainQueue;
    [n addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *x) { begin(); }];
    [n addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification *x) { end(); }];
    [n addObserverForName:@"CarriageDidDisconnectNotification" object:nil queue:q usingBlock:^(NSNotification *x) { if (gLook) soon(kSoon); }];
    [n addObserverForName:AVAudioSessionInterruptionNotification object:nil queue:q usingBlock:^(NSNotification *x) { if (gLook && [x.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] == AVAudioSessionInterruptionTypeEnded) play(); }];
    [n addObserverForName:AVAudioSessionMediaServicesWereResetNotification object:nil queue:q usingBlock:^(NSNotification *x) { gPlayer = nil; if (gLook) play(); }];
    KTLog(@"STAY installed %d", KTHook("UNUserNotificationCenter", "addNotificationRequest:withCompletionHandler:", (IMP)n_add, (void **)&o_add));
}
