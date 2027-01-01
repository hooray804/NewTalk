// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// What the files of the tweak have in common: a damaged one is put aside as "….bad" so that nothing is written over it (the newest of each, for 30 days),
// the user is told once, and long work on them is done beside the main thread, one at a time.
#import "KT.h"
#import <sys/time.h>
static NSString *place(NSString *n) { return [KTFolder() stringByAppendingPathComponent:n]; }
static NSArray<NSString *> *names(void) { return [NSFileManager.defaultManager contentsOfDirectoryAtPath:KTFolder() error:nil]; }
static NSDictionary *facts(NSString *n) { return [NSFileManager.defaultManager attributesOfItemAtPath:place(n) error:nil]; }
id KTReadList(NSString *name, Class kind, KTFound *how) {   // nil unless it is there and what it should be
    NSData *d = KTReadData(name, how); if (!d) return nil; id o = [NSPropertyListSerialization propertyListWithData:d options:NSPropertyListImmutable format:NULL error:NULL];
    if ([o isKindOfClass:kind]) return o; *how = KTBroken; return nil;
}

static NSMutableArray<NSString *> *gNews; static BOOL gAsking;   // main thread
static void tell(void) {
    if (gAsking || !gNews.count) return; gAsking = YES;
    KTWhenQuiet(60, ^UIViewController *{
        gAsking = NO; NSString *all = [gNews componentsJoinedByString:@"\n\n"]; [gNews removeAllObjects];
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"손상된 트윅 데이터를 발견했습니다" message:[all stringByAppendingString:@"\n\n카카오톡의 대화 내용에는 영향이 없습니다. 트윅 백업 파일이 있다면 복원할 수 있습니다."] preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:nil]]; return a;
    }, ^{ gAsking = NO; });   // else when the app comes to the front the next time
}
void KTDamaged(NSString *name, NSString *says) {   // any thread. name: to be put aside, nil = nothing. says: for the user, nil = not worth keeping either
    if (name && says) { NSString *bad = place([name stringByAppendingString:@".bad"]); if (!rename(place(name).fileSystemRepresentation, bad.fileSystemRepresentation)) utimes(bad.fileSystemRepresentation, NULL); } else if (name) unlink(place(name).fileSystemRepresentation);
    KTLog(@"FILES damaged: %@", name ?: @"mended"); if (says) dispatch_async(dispatch_get_main_queue(), ^{ if (!gNews) gNews = [NSMutableArray array]; [gNews addObject:says]; tell(); });
}
int64_t KTAsideSize(void) { int64_t n = 0; for (NSString *f in names()) if ([f hasSuffix:@".bad"]) n += (int64_t)facts(f).fileSize; return n; }
void KTDropAside(void) { for (NSString *f in names()) if ([f hasSuffix:@".bad"]) unlink(place(f).fileSystemRepresentation); }
static void sweep(void) {   // also what a file that is replaced in one step leaves when the app is closed in the middle
    for (NSString *f in names()) { double most = [f hasSuffix:@".bad"] ? 30 * 86400 : [f hasPrefix:@".dat.nosync"] ? 86400 : 0; if (most && -facts(f).fileModificationDate.timeIntervalSinceNow > most) unlink(place(f).fileSystemRepresentation); }
}
BOOL KTSpaceFor(int64_t bytes) { NSNumber *n = [NSFileManager.defaultManager attributesOfFileSystemForPath:KTFolder() error:nil][NSFileSystemFreeSize]; return !n || n.longLongValue > bytes + (32 << 20); }

static NSString *gDoing;   // main thread
NSString *KTDoing(void) { return gDoing; }
BOOL KTWork(NSString *what, dispatch_block_t work, dispatch_block_t then) {   // main thread; `then` comes back to it. NO = something else is still going on, and the user is told
    if (gDoing) { KTSay([gDoing stringByAppendingString:@" 중입니다. 잠시 후 다시 시도해 주세요"]); return NO; } gDoing = what;
    UIApplication *a = UIApplication.sharedApplication; __block UIBackgroundTaskIdentifier t = [a beginBackgroundTaskWithExpirationHandler:^{ [a endBackgroundTask:t]; t = UIBackgroundTaskInvalid; }]; __block BOOL over = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (!over) KTSay([what stringByAppendingString:@" 중입니다"]); });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ @autoreleasepool { work(); } dispatch_async(dispatch_get_main_queue(), ^{ over = YES; gDoing = nil; then(); if (t != UIBackgroundTaskInvalid) [a endBackgroundTask:t]; t = UIBackgroundTaskInvalid; }); }); return YES;
}
void KTInstallFiles(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ sweep(); });
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { tell(); }];
}
