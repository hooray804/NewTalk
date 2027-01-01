// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// A re-signed app may not use KakaoTalk's own keychain group, so every save or read that names that group fails with "missing entitlement"
// (the team chat password makes keys that are kept there). Only for that error: do the same call again in this app's own keychain.
// Nothing is sent anywhere and no other result is changed. Logged: the kind of call and its result code, never names or values.
#import "KT.h"
#import <Security/Security.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach/mach.h>
#import <dlfcn.h>
#import <stdatomic.h>
static _Atomic int gRetry, gSaved, gSeen, gEmpty, gMade, gMadeOK; static _Atomic long gMadeCode;
static void note(const char *op, OSStatus a, OSStatus b, NSDictionary *q, void *from) {
    if (a == errSecSuccess || a == errSecItemNotFound || a == errSecDuplicateItem) return;
    if (atomic_fetch_add(&gSeen, 1) > 60) return;
    Dl_info i; const char *img = dladdr(from, &i) && i.dli_fname ? strrchr(i.dli_fname, '/') + 1 : "?";
    id g = q[(__bridge id)kSecAttrAccessGroup]; NSString *group = [g isKindOfClass:NSString.class] ? g : @"-"; NSRange dot = [group rangeOfString:@"."];
    KTLog(@"KEYCHAIN %s result=%d again=%d class=%@ group=%@ from=%s+%lx", op, (int)a, (int)b, q[(__bridge id)kSecClass], dot.length ? [group substringToIndex:dot.location] : group, img, (unsigned long)((uintptr_t)from - (uintptr_t)i.dli_fbase));
}
// The same query without the group; nil when it named none.
static NSDictionary *own(CFDictionaryRef q) {
    NSDictionary *d = (__bridge NSDictionary *)q; if (!d[(__bridge id)kSecAttrAccessGroup]) return nil;
    NSMutableDictionary *m = [d mutableCopy]; [m removeObjectForKey:(__bridge id)kSecAttrAccessGroup]; return m;
}
#define AGAIN(op, call) OSStatus r = call(q), r2 = r; NSDictionary *o = r == errSecMissingEntitlement && q ? own(q) : nil; \
    if (o) { r2 = call((__bridge CFDictionaryRef)o); atomic_fetch_add(&gRetry, 1); if (r2 == errSecSuccess) atomic_fetch_add(&gSaved, 1); else if (r2 == errSecItemNotFound || r2 == errSecDuplicateItem) atomic_fetch_add(&gEmpty, 1); } note(op, r, r2, (__bridge NSDictionary *)q, __builtin_return_address(0)); return r2;
static OSStatus kAdd(CFDictionaryRef q, CFTypeRef *out) {
#define C(x) SecItemAdd(x, out)
    AGAIN("add", C)
#undef C
}
static OSStatus kCopy(CFDictionaryRef q, CFTypeRef *out) {
#define C(x) SecItemCopyMatching(x, out)
    AGAIN("read", C)
#undef C
}
static OSStatus kDelete(CFDictionaryRef q) {
#define C(x) SecItemDelete(x)
    AGAIN("delete", C)
#undef C
}
static OSStatus kUpdate(CFDictionaryRef q, CFDictionaryRef to) {
    NSDictionary *t = to ? own(to) : nil;
#define C(x) SecItemUpdate(x, (x) != q && t ? (__bridge CFDictionaryRef)t : to)
    AGAIN("update", C)
#undef C
}
void KTKeychainCounts(int *again, int *worked, int *empty) { *again = gRetry; *worked = gSaved; *empty = gEmpty; }
static SecKeyRef kMake(CFDictionaryRef q, CFErrorRef *err) {   // only watched: a key of the app's own, for a password or a signature
    CFErrorRef e = NULL; SecKeyRef k = SecKeyCreateRandomKey(q, &e); gMade++; if (k) gMadeOK++; else { gMadeCode = e ? CFErrorGetCode(e) : 0; KTLog(@"KEYCHAIN key not made code=%ld", (long)gMadeCode); }
    if (err) *err = e; else if (e) CFRelease(e); return k;
}
void KTKeysMade(int *all, int *ok, long *code) { *all = gMade; *ok = gMadeOK; *code = gMadeCode; }
// Point each app image's own import slots for these five functions at ours. System images are left alone.
static int patchImage(const struct mach_header_64 *h, intptr_t slide, void *const from[5], void *const to[5]) {
    int n = 0; const struct load_command *c = (void *)(h + 1);
    for (uint32_t i = 0; i < h->ncmds; i++, c = (void *)((char *)c + c->cmdsize)) {
        if (c->cmd != LC_SEGMENT_64) continue;
        const struct segment_command_64 *g = (void *)c; if (strncmp(g->segname, "__DATA", 6) && strncmp(g->segname, "__AUTH", 6)) continue;
        const struct section_64 *s = (void *)(g + 1);
        for (uint32_t k = 0; k < g->nsects; k++) {
            uint32_t type = s[k].flags & SECTION_TYPE; if (type != S_NON_LAZY_SYMBOL_POINTERS && type != S_LAZY_SYMBOL_POINTERS) continue;
            void **p = (void **)(s[k].addr + slide);
            for (uint64_t j = 0; j < s[k].size / 8; j++) for (int f = 0; f < 5; f++) if (p[j] == from[f]) {
                vm_address_t a = (vm_address_t)&p[j]; vm_size_t z = 8;
                BOOL ro = !(g->flags & 0x10) ? NO : YES;   // SG_READ_ONLY: made read-only after launch
                if (vm_protect(mach_task_self(), a, z, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) continue;
                p[j] = to[f]; n++;
                if (ro) vm_protect(mach_task_self(), a, z, false, VM_PROT_READ);
            }
        }
    }
    return n;
}
static const char *plain(const char *p) { return strncmp(p, "/private/", 9) ? p : p + 8; }   // the same place has both names; asking the file system about each of a thousand images takes long
void KTInstallKeychain(void) {
    void *sec = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY); if (!sec) return;
    void *from[5] = {dlsym(sec, "SecItemAdd"), dlsym(sec, "SecItemCopyMatching"), dlsym(sec, "SecItemDelete"), dlsym(sec, "SecItemUpdate"), dlsym(sec, "SecKeyCreateRandomKey")};
    void *to[5] = {(void *)kAdd, (void *)kCopy, (void *)kDelete, (void *)kUpdate, (void *)kMake}; int slots = 0, images = 0;
    Dl_info me; dladdr((void *)KTInstallKeychain, &me); char dir[1024]; snprintf(dir, sizeof dir, "%s/", plain(NSBundle.mainBundle.bundlePath.fileSystemRepresentation)); size_t z = strlen(dir);
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const struct mach_header *h = _dyld_get_image_header(i); const char *n = _dyld_get_image_name(i); if (!h || !n || (const void *)h == me.dli_fbase) continue;
        if (strncmp(plain(n), dir, z)) continue;
        int k = patchImage((const void *)h, _dyld_get_image_vmaddr_slide(i), from, to); slots += k; images += k > 0;
    }
    KTLog(@"KEYCHAIN installed slots=%d images=%d", slots, images);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ KTLog(@"KEYCHAIN after 12 s: again=%d worked=%d", gRetry, gSaved); });
}
