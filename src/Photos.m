// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "사진·영상 촬영 정보 제거": every copy of a photo or video file the app reads from the library (or gets by drop and paste) is cleaned before the
// app sees it. The original in the library is never changed. Videos the app makes itself are in Videos.m.
#import "KT.h"
#import "Strip.h"
#import <Photos/Photos.h>
void KTInfoFailed(BOOL video) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static BOOL showing; if (showing) return;
        UIWindow *w = nil; for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *x in ((UIWindowScene *)s).windows) if (x.isKeyWindow) w = x;
        UIViewController *v = w.rootViewController; while (v.presentedViewController) v = v.presentedViewController; if (!v) return;
        NSString *k = video ? @"영상" : @"사진"; showing = YES;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:[k stringByAppendingString:@" 촬영 정보를 제거하지 못했습니다"] message:[NSString stringWithFormat:@"이 %@에는 위치나 촬영 정보가 남아 있을 수 있습니다.", k] preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { showing = NO; }]]; [v presentViewController:a animated:YES completion:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ showing = NO; });
    });
}
static NSData *clean(NSData *d, BOOL pair, const char *from) {
    if (!d.length) return d;
    NSString *how = @""; double t = NSProcessInfo.processInfo.systemUptime; NSData *o = nil;
    @autoreleasepool { @try { o = KTStripPhoto(d, pair, &how); } @catch (NSException *e) { how = @"exception"; } }
    KTLog(@"PHOTO %s %@ %lu->%lu KB %.0f ms", from, how, (unsigned long)d.length / 1024, (unsigned long)o.length / 1024, (NSProcessInfo.processInfo.systemUptime - t) * 1000);
    if (!o) { KTInfoFailed(NO); return d; }
    return o;
}
static dispatch_queue_t work(void) { static dispatch_queue_t q; static dispatch_once_t t; dispatch_once(&t, ^{ q = dispatch_queue_create("kt.photo", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0)); }); return q; }
static BOOL isPhoto(PHAssetResource *r) { switch (r.type) { case PHAssetResourceTypePhoto: case PHAssetResourceTypeFullSizePhoto: case PHAssetResourceTypeAlternatePhoto: case PHAssetResourceTypeAdjustmentBasePhoto: return YES; default: return NO; } }
static BOOL isVideo(PHAssetResource *r) { switch (r.type) { case PHAssetResourceTypeVideo: case PHAssetResourceTypeFullSizeVideo: case PHAssetResourceTypePairedVideo: case PHAssetResourceTypeFullSizePairedVideo: case PHAssetResourceTypeAdjustmentBasePairedVideo: case PHAssetResourceTypeAdjustmentBaseVideo: return YES; default: return NO; } }

// 1. Whole picture data.
typedef void (^DataDone)(NSData *, NSString *, CGImagePropertyOrientation, NSDictionary *);
static PHImageRequestID (*o_data)(id, SEL, PHAsset *, PHImageRequestOptions *, DataDone);
static PHImageRequestID n_data(id self, SEL c, PHAsset *a, PHImageRequestOptions *o, DataDone done) {
    if (!done || !KTOn(KTPhotoInfo)) return o_data(self, c, a, o, done);
    BOOL sync = o.synchronous;
    return o_data(self, c, a, o, ^(NSData *d, NSString *u, CGImagePropertyOrientation r, NSDictionary *i) {
        if (!d) { done(d, u, r, i); return; }
        if (sync || !NSThread.isMainThread) { done(clean(d, NO, "data"), u, r, i); return; }
        dispatch_async(work(), ^{ NSData *x = clean(d, NO, "data"); dispatch_async(dispatch_get_main_queue(), ^{ done(x, u, r, i); }); });   // the app expects this on the main thread
    });
}
// 2. The file behind a photo, in pieces: collect it, clean it, hand it over once.
static PHAssetResourceDataRequestID (*o_res)(id, SEL, PHAssetResource *, PHAssetResourceRequestOptions *, void (^)(NSData *), void (^)(NSError *));
// A video can be large, so it goes through a file instead of memory.
static PHAssetResourceDataRequestID movieRes(id self, SEL c, PHAssetResource *r, PHAssetResourceRequestOptions *o, void (^got)(NSData *), void (^done)(NSError *)) {
    NSURL *dir = KTCopyFolder(), *f = [dir URLByAppendingPathComponent:@"v.mov"]; FILE *out = fopen(f.fileSystemRepresentation, "w"); if (!out) { KTInfoFailed(YES); return o_res(self, c, r, o, got, done); }
    __block BOOL bad = NO;
    return o_res(self, c, r, o, ^(NSData *d) { [d enumerateByteRangesUsingBlock:^(const void *p, NSRange n, BOOL *stop) { if (fwrite(p, 1, n.length, out) != n.length) bad = YES; }]; }, ^(NSError *e) {
        if (fclose(out)) bad = YES;
        if (!e && bad) e = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteOutOfSpaceError userInfo:nil];
        if (!e) {
            if (!KTCleanMovie(f, YES, "resource")) KTInfoFailed(YES);
            FILE *in = fopen(f.fileSystemRepresentation, "r"); const size_t piece = 1 << 20;
            for (BOOL more = in != NULL; more;) @autoreleasepool { NSMutableData *d = [NSMutableData dataWithLength:piece]; size_t n = fread(d.mutableBytes, 1, piece, in); more = n == piece; d.length = n; if (n) got(d); }
            if (in) fclose(in); else e = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
        }
        [NSFileManager.defaultManager removeItemAtURL:dir error:nil]; if (done) done(e);
    });
}
static PHAssetResourceDataRequestID n_res(id self, SEL c, PHAssetResource *r, PHAssetResourceRequestOptions *o, void (^got)(NSData *), void (^done)(NSError *)) {
    if (!got || !KTOn(KTPhotoInfo) || !(isPhoto(r) || isVideo(r))) return o_res(self, c, r, o, got, done);
    if (isVideo(r)) return movieRes(self, c, r, o, got, done);
    NSMutableData *all = [NSMutableData data];
    return o_res(self, c, r, o, ^(NSData *d) { @synchronized (all) { [all appendData:d]; } }, ^(NSError *e) {
        if (!e) { NSData *whole; @synchronized (all) { whole = all.copy; } if (whole.length) got(clean(whole, YES, "resource")); }
        if (done) done(e);
    });
}
static BOOL cleanFile(NSURL *u, BOOL pair, const char *from) {
    NSData *d = [NSData dataWithContentsOfURL:u]; if (!d) return NO;
    NSData *o = clean(d, pair, from); return o == d || [o writeToURL:u options:NSDataWritingAtomic error:nil];
}
static void (*o_file)(id, SEL, PHAssetResource *, NSURL *, PHAssetResourceRequestOptions *, void (^)(NSError *));
static void n_file(id self, SEL c, PHAssetResource *r, NSURL *u, PHAssetResourceRequestOptions *o, void (^done)(NSError *)) {
    if (!KTOn(KTPhotoInfo) || !(isPhoto(r) || isVideo(r))) { o_file(self, c, r, u, o, done); return; }
    if (isVideo(r)) { o_file(self, c, r, u, o, ^(NSError *e) { if (!e && !KTCleanMovie(u, YES, "file")) KTInfoFailed(YES); if (done) done(e); }); return; }
    o_file(self, c, r, u, o, ^(NSError *e) { if (!e && !cleanFile(u, YES, "file")) KTInfoFailed(NO); if (done) done(e); });
}
// 3. A path straight into the library: give a cleaned copy instead.
NSURL *KTCopyFolder(void) {
    NSURL *dir = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:[@"kt-" stringByAppendingString:NSUUID.UUID.UUIDString] isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil]; return dir;
}
static NSURL *copyOf(NSURL *u, const char *from) {
    NSData *d = [NSData dataWithContentsOfURL:u]; if (!d) return u;
    NSData *o = clean(d, NO, from); if (o == d) return u;
    NSURL *f = [KTCopyFolder() URLByAppendingPathComponent:u.lastPathComponent]; if ([o writeToURL:f options:0 error:nil]) return f;
    [NSFileManager.defaultManager removeItemAtURL:f.URLByDeletingLastPathComponent error:nil]; KTInfoFailed(NO); return u;
}
static NSURL *(*o_url)(id, SEL);
static NSURL *n_url(id self, SEL c) {
    static const void *kCopy = &kCopy; NSURL *u = o_url(self, c); if (!u || !KTOn(KTPhotoInfo)) return u;
    @synchronized (self) { NSURL *f = objc_getAssociatedObject(self, kCopy); if (!f) { f = copyOf(u, "library file"); objc_setAssociatedObject(self, kCopy, f, OBJC_ASSOCIATION_RETAIN); } return f; }
}
// 4. Dropped or pasted pictures and videos.
static BOOL isImage(NSString *t) { static NSSet *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [NSSet setWithArray:@[@"public.image", @"public.jpeg", @"public.heic", @"public.heif", @"public.png", @"public.tiff", @"org.webmproject.webp"]]; }); return [s containsObject:t]; }
static BOOL isMovie(NSString *t) { static NSSet *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [NSSet setWithArray:@[@"public.movie", @"public.video", @"com.apple.quicktime-movie", @"public.mpeg-4", @"com.apple.m4v-video"]]; }); return [s containsObject:t]; }
static NSData *cleanMovieData(NSData *d) {
    NSURL *dir = KTCopyFolder(), *f = [dir URLByAppendingPathComponent:@"v.mov"]; NSData *o = nil;
    if ([d writeToURL:f options:0 error:nil] && KTCleanMovie(f, YES, "drop")) o = [NSData dataWithContentsOfURL:f];
    [NSFileManager.defaultManager removeItemAtURL:dir error:nil]; if (!o) KTInfoFailed(YES); return o ?: d;
}
static NSURL *movieCopy(NSURL *u) {   // the system deletes its own file afterwards; ours is deleted by the caller
    NSURL *dir = KTCopyFolder(), *f = [dir URLByAppendingPathComponent:u.lastPathComponent];   // on this file system a copy costs no space until it changes
    if ([NSFileManager.defaultManager copyItemAtURL:u toURL:f error:nil] && KTCleanMovie(f, YES, "drop file")) return f;
    [NSFileManager.defaultManager removeItemAtURL:dir error:nil]; KTInfoFailed(YES); return u;
}
static NSProgress *(*o_ldata)(id, SEL, NSString *, void (^)(NSData *, NSError *));
static NSProgress *n_ldata(id self, SEL c, NSString *t, void (^done)(NSData *, NSError *)) {
    if (!done || !KTOn(KTPhotoInfo) || !(isImage(t) || isMovie(t))) return o_ldata(self, c, t, done);
    if (isMovie(t)) return o_ldata(self, c, t, ^(NSData *d, NSError *e) { done(d ? cleanMovieData(d) : d, e); });
    return o_ldata(self, c, t, ^(NSData *d, NSError *e) { done(d ? clean(d, NO, "drop") : d, e); });
}
static NSProgress *(*o_lfile)(id, SEL, NSString *, void (^)(NSURL *, NSError *));
static NSProgress *n_lfile(id self, SEL c, NSString *t, void (^done)(NSURL *, NSError *)) {
    if (!done || !KTOn(KTPhotoInfo) || !(isImage(t) || isMovie(t))) return o_lfile(self, c, t, done);
    return o_lfile(self, c, t, ^(NSURL *u, NSError *e) { NSURL *f = !u ? u : isMovie(t) ? movieCopy(u) : copyOf(u, "drop file"); done(f, e); if (f != u) [NSFileManager.defaultManager removeItemAtURL:f.URLByDeletingLastPathComponent error:nil]; });
}
static int swap(const char *cls, SEL s, IMP n, void **o) { Method m = class_getInstanceMethod(objc_getClass(cls), s); if (!m) return 0; *o = (void *)method_setImplementation(m, n); return 1; }
static void sweep(double age) {   // cleaned copies made longer ago than this. The app may go on using one after it asked for it, so they are not removed at once
    NSString *tmp = NSTemporaryDirectory(); NSFileManager *m = NSFileManager.defaultManager; NSArray<NSString *> *old = [m contentsOfDirectoryAtPath:tmp error:nil];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{ for (NSString *f in old) if ([f hasPrefix:@"kt-"] && [[NSUUID alloc] initWithUUIDString:[f substringFromIndex:3]]) { NSString *p = [tmp stringByAppendingPathComponent:f]; if (!age || -[m attributesOfItemAtPath:p error:nil].fileCreationDate.timeIntervalSinceNow > age) [m removeItemAtPath:p error:nil]; } });
}
void KTInstallPhotos(void) {
    sweep(0); [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { sweep(86400); }];   // left from an earlier run, and in one that is kept awake for days
    int ok = swap("PHImageManager", @selector(requestImageDataAndOrientationForAsset:options:resultHandler:), (IMP)n_data, (void **)&o_data)
        + swap("PHAssetResourceManager", @selector(requestDataForAssetResource:options:dataReceivedHandler:completionHandler:), (IMP)n_res, (void **)&o_res)
        + swap("PHAssetResourceManager", @selector(writeDataForAssetResource:toFile:options:completionHandler:), (IMP)n_file, (void **)&o_file)
        + swap("PHContentEditingInput", @selector(fullSizeImageURL), (IMP)n_url, (void **)&o_url)
        + swap("NSItemProvider", @selector(loadDataRepresentationForTypeIdentifier:completionHandler:), (IMP)n_ldata, (void **)&o_ldata)
        + swap("NSItemProvider", @selector(loadFileRepresentationForTypeIdentifier:completionHandler:), (IMP)n_lfile, (void **)&o_lfile);
    Method base = class_getInstanceMethod(PHImageManager.class, @selector(requestImageDataAndOrientationForAsset:options:resultHandler:)), sub = class_getInstanceMethod(PHCachingImageManager.class, @selector(requestImageDataAndOrientationForAsset:options:resultHandler:));
    KTLog(@"PHOTO installed %d/6 caching=%d", ok, base == sub);
}
