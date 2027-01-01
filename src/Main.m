// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

#import "KT.h"
// Documents/kt.log of this launch and kt-prev.log of the one before, only while "진단 기록 저장" is on.
static FILE *gLog; static BOOL gMoved; static dispatch_queue_t gQ;   // all but gQ are used on gQ only
static NSString *path(NSString *name) { static NSString *d; if (!d) d = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject; return [d stringByAppendingPathComponent:name]; }
static void writeLine(NSString *s, double at) {
    if (!gLog) {
        if (!gMoved) { rename(path(@"kt.log").fileSystemRepresentation, path(@"kt-prev.log").fileSystemRepresentation); gMoved = YES; }
        gLog = fopen(path(@"kt.log").fileSystemRepresentation, "a"); if (!gLog) return;   // not before the first unlock; tried again with the next line
    }
    fprintf(gLog, "%.3f %s\n", at, s.UTF8String); fflush(gLog);
}
void KTLog(NSString *fmt, ...) {
    if (!KTOn(KTLogging)) return;
    va_list a; va_start(a, fmt); NSString *s = [[NSString alloc] initWithFormat:fmt arguments:a]; va_end(a); double at = CFAbsoluteTimeGetCurrent();
    dispatch_async(gQ, ^{ writeLine(s, at); });
}
NSArray<NSString *> *KTLogFiles(void) { NSMutableArray *a = [NSMutableArray array]; for (NSString *n in @[@"kt.log", @"kt-prev.log"]) { NSString *p = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:n]; if ([NSFileManager.defaultManager fileExistsAtPath:p]) [a addObject:p]; } return a; }
void KTDropLogs(void) {   // the log was switched off: leave nothing behind
    dispatch_async(gQ, ^{ if (gLog) fclose(gLog); gLog = NULL; gMoved = NO; for (NSString *n in @[@"kt.log", @"kt-prev.log"]) unlink(path(n).fileSystemRepresentation); });
}
NSString *KTClass(id o) { return o ? NSStringFromClass(object_getClass(o)) : @"nil"; }
__attribute__((constructor)) static void start(void) { @autoreleasepool {
    double t = CFAbsoluteTimeGetCurrent();
    gQ = dispatch_queue_create("kt.log", DISPATCH_QUEUE_SERIAL);
    KTLoadSwitches();   // first: everything below asks them, the log too
    KTLoadRooms();
    if (!KTOn(KTLogging)) KTDropLogs();
    KTLog(@"LOADED NewTalk %@", KT_VERSION);
    KTInstallRestart();
    KTInstallFiles();
    KTInstallUsage();
    KTInstallSwitches();
    KTInstallVault();
    KTInstallKeychain();
    KTInstallGroup();
    KTInstallSiri();
    KTInstallQuiet();
    KTInstallAds();
    KTInstallWebAds();
    KTInstallCollapse();
    KTInstallFeed();
    KTInstallGames();
    KTInstallBrowser();
    KTInstallSettings();
    KTInstallSendRead();
    KTInstallHistory();
    KTInstallMarks();
    KTInstallJoined();
    KTInstallBlank();
    KTInstallCounts();
    KTInstallPhotos();
    KTInstallVideos();
    KTInstallProfile();
    KTInstallFriend();
    KTInstallTypers();
    KTInstallTidy();
    KTInstallMore();
    KTInstallGone();
    KTInstallUnread();
    KTInstallExtras();
    KTInstallStay();
    KTInstallRooms();
    KTInstallReads();
    KTInstallView();
    KTInstallProbe();
    KTInstallOptions();
    KTInstallSign();
    KTInstallGate();
    KTInstallExport();
    KTInstallCollect();
    KTInstallTabs();
    KTLog(@"READY in %.0f ms", (CFAbsoluteTimeGetCurrent() - t) * 1000);
}}
