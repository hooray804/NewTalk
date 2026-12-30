// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// News in the friends tab with only the posts of friends: patch.py leaves the other entries out while the answer is read. What is left of a page may not fill
// the screen, and the app asks for the next page only when a list longer than the screen is at its end. So bring it there for a moment, as long as the
// row that says "loading" is in view.
#import "KT.h"
static const void *kBusy = &kBusy;
static __weak UICollectionView *gList;   // the news
static CGFloat room(UICollectionView *v) { UIEdgeInsets i = v.adjustedContentInset; return v.bounds.size.height - i.top - i.bottom; }
static int waits(UICollectionView *v) {   // 1 = for the next page, 2 = that too, but the list is being moved
    if (!v.window || v.contentSize.height < 2 || v.contentSize.height > room(v)) return 0;
    for (UICollectionViewCell *c in v.visibleCells) if ([NSStringFromClass(c.class) hasSuffix:@"FriendFeedLoadingCell"]) return v.isDragging || v.isDecelerating || v.refreshControl.isRefreshing ? 2 : 1;
    return 0;
}
static void more(UICollectionView *v, int left) {
    __weak UICollectionView *w = v; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        UICollectionView *x = w; if (!x) return; int now = left > 0 && KTOn(KTFriendPosts) ? waits(x) : 0; if (!now) { objc_setAssociatedObject(x, kBusy, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
        if (now == 2) { more(x, left); return; }
        id<UICollectionViewDelegate> d = x.delegate; UIEdgeInsets was = x.contentInset, in = was; CGPoint at = x.contentOffset; in.bottom += room(x) - x.contentSize.height + 1;   // one point longer than the screen
        [UIView performWithoutAnimation:^{ x.contentInset = in; x.contentOffset = CGPointMake(at.x, 1 - x.adjustedContentInset.top); if ([d respondsToSelector:@selector(scrollViewDidScroll:)]) [d scrollViewDidScroll:x]; x.contentInset = was; x.contentOffset = at; }];
        KTLog(@"FEED next page asked for, %d left", left); more(x, left - 1);
    });
}
static void begin(UICollectionView *v) {
    if (!v || !KTOn(KTFriendPosts) || objc_getAssociatedObject(v, kBusy)) return;   // how long the list is counts a second later: now the heights may still be guesses
    objc_setAssociatedObject(v, kBusy, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); more(v, 15);
}
void KTFeedShown(UICollectionView *v) { if (gList != v) gList = v; begin(v); }   // a row of the news is about to be shown: also those of a page that came late
// While another screen was in front nothing was asked for, and coming back shows no row anew.
static void (*o_seen)(id, SEL, BOOL);
static void n_seen(UIViewController *self, SEL c, BOOL a) { o_seen(self, c, a); UICollectionView *v = gList; if ([v isDescendantOfView:self.view]) begin(v); }
void KTInstallFeed(void) { KTLog(@"FEED installed %d", KTHook("_TtC23FriendsFeedPresentation25FriendsFeedViewController", "viewDidAppear:", (IMP)n_seen, (void **)&o_seen)); }
