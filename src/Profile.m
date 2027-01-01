// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "프로필 사진·영상 저장": KakaoTalk can save the picture or video of a profile, but offers it only on one's own. patch.py makes the viewer
// (the opened profile picture or background) offer it everywhere; here the same is done for the menu of posts, and
// patch.py makes the app create its saving object for every post (without it the menu item does nothing). The saving itself is the app's own.
#import "KT.h"
#import "Offsets.h"
#import <dlfcn.h>
enum { kSave = 5, kReport = 9 };   // the app's numbers for the items of a post's menu
typedef struct { void *isa; int64_t refs, count, capacity; int64_t item[]; } Items;   // Swift array of plain 8-byte values; capacity is stored doubled
static void *(*gAlloc)(void *, size_t, size_t); static void (*gRelease)(void *);
// The finished menu of a post with one picture or video, about to be returned by the app. Someone else's has "report" and no "save": give back
// a new list with "save" in front. `model` is the app's object for the post; its byte at 0x59 is the kind of post (2 picture, 3 video). (26.11.2)
static void *onMenu(Items *a, uint8_t *model) {
    if (!a || !gAlloc || !gRelease || a->count < 1 || a->count > 16) return a;
    BOOL other = NO; for (int64_t i = 0; i < a->count; i++) { if (a->item[i] == kSave) return a; if (a->item[i] == kReport) other = YES; }
    if (!other || (uintptr_t)model < 1ull << 32 || (uintptr_t)model & 7 || (model[OFF_PROFILE_POST_KIND] != 2 && model[OFF_PROFILE_POST_KIND] != 3)) return a;
    Items *b = gAlloc(a->isa, sizeof(Items) + 8 * (a->count + 1), 7); b->count = a->count + 1; b->capacity = b->count * 2 | (a->capacity & 1);
    b->item[0] = kSave; memcpy(b->item + 1, a->item, 8 * a->count); gRelease(a);
    KTLog(@"PROFILE save added to a post menu of %lld", b->count - 1); return b;
}
void KTInstallProfile(void) {
    gAlloc = dlsym(RTLD_DEFAULT, "swift_allocObject"); gRelease = dlsym(RTLD_DEFAULT, "swift_release");
    KTSetCallback(KTSitePostImage, (void *)onMenu); KTSetCallback(KTSitePostVideo, (void *)onMenu);
    KTLog(@"PROFILE installed alloc=%d release=%d", gAlloc != NULL, gRelease != NULL);
}
