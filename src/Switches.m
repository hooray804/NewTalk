// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Which features are on. The code patched into the app (patch.py) reads one byte per site: 0 = feature on.
#import "KT.h"
#import "Offsets.h"
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
static NSString *const kKeys[KTFeatureCount] = {@"keepDeleted", @"hideTyping", @"hideRead", @"hideAds", @"externalBrowser", @"markDeleted", @"readButton", @"showEdits", @"readers", @"fullCount", @"mediaInfo", @"mention", @"glassTabs", @"profileSave", @"blockGone", @"quickSettings", @"readTimes", @"hideShortForm", @"hideCommunity", @"reactRead", @"keepUnread", @"background", @"log", @"hideGift", @"hideBadges", @"hideWebAds", @"hideShortAds", @"hideAI", @"hideRecommendFriends", @"hideGames", @"snow", @"noSentry", @"joinedProfile", @"friendPosts", @"keepHidden", @"blankMessage", @"showKicker", @"noVisit", @"pungQuiet", @"pungSave", @"clicker", @"copyStatus", @"typers"};
// Sites that follow a switch; the others only report. Room enter (both sites) always passes, see push().
static const struct { int site; KTFeature f; } kFollow[] = {{KTSiteTyping, KTTyping}, {KTSiteMention, KTMention}, {KTSiteProfileSave, KTProfileSave}, {KTSitePostImage, KTProfileSave}, {KTSitePostVideo, KTProfileSave}, {KTSiteSaveImage, KTProfileSave}, {KTSiteSaveVideo, KTProfileSave},
    {KTSiteShorts, KTHideShorts}, {KTSiteCommunity, KTHidePosts}, {KTSiteRecommend, KTHidePosts}, {KTSitePosts, KTHidePosts},
    {KTSiteShortAd, KTShortAds}, {KTSiteTabNotice, KTShortAds}, {KTSiteMoreAd, KTAds},
    {KTSiteFriendsAI, KTHideAI}, {KTSiteRecommendFriends, KTHideRecommend}, {KTSiteGames, KTHideGames}, {KTSiteGamesNext, KTHideGames}, {KTSiteSnow, KTSnow}, {KTSiteFeed, KTFriendPosts}, {KTSiteHidden, KTKeepHidden}, {KTSiteHiddenMany, KTKeepHidden}, {KTSiteKickText, KTKicker}, {KTSiteVisit, KTNoVisit}, {KTSiteVisitLater, KTNoVisit}, {KTSitePungSeen, KTPungQuiet},
    {KTSiteReplyStart, KTBlockGone}, {KTSiteComment, KTBlockGone},
    {KTSiteOpenRoom, KTKeepUnread}, {KTSiteOneToOne, KTKeepUnread}, {KTSiteMyCount, KTKeepUnread}};
// The sites about reads are always on: each asks for the room it is about, see KTHides(). So does the one for reactions.
static volatile BOOL gOff[KTFeatureCount];
static volatile uint8_t *gSwitch; static volatile uint32_t *gHits, *gPasses; static void *volatile *gCalls;
const void *KTAppHeader(void) {
    static const void *found; if (found) return found;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) { const struct mach_header *h = _dyld_get_image_header(i); if (h->filetype == MH_EXECUTE) return found = h; }
    return NULL;
}
static void push(void) {
    if (!gSwitch) return;
    for (size_t i = 0; i < sizeof kFollow / sizeof *kFollow; i++) gSwitch[kFollow[i].site] = gOff[kFollow[i].f];
    gSwitch[KTSiteDeleted] = gOff[KTKeepDeleted] && gOff[KTKeepHidden];   // hiding comes this way as well; the callback knows which it is
    // Entering a room does not mark anything as read; the message sync the app sends around it, also right after leaving, does.
    // So the app enters and leaves as usual and only the sync is held back. Without this library both sites keep blocking the room report.
    gSwitch[KTSiteEnter] = gSwitch[KTSiteEnterAll] = 1;
}
static BOOL isAds(int f) { return f == KTAds || f == KTWebAds || f == KTShortAds; }
static BOOL startsOff(int f) { return !isAds(f) && f != KTQuick; }   // everything else only when asked
static BOOL safer(int f) { return f == KTRead || f == KTTyping || f == KTKeepUnread || f == KTKeepDeleted || f == KTKeepHidden || !startsOff(f); }
BOOL KTOn(KTFeature f) { return !gOff[f]; }
void KTSetOn(KTFeature f, BOOL on) { gOff[f] = !on; push(); KTPut(kKeys[f], @(on)); KTLog(@"SWITCH %@ %@", kKeys[f], on ? @"on" : @"off"); }
uint32_t KTPasses(int s) { return gPasses ? gPasses[s] : 0; }
void KTSetCallback(int s, void *f) { if (gCalls) gCalls[s] = f; }
BOOL KTSitesReady(void) { return gSwitch != NULL; }
uint32_t KTHits(int s) { return gHits ? gHits[s] : 0; }
void KTLoadSwitches(void) {
    BOOL lost = KTStoreLost(), blind = lost || KTVaultState() != 0;   // the settings are encrypted and cannot be read now, or gone: rather keep reads back than let them out
    for (int i = 0; i < KTFeatureCount; i++) { NSNumber *v = KTGet(kKeys[i]); gOff[i] = [v isKindOfClass:NSNumber.class] ? !v.boolValue : blind ? !safer(i) : startsOff(i); if (lost && safer(i) && !v) KTPut(kKeys[i], @YES); } push();
}
NSDictionary *KTSwitchStates(void) { NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (int i = 0; i < KTFeatureCount; i++) d[kKeys[i]] = @(!gOff[i]); return d; }
void KTInstallSwitches(void) {
    const char *h = KTAppHeader(); uint32_t n = 0; uint64_t slot = 0;
    if (h && !memcmp(h + OFF_TABLE, "KTS6", 4)) { memcpy(&n, h + OFF_TABLE + 4, 4); memcpy(&slot, h + OFF_TABLE + 8, 8); }
    if (n == KTSiteCount) { gSwitch = (uint8_t *)h + slot; gHits = (uint32_t *)(h + slot + OFF_SLOT_HITS); gPasses = (uint32_t *)(h + slot + OFF_SLOT_PASS); gCalls = (void **)(h + slot + OFF_SLOT_CALL); }
    push(); KTLog(@"SWITCHES sites=%u ready=%d off=%d%d%d%d%d", n, KTSitesReady(), gOff[0], gOff[1], gOff[2], gOff[3], gOff[4]);
}
int KTHook(const char *cls, const char *sel, IMP now, void **old) {
    Class k = objc_getClass(cls); unsigned n = 0; Method *ms = k ? class_copyMethodList(k, &n) : NULL; int ok = 0;
    for (unsigned i = 0; i < n && !ok; i++) if (method_getName(ms[i]) == sel_registerName(sel)) { *old = (void *)method_setImplementation(ms[i], now); ok = 1; }
    free(ms); return ok;
}
void KTOnScreen(const char *cls, void (^then)(UIView *v)) {   // the class has no such method of its own, so it gets one
    Class k = objc_getClass(cls); SEL s = @selector(didMoveToWindow); if (!k) { KTLog(@"SCREEN MISSING %s", cls); return; } void (*was)(id, SEL) = (void *)class_getMethodImplementation(class_getSuperclass(k), s);
    if (!class_addMethod(k, s, imp_implementationWithBlock(^(UIView *v) { was(v, s); if (v.window) then(v); }), "v@:")) KTLog(@"SCREEN has one already: %s", cls);
}
