// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Earlier text of an edited message. The app already keeps some of it with the message (the first text and the one before the last edit); this decodes and shows it.
// The ones in between are kept here as well, from the first edit seen on: these texts, and nothing else of a message, are in Library/NewTalk/edits.plist. They are never logged.
#import "Page.h"
#import "Offsets.h"
#import <dlfcn.h>
typedef struct { void *index, *revisions, *entries; } History;
typedef struct { uint64_t text[2]; int32_t revision; uint8_t noRevision; } Entry;   // 24 bytes in the array
_Static_assert(sizeof(Entry) == 24, "entry size");
// ChatMessage's own history decoder. Swift method: self in x20; returns three owned references.
typedef History (*DecodeFn)(__attribute__((swift_context)) void *self) __attribute__((swiftcall));
typedef void *(*BridgeFn)(uint64_t, uint64_t) __attribute__((swiftcall));
static BridgeFn gBridge; static void (*gRelease)(void *); static BOOL gReady, gStopped; static NSString *gProbe;
static int gProven;   // this run: 1 = the decoder works here, 2 = so does reading its entries

// If the app dies inside the first decodes, the probe file stays behind and the feature stays off until it is switched off and on again.
static void probe(BOOL on) { if (on) [KT_VERSION writeToFile:gProbe atomically:NO encoding:NSUTF8StringEncoding error:nil]; else unlink(gProbe.fileSystemRepresentation); }
NSString *KTText(uint64_t a, uint64_t b) { return gBridge && b ? CFBridgingRelease(gBridge(a, b)) : nil; }
BOOL KTHistoryStopped(void) { return gStopped; }
void KTHistoryAgain(void) { if (!gStopped) return; probe(NO); gStopped = NO; gReady = YES; }
// The texts kept here: number of the message -> [[text, when it was replaced (0 = not known)], ...], oldest first.
static NSString *const kFile = @"edits.plist";   // every message, never cut short
static NSMutableDictionary<NSString *, NSArray<NSArray *> *> *gPast; static BOOL gDirty;   // guarded by @synchronized(kFile); the arrays in it are never changed in place
static NSMutableDictionary *checked(id o) {   // only what has the right form, of a file or a backup
    NSMutableDictionary *m = [NSMutableDictionary dictionary]; if (![o isKindOfClass:NSDictionary.class]) return m;
    for (id k in o) { NSMutableArray *a = [NSMutableArray array]; id v = o[k]; if (![k isKindOfClass:NSString.class] || [k longLongValue] <= 0 || ![v isKindOfClass:NSArray.class]) continue; for (id e in v) if ([e isKindOfClass:NSArray.class] && [e count] == 2 && [e[0] isKindOfClass:NSString.class] && [e[1] isKindOfClass:NSNumber.class]) [a addObject:e]; if (a.count) m[k] = a; }
    return m;
}
static NSMutableDictionary *past(void) {   // nil = there, but it cannot be opened now
    if (gPast) return gPast; KTFound how; id o = KTReadList(kFile, NSDictionary.class, &how); if (how == KTShut) return nil;
    if (how == KTBroken) KTDamaged(kFile, @"수정 기록: 복구하지 못해 새로 기록합니다. 카카오톡 자체에 보관된 최초 내용과 직전 내용은 계속 볼 수 있습니다."); return gPast = checked(o);
}
static dispatch_queue_t line(void) { static dispatch_queue_t q; static dispatch_once_t once; dispatch_once(&once, ^{ q = dispatch_queue_create("NewTalk.edits", dispatch_queue_attr_make_with_qos_class(NULL, QOS_CLASS_UTILITY, 0)); }); return q; }
static BOOL save(void) {   // on line(). A copy is written, so that the screen never waits for a long list
    NSDictionary *now; @synchronized (kFile) { gDirty = NO; if (!gPast) return access([KTFolder() stringByAppendingPathComponent:kFile].fileSystemRepresentation, F_OK) != 0; now = gPast.copy; }
    NSData *d = [NSPropertyListSerialization dataWithPropertyList:now format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]; return d && KTWriteData(kFile, d);
}
static void soon(void) { if (gDirty) return; gDirty = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), line(), ^{ if (!save()) KTLog(@"HISTORY not saved"); }); }   // inside @synchronized(kFile)
BOOL KTEditsRewrite(void) { __block BOOL ok; @synchronized (kFile) { past(); } dispatch_sync(line(), ^{ ok = save(); }); return ok; }
static void keep(int64_t log, NSArray<NSArray *> *a) {   // inside @synchronized(kFile)
    NSMutableDictionary *p = past(); if (!p) return; p[@(log).stringValue] = a; soon();
}
void KTEdited(void *msg, NSString *now) {
    int64_t log = KTLogID(msg); SEL s = sel_registerName("messageTextForTransmission"); id m = (__bridge id)msg; if (log <= 0 || !now.length || ![m respondsToSelector:s]) return;
    NSString *was = ((id (*)(id, SEL))objc_msgSend)(m, s); if (![was isKindOfClass:NSString.class] || !was.length || [was isEqual:now]) return;
    @synchronized (kFile) { NSArray *a = past()[@(log).stringValue] ?: @[]; if ([a.lastObject[0] isEqual:was] && [a.lastObject[1] doubleValue] > 0) return; if ([a.lastObject[0] isEqual:was]) a = [a subarrayWithRange:NSMakeRange(0, a.count - 1)]; keep(log, [a arrayByAddingObject:@[was.copy, @(CFAbsoluteTimeGetCurrent())]]); }
    KTLog(@"HISTORY kept one more");
}
void KTForgetEdit(int64_t log) { if (log <= 0) return; @synchronized (kFile) { NSString *k = @(log).stringValue; if (!past()[k]) return; [gPast removeObjectForKey:k]; soon(); } }
void KTForgetEdits(void) { @synchronized (kFile) { gPast = [NSMutableDictionary dictionary]; soon(); } unlink([KTFolder() stringByAppendingPathComponent:[kFile stringByAppendingString:@".bad"]].fileSystemRepresentation); }
NSUInteger KTEditCount(void) { @synchronized (kFile) { return past().count; } }
// For a backup. Two lists of one message become one in the order of time. A text without a time stands before the next one that has one.
static NSArray<NSArray *> *merged(NSArray<NSArray *> *a, NSArray<NSArray *> *b) {
    if (!a.count || [a isEqual:b]) return b; NSMutableArray<NSArray *> *o = [NSMutableArray array];   // [entry, its place in time]
    NSUInteger (^find)(NSArray *, NSArray *, BOOL) = ^(NSArray *in, NSArray *e, BOOL timed) { return [in indexOfObjectPassingTest:^BOOL(NSArray *x, NSUInteger n, BOOL *stop) { double at = [x[1] doubleValue]; return [x[0] isEqual:e[0]] && (timed ? at > 0 : at <= 0); }]; };
    for (NSArray<NSArray *> *l in @[a, b]) {
        NSArray *other = l == a ? b : a; double next = INFINITY;
        for (NSUInteger i = l.count; i-- > 0;) {
            NSArray *e = l[i]; double at = [e[1] doubleValue]; if (at > 0) next = at; NSUInteger same = NSNotFound; for (NSUInteger k = 0; k < o.count; k++) if ([o[k][0] isEqual:e]) same = k;
            if (same != NSNotFound) { if (at <= 0 && next < [o[same][1] doubleValue]) o[same] = @[e, @(next)]; continue; }
            if (at <= 0 && find(l, e, YES) == NSNotFound && find(other, e, YES) != NSNotFound) continue;   // the other list knows when that was
            [o insertObject:@[e, @(next)] atIndex:0];
        } }
    [o sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *x, NSArray *y) { return [x[1] compare:y[1]] ?: [@([x[0][1] doubleValue] > 0) compare:@([y[0][1] doubleValue] > 0)]; }];
    NSMutableArray *r = [NSMutableArray array]; for (NSArray *x in o) [r addObject:x[0]]; return r;
}
NSDictionary *KTEditsOut(void) { @synchronized (kFile) { return past().copy; } }   // nil = cannot be read now
int64_t KTEditsIn(NSDictionary *d) {   // adds what is not here yet; -1 = could not be saved
    NSDictionary<NSString *, NSArray *> *new = checked(d); int64_t n = 0; if (!new.count) return 0;
    for (NSString *k in new) @autoreleasepool { @synchronized (kFile) { NSMutableDictionary *p = past(); if (!p) return -1; NSArray *m = merged(p[k], new[k]); if (![m isEqual:p[k]]) { p[k] = m; n++; } } }   // one at a time: the screen asks for them too
    return !n || KTEditsRewrite() ? n : -1;
}
static NSArray<NSArray *> *fromApp(void *msg) {   // [[revision, text], ...], oldest first
    if (!gReady) return nil;
    BOOL first = !gProven; if (first) probe(YES);
    History h = ((DecodeFn)((uintptr_t)KTAppHeader() + OFF_EDIT_HISTORY))(msg);
    NSMutableArray *all = [NSMutableArray array]; int64_t n = h.entries ? *(int64_t *)((char *)h.entries + 16) : 0;
    if (n > 0 && gProven < 2 && !first) { first = YES; probe(YES); }
    if (n > 0 && n <= 16) for (int64_t i = 0; i < n; i++) {
        Entry *e = (Entry *)((char *)h.entries + 32) + i;
        NSString *s = CFBridgingRelease(gBridge(e->text[0], e->text[1]));
        if (s.length) [all addObject:@[@(e->noRevision ? 0 : e->revision), s.copy]];
    }
    gRelease(h.index); gRelease(h.revisions); gRelease(h.entries);
    if (first) { probe(NO); gProven = n > 0 ? 2 : 1; KTLog(@"HISTORY decoded entries=%lld", n); }
    [all sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }]; return all;
}
// What the app has and what is kept here, as one list. The app's first text goes first, its other one last, unless they are here already.
static NSArray<NSArray *> *joined(NSArray<NSArray *> *app, NSArray<NSArray *> *own) {
    NSMutableArray *o = [NSMutableArray arrayWithArray:own ?: @[]]; BOOL (^has)(NSString *) = ^BOOL(NSString *t) { for (NSArray *e in o) if ([e[0] isEqual:t]) return YES; return NO; };
    for (NSArray *e in app) if (!has(e[1])) { if ([e[0] intValue] == 0) [o insertObject:@[e[1], @0] atIndex:0]; else [o addObject:@[e[1], @0]]; } return o;
}
NSArray<NSArray *> *KTHistory(void *msg) {   // main thread; msg must be a TalkAppBase.ChatMessage. [[title, text], ...], oldest first
    if (!msg || !KTOn(KTShowEdits)) return nil; NSArray *app = fromApp(msg), *all; int64_t log = KTLogID(msg);
    @synchronized (kFile) { NSArray *own = log > 0 ? past()[@(log).stringValue] : nil; if (!app.count && !own.count) return nil; all = joined(app, own); if (log > 0 && all.count > own.count) keep(log, all); }
    static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.dateStyle = NSDateFormatterMediumStyle; f.timeStyle = NSDateFormatterShortStyle; f.doesRelativeDateFormatting = YES; }
    NSMutableArray *out = [NSMutableArray array]; NSUInteger n = all.count; BOOL start = [app.firstObject[0] intValue] == 0 && app.count;   // is the first one really the first?
    for (NSUInteger i = 0; i < n; i++) { double at = [all[i][1] doubleValue]; NSString *t = i == 0 && (start || n > 1) ? @"최초 내용" : i == n - 1 ? @"직전 내용" : [NSString stringWithFormat:@"%lu번째 내용", (unsigned long)i + 1];
        [out addObject:@[at ? [t stringByAppendingFormat:@" · %@에 수정됨", [f stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:at]]] : t, all[i][0]]]; }
    return out;
}
void KTShowHistory(UIView *from, NSArray<NSArray *> *h) {
    UIViewController *v = from.window.rootViewController; while (v.presentedViewController && !v.presentedViewController.isBeingDismissed) v = v.presentedViewController;
    if (!v || !h.count) return;
    KTPage *p = [KTPage title:@"수정 전 내용" build:^{
        NSMutableArray *g = [NSMutableArray array]; for (NSArray<NSString *> *e in h) { KTItem *i = KTRow(e[1], nil); i.whole = YES; i.tap = ^(KTPage *x) { UIPasteboard.generalPasteboard.string = e[1]; KTSay(@"복사되었습니다"); }; [g addObject:KTGroup(e[0], @[i], e == h.lastObject ? @"항목을 누르면 내용이 복사됩니다." : nil)]; }
        return g; }];
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:p]; n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent]; n.sheetPresentationController.prefersGrabberVisible = YES;
    [v presentViewController:n animated:YES completion:nil];
}
void KTInstallHistory(void) {
    gProbe = [KTFolder() stringByAppendingPathComponent:@"history-probe"];
    BOOL died = [[NSString stringWithContentsOfFile:gProbe encoding:NSUTF8StringEncoding error:nil] isEqualToString:KT_VERSION];
    gBridge = (BridgeFn)dlsym(RTLD_DEFAULT, "$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF"); gRelease = dlsym(RTLD_DEFAULT, "swift_release");
    BOOL can = KTSitesReady() && gBridge && gRelease; gReady = can && !died; gStopped = can && died;
    dispatch_async(line(), ^{ @synchronized (kFile) { past(); } });   // read now, not when the first room opens
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { dispatch_async(line(), ^{ BOOL now; @synchronized (kFile) { now = gDirty; } if (now) save(); }); }];   // the app may never come back
    KTLog(@"HISTORY installed ready=%d bridge=%d release=%d died=%d", gReady, gBridge != NULL, gRelease != NULL, died);
}
