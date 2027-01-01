// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "사진·영상 촬영 정보 제거", the video part: a converted video still carries the place, date and phone of the original.
#import "KT.h"
#import "Movie.h"
#import <AVFoundation/AVFoundation.h>
BOOL KTCleanMovie(NSURL *file, BOOL keepPair, const char *from) {
    if (!file.isFileURL) return YES;
    NSString *how = @""; double t = NSProcessInfo.processInfo.systemUptime; int r = -1;
    @autoreleasepool { @try { r = KTStripMovie(file.path, keepPair, &how); } @catch (NSException *e) { how = @"exception"; } }
    if (KTOn(KTLogging)) KTLog(@"VIDEO %s %@ %.0f ms", from, how, (NSProcessInfo.processInfo.systemUptime - t) * 1000);
    return r >= 0;
}
// 1. The file of a video message right before it is uploaded: the app works out its path, then reads it for the checksum. Every way of making
// the video ends here (converted, sent as it is, sent again). Called from the patched code with a Swift String? and the message.
static void onUpload(uint64_t a, uint64_t b, void *msg) {
    if (!b || !msg || !KTOn(KTPhotoInfo)) return;
    static Class movie; static dispatch_once_t t; dispatch_once(&t, ^{ movie = objc_getClass("_TtC11TalkAppBase12MovieMessage"); });
    Class c = object_getClass((__bridge id)msg); while (c && c != movie) c = class_getSuperclass(c);
    if (!c) return;   // files are sent as they are; photos are cleaned where they are read
    @autoreleasepool {
        NSString *p = KTText(a, b); if (!p.length) return; if ([p hasPrefix:@"file:"]) p = [NSURL URLWithString:p].path; if (!p || ![NSFileManager.defaultManager fileExistsAtPath:p]) return;
        if (!KTCleanMovie([NSURL fileURLWithPath:p], NO, "upload")) KTInfoFailed(YES);
    }
}
// 2. Everything else the app converts (profile, posts): clean the finished file before the app hears that it is finished.
static void (*o_export)(id, SEL, void (^)(void));
static void n_export(AVAssetExportSession *self, SEL c, void (^done)(void)) {
    o_export(self, c, ^{ if (self.status == AVAssetExportSessionStatusCompleted && self.outputURL && KTOn(KTPhotoInfo) && !KTCleanMovie(self.outputURL, YES, "export")) KTInfoFailed(YES); if (done) done(); });
}
static void (*o_finish)(id, SEL, void (^)(void));
static void n_finish(AVAssetWriter *self, SEL c, void (^done)(void)) {
    o_finish(self, c, ^{ if (self.status == AVAssetWriterStatusCompleted && self.outputURL && KTOn(KTPhotoInfo) && !KTCleanMovie(self.outputURL, YES, "writer")) KTInfoFailed(YES); if (done) done(); });
}
static int swap(Class k, SEL s, IMP n, void **o) { Method m = class_getInstanceMethod(k, s); if (!m) return 0; *o = (void *)method_setImplementation(m, n); return 1; }
void KTInstallVideos(void) {
    for (int s = KTSiteUpload; s <= KTSiteUploadShare; s++) KTSetCallback(s, (void *)onUpload);
    int ok = swap(AVAssetExportSession.class, @selector(exportAsynchronouslyWithCompletionHandler:), (IMP)n_export, (void **)&o_export) + swap(AVAssetWriter.class, @selector(finishWritingWithCompletionHandler:), (IMP)n_finish, (void **)&o_finish);
    KTLog(@"VIDEO installed %d/2 message=%d", ok, objc_getClass("_TtC11TalkAppBase12MovieMessage") != nil);
}
