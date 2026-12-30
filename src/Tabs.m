// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Bottom tabs: choose which ones show, their order, and draw them with the system's own Liquid Glass tab bar.
// The app's bar (MainTabBarView) stays in place and keeps doing everything (hiding in rooms, switching, badges). Tabs are only hidden or moved
// inside its stack; the glass bar lies on top of the app's bar and passes each tap to the app's own button.
#import "KT.h"
#define TABVC "_TtC9KakaoTalk20MainTabBarController"
#define TABBAR "_TtC9KakaoTalk14MainTabBarView"
static NSArray *saved(NSString *k) { id a = KTGet(k); return [a isKindOfClass:NSArray.class] ? a : nil; }
// A tab is known by the class of its first screen, so a change of order in the app does not mix them up.
static const struct { __unsafe_unretained NSString *part, *key, *title, *icon; } kTabs[] = {
    {@"FriendsTab", @"friends", @"친구", @"person"}, {@"ChatsViewController", @"chats", @"채팅", @"bubble"}, {@"NowTab", @"now", @"지금", @"play.square"},
    {@"Shopper", @"shopping", @"쇼핑", @"bag"}, {@"MoreTab", @"more", @"더보기", @"ellipsis"},
};
enum { kCount = sizeof kTabs / sizeof *kTabs };
static __weak UITabBarController *gVC; static BOOL gSoon;
static NSString *keyOf(UIViewController *v) {
    UIViewController *r = [v isKindOfClass:UINavigationController.class] ? ((UINavigationController *)v).viewControllers.firstObject ?: v : v; NSString *a = KTClass(r), *b = KTClass(v);
    for (int i = 0; i < kCount; i++) if ([a containsString:kTabs[i].part] || [b containsString:kTabs[i].part]) return kTabs[i].key;
    return nil;
}
static int infoOf(NSString *k) { for (int i = 0; i < kCount; i++) if ([kTabs[i].key isEqualToString:k]) return i; return -1; }
static NSArray<NSString *> *order(void) {
    NSMutableArray *o = [NSMutableArray new]; for (id k in saved(@"tabs.order")) if ([k isKindOfClass:NSString.class] && infoOf(k) >= 0 && ![o containsObject:k]) [o addObject:k];
    for (int i = 0; i < kCount; i++) if (![o containsObject:kTabs[i].key]) [o addObject:kTabs[i].key];
    return o;
}
static BOOL hiddenTab(NSString *k) { return ![k isEqualToString:@"chats"] && [saved(@"tabs.hidden") containsObject:k]; }   // chats always stays, so no one is locked out
static UIView *child(UIView *v, Class c) { for (UIView *x in v.subviews) if ([x isKindOfClass:c]) return x; return nil; }
static UIView *named(UIView *v, NSString *n) { for (UIView *x in v.subviews) if ([KTClass(x) hasSuffix:n]) return x; return nil; }
static UILabel *shownLabel(UIView *v) {
    if ([v isKindOfClass:UILabel.class]) return !v.hidden && ((UILabel *)v).text.length ? (id)v : nil;
    for (UIView *x in v.subviews) { UILabel *l = shownLabel(x); if (l) return l; }
    return nil;
}
static void soon(void);

// Tells us when a badge or an icon of one of the app's buttons changes.
@interface KTTabWatch : NSObject @end
@implementation KTTabWatch
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x { if (NSThread.isMainThread) soon(); else dispatch_async(dispatch_get_main_queue(), ^{ soon(); }); }
@end
static KTTabWatch *watcher(void) { static KTTabWatch *w; static dispatch_once_t t; dispatch_once(&t, ^{ w = [KTTabWatch new]; }); return w; }
static void watch(id o, NSString *key) {
    static const void *kSeen = &kSeen; if (!o || objc_getAssociatedObject(o, kSeen)) return;
    objc_setAssociatedObject(o, kSeen, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [o addObserver:watcher() forKeyPath:key options:0 context:NULL];
}
static void watchLabels(UIView *v) { if ([v isKindOfClass:UILabel.class]) watch(v, @"text"); for (UIView *x in v.subviews) watchLabels(x); }

@interface KTGlassBar : UITabBar <UITabBarDelegate> @property (nonatomic, weak) UIView *app; @property (nonatomic, copy) NSArray<NSString *> *keys; @property (nonatomic, copy) NSArray<UIControl *> *buttons; @end
@implementation KTGlassBar
- (void)tabBar:(UITabBar *)t didSelectItem:(UITabBarItem *)i {
    NSUInteger n = [self.items indexOfObject:i]; if (n >= self.buttons.count) return;
    UIControl *b = self.buttons[n]; UIView *a = self.app;
    for (NSString *s in @[@"handleButtonTouchDown:", @"handleButtonTouchUpInside:"]) if ([a respondsToSelector:NSSelectorFromString(s)]) ((void (*)(id, SEL, id))objc_msgSend)(a, NSSelectorFromString(s), b);
    soon();
}
@end

// Inside the app's bar the bottom inset is the whole bar (82 instead of 34), which would squash the glass from 62 points to 14. The holder
// takes off all but the home indicator's part. In a room the app's inset drops to 34, so the right correction there is none, and it
// goes back to 82 afterwards. So the holder corrects itself at every change.
@interface KTHolder : UIViewController @property (nonatomic, weak) UIView *bar; - (void)follow; @end
@implementation KTHolder { BOOL _busy; }
- (void)follow {
    UIView *b = self.bar; if (!b.window || _busy) return;
    CGFloat want = b.window.safeAreaInsets.bottom, extra = MIN(0, want - b.safeAreaInsets.bottom);
    BOOL stuck = self.additionalSafeAreaInsets.bottom == extra && self.view.window && self.view.safeAreaInsets.bottom > want + 0.5;   // UIKit kept an old value
    if (self.additionalSafeAreaInsets.bottom == extra && !stuck) return;
    _busy = YES; if (stuck) self.additionalSafeAreaInsets = UIEdgeInsetsMake(0, 0, extra - 1, 0);
    self.additionalSafeAreaInsets = UIEdgeInsetsMake(0, 0, extra, 0); _busy = NO;
    KTLog(@"TABS inset app=%.0f window=%.0f correction=%.0f stuck=%d", b.safeAreaInsets.bottom, want, extra, stuck);
}
- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self follow];
}
@end
static const void *kButtons = &kButtons, *kGlass = &kGlass, *kIcon = &kIcon, *kIconOn = &kIconOn, *kHolder = &kHolder;
// "하단 탭 알림 배지": the app shows and hides its badges itself, so they are made clear and not hidden, and are right again at once when switched off.
static BOOL isBadge(UIView *v) { return [KTClass(v) hasSuffix:@"UnreadBadge"] || [KTClass(v) hasSuffix:@"UnreadDotBadge"]; }
static void clear(UIView *button) { CGFloat a = KTOn(KTHideBadges) ? 0 : 1; for (UIView *v in button.subviews) if (isBadge(v) && v.alpha != a) v.alpha = a; }
static void glass(UIView *bar, UIStackView *stack, NSArray<UIControl *> *buttons, NSArray<NSString *> *keys, NSUInteger selected) {
    KTGlassBar *g = objc_getAssociatedObject(bar, kGlass); BOOL want = NO; if (@available(iOS 26.0, *)) want = KTOn(KTGlassTabs);
    UIView *back = child(bar, UIImageView.class);
    if (!want) { if (g) { [((UIViewController *)objc_getAssociatedObject(bar, kHolder)).view removeFromSuperview]; objc_setAssociatedObject(bar, kHolder, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); objc_setAssociatedObject(bar, kGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); stack.alpha = 1; back.alpha = 1; bar.clipsToBounds = YES; } return; }
    if (!g) {
        KTHolder *made = [KTHolder new]; made.bar = bar; made.view.frame = bar.bounds; made.view.backgroundColor = nil; objc_setAssociatedObject(bar, kHolder, made, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [bar addSubview:made.view];
        g = [[KTGlassBar alloc] initWithFrame:bar.bounds]; g.delegate = g; g.app = bar; g.tintColor = UIColor.labelColor; g.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [made.view addSubview:g]; objc_setAssociatedObject(bar, kGlass, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC); KTLog(@"TABS glass made");
    }
    KTHolder *hold = objc_getAssociatedObject(bar, kHolder); [hold follow];
    stack.alpha = 0; back.alpha = 0; bar.clipsToBounds = NO; if (!CGRectEqualToRect(hold.view.frame, bar.bounds)) hold.view.frame = bar.bounds;
    if (![g.keys isEqualToArray:keys] || ![g.buttons isEqualToArray:buttons]) {
        NSMutableArray *items = [NSMutableArray new];
        for (NSUInteger i = 0; i < buttons.count; i++) { int f = infoOf(keys[i]); UITabBarItem *t = [[UITabBarItem alloc] initWithTitle:f < 0 ? nil : kTabs[f].title image:nil tag:i]; [items addObject:t]; }
        g.buttons = buttons; g.keys = keys; [g setItems:items animated:NO];
    }
    [buttons enumerateObjectsUsingBlock:^(UIControl *b, NSUInteger i, BOOL *stop) {
        UITabBarItem *t = g.items[i]; UIImageView *v = (id)child(b, UIImageView.class); watch(v, @"image");
        // The app draws a filled icon while a tab is selected; remember each kind when it is first seen.
        if (v.image) objc_setAssociatedObject(b, b.selected ? kIconOn : kIcon, [v.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIImage *off = objc_getAssociatedObject(b, kIcon), *on = objc_getAssociatedObject(b, kIconOn);
        if (t.image != (off ?: on)) t.image = off ?: on;
        if (t.selectedImage != (on ?: off)) t.selectedImage = on ?: off;
        UIView *n = named(b, @"UnreadBadge"), *d = named(b, @"UnreadDotBadge"); watch(n, @"hidden"); watch(d, @"hidden"); watchLabels(n);
        NSString *s = KTOn(KTHideBadges) ? nil : n && !n.hidden ? shownLabel(n).text ?: @"" : d && !d.hidden ? @"" : nil;
        if (s != t.badgeValue && ![s isEqualToString:t.badgeValue]) t.badgeValue = s;
    }];
    UITabBarItem *cur = nil; for (NSUInteger i = 0; i < buttons.count; i++) if (buttons[i].tag == 0 && [objc_getAssociatedObject(bar, kButtons) indexOfObject:buttons[i]] == selected) cur = g.items[i];
    if (g.selectedItem != cur) g.selectedItem = cur;
}
static void apply(UITabBarController *t) {
    UIView *bar = nil; Class c = objc_getClass(TABBAR); for (UIView *x in t.view.subviews) if ([x isKindOfClass:c]) bar = x;
    UIStackView *stack = (id)child(bar, UIStackView.class); if (!stack) return;
    NSArray<UIControl *> *all = objc_getAssociatedObject(bar, kButtons);   // in the app's own order
    if (all.count != stack.arrangedSubviews.count || ![[NSSet setWithArray:all] isEqualToSet:[NSSet setWithArray:stack.arrangedSubviews]]) { all = stack.arrangedSubviews; objc_setAssociatedObject(bar, kButtons, all, OBJC_ASSOCIATION_COPY_NONATOMIC); }
    for (UIView *b in all) clear(b);
    if (all.count != t.viewControllers.count) { KTLog(@"TABS %lu buttons for %lu screens, left alone", (unsigned long)all.count, (unsigned long)t.viewControllers.count); return; }
    NSMutableDictionary<NSString *, UIControl *> *by = [NSMutableDictionary new]; NSMutableArray *unknown = [NSMutableArray new];
    for (NSUInteger i = 0; i < all.count; i++) { NSString *k = keyOf(t.viewControllers[i]); if (k && !by[k]) by[k] = all[i]; else [unknown addObject:all[i]]; }
    NSMutableArray *want = [NSMutableArray new], *shown = [NSMutableArray new], *keys = [NSMutableArray new];
    for (NSString *k in order()) if (by[k]) { [want addObject:by[k]]; BOOL h = hiddenTab(k); if (by[k].hidden != h) by[k].hidden = h; if (!h) { [shown addObject:by[k]]; [keys addObject:k]; } }
    for (UIControl *b in unknown) { [want addObject:b]; [shown addObject:b]; [keys addObject:@"?"]; }   // a tab this version does not know is never hidden
    if (![stack.arrangedSubviews isEqualToArray:want]) for (NSUInteger i = 0; i < want.count; i++) [stack insertArrangedSubview:want[i] atIndex:i];
    glass(bar, stack, shown, keys, t.selectedIndex);
}
static void soon(void) {
    if (gSoon) return; gSoon = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ gSoon = NO; UITabBarController *t = gVC; if (t.isViewLoaded) apply(t); });
}
void KTTabsChanged(void) { soon(); }
static void (*o_layout)(id, SEL); static void n_layout(UITabBarController *s, SEL c) { o_layout(s, c); gVC = s; apply(s); KTWelcomeSoon(s); }
static void (*o_sel)(id, SEL, BOOL); static void n_sel(id s, SEL c, BOOL on) { o_sel(s, c, on); soon(); }
static BOOL own(const char *cn, SEL s, IMP n, void **o) {
    Class k = objc_getClass(cn); unsigned z = 0; Method *ms = k ? class_copyMethodList(k, &z) : NULL; BOOL ok = NO;
    for (unsigned i = 0; i < z; i++) if (method_getName(ms[i]) == s) { *o = (void *)method_setImplementation(ms[i], n); ok = YES; }
    free(ms); return ok;
}
static void n_added(UIView *s, SEL c, UIView *v) {   // a badge that is made later
    struct objc_super u = {s, UIControl.class}; ((void (*)(struct objc_super *, SEL, id))objc_msgSendSuper)(&u, c, v); if (isBadge(v)) { clear(s); soon(); }
}
void KTInstallTabs(void) {
    Class b = objc_getClass("_TtC9KakaoTalk16MainTabBarButton"); if (b) class_addMethod(b, @selector(didAddSubview:), (IMP)n_added, "v@:@");
    int n = own(TABVC, @selector(viewDidLayoutSubviews), (IMP)n_layout, (void **)&o_layout) + own("_TtC9KakaoTalk16MainTabBarButton", @selector(setSelected:), (IMP)n_sel, (void **)&o_sel);
    KTLog(@"TABS installed %d/2", n);
}

// The screen for choosing tabs.
@interface KTTabSettings : UITableViewController @end
@implementation KTTabSettings { NSMutableArray<NSString *> *_o; }
- (void)viewDidLoad { [super viewDidLoad]; self.title = @"하단 탭"; KTPaintList(self.tableView); _o = [order() mutableCopy]; self.tableView.editing = YES; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s ? _o.count : 1; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return s ? @"표시할 탭 및 순서" : @"스타일"; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return s ? @"오른쪽 핸들을 끌어 순서를 변경할 수 있습니다. 채팅 탭은 숨길 수 없으며, 숨긴 탭의 기능은 그대로 유지됩니다." : nil; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; c.selectionStyle = UITableViewCellSelectionStyleNone;
    UIListContentConfiguration *k = UIListContentConfiguration.subtitleCellConfiguration; k.secondaryTextProperties.color = UIColor.secondaryLabelColor; UISwitch *s = [UISwitch new];
    if (p.section) {
        int f = infoOf(_o[p.row]); k.text = kTabs[f].title; k.image = [UIImage systemImageNamed:kTabs[f].icon]; s.on = !hiddenTab(_o[p.row]); s.enabled = ![_o[p.row] isEqualToString:@"chats"]; s.tag = f;
        [s addTarget:self action:@selector(flip:) forControlEvents:UIControlEventValueChanged];
    } else {
        BOOL can = NO; if (@available(iOS 26.0, *)) can = YES;
        k.text = @"Liquid Glass 탭 바"; k.secondaryText = can ? @"iOS 기본 탭 바 스타일을 적용합니다" : @"iOS 26 이상에서 사용할 수 있습니다"; s.on = can && KTOn(KTGlassTabs); s.enabled = can;
        [s addTarget:self action:@selector(look:) forControlEvents:UIControlEventValueChanged];
    }
    s.accessibilityLabel = k.text; c.contentConfiguration = k; c.accessoryView = s; c.editingAccessoryView = s; c.showsReorderControl = p.section == 1; KTPaint(c); return c;
}
- (void)look:(UISwitch *)s { KTSetOn(KTGlassTabs, s.on); soon(); }
- (void)flip:(UISwitch *)s {
    NSMutableArray *h = [(saved(@"tabs.hidden") ?: @[]) mutableCopy]; NSString *k = kTabs[s.tag].key; [h removeObject:k]; if (!s.on) [h addObject:k];
    KTPut(@"tabs.hidden", h); KTLog(@"TABS %@ %@", k, s.on ? @"shown" : @"hidden"); soon();
}
- (UITableViewCellEditingStyle)tableView:(UITableView *)t editingStyleForRowAtIndexPath:(NSIndexPath *)p { return UITableViewCellEditingStyleNone; }
- (BOOL)tableView:(UITableView *)t shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)p { return NO; }
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)p { return p.section == 1; }
- (NSIndexPath *)tableView:(UITableView *)t targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)a toProposedIndexPath:(NSIndexPath *)b { return b.section == 1 ? b : [NSIndexPath indexPathForRow:0 inSection:1]; }
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)a toIndexPath:(NSIndexPath *)b { NSString *k = _o[a.row]; [_o removeObjectAtIndex:a.row]; [_o insertObject:k atIndex:b.row]; KTPut(@"tabs.order", _o.copy); soon(); }
@end
UIViewController *KTMakeTabSettings(void) { return [[KTTabSettings alloc] initWithStyle:UITableViewStyleInsetGrouped]; }
