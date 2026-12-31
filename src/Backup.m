// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// One file with what the tweak keeps: settings (also of single rooms and tabs), the numbers of kept deleted messages, earlier texts of edited messages, and
// the times others read. It is not encrypted, so there is a warning first. KakaoTalk's own data (messages, pictures) and made-up conversations are not in it.
#import "KT.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
static NSString *const kKind = @"NewTalk backup";
static NSString *listed(NSArray<NSString *> *a) { return [a componentsJoinedByString:@", "]; }
static NSData *backup(NSArray<NSString *> **lacks) {   // any thread. lacks: what could not be read and is not in it
    NSMutableDictionary *set = [KTAllSettings() mutableCopy]; [set addEntriesFromDictionary:KTSwitchStates()]; NSData *gone = KTGoneOut(), *hidden = KTHiddenOut(), *reads = KTReadsOut(); NSDictionary *edits = KTEditsOut(); NSMutableArray *no = [NSMutableArray array]; if (!gone || !hidden) [no addObject:@"삭제되거나 가려진 메시지 표시"]; if (!edits) [no addObject:@"수정 기록"]; if (!reads) [no addObject:@"읽은 시각"]; *lacks = no;
    return [NSPropertyListSerialization dataWithPropertyList:@{@"kind": kKind, @"format": @1, @"version": KT_VERSION, @"made": NSDate.date, @"settings": set, @"deleted": gone ?: NSData.data, @"hidden": hidden ?: NSData.data, @"reads": reads ?: NSData.data, @"edits": edits ?: @{}} format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
}
static NSDictionary *contents(NSData *d) {   // nil = not one of ours, or damaged
    NSDictionary *p = d ? [NSPropertyListSerialization propertyListWithData:d options:NSPropertyListImmutable format:NULL error:NULL] : nil; if (![p isKindOfClass:NSDictionary.class] || ![p[@"kind"] isEqual:kKind]) return nil;
    return [p[@"format"] isEqual:@1] && [p[@"settings"] isKindOfClass:NSDictionary.class] && [p[@"deleted"] isKindOfClass:NSData.class] && [p[@"reads"] isKindOfClass:NSData.class] && [p[@"made"] isKindOfClass:NSDate.class] && [p[@"reads"] length] % 40 == 0 && [p[@"deleted"] length] % 8 == 0 && [p[@"edits"] isKindOfClass:NSDictionary.class] && (!p[@"hidden"] || ([p[@"hidden"] isKindOfClass:NSData.class] && [p[@"hidden"] length] % 16 == 0)) ? p : nil;   // "hidden" came later
}
// The records first: each kind is only added to, so a restore that was cut short can simply be done again. The settings come last and all at once.
static NSArray<NSString *> *records(NSDictionary *p) {   // any thread; what could not be saved
    NSMutableArray *no = [NSMutableArray array]; BOOL who = KTHiddenIn(p[@"hidden"]), gone = KTGoneIn(p[@"deleted"]) >= 0; if (!who || !gone) [no addObject:@"삭제되거나 가려진 메시지 표시"]; if (KTEditsIn(p[@"edits"]) < 0) [no addObject:@"수정 기록"]; if (KTReadsIn(p[@"reads"]) < 0) [no addObject:@"읽은 시각"]; return no;
}
static BOOL settings(NSDictionary *p) {   // main thread; they become those of the backup. Of the two times to keep the records the longer one stays, so that none of them goes
    KTSwapSettings(^{ int was = KTReadDays(); KTReplaceSettings(p[@"settings"]); int days = KTReadDays(); KTSetReadDays(was && days ? MAX(was, days) : 0); KTLoadSwitches(); KTLoadRooms(); });
    if (!KTOn(KTLogging)) KTDropLogs();
    KTLockChanged(); KTEyeChanged(); KTRecount(); KTRefreshMarks(); KTGoneChanged(); KTTabsChanged(); KTExtrasChanged(); KTTidyChanged(); BOOL ok = KTStoreSave(); KTLog(@"BACKUP restored settings=%d", ok); return ok;
}
static UIAlertController *note(NSString *t, NSString *m) { UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:m preferredStyle:UIAlertControllerStyleAlert]; [a addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:nil]]; return a; }
static void tell(NSString *t, NSString *m) { KTWhenQuiet(600, ^UIViewController *{ return note(t, m); }, ^{ KTSay(t); }); }   // wherever the user is by now
static BOOL closed(void) { if (!KTVaultState()) return NO; tell(@"트윅 데이터를 열 수 없습니다", @"암호화 키를 찾을 수 없습니다. 트윅 설정 상단의 안내에 따라 초기화한 뒤 다시 시도해 주세요."); return YES; }
static void restore(NSDictionary *p, int64_t size, void (^done)(void)) {
    if (!KTSpaceFor(size * 3)) { tell(@"저장 공간이 부족합니다", @"기기의 저장 공간을 확보한 뒤 다시 복원해 주세요. 변경된 내용은 없습니다."); return; } __block NSArray<NSString *> *no = nil;
    KTWork(@"복원", ^{ no = records(p); }, ^{
        if (!settings(p)) no = [@[@"설정"] arrayByAddingObjectsFromArray:no]; if (done) done(); KTLog(@"BACKUP not restored=%lu", (unsigned long)no.count);
        if (no.count) tell(@"일부만 복원했습니다", [NSString stringWithFormat:@"저장하지 못한 항목: %@\n\n저장 공간을 확인한 뒤 같은 파일로 다시 복원해 주세요. 이미 복원된 기록은 중복되지 않습니다.", listed(no)]); else tell(@"복원했습니다", @"앱을 재시작하면 모두 적용됩니다."); });
}
static BOOL covered(UIViewController *v) { UIViewController *p = v.presentedViewController; return ([p isKindOfClass:UISearchController.class] ? p.presentedViewController : p) != nil; }   // an open search field does not count
static void whenFree(UIViewController *v, int tries, dispatch_block_t f) {   // the file picker may still be closing
    if (!covered(v) || tries > 30) { f(); return; } dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ whenFree(v, tries + 1, f); });
}
@interface KTPicker : NSObject <UIDocumentPickerDelegate> @property (nonatomic, weak) UIViewController *from; @property (nonatomic) BOOL saving; @property (nonatomic, copy) void (^done)(void); @property (nonatomic, copy) NSString *said; @end
static KTPicker *gPicker; static NSURL *gFile;
@implementation KTPicker
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c { [self end]; }
- (void)end { if (gFile) [NSFileManager.defaultManager removeItemAtURL:gFile error:nil]; gFile = nil; gPicker = nil; }
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)u {
    UIViewController *v = self.from; void (^done)(void) = self.done; if (self.saving) { NSString *t = self.said; [self end]; KTSay(t); return; }
    [self end]; NSURL *f = u.firstObject; __block NSDictionary *p = nil; __block int64_t size = 0; if (!f) return;
    KTWork(@"백업 파일 확인", ^{
        BOOL in = [f startAccessingSecurityScopedResource]; NSData *d = [NSData dataWithContentsOfURL:f options:NSDataReadingMappedIfSafe error:nil]; size = (int64_t)d.length; p = contents(d); if (in) [f stopAccessingSecurityScopedResource];
        if ([f.URLByResolvingSymlinksInPath.path hasPrefix:[NSURL fileURLWithPath:NSTemporaryDirectory()].URLByResolvingSymlinksInPath.path]) [NSFileManager.defaultManager removeItemAtURL:f error:nil];   // the picker's copy
    }, ^{
        if (!v.viewIfLoaded.window) return; if (!p) { whenFree(v, 0, ^{ [v presentViewController:note(@"복원할 수 없습니다", @"트윅 백업 파일이 아니거나 파일이 손상되었습니다.") animated:YES completion:nil]; }); return; }
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"이 백업 파일로 복원하시겠습니까?" message:[NSString stringWithFormat:@"%@에 생성된 백업입니다.\n현재 설정은 백업 파일로 덮어쓰며, 삭제되거나 가려진 메시지 %lu건, 수정 기록 %lu건, 읽은 시각 %lu건은 기존 기록에 병합됩니다. 읽은 시각 보관 기간은 현재 설정과 백업 중 더 긴 쪽으로 유지됩니다.", [NSDateFormatter localizedStringFromDate:p[@"made"] dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle], (unsigned long)[p[@"deleted"] length] / 8, (unsigned long)[p[@"edits"] count], (unsigned long)[p[@"reads"] length] / 40] preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; [a addAction:[UIAlertAction actionWithTitle:@"복원" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { restore(p, size, done); }]];
        whenFree(v, 0, ^{ [v presentViewController:a animated:YES completion:nil]; }); });
}
@end
static void show(UIDocumentPickerViewController *c, UIViewController *v, BOOL saving, void (^done)(void)) { gPicker = [KTPicker new]; gPicker.from = v; gPicker.saving = saving; gPicker.done = done; c.delegate = gPicker; [v presentViewController:c animated:YES completion:nil]; }
void KTSaveFile(UIViewController *v, NSURL *u, NSURL *thenRemove, NSString *said) { show([[UIDocumentPickerViewController alloc] initForExportingURLs:@[u] asCopy:YES], v, YES, nil); gFile = thenRemove; gPicker.said = said; }
static void saveBackup(UIViewController *v) {
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd HHmm";
    NSURL *u = [KTCopyFolder() URLByAppendingPathComponent:[NSString stringWithFormat:@"NewTalk %@.ktbackup", [f stringFromDate:NSDate.date]]];
    __weak UIViewController *w = v; __block NSArray<NSString *> *lacks = nil; __block BOOL ok = NO; void (^drop)(void) = ^{ [NSFileManager.defaultManager removeItemAtURL:u.URLByDeletingLastPathComponent error:nil]; };
    if (!KTWork(@"백업", ^{ NSData *d = backup(&lacks); ok = d && KTSpaceFor((int64_t)d.length * 2) && [d writeToURL:u options:0 error:nil]; }, ^{
        if (!ok) { drop(); tell(@"백업을 만들지 못했습니다", @"기기의 저장 공간을 확인한 뒤 다시 시도해 주세요."); return; } UIViewController *s = w; if (!s.viewIfLoaded.window) { drop(); KTSay(@"화면을 벗어나 백업이 취소되었습니다"); return; }
        KTSaveFile(s, u, u.URLByDeletingLastPathComponent, lacks.count ? [NSString stringWithFormat:@"백업을 저장했지만 읽지 못한 항목은 제외되었습니다: %@", listed(lacks)] : @"백업을 저장했습니다"); })) drop();
}
void KTSaveBackup(UIViewController *v) {   // the warning comes before anything is written
    if (closed()) return; NSUInteger n = KTEditCount(); UIAlertController *a = [UIAlertController alertControllerWithTitle:@"백업 전 확인해 주세요" message:[NSString stringWithFormat:@"삭제되거나 가려진 메시지의 본문은 카카오톡에 저장되어 있어 백업에 포함되지 않습니다. 수정된 메시지의 이전 내용%@이 암호화되지 않은 상태로 저장되므로 타인과 공유하지 마세요.", n ? [NSString stringWithFormat:@"(%lu건)", (unsigned long)n] : @""] preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; [a addAction:[UIAlertAction actionWithTitle:@"저장" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { saveBackup(v); }]]; [v presentViewController:a animated:YES completion:nil];
}
void KTOpenBackup(UIViewController *v, void (^done)(void)) { if (closed()) return; show([[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeItem] asCopy:YES], v, NO, done); }
