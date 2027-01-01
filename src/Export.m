// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "앱 데이터 내보내기": the files of this app, one by one, a folder as a zip, or all. The app has its databases open and closing a second handle to one would
// drop its locks, so everything is cloned first, which opens nothing, and only the clone is read. The clone is removed afterwards.
#import "Page.h"
#import <sys/clonefile.h>
#import <sys/stat.h>
static NSURL *work(void) { return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"kt-export"] isDirectory:YES]; }
static NSString *size(int64_t n) { return [NSByteCountFormatter stringFromByteCount:n countStyle:NSByteCountFormatterCountStyleFile]; }
static int64_t weigh(NSString *p) { int64_t n = 0; for (NSURL *u in [NSFileManager.defaultManager enumeratorAtURL:[NSURL fileURLWithPath:p] includingPropertiesForKeys:@[NSURLFileSizeKey] options:0 errorHandler:^BOOL(NSURL *x, NSError *e) { return YES; }]) { NSNumber *z; [u getResourceValue:&z forKey:NSURLFileSizeKey error:nil]; n += z.longLongValue; } return n; }
static BOOL gBusy;
static int clone(NSString *from, NSString *to) {   // gives how many files are missing. A folder that cannot be cloned as a whole is made anew and filled one by one
    if (!clonefile(from.fileSystemRepresentation, to.fileSystemRepresentation, CLONE_NOFOLLOW)) return 0; struct stat s; if (lstat(from.fileSystemRepresentation, &s)) return errno != ENOENT;   // gone meanwhile
    if (!S_ISDIR(s.st_mode)) return S_ISREG(s.st_mode) || S_ISLNK(s.st_mode); [NSFileManager.defaultManager removeItemAtPath:to error:nil]; if (mkdir(to.fileSystemRepresentation, 0755)) return 1; NSArray<NSString *> *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:from error:nil]; if (!all) return 1;
    int n = 0; for (NSString *x in all) @autoreleasepool { n += clone([from stringByAppendingPathComponent:x], [to stringByAppendingPathComponent:x]); } return n;
}
// Background: clone what is asked for into one new folder; a folder, or a database with its side files, becomes a zip.
static NSURL *prepare(NSArray<NSString *> *paths, NSString *name, NSString **why, int *missing) {
    NSFileManager *m = NSFileManager.defaultManager; NSURL *top = [work() URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES], *in = [top URLByAppendingPathComponent:name isDirectory:YES]; if (![m createDirectoryAtURL:in withIntermediateDirectories:YES attributes:nil error:nil]) { *why = @"임시 폴더를 생성하지 못했습니다"; return nil; }
    int gone = 0; for (NSString *p in paths) gone += clone(p, [in URLByAppendingPathComponent:p.lastPathComponent].path); *missing = gone;
    if (![m contentsOfDirectoryAtPath:in.path error:nil].count) { *why = @"파일을 복제하지 못했습니다"; return nil; } BOOL dir = NO; [m fileExistsAtPath:paths[0] isDirectory:&dir]; if (paths.count == 1 && !dir) return [in URLByAppendingPathComponent:paths[0].lastPathComponent];
    NSURL *zip = [top URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"zip"]]; __block BOOL made = NO; NSError *e = nil; [[NSFileCoordinator new] coordinateReadingItemAtURL:in options:NSFileCoordinatorReadingForUploading error:&e byAccessor:^(NSURL *u) { made = [m moveItemAtURL:u toURL:zip error:nil] || [m copyItemAtURL:u toURL:zip error:nil]; }];
    [m removeItemAtURL:in error:nil]; if (!made) *why = @"압축에 실패했습니다. 남은 저장 공간을 확인해 주세요"; return made ? zip : nil;
}
static void start(KTPage *p, NSArray<NSString *> *paths, NSString *name) {
    if (gBusy) { KTSay(@"다른 파일을 준비하는 중입니다"); return; } gBusy = YES; KTSay(@"파일을 준비하는 중입니다"); __weak KTPage *w = p; UIApplication *a = UIApplication.sharedApplication; __block UIBackgroundTaskIdentifier t = [a beginBackgroundTaskWithExpirationHandler:^{ [a endBackgroundTask:t]; t = UIBackgroundTaskInvalid; }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ NSString *why = nil; int gone = 0; NSURL *u = prepare(paths, name, &why, &gone); NSString *done = gone ? [NSString stringWithFormat:@"내보냈지만 복제하지 못한 항목 %d개가 빠져 있습니다", gone] : @"내보내기를 완료했습니다";
        dispatch_async(dispatch_get_main_queue(), ^{ gBusy = NO; if (t != UIBackgroundTaskInvalid) [a endBackgroundTask:t]; KTLog(@"EXPORT ready=%d missing=%d", u != nil, gone); if (!u) { [NSFileManager.defaultManager removeItemAtURL:work() error:nil]; KTSay(why); return; }
            KTPage *v = w; if (!v.view.window) { [NSFileManager.defaultManager removeItemAtURL:work() error:nil]; return; } KTSaveFile(v, u, work(), done); }); });
}
void KTExportFiles(UIViewController *p, NSArray<NSString *> *paths, NSString *name) { start((KTPage *)p, paths, name); }
static void ask(KTPage *p, NSArray<NSString *> *paths, NSString *name) {
    [p ask:@"내보내시겠습니까?" note:@"대화 내용이나 로그인 정보가 포함될 수 있으므로 타인과 공유하지 마세요." button:@"내보내기" then:^{ start(p, paths, name); }];
}
static KTPage *folder(NSString *path, NSString *title) {
    __block NSMutableDictionary<NSString *, NSNumber *> *known = [NSMutableDictionary dictionary]; __block __weak KTPage *me; NSString *mine = work().path;
    KTPage *page = [KTPage title:title build:^NSArray<KTSection *> *{
        NSFileManager *m = NSFileManager.defaultManager; NSArray<NSString *> *all = [[m contentsOfDirectoryAtPath:path error:nil] sortedArrayUsingSelector:@selector(localizedStandardCompare:)]; NSMutableArray *dirs = [NSMutableArray array], *files = [NSMutableArray array], *later = [NSMutableArray array];
        for (NSString *n in all) {
            NSString *f = [path stringByAppendingPathComponent:n]; if ([f isEqual:mine]) continue; NSDictionary *a = [m attributesOfItemAtPath:f error:nil];
            if ([a.fileType isEqual:NSFileTypeDirectory]) { KTItem *i = KTLink(@"folder", UIColor.systemBlueColor, n, known[f].longLongValue >= 0 && known[f] ? size(known[f].longLongValue) : @"용량 계산 중", ^{ return folder(f, n); }); if (!known[f]) [later addObject:f]; [dirs addObject:i]; }
            else if ([a.fileType isEqual:NSFileTypeRegular]) { KTItem *i = KTRow(n, [NSString stringWithFormat:@"%@ · %@", size((int64_t)a.fileSize), [NSDateFormatter localizedStringFromDate:a.fileModificationDate ?: NSDate.date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]]); i.tap = ^(KTPage *p) { NSMutableArray *g = [NSMutableArray arrayWithObject:f]; for (NSString *x in @[@"-wal", @"-shm"]) if ([m fileExistsAtPath:[f stringByAppendingString:x]]) [g addObject:[f stringByAppendingString:x]]; ask(p, g, n); }; [files addObject:i]; }
        }
        if (later.count) { NSArray *l = later.copy; for (NSString *f in l) known[f] = known[f] ?: @-1; dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ NSMutableDictionary *r = [NSMutableDictionary dictionary]; for (NSString *f in l) r[f] = @(weigh(f)); dispatch_async(dispatch_get_main_queue(), ^{ [known addEntriesFromDictionary:r]; [me again]; }); }); }
        KTItem *whole = KTRow(@"이 폴더 내보내기", @"하나의 압축 파일로 내보냅니다"); whole.tap = ^(KTPage *p) { NSMutableArray *g = [NSMutableArray array]; for (NSString *n in all) if (![[path stringByAppendingPathComponent:n] isEqual:mine]) [g addObject:[path stringByAppendingPathComponent:n]]; if (g.count) ask(p, g, title); };
        NSMutableArray *o = [NSMutableArray array]; if (dirs.count + files.count) [o addObject:KTGroup(nil, @[whole], nil)]; if (dirs.count) [o addObject:KTGroup(@"폴더", dirs, nil)]; if (files.count) [o addObject:KTGroup(@"파일", files, @"항목을 누르면 내보냅니다. 데이터베이스는 연관 파일까지 함께 묶어 내보냅니다.")];
        return o.count ? o : @[KTGroup(nil, @[KTRow(@"비어 있습니다", nil)], nil)]; }];
    me = page; return page;
}
UIViewController *KTMakeExport(void) {
    return [KTPage title:@"앱 데이터 내보내기" build:^{
        NSString *home = NSHomeDirectory(), *docs = [home stringByAppendingPathComponent:@"Documents"], *lib = [home stringByAppendingPathComponent:@"Library"];
        KTItem *all = KTRow(@"전체 내보내기", @"문서와 라이브러리를 하나의 압축 파일로 내보냅니다"); all.tap = ^(KTPage *p) { ask(p, @[docs, lib], @"KakaoTalk 데이터"); };
        KTItem *tweak = KTRow(@"트윅 데이터만 내보내기", @"트윅 설정 및 기록 파일"); tweak.tap = ^(KTPage *p) { ask(p, @[KTFolder()], @"NewTalk 데이터"); };
        return @[KTGroup(@"일괄 내보내기", @[all, tweak], @"복제본을 생성해 내보내므로 앱 원본 파일에는 영향을 주지 않습니다. 전체 내보내기는 데이터 양에 따라 시간이 걸리며 충분한 저장 공간이 필요합니다."),
            KTGroup(@"개별 선택", @[KTLink(@"doc", UIColor.systemBlueColor, @"문서", @"Documents", ^{ return folder(docs, @"문서"); }), KTLink(@"books.vertical", UIColor.systemBlueColor, @"라이브러리", @"Library", ^{ return folder(lib, @"라이브러리"); }), KTLink(@"clock", UIColor.systemBlueColor, @"임시 파일", @"tmp", ^{ return folder([NSTemporaryDirectory() stringByStandardizingPath], @"임시 파일"); })], @"파일을 조회하고 내보내는 기능만 제공하며, 원본을 수정하거나 삭제하지 않습니다.")]; }];
}
void KTInstallExport(void) { dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{ [NSFileManager.defaultManager removeItemAtURL:work() error:nil]; }); }
