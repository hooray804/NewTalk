// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Open chats: a message the host or a co-host hid ("가리기") stays, if the user wants that, with "가려짐" beside it. The app is told to hide by a notice, and
// the author of that notice is who hid it. What is hidden by law or by the app's own filter comes another way and is left alone.
// The message itself is kept as a deleted one is (Marks.m); here is only who hid it.
#import "KT.h"
// Library/NewTalk/hidden.ids: 16 bytes per message, its number and that of the person (0 = not known).
static NSString *const kFile = @"hidden.ids";
static NSMutableDictionary<NSNumber *, NSNumber *> *gBy; static BOOL gBlind, gWaiting;   // guarded by @synchronized(gBy). gBlind: the file could not be read yet
static NSData *packed(void) { NSMutableData *d = [NSMutableData dataWithCapacity:gBy.count * 16]; for (NSNumber *n in gBy) { int64_t v[2] = {n.longLongValue, gBy[n].longLongValue}; [d appendBytes:v length:16]; } return d; }
static BOOL addFrom(NSData *d) { BOOL new = NO; const char *p = d.bytes; for (NSUInteger i = 0; i + 16 <= d.length; i += 16) { int64_t v[2]; memcpy(v, p + i, 16); if (v[0] > 0 && !gBy[@(v[0])]) { gBy[@(v[0])] = @(v[1]); new = YES; } } return new; }
static BOOL see(void) {
    if (!gBlind) return YES; KTFound how; NSData *d = KTReadData(kFile, &how); if (how == KTShut) return NO;
    if (how == KTBroken) KTDamaged(kFile, @"가려진 메시지 표시: 복구하지 못해 새로 기록합니다. 유지된 메시지는 그대로 있지만 '가려짐' 대신 '삭제됨'으로 표시됩니다."); addFrom(d); gBlind = NO; return YES;
}
static BOOL save(void) { return see() && KTWriteData(kFile, packed()); }   // never over what has not been read
static void soon(void) {   // many can be hidden at once: written together. Without a delay: a notice can arrive in the background, where the app is soon put to sleep
    if (gWaiting) return; gWaiting = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ @synchronized (gBy) { gWaiting = NO; if (!save()) KTLog(@"HIDDEN not saved"); } });
}
void KTHiddenReload(void) { @synchronized (gBy) { BOOL more = gBy.count > 0; gBlind = YES; if (see() && more) soon(); } }
BOOL KTHiddenRewrite(void) { @synchronized (gBy) { return !gBy.count && !gBlind && access([KTFolder() stringByAppendingPathComponent:kFile].fileSystemRepresentation, F_OK) ? YES : save(); } }
BOOL KTHiddenBy(int64_t log, int64_t *who) { @synchronized (gBy) { NSNumber *n = gBy[@(log)]; *who = n.longLongValue; return n != nil; } }
void KTForgetHidden(NSArray<NSNumber *> *logs) { @synchronized (gBy) { see(); NSUInteger was = gBy.count; [gBy removeObjectsForKeys:logs]; if (gBy.count != was) soon(); } }
NSUInteger KTHiddenCount(void) { @synchronized (gBy) { return gBy.count; } }
NSData *KTHiddenOut(void) { @synchronized (gBy) { return see() ? packed() : nil; } }
BOOL KTHiddenIn(NSData *d) { @synchronized (gBy) { return addFrom(d) ? save() : YES; } }
// How many messages were kept since the app was started. The same one can be asked about again, when the app fetches the notice once more: counted once.
static NSMutableSet<NSNumber *> *gSeen[2];
static void counted(BOOL hidden, int64_t log) { @synchronized (gBy) { [gSeen[hidden] addObject:@(log)]; } }
NSUInteger KTKeptNow(BOOL hidden) { @synchronized (gBy) { return gSeen[hidden].count; } }
// Called from the patched code, on any thread. 1 = it stays, also when I hid it myself as the host.
static int onHidden(int64_t log, void *notice) {
    @autoreleasepool {
        int64_t who = KTAuthorOf(notice); if (log <= 0) return 0; counted(YES, log);
        @synchronized (gBy) { if (!gBy[@(log)]) { gBy[@(log)] = @(who); soon(); } } KTLog(@"HIDDEN kept, known who=%d", who > 0); KTKeepGone(log); return 1;
    }
}
static int onDeleted(int64_t log, void *notice, uint64_t byHost) { if (byHost & 1) return onHidden(log, notice); if (!KTOn(KTKeepDeleted)) return 0; @autoreleasepool { counted(NO, log); KTKeepGone(log); } return 1; }
void KTInstallHidden(void) {
    gBy = [NSMutableDictionary dictionary]; gSeen[0] = [NSMutableSet set]; gSeen[1] = [NSMutableSet set]; KTHiddenReload(); KTSetCallback(KTSiteDeleted, (void *)onDeleted); KTSetCallback(KTSiteHidden, (void *)onHidden); KTSetCallback(KTSiteHiddenMany, (void *)onHidden);
    KTLog(@"HIDDEN installed, %lu so far", (unsigned long)gBy.count);
}
