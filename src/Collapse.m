// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Some screens reserve a row for the ad even when no ad arrives. Collapse those rows.
#import "KT.h"
static const CGFloat kH = 0.5;   // not 0: a zero-height row gets no cell, so we could not re-check what it holds
static const void *kKey = &kKey;

static void addFit(const char *cn) {
    Class c = objc_getClass(cn); if (!c) { KTLog(@"COLLAPSE MISSING %s", cn); return; }
    SEL s = @selector(preferredLayoutAttributesFittingAttributes:);
    UICollectionViewLayoutAttributes *(*orig)(id, SEL, id) = (void *)class_getMethodImplementation(c, s);
    IMP imp = imp_implementationWithBlock(^(UICollectionViewCell *self, UICollectionViewLayoutAttributes *a) {
        if (!KTOn(KTAds)) {   // undo what we did to this cell while ads were hidden
            if (objc_getAssociatedObject(self, kKey)) { self.contentView.hidden = NO; self.clipsToBounds = NO; objc_setAssociatedObject(self, kKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            return orig(self, s, a);
        }
        objc_setAssociatedObject(self, kKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UICollectionViewLayoutAttributes *r = [a copy]; r.size = CGSizeMake(a.size.width, kH);
        self.clipsToBounds = YES; self.contentView.hidden = YES; return r;
    });
    class_replaceMethod(c, s, imp, method_getTypeEncoding(class_getInstanceMethod(UICollectionViewCell.class, s)));
}
static BOOL isAdRow(UITableViewCell *c) {
    static const char *names[] = {"_TtC11TalkAppBase12BizboardCell","_TtC11TalkAppBase23ChatsGlobalBizboardCell","_TtC9KakaoTalk18GlobalBizBoardCell","_TtC9KakaoTalk15ChatsListAdCell","_TtC8OpenLink28OpenChatsFeedADTableViewCell"};
    for (int i = 0; i < 5; i++) { Class k = objc_getClass(names[i]); if (k && [c isKindOfClass:k]) return YES; }
    return NO;
}
static CGFloat (*o_height)(id, SEL, UITableView *, NSIndexPath *);
static CGFloat n_height(id self, SEL c, UITableView *t, NSIndexPath *p) {
    return KTOn(KTAds) && [(NSSet *)objc_getAssociatedObject(t, kKey) containsObject:p] ? kH : o_height(self, c, t, p);
}
static void (*o_display)(id, SEL, UITableView *, UITableViewCell *, NSIndexPath *);
static void n_display(id self, SEL c, UITableView *t, UITableViewCell *cell, NSIndexPath *p) {
    o_display(self, c, t, cell, p);
    NSMutableSet *set = objc_getAssociatedObject(t, kKey);
    if (!set) { set = [NSMutableSet new]; objc_setAssociatedObject(t, kKey, set, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    BOOL ad = KTOn(KTAds) && isAdRow(cell); if (ad) cell.clipsToBounds = YES;
    if (ad == [set containsObject:p]) return;
    NSIndexPath *k = [NSIndexPath indexPathForRow:p.row inSection:p.section];
    ad ? [set addObject:k] : [set removeObject:k];
    __weak UITableView *w = t;   // ask the table for heights again
    dispatch_async(dispatch_get_main_queue(), ^{ if (w.window) [UIView performWithoutAnimation:^{ [w beginUpdates]; [w endUpdates]; }]; });
}
static BOOL swap(Class c, SEL s, IMP n, void **o) {
    unsigned k = 0; Method *ms = c ? class_copyMethodList(c, &k) : NULL; BOOL ok = NO;
    for (unsigned i = 0; i < k; i++) if (method_getName(ms[i]) == s) { *o = (void *)method_setImplementation(ms[i], n); ok = YES; }
    free(ms); return ok;
}

// News list: the ad's section has a fixed height, so the cell's own wish is ignored. Give that section a flat layout instead. Which section it
// is comes from the cell really shown there, checked again every time one is shown.
typedef NSCollectionLayoutSection *(^Provider)(NSInteger, id<NSCollectionLayoutEnvironment>);
static const void *kFlat = &kFlat;
@interface KTWeak : NSObject { @public __weak id v; } @end
@implementation KTWeak @end
static Provider boxed(Provider p, KTWeak *b) {
    return ^NSCollectionLayoutSection *(NSInteger i, id<NSCollectionLayoutEnvironment> e) {
        id l = b->v; NSIndexSet *flat = l ? objc_getAssociatedObject(l, kFlat) : nil;
        if (!KTOn(KTAds) || ![flat containsIndex:i]) return p(i, e);
        NSCollectionLayoutSize *z = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:kH]];
        NSCollectionLayoutSection *s = [NSCollectionLayoutSection sectionWithGroup:[NSCollectionLayoutGroup horizontalGroupWithLayoutSize:z subitems:@[[NSCollectionLayoutItem itemWithLayoutSize:z]]]];
        s.contentInsets = NSDirectionalEdgeInsetsMake(0, 0, 8, 0); return s;   // the first post has no room of its own above it
    };
}
typedef id (*Init1)(NS_RELEASES_ARGUMENT id, SEL, Provider) NS_RETURNS_RETAINED;
typedef id (*Init2)(NS_RELEASES_ARGUMENT id, SEL, Provider, id) NS_RETURNS_RETAINED;
static Init1 o_init1; static Init2 o_init2;
static id n_init1(NS_RELEASES_ARGUMENT id self, SEL c, Provider p) NS_RETURNS_RETAINED;
static id n_init1(NS_RELEASES_ARGUMENT id self, SEL c, Provider p) { KTWeak *b = [KTWeak new]; id r = o_init1(self, c, p ? boxed(p, b) : p); b->v = r; return r; }
static id n_init2(NS_RELEASES_ARGUMENT id self, SEL c, Provider p, id k) NS_RETURNS_RETAINED;
static id n_init2(NS_RELEASES_ARGUMENT id self, SEL c, Provider p, id k) { KTWeak *b = [KTWeak new]; id r = o_init2(self, c, p ? boxed(p, b) : p, k); b->v = r; return r; }
static void (*o_news)(id, SEL, UICollectionView *, UICollectionViewCell *, NSIndexPath *);
static void n_news(id self, SEL c, UICollectionView *v, UICollectionViewCell *cell, NSIndexPath *p) {
    o_news(self, c, v, cell, p);
    UICollectionViewLayout *l = v.collectionViewLayout; NSIndexSet *old = objc_getAssociatedObject(l, kFlat) ?: [NSIndexSet indexSet];
    Class k = objc_getClass("_TtC11TalkAppBase41BizboardCollectionCellWithoutSoundManager"); BOOL ad = KTOn(KTAds) && k && [cell isKindOfClass:k];
    if (ad) cell.clipsToBounds = YES;
    if (ad == [old containsIndex:p.section]) return;
    NSMutableIndexSet *now = [old mutableCopy]; if (ad) [now addIndex:p.section]; else [now removeIndex:p.section];
    objc_setAssociatedObject(l, kFlat, now, OBJC_ASSOCIATION_COPY_NONATOMIC);
    static int logged; if (logged++ < 20) KTLog(@"COLLAPSE news section=%ld ad=%d", (long)p.section, ad);
    __weak UICollectionView *w = v; dispatch_async(dispatch_get_main_queue(), ^{
        UICollectionView *x = w; if (!x) return; BOOL top = x.contentOffset.y <= -x.adjustedContentInset.top + 1;
        [UIView performWithoutAnimation:^{ [x.collectionViewLayout invalidateLayout]; [x layoutIfNeeded]; if (top) x.contentOffset = CGPointMake(x.contentOffset.x, -x.adjustedContentInset.top); }];
    });
}
static BOOL installNews(void) {
    Class k = UICollectionViewCompositionalLayout.class; Method a = class_getInstanceMethod(k, @selector(initWithSectionProvider:)), b = class_getInstanceMethod(k, @selector(initWithSectionProvider:configuration:));
    if (!a || !b || !swap(objc_getClass("_TtC23FriendsFeedPresentation25FriendsFeedViewController"), @selector(collectionView:willDisplayCell:forItemAtIndexPath:), (IMP)n_news, (void **)&o_news)) return NO;
    o_init1 = (Init1)method_setImplementation(a, (IMP)n_init1); o_init2 = (Init2)method_setImplementation(b, (IMP)n_init2); return YES;
}
void KTInstallCollapse(void) {
    addFit("_TtC11TalkAppBase41BizboardCollectionCellWithoutSoundManager");
    addFit("_TtC11TalkAppBase28GlobalBizboardCollectionCell");
    addFit("_TtC9KakaoTalk24ChatListADCollectionCell");
    addFit("_TtC23FriendsFeedPresentation16FriendFeedADCell");
    addFit("_TtC23FriendsFeedPresentation29FriendsListGlobalBizboardCell");
    Class v = objc_getClass("_TtC9KakaoTalk28OpenChatsTableViewController");
    SEL d = @selector(tableView:willDisplayCell:forRowAtIndexPath:), h = @selector(tableView:heightForRowAtIndexPath:);
    BOOL ok = class_getInstanceMethod(v, d) && class_getInstanceMethod(v, h) && swap(v, d, (IMP)n_display, (void **)&o_display) && swap(v, h, (IMP)n_height, (void **)&o_height);
    KTLog(@"COLLAPSE installed table=%d news=%d", ok, installNews());
}
