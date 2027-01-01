// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Open chat tab, only when asked: without the short-form screen, and without the community posts below the list of rooms.
// patch.py does the main part, always through an exit the app has itself: short form counts as "not available", the two post sections as "no posts".
#import "KT.h"
// Buttons that go away with a switch: the chip that leads to short form, and the moving gift button at the top of the friends tab.
// The app shows and hides them too, so remember what it wants. Both sit in a stack that closes the gap by itself.
static NSHashTable<UIView *> *gViews; static const void *kWant = &kWant;
static void again(UIView *v) { v.hidden = [objc_getAssociatedObject(v, kWant) boolValue]; }
void KTTidyChanged(void) { for (UIView *v in gViews.allObjects) again(v); }
static int hide(const char *cls, KTFeature f) {
    Class k = objc_getClass(cls); SEL h = @selector(setHidden:), w = @selector(didMoveToWindow); if (!k) return 0;
    void (*hidden)(id, SEL, BOOL) = (void *)class_getMethodImplementation(k, h); void (*window)(id, SEL) = (void *)class_getMethodImplementation(k, w);
    class_replaceMethod(k, h, imp_implementationWithBlock(^(UIView *v, BOOL x) { objc_setAssociatedObject(v, kWant, @(x), OBJC_ASSOCIATION_RETAIN_NONATOMIC); hidden(v, h, x || KTOn(f)); }), method_getTypeEncoding(class_getInstanceMethod(UIView.class, h)));
    class_replaceMethod(k, w, imp_implementationWithBlock(^(UIView *v) { window(v, w); [gViews addObject:v]; again(v); }), method_getTypeEncoding(class_getInstanceMethod(UIView.class, w)));
    return 1;
}
// Reaching the end of the list asks for more posts. They would not show, so the end would be reached again at once: let one request through
// a minute (it also brings notices about the account). 1 = take the app's "already loading" exit.
static _Atomic double gAsked;
static int holdPosts(void *x) { double now = CFAbsoluteTimeGetCurrent(); if (now - gAsked < 60) return 1; gAsked = now; return 0; }
void KTInstallTidy(void) {
    KTSetCallback(KTSitePosts, (void *)holdPosts);
    gViews = [NSHashTable weakObjectsHashTable];
    KTLog(@"TIDY installed %d/2", hide("_TtC11TalkAppBase23ShortFormChipRenderable", KTHideShorts) + hide("_TtC23FriendsFeedPresentation20FriendsTabGiftButton", KTHideGift));
}
