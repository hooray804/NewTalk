// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// A button for the tweak's settings at the top of the list of rooms.
#import "KT.h"
static NSHashTable<UIView *> *gHeads; static const void *kButton = &kButton; static void (*o_lay)(id, SEL);
static void place(UIView *h) {
    if (![KTClass(h.superview) hasSuffix:@"ChatsHeaderView"]) return;   // the list of rooms only
    Ivar i = class_getInstanceVariable(object_getClass(h), "rightButtons"); UIStackView *st = i ? object_getIvar(h, i) : nil; UIButton *b = objc_getAssociatedObject(h, kButton); if (![st isKindOfClass:UIStackView.class]) return;
    if (!KTOn(KTQuick)) { if (b.superview) { [st removeArrangedSubview:b]; [b removeFromSuperview]; } return; }
    if (b.superview == st || !st.arrangedSubviews.count) return;
    if (!b) {
        UIImage *m = [UIImage systemImageNamed:@"slider.horizontal.3" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightRegular]];
        b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:m identifier:nil handler:^(UIAction *a) { [KTTop() presentViewController:KTMakeSettings() animated:YES completion:nil]; }]];
        b.tintColor = UIColor.labelColor; b.accessibilityLabel = @"트윅 설정"; objc_setAssociatedObject(h, kButton, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [b.widthAnchor constraintEqualToConstant:32].active = YES;   // as wide as the buttons beside it
    }
    [st insertArrangedSubview:b atIndex:0]; KTLog(@"EXTRAS settings button in, %lu in the row", (unsigned long)st.arrangedSubviews.count);
}
static void n_lay(UIView *h, SEL s) { o_lay(h, s); [gHeads addObject:h]; place(h); }
void KTExtrasChanged(void) { for (UIView *h in gHeads.allObjects) place(h); }
void KTInstallExtras(void) {
    gHeads = [NSHashTable weakObjectsHashTable];
    int ok = KTHook("_TtC11TalkAppBase14MainHeaderView", "layoutSubviews", (IMP)n_lay, (void **)&o_lay);
    KTLog(@"EXTRAS installed %d/1", ok);
}
