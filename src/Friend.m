// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Profiles of friends: save a pung, raise a clicker by a number, copy the status message. That a visit is not counted and a pung not reported as seen is in
// patch.py: both are requests the app makes, so there is nothing to do here but to count them.
#import "KT.h"
#import "Offsets.h"
#import <dlfcn.h>
#import <stdatomic.h>
#import <QuartzCore/QuartzCore.h>
#import <Photos/Photos.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
static char *field(id o, const char *name) { Ivar i = o ? class_getInstanceVariable(object_getClass(o), name) : NULL; return i ? (char *)(__bridge void *)o + ivar_getOffset(i) : NULL; }
static id object(id o, const char *name) { char *p = field(o, name); return p ? (__bridge id)*(void **)p : nil; }
static id above(UIView *v, const char *cls) { Class k = objc_getClass(cls); for (UIResponder *r = v; r && k; r = r.nextResponder) if ([r isKindOfClass:k]) return r; return nil; }

// Pung. The picture or video is at an address signed for a while, which the app has just shown it from.
static void keep(NSURL *file, BOOL video, UIButton *b) {
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus a) {
        if (a != PHAuthorizationStatusAuthorized && a != PHAuthorizationStatusLimited) { unlink(file.fileSystemRepresentation); dispatch_async(dispatch_get_main_queue(), ^{ b.enabled = YES; KTSay(@"iOS 설정에서 사진 추가를 허용해야 저장할 수 있습니다"); }); return; }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{ PHAssetResourceCreationOptions *o = [PHAssetResourceCreationOptions new]; o.shouldMoveFile = YES; [PHAssetCreationRequest.creationRequestForAsset addResourceWithType:video ? PHAssetResourceTypeVideo : PHAssetResourceTypePhoto fileURL:file options:o]; }
            completionHandler:^(BOOL ok, NSError *e) { unlink(file.fileSystemRepresentation); KTLog(@"PUNG saved=%d video=%d %ld", ok, video, (long)e.code); dispatch_async(dispatch_get_main_queue(), ^{ b.enabled = YES; KTSay(ok ? @"사진 앱에 저장했습니다" : @"저장하지 못했습니다"); }); }];
    }];
}
static void savePung(UIButton *b) {
    id c = object(object(object(above(b, "_TtC4Pung34PungContentContainerViewController"), "currentContentViewController"), "viewModel"), "content"); uint64_t *s = (uint64_t *)field(c, "contentURL"); NSURL *u = s && s[1] ? [NSURL URLWithString:KTText(s[0], s[1])] : nil;
    if (![u.scheme hasPrefix:@"http"]) { KTSay(@"저장할 펑을 찾을 수 없습니다"); return; } b.enabled = NO;
    [[NSURLSession.sharedSession downloadTaskWithURL:u completionHandler:^(NSURL *at, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0; UTType *t = r.MIMEType ? [UTType typeWithMIMEType:r.MIMEType] : nil; if (![t conformsToType:UTTypeImage] && ![t conformsToType:UTTypeMovie]) t = [UTType typeWithFilenameExtension:u.pathExtension]; BOOL video = [t conformsToType:UTTypeMovie];
        NSURL *to = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", NSUUID.UUID.UUIDString, t.preferredFilenameExtension ?: @"jpg"]]];
        BOOL ok = at && code == 200 && (video || [t conformsToType:UTTypeImage]) && [NSFileManager.defaultManager moveItemAtURL:at toURL:to error:nil]; KTLog(@"PUNG fetched=%d code=%ld", ok, (long)code);
        if (ok) keep(to, video, b); else dispatch_async(dispatch_get_main_queue(), ^{ b.enabled = YES; KTSay(@"펑을 내려받지 못했습니다"); });
    }] resume];
}
static const void *kSave = &kSave;
static void offerSave(UIView *bar) {   // the buttons above a pung: on glass in a row, or the older ones without
    UIView *mine = objc_getAssociatedObject(bar, kSave); if (!KTOn(KTPungSave)) { [mine removeFromSuperview]; objc_setAssociatedObject(bar, kSave, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; } if (mine.superview) return;
    UIButton *more = object(bar, "moreButton"); UIStackView *row = object(bar, "rightButtonsStackView"); UIVisualEffectView *glass = object(bar, "moreGlassView"); if (![more isKindOfClass:UIButton.class]) return;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.down.to.line" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium]] identifier:nil handler:^(UIAction *a) { savePung(a.sender); }]];
    b.tintColor = UIColor.whiteColor; b.accessibilityLabel = @"펑 저장"; b.translatesAutoresizingMaskIntoConstraints = NO; UIView *v = b;
    if ([row isKindOfClass:UIStackView.class] && [glass isKindOfClass:UIVisualEffectView.class]) {
        UIVisualEffectView *g = [[UIVisualEffectView alloc] initWithEffect:glass.effect]; if (@available(iOS 26.0, *)) g.cornerConfiguration = glass.cornerConfiguration; g.clipsToBounds = glass.clipsToBounds; g.layer.cornerRadius = glass.layer.cornerRadius; g.overrideUserInterfaceStyle = glass.overrideUserInterfaceStyle;
        [g.contentView addSubview:b]; v = g; [row insertArrangedSubview:g atIndex:0]; [NSLayoutConstraint activateConstraints:@[[b.leadingAnchor constraintEqualToAnchor:g.contentView.leadingAnchor], [b.trailingAnchor constraintEqualToAnchor:g.contentView.trailingAnchor], [b.topAnchor constraintEqualToAnchor:g.contentView.topAnchor], [b.bottomAnchor constraintEqualToAnchor:g.contentView.bottomAnchor]]];
    } else {   // left of the others, with room for the sound button, which is only there at times. As high as the bar: nothing outside it could be tapped
        UIView *next = object(bar, "createButton"); if (![next isKindOfClass:UIView.class] || next.superview != bar) next = more; if (next.superview != bar) return;
        [bar addSubview:b]; [NSLayoutConstraint activateConstraints:@[[b.trailingAnchor constraintEqualToAnchor:next.leadingAnchor constant:-58], [b.topAnchor constraintEqualToAnchor:bar.topAnchor], [b.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor]]];
    }
    [b.widthAnchor constraintEqualToConstant:44].active = YES; if (v != b) [b.heightAnchor constraintEqualToConstant:44].active = YES; objc_setAssociatedObject(bar, kSave, v, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Status message: hold it down to copy it.
@interface KTFriendHold : NSObject @end
static const void *kHold = &kHold;
static UILongPressGestureRecognizer *hold(UIView *v, SEL what) {   // once for a view
    static KTFriendHold *one; if (!one) one = [KTFriendHold new]; UILongPressGestureRecognizer *g = objc_getAssociatedObject(v, kHold); if (g || !v) return g;
    g = [[UILongPressGestureRecognizer alloc] initWithTarget:one action:what]; [v addGestureRecognizer:g]; objc_setAssociatedObject(v, kHold, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return g;
}
static UILabel *statusLabel(UIView *v) { Class k = objc_getClass("_TtC7Profile18StatusMessageLabel"); if (k && [v isKindOfClass:k]) return (UILabel *)v; for (UIView *s in v.subviews) { UILabel *l = statusLabel(s); if (l) return l; } return nil; }
static void (*o_cover)(id, SEL);
static void n_cover(UIView *v, SEL c) { o_cover(v, c); UILabel *l = object(v, "stateMessageLabel"); if ([l isKindOfClass:UILabel.class]) hold(l.superview, @selector(copyStatus:)).enabled = KTOn(KTCopyStatus); }

// Clicker: hold it down and type how often. The app adds up the taps on it and sends their number. So numbers are handed to the same function of the app
// (IntickerMultiClickItemViewModel.mutate), and what it also counts up at each tap is raised with it. The server refuses more than 100 in one request, and
// the app would send refused ones again with every later tap, over the limit for good. So it goes in parts, each after the answer to the one before.
typedef void (*MutateFn)(int64_t by, uint8_t kind, __attribute__((swift_context)) void *model) __attribute__((swiftcall));   // kind 0: add `by` to what is to be sent
typedef int64_t (*CountFn)(__attribute__((swift_context)) void *model) __attribute__((swiftcall));
typedef void (*SetCountFn)(const int64_t *to, void *const *model);
typedef struct { int64_t is; uint8_t none; } MaybeInt;
typedef MaybeInt (*ItemFn)(void *type, void *table, __attribute__((swift_context)) void *item) __attribute__((swiftcall));
typedef void (*StoreFn)(uint8_t kind, int64_t item, const void *any, void *type, void *table, __attribute__((swift_context)) void *store) __attribute__((swiftcall));
static NSString *number(long n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }
static const long kMost = 10000, kOnce = 100;
static void *inBox(char *any) {   // a Swift value of a protocol type: in place, or in a box of its own
    void **type = *(void ***)(any + 24); uint32_t f = *(uint32_t *)((char *)type[-1] + 0x50); uintptr_t a = f & 0xff; return f & 0x20000 ? *(char **)any + ((16 + a) & ~a) : any;
}
static BOOL itemOf(id model, int64_t *item) {   // the clicker of somebody else, which the app sends taps for. NO: my own, or one that is being edited
    char *p = field(model, "payload"); if (!p || !*(void **)(p + 24) || p[40]) return NO; void ***t = *(void ****)(p + 32), **base = ((void ***)t[1])[1];
    MaybeInt i = ((ItemFn)base[2])(*(void **)(p + 24), base, inBox(p)); *item = i.is; return !i.none;
}
static id clickerOf(UIView *v) { id m = object(v, "viewModel"); Class k = objc_getClass("_TtC21ProfileDecorationItem31IntickerMultiClickItemViewModel"); int64_t i; return KTSitesReady() && k && [m isKindOfClass:k] && itemOf(m, &i) ? m : nil; }
static MutateFn mutate; static CountFn all, mine, unsent; static void *kInt; static SetCountFn setAll, setMine;
static BOOL clickable(void) {
    static BOOL ok; static dispatch_once_t t; dispatch_once(&t, ^{ const char *app = KTAppHeader();
#define M "$s21ProfileDecorationItem018IntickerMultiClickC9ViewModelC"
        mutate = (MutateFn)dlsym(RTLD_DEFAULT, M "6mutate8mutationyAC8MutationO_tF"); all = (CountFn)dlsym(RTLD_DEFAULT, M "5countSivg"); mine = (CountFn)dlsym(RTLD_DEFAULT, M "7myCountSivg"); kInt = dlsym(RTLD_DEFAULT, "$sSiN");
        unsent = (CountFn)(app + OFF_UNSENT_CLICKS); setAll = (SetCountFn)(app + OFF_SET_CLICKS); setMine = (SetCountFn)(app + OFF_SET_MY_CLICKS); ok = mutate && all && mine && kInt && KTSitesReady(); KTLog(@"CLICKER functions=%d", ok); }); return ok;
}
static void lift(id model, int64_t n) {   // the numbers on screen, and what the profile shows when it is drawn again
    void *m = (__bridge void *)model; int64_t a = all(m) + n, b = mine(m) + n, item; setMine(&b, &m); setAll(&a, &m);
    char *s = field(model, "dependency"); if (!s || !*(void **)(s + 24) || !itemOf(model, &item)) return;
    void **table = *(void ***)(s + 32); const void *any[4] = {(void *)n, NULL, NULL, kInt}; ((StoreFn)table[1])(2, item, any, *(void **)(s + 24), table, inBox(s));
}
static id gRun; static NSTimer *gTimer; static long gLeft, gDone, gAll; static int gCalm; static BOOL gOut, gRested; static double gSince; static NSURLSessionTask *gAsk; static atomic_bool gWaits;   // one at a time; main thread, but for the last
void KTClicksSent(NSURLSessionTask *t) { if (atomic_load(&gWaits) && [t.originalRequest.URL.path hasSuffix:@"/reaction/multi_click"]) dispatch_async(dispatch_get_main_queue(), ^{ gAsk = t; gSince = CACurrentMediaTime(); }); }
static void endClicks(BOOL ok) {
    [gTimer invalidate]; gTimer = nil; gRun = nil; gAsk = nil; atomic_store(&gWaits, NO); gDone = MAX(gDone, 0); KTLog(@"CLICKER ended=%d %ld/%ld", ok, gDone, gAll);
    KTSay(ok || gDone ? [NSString stringWithFormat:ok ? @"클릭 %@회를 반영했습니다" : @"오류가 발생하여 클릭 %@회까지만 반영했습니다", number(gDone)] : @"클릭 횟수를 반영하지 못했습니다");
}
static void nextClicks(void) {
    void *m = (__bridge void *)gRun; int64_t *failed = (int64_t *)field(gRun, "failedPendingCount"), rest = unsent(m);
    static double last; double now = CACurrentMediaTime(); if (now - last > 2) gSince = now; last = now;   // the app was asleep
    BOOL late = gOut && !gAsk && now - gSince > 15; if (gOut && gAsk && now - gSince > 60) { [gAsk cancel]; gSince = now; }   // late: never sent at all. Cancelled, it counts as refused
    if (!late) { if (rest > 0 || (gOut && gAsk.state != NSURLSessionTaskStateCompleted)) { gCalm = 0; return; } if (gOut && ++gCalm < 2) return; }   // the second time, the app has read the answer as well
    if (gOut ? late || *failed > 0 : *failed >= kOnce) {   // take back what the server does not have
        if (late && rest > 0) mutate(-rest, 0, m); else rest = 0; rest += *failed; *failed = 0; lift(gRun, -rest); if (gOut) { gDone -= rest; endClicks(NO); return; }
    }
    if (!gLeft) { endClicks(YES); return; }
    if (gOut && !gRested) { gRested = YES; gTimer.fireDate = [NSDate dateWithTimeIntervalSinceNow:.2 + arc4random_uniform(1001) / 1000.0]; return; }   // a pause of another length each time; then all of the above is looked at again
    long n = MIN(gLeft, kOnce - (long)*failed); gLeft -= n; gDone += n; gOut = YES; gRested = NO; gAsk = nil; gCalm = 0; gSince = now; mutate(n, 0, m); lift(gRun, n);
}
static BOOL startClicks(id model, long times) {
    if (gTimer || times < 1 || times > kMost || !clickable() || !field(model, "failedPendingCount")) return NO; gRun = model; gAll = gLeft = times; gDone = 0; gOut = NO; gAsk = nil; gCalm = 0; atomic_store(&gWaits, YES);
    gTimer = [NSTimer timerWithTimeInterval:.1 repeats:YES block:^(NSTimer *t) { nextClicks(); }]; [NSRunLoop.mainRunLoop addTimer:gTimer forMode:NSRunLoopCommonModes]; nextClicks(); return YES;
}
@implementation KTFriendHold
- (void)copyStatus:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !KTOn(KTCopyStatus)) return; NSString *t = statusLabel(g.view).text; if (![t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;
    UIPasteboard.generalPasteboard.string = t; [[UIImpactFeedbackGenerator new] impactOccurred]; KTSay(@"상태 메시지를 복사했습니다");
}
- (void)clicks:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !KTOn(KTClicker)) return; UIView *v = g.view; UIViewController *on = KTTop(); if (!clickerOf(v) || !on || [on isKindOfClass:UIAlertController.class]) return; [[UIImpactFeedbackGenerator new] impactOccurred];
    if (gTimer) {
        UIAlertController *c = [UIAlertController alertControllerWithTitle:@"클릭 반영 중" message:[NSString stringWithFormat:@"%@회 중 %@회를 보냈습니다.", number(gAll), number(gDone)] preferredStyle:UIAlertControllerStyleAlert];
        [c addAction:[UIAlertAction actionWithTitle:@"중지" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) { gLeft = 0; }]]; [c addAction:[UIAlertAction actionWithTitle:@"닫기" style:UIAlertActionStyleCancel handler:nil]]; [on presentViewController:c animated:YES completion:nil]; return;
    }
    UIAlertController *c = [UIAlertController alertControllerWithTitle:@"클릭 횟수 입력" message:[NSString stringWithFormat:@"한 번에 %@회까지 입력할 수 있습니다.", number(kMost)] preferredStyle:UIAlertControllerStyleAlert]; __weak UIAlertController *w = c; __weak UIView *wv = v;
    UIAlertAction *add = [UIAlertAction actionWithTitle:@"반영" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { UIView *x = wv; id m = x ? clickerOf(x) : nil; if (!m || !startClicks(m, w.textFields.firstObject.text.integerValue)) KTSay(@"클릭 횟수를 반영하지 못했습니다"); }]; add.enabled = NO;
    [c addTextFieldWithConfigurationHandler:^(UITextField *f) { f.keyboardType = UIKeyboardTypeNumberPad; f.placeholder = @"횟수"; __weak UITextField *wf = f; __weak UIAlertAction *wa = add; [f addAction:[UIAction actionWithHandler:^(UIAction *a) { NSInteger n = wf.text.integerValue; wa.enabled = n > 0 && n <= kMost; }] forControlEvents:UIControlEventEditingChanged]; }];
    [c addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; [c addAction:add]; c.preferredAction = add; [on presentViewController:c animated:YES completion:nil];
}
@end
static void (*o_whole)(id, SEL);
static void n_whole(UIViewController *v, SEL c) { o_whole(v, c); UIView *l = object(v, "$__lazy_storage_$_statusMessageLabel"); if ([l isKindOfClass:UILabel.class]) hold(v.view, @selector(copyStatus:)).enabled = KTOn(KTCopyStatus); }   // all of a long one, on a page of its own
void KTInstallFriend(void) {
    for (NSString *n in @[@"_TtC4Pung25PungContentLiquidNaviView", @"_TtC4Pung25PungContentLegacyNaviView"]) KTOnScreen(n.UTF8String, ^(UIView *v) { offerSave(v); });
    KTOnScreen("_TtC21ProfileDecorationItem28DecorationMultiClickItemView", ^(UIView *v) { BOOL on = KTOn(KTClicker) && clickerOf(v); if (on || objc_getAssociatedObject(v, kHold)) hold(v, @selector(clicks:)).enabled = on; });
    int ok = KTHook("_TtC7Profile20ProfileHomeCoverView", "layoutSubviews", (IMP)n_cover, (void **)&o_cover) + KTHook("_TtC7Profile39ProfileFrontStatusMessageViewController", "viewDidLoad", (IMP)n_whole, (void **)&o_whole); KTLog(@"FRIEND installed %d/2", ok);
}
