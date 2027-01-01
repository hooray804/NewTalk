// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// The tweak's own small files, in Library/NewTalk. They are readable at any time: iOS may start the app early, before the phone is
// unlocked for the first time after a restart, when the usual settings (NSUserDefaults) come back empty and would later be written over.
// They can be encrypted, see Vault.m, which also keeps the ones with texts and pictures closed until then.
#import "KT.h"
static NSMutableDictionary *gAll; static dispatch_queue_t gWrite;
NSString *KTFolder(void) {
    static NSString *d; static dispatch_once_t t; dispatch_once(&t, ^{
        d = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"NewTalk"];
        [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:@{NSFileProtectionKey: NSFileProtectionNone} error:nil];
    });
    return d;
}
// settings.plist.old is as the settings were when the app last started: they decide what others get to see, so damage must not bring back the defaults.
static NSString *const kFile = @"settings.plist", *const kOld = @"settings.plist.old"; static _Atomic int gFound; static BOOL gLost;
static BOOL toFile(NSDictionary *now, NSString *f) { if (gFound == KTShut) return NO; NSData *d = [NSPropertyListSerialization dataWithPropertyList:now format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]; return d && KTWriteData(f, d); }   // never over what has not been read
static void save(NSDictionary *now) { dispatch_async(gWrite, ^{ toFile(now, kFile); }); }
static NSMutableDictionary *fromFile(void) {
    KTFound how, was = KTAbsent; NSDictionary *p = KTReadList(kFile, NSDictionary.class, &how), *o = how == KTBroken || how == KTAbsent ? KTReadList(kOld, NSDictionary.class, &was) : nil; gFound = how == KTShut || was == KTShut ? KTShut : KTThere;
    if (p) dispatch_async(gWrite, ^{ KTFound h; if (![KTReadList(kOld, NSDictionary.class, &h) isEqual:p]) toFile(p, kOld); });
    if (how == KTBroken && was != KTShut) { gLost = !o; KTDamaged(kFile, o ? @"설정: 앱을 마지막으로 시작했을 때의 설정으로 복구했습니다. 그 이후에 변경한 설정은 다시 확인해 주세요." : @"설정: 복구하지 못해 기본값으로 시작합니다. 읽음·입력 중 숨기기와 삭제된 메시지 유지는 활성화되어 있습니다."); }
    if (o) save(o); return [p ?: o mutableCopy] ?: [NSMutableDictionary dictionary];
}
static NSMutableDictionary *all(void) { static dispatch_once_t t; dispatch_once(&t, ^{ gWrite = dispatch_queue_create("kt.store", DISPATCH_QUEUE_SERIAL); gAll = fromFile(); }); return gAll; }
id KTGet(NSString *key) { NSMutableDictionary *a = all(); @synchronized (a) { return a[key]; } }
void KTPut(NSString *key, id value) { NSMutableDictionary *a = all(); @synchronized (a) { a[key] = value; save(a.copy); } }   // value: property list; nil removes it. Saved in the order of the changes
NSDictionary *KTAllSettings(void) { NSMutableDictionary *a = all(); @synchronized (a) { return a.copy; } }
void KTReplaceSettings(NSDictionary *d) { NSMutableDictionary *a = all(); @synchronized (a) { [a setDictionary:d]; save(a.copy); } }
BOOL KTStoreLost(void) { all(); BOOL was = gLost; gLost = NO; return was; }   // says so once
BOOL KTStoreSave(void) { __block BOOL ok; dispatch_sync(gWrite, ^{ ok = toFile(KTAllSettings(), kFile); }); return ok; }
BOOL KTStoreRewrite(void) { __block BOOL ok; dispatch_sync(gWrite, ^{ NSDictionary *d = KTAllSettings(); ok = toFile(d, kOld) && toFile(d, kFile); }); return ok; }
void KTStoreReload(void) {   // main thread
    NSMutableDictionary *a = all(), *n = fromFile(); @synchronized (a) { [a setDictionary:n]; } KTLoadSwitches(); KTLoadRooms(); KTMarksReload(); KTLockChanged(); KTEyeChanged(); KTRecount(); KTTabsChanged(); KTExtrasChanged(); KTTidyChanged();
}
