// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Ads on web pages inside the app, the search screen for one. The page asks Kakao's ad server itself, outside of the app's own requests, so WebKit has to refuse it.
// On the search page the places for ads are hidden as well; everywhere else the page takes the space away itself, as on any day without an ad.
#import "KT.h"
#import <WebKit/WebKit.h>
// Not on t1.kakaocdn.net: the "watch an ad for a reward" page is opened on purpose and is of no use without its ad.
static NSString *const kRules = @"[{\"trigger\":{\"url-filter\":\"^https?://[^/]*\\\\.ds\\\\.kakao\\\\.com/sdk/\",\"unless-domain\":[\"t1.kakaocdn.net\"]},\"action\":{\"type\":\"block\"}},"
                                  "{\"trigger\":{\"url-filter\":\"^https?://display\\\\.ad\\\\.daum\\\\.net/sdk/\",\"unless-domain\":[\"t1.kakaocdn.net\"]},\"action\":{\"type\":\"block\"}},"
                                  // The search page keeps a place open until the answer is in: gone from the start, so nothing jumps.
                                  "{\"trigger\":{\"url-filter\":\".*\",\"if-domain\":[\"talk-pilsner.kakao.com\"]},\"action\":{\"type\":\"css-display-none\",\"selector\":\".box_g:has(> ins.kakao_ad_area)\"}}]";
static WKContentRuleList *gRules; static BOOL gAsked;
static NSHashTable<WKUserContentController *> *gWaiting;   // of web views made before the rules were ready
static id (*o_init)(id, SEL, CGRect, WKWebViewConfiguration *);
static id n_init(WKWebView *self, SEL c, CGRect r, WKWebViewConfiguration *f) {
    self = o_init(self, c, r, f); WKUserContentController *u = self.configuration.userContentController;
    if (!u || !KTOn(KTWebAds)) return self;
    if (gRules) { [u addContentRuleList:gRules]; return self; }
    [gWaiting addObject:u]; if (gAsked) return self;
    gAsked = YES;   // with the first web view, not at launch: this starts WebKit
    [WKContentRuleListStore.defaultStore compileContentRuleListForIdentifier:@"NewTalk.ads" encodedContentRuleList:kRules completionHandler:^(WKContentRuleList *l, NSError *e) {
        gRules = l; gAsked = l != nil;   // failed: tried again with the next web view
        if (l) { for (WKUserContentController *w in gWaiting.allObjects) [w addContentRuleList:l]; [gWaiting removeAllObjects]; }
        KTLog(@"WEBADS rules ready=%d error=%ld", l != nil, (long)e.code);
    }];
    return self;
}
void KTInstallWebAds(void) {
    gWaiting = [NSHashTable weakObjectsHashTable];
    int ok = KTHook("WKWebView", "initWithFrame:configuration:", (IMP)n_init, (void **)&o_init);
    KTLog(@"WEBADS installed %d", ok);
}
