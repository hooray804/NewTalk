// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Ad removal in the app's own screens, in two places. The AdFit SDK is refused its requests, which covers every kind of ad it has, also those it reports only to Swift code
// (updated profiles). And it reports results through ObjC delegate protocols: "ad received" becomes "no ad" there (or is dropped), so the app never
// inserts an ad cell, whatever way the ad came. Ads on web pages: WebAds.m.
#import "KT.h"
typedef struct { const char *cls, *recv, *fail; } Hook;   // fail NULL = drop
#define NATIVE_FAIL "nativeAdLoaderDidFailToReceiveAd:error:"
static const Hook kHooks[] = {
  {"_TtC11TalkAppBase15BizboardManager","bizBoardProviderDidReceiveAd:",0},
  {"_TtC17FriendsFeedDomain21FriendBizboardManager","bizBoardProviderDidReceiveAd:",0},
  {"_TtC17FriendsFeedDomain25FriendListBizboardManager","bizBoardProviderDidReceiveAd:",0},
  {"_TtC9KakaoTalk20ChatsBizboardManager","bizBoardProviderDidReceiveAd:",0},
  {"_TtC9KakaoTalk24OpenChatsBizboardManager","bizBoardProviderDidReceiveAd:",0},
  {"_TtC9KakaoTalk27OpenChatsTabBizboardManager","bizBoardProviderDidReceiveAd:",0},
  {"_TtC23FriendsFeedPresentation32FriendsListGlobalBizboardManager","adViewDidReceiveAd:",0},
  {"_TtC9KakaoTalk21GlobalBizboardManager","adViewDidReceiveAd:",0},
  {"_TtC9KakaoTalk18ChatsListAdService","nativeAdLoaderDidReceiveAd:",NATIVE_FAIL},
  {"_TtC23FriendsFeedPresentation34FriendsBirthdayListBizboardManager","nativeAdLoaderDidReceiveAd:",NATIVE_FAIL},
  {"_TtC8OpenLinkP33_1DB0A36F79B52207651242425005DB9B27OpenChatListBannerAdService","nativeAdLoaderDidReceiveAd:",NATIVE_FAIL},
  {"_TtC9KakaoTalk23MoreTabNativeADProvider","nativeAdLoaderDidReceiveAd:",NATIVE_FAIL},
  {"_TtC9KakaoTalk23MoreTabNativeADProvider","nativeAdLoaderDidReceiveAds:",NATIVE_FAIL},
  {"_TtC9KakaoTalk30MoreTabLocalBizboardADProvider","nativeAdLoaderDidReceiveAd:",NATIVE_FAIL},
  {"_TtC9KakaoTalk30MoreTabLocalBizboardADProvider","nativeAdLoaderDidReceiveAds:",NATIVE_FAIL},
  {"_TtC10PlusFriend24PlusFriendDataController","nativeAdLoaderDidReceiveAds:",NATIVE_FAIL},
  {"_TtC9VoiceTalk17VTNativeAdManager","nativeAdLoaderDidReceiveAd:",NATIVE_FAIL},
  {"_TtC15FriendsFeedDataP33_833E56AAC4A2454FD0B5AFA8BEFB5F9517FeedADLoadHandler","friendFeedAdLoaderDidReceiveAd:","friendFeedAdLoaderDidFailToReceiveAd:error:"},
  {"_TtC11TalkAppBaseP33_65BFABE6C24503B800EA911456D182DF27BrandChipADLoaderSDKWrapper","brandChipAdLoaderDidReceiveAd:","brandChipAdLoaderDidFailToReceiveAdWithError:"},
  {"_TtC8OpenLink27OpenChatFeedAdCellViewModel","threadAdLoaderDidReceiveAd:",0},
  {"_TtC16ShortFormTabDataP33_3084A0625F7B2C07971A8A4421FE874E17ShortFormADLoader","shortFormNativeAdLoaderDidReceiveAd:",0},
};
// Short form ads have a switch of their own and ask at the same address as the others. Only the number of the place differs: these belong to short form.
// One that is missing here counts as a banner.
static NSString *const kShortUnits = @"dALQXxv3nujaTjmU Hk7FVPbMelkDSdvd MJYQBVJioPW1uoKQ 5yGrRYO3tGa2PmLz nRU9SS2dujK0PFrG ygsAcmNwFPcnVuel "
    "LoGovlmo2LfRe9Xd pJG96H5zyKEWeqlz jPMeo0Xc9zvlVQjK u0WttmsaOjpTFoIj 9ZetK8BTbzPMtdKa xnU5r0kQFKiCDHUs "
    "7wuGjlKaQ4UzLmk8 8NsuAkitzOvIdIUM xDT3OpxUyzFrUbQo jfisLq33PWM2idT3 LietJM3pDOyLLuFv OdX0eBil2JbJucPc "
    "PbBIDBICEMoogGaR x9GnAA1B99p5K3z4 m6yUSAlHXMMp3zVc rItKT7DXs0Mhlw0n bST10S4A51VLqnaA qWLPHM7SbOIGbBsX";
static KTFeature switchFor(NSURL *u) {
    for (NSURLQueryItem *q in [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO].queryItems)
        if ([q.name isEqualToString:@"id"]) return [q.value hasPrefix:@"DAN-"] && q.value.length == 20 && [kShortUnits containsString:[q.value substringFromIndex:4]] ? KTShortAds : KTAds;
    return KTAds;
}
// Called for every request of the app before it starts. Cancelled here, the SDK gets the error at once and reports "no ad", as it does without a network.
BOOL KTRefuseAd(NSURLSessionTask *t) {
    NSURL *u = t.originalRequest.URL; NSString *h = u.host.lowercaseString;
    if (!h || !([h isEqualToString:@"display.ad.daum.net"] || [h hasSuffix:@".ds.kakao.com"]) || ![u.path hasPrefix:@"/sdk/"]) return NO;
    KTFeature f = switchFor(u); if (!KTOn(f)) return NO;
    KTLog(@"ADS REFUSED %@%@", u.path, f == KTShortAds ? @" short" : @""); [t cancel]; return YES;
}
void KTInstallAds(void) {
    NSError *err = [NSError errorWithDomain:@"AdFitErrorDomain" code:-1 userInfo:nil];
    int ok = 0, total = sizeof kHooks / sizeof *kHooks;
    for (int i = 0; i < total; i++) {
        Hook h = kHooks[i]; KTFeature sw = strstr(h.cls, "ShortFormADLoader") ? KTShortAds : KTAds; Class c = objc_getClass(h.cls); SEL r = sel_registerName(h.recv);
        Method own = NULL; unsigned n = 0; Method *ms = c ? class_copyMethodList(c, &n) : NULL;
        for (unsigned k = 0; k < n; k++) if (method_getName(ms[k]) == r) own = ms[k];
        free(ms);
        SEL f = h.fail ? sel_registerName(h.fail) : NULL;
        if (!own || (f && !class_getInstanceMethod(c, f))) { KTLog(@"ADS MISSING %s %s", h.cls, h.recv); continue; }
        BOOL one = h.fail && strstr(h.fail, "WithError:"); const char *cn = h.cls, *rn = h.recv;
        void (*orig)(id, SEL, id) = (void *)method_getImplementation(own);
        IMP imp = imp_implementationWithBlock(^(id self, id loader) {
            if (!KTOn(sw)) { orig(self, r, loader); return; }
            KTLog(@"ADS BLOCKED %s %s", cn, rn);
            if (!f) return;
            if (one) ((void (*)(id, SEL, id))objc_msgSend)(self, f, err);
            else ((void (*)(id, SEL, id, id))objc_msgSend)(self, f, loader, err);
        });
        method_setImplementation(own, imp); ok++;
    }
    KTLog(@"ADS hooks %d/%d", ok, total);
    // The rest is in patch.py: no black place in short form, no notice above the tabs, no guessed height in the More tab. Say how often that happened.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *x) {
        KTLog(@"ADS places short=%u notice=%u more=%u", KTHits(KTSiteShortAd), KTHits(KTSiteTabNotice), KTHits(KTSiteMoreAd)); }];
}
