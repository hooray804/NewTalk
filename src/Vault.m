// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "트윅 데이터 암호화": the tweak's own files, encrypted on this phone. AES-256 (CBC) and then HMAC-SHA256 over all of it, with a random key of 64 bytes that
// stays in this phone's keychain and in no backup. A sealed file says so itself: "KTE1", 16 bytes of start value, the data, 32 bytes of check. Plain files are
// read as well, so switching on or off can be interrupted. The database of read times uses the app's own SQLCipher with a part of the same key (Reads.m).
#import "KT.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonCrypto.h>
#import <stdatomic.h>
static _Atomic int gOn = -1; static NSData *gKey; static OSStatus gWhy;   // key: under @synchronized(NSProcessInfo)
static NSString *path(NSString *n) { return [KTFolder() stringByAppendingPathComponent:n]; }
BOOL KTEncrypting(void) { if (gOn < 0) gOn = access(path(@"encrypted").fileSystemRepresentation, F_OK) == 0; return gOn; }
static NSDictionary *item(void) { return @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword, (__bridge id)kSecAttrService: @"NewTalk", (__bridge id)kSecAttrAccount: @"data key"}; }
static NSData *key(BOOL make) {
    @synchronized (NSProcessInfo.processInfo) {
        if (gKey) return gKey; NSMutableDictionary *q = [item() mutableCopy]; q[(__bridge id)kSecReturnData] = @YES; CFTypeRef r = NULL; gWhy = SecItemCopyMatching((__bridge CFDictionaryRef)q, &r); NSData *d = CFBridgingRelease(r);
        if (gWhy == errSecSuccess && d.length == 64) return gKey = d; if (!make || gWhy != errSecItemNotFound) return nil;
        NSMutableData *n = [NSMutableData dataWithLength:64]; if (SecRandomCopyBytes(kSecRandomDefault, 64, n.mutableBytes)) return nil;
        q = [item() mutableCopy]; q[(__bridge id)kSecValueData] = n; q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly; gWhy = SecItemAdd((__bridge CFDictionaryRef)q, NULL); return gWhy == errSecSuccess ? gKey = n.copy : nil;
    }
}
int KTVaultState(void) { if (!KTEncrypting() || key(NO)) return 0; return gWhy == errSecItemNotFound ? 2 : 1; }   // 0 = fine, 1 = the phone has not been unlocked yet, 2 = the key is gone
NSString *KTVaultKeyForReads(void) { NSData *k = key(NO); if (!k) return nil; uint8_t d[32]; CCHmac(kCCHmacAlgSHA256, k.bytes, 64, "reads.db", 8, d); NSMutableString *s = [NSMutableString new]; for (int i = 0; i < 32; i++) [s appendFormat:@"%02x", d[i]]; return s; }
static NSData *seal(NSData *d) {
    NSData *k = key(NO); if (!k || !d) return nil; NSMutableData *o = [NSMutableData dataWithBytes:"KTE1" length:4]; uint8_t iv[16]; if (SecRandomCopyBytes(kSecRandomDefault, 16, iv)) return nil; [o appendBytes:iv length:16];
    size_t n = 0; NSMutableData *c = [NSMutableData dataWithLength:d.length + 16]; if (CCCrypt(kCCEncrypt, kCCAlgorithmAES, kCCOptionPKCS7Padding, k.bytes, 32, iv, d.bytes, d.length, c.mutableBytes, c.length, &n) != kCCSuccess) return nil; c.length = n; [o appendData:c];
    uint8_t m[32]; CCHmac(kCCHmacAlgSHA256, (const uint8_t *)k.bytes + 32, 32, o.bytes, o.length, m); [o appendBytes:m length:32]; return o;
}
static NSData *unseal(NSData *d) {   // plain data comes back as it is; nil = no key, or damaged
    if (d.length < 4 || memcmp(d.bytes, "KTE1", 4)) return d; NSData *k = key(NO); if (!k || d.length < 4 + 16 + 16 + 32) return nil; const uint8_t *p = d.bytes; size_t n = d.length - 32;
    uint8_t m[32], x = 0; CCHmac(kCCHmacAlgSHA256, (const uint8_t *)k.bytes + 32, 32, p, n, m); for (int i = 0; i < 32; i++) x |= m[i] ^ p[n + i]; if (x) { KTLog(@"VAULT a file was changed"); return nil; }
    size_t z = 0; NSMutableData *o = [NSMutableData dataWithLength:n]; if (CCCrypt(kCCDecrypt, kCCAlgorithmAES, kCCOptionPKCS7Padding, k.bytes, 32, p + 4, p + 20, n - 20, o.mutableBytes, o.length, &z) != kCCSuccess) return nil; o.length = z; return o;
}
NSData *KTReadData(NSString *name, KTFound *how) {
    NSString *p = path(name); if (access(p.fileSystemRepresentation, F_OK) && errno == ENOENT) { *how = KTAbsent; return nil; }
    NSData *d = [NSData dataWithContentsOfFile:p], *o = d ? unseal(d) : nil; *how = o ? KTThere : d && (key(NO) || !KTEncrypting()) ? KTBroken : KTShut; return o;
}
// Texts and pictures wait for the first unlock, like the app's own data. The rest is needed before: the switches, and what is only numbers.
static NSDataWritingOptions guard(NSString *n) { return [n isEqual:@"edits.plist"] || [n hasPrefix:@"scene"] ? NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication : NSDataWritingFileProtectionNone; }
BOOL KTWriteData(NSString *name, NSData *d) {
    NSData *o = KTEncrypting() ? seal(d) : d; NSError *e = nil; if (!o) { KTLog(@"VAULT not saved, no key"); return NO; }   // never plain instead, and never over what cannot be read now
    if ([o writeToFile:path(name) options:NSDataWritingAtomic | guard(name) error:&e]) return YES; KTLog(@"STORE not saved code=%ld", (long)e.code); return NO;
}
static BOOL rewrite(void) { BOOL a = KTStoreRewrite(), b = KTMarksRewrite(), c = KTUsageRewrite(), d = KTReadsConvert(), e = KTScenesRewrite(), f = KTEditsRewrite(), g = KTHiddenRewrite(); KTLog(@"VAULT rewritten settings=%d ids=%d usage=%d reads=%d scenes=%d edits=%d hidden=%d", a, b, c, d, e, f, g); return a && b && c && d && e && f && g; }
BOOL KTSetEncrypting(BOOL on) {   // any thread, one at a time. NO = it stays as it was. What was put aside goes: it would stay plain, or lose its key
    if (on == KTEncrypting()) return YES; if (KTVaultState()) return NO;
    if (on) {
        NSData *t = [@"NewTalk" dataUsingEncoding:NSUTF8StringEncoding]; if (!key(YES) || ![unseal(seal(t)) isEqual:t] || ![NSData.data writeToFile:path(@"encrypted") options:NSDataWritingFileProtectionNone error:nil]) { KTLog(@"VAULT cannot start code=%d", (int)gWhy); return NO; }
        gOn = 1; if (rewrite()) { KTDropAside(); return YES; } gOn = 0; rewrite(); unlink(path(@"encrypted").fileSystemRepresentation); return NO;
    }
    gOn = 0; if (!rewrite()) { gOn = 1; rewrite(); return NO; }
    unlink(path(@"encrypted").fileSystemRepresentation); @synchronized (NSProcessInfo.processInfo) { SecItemDelete((__bridge CFDictionaryRef)item()); gKey = nil; } KTDropAside(); return YES;
}
void KTVaultReset(void) {   // the key is gone, so what was sealed can never be read again
    for (NSString *n in [NSFileManager.defaultManager contentsOfDirectoryAtPath:KTFolder() error:nil]) { NSData *d = [NSData dataWithContentsOfFile:path(n) options:NSDataReadingMappedIfSafe error:nil]; if (d.length >= 4 && !memcmp(d.bytes, "KTE1", 4)) unlink(path(n).fileSystemRepresentation); }
    KTForgetReads(); unlink(path(@"encrypted").fileSystemRepresentation); gOn = 0; KTStoreReload();
}
static BOOL isPlain(NSString *n) { NSData *d = [NSData dataWithContentsOfFile:path(n) options:NSDataReadingMappedIfSafe error:nil]; return [n isEqual:@"reads.db"] ? d.length >= 16 && !memcmp(d.bytes, "SQLite format 3", 16) : d.length >= 4 && memcmp(d.bytes, "KTE1", 4); }
static void finish(void) {   // the app was closed in the middle of switching: seal what is still plain. By way of the main queue, so not before everything is installed
    dispatch_async(dispatch_get_main_queue(), ^{ dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *all = @[@"settings.plist", @"deleted.ids", @"hidden.ids", @"usage.plist", @"scenes.plist", @"edits.plist", @"reads.db"], *pics = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:KTFolder() error:nil] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF BEGINSWITH 'scene-'"]];
        for (NSString *n in [all arrayByAddingObjectsFromArray:pics ?: @[]]) if (KTEncrypting() && isPlain(n)) { KTLog(@"VAULT still plain: %@", n); rewrite(); KTDropAside(); return; } }); });
}
void KTInstallVault(void) {   // started before the first unlock: read everything once the key can be read
    if (!KTEncrypting()) return; KTLog(@"VAULT on state=%d", KTVaultState()); if (KTVaultState() == 0) finish(); if (KTVaultState() != 1) return;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationProtectedDataDidBecomeAvailable object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { static BOOL once; if (once || KTVaultState()) return; once = YES; KTStoreReload(); KTInstallRestart(); finish(); KTLog(@"VAULT opened"); }];
}
