// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

#import "Page.h"
@implementation KTItem
- (instancetype)init { if ((self = [super init])) _feature = -1; return self; }
@end
@implementation KTSection @end
KTItem *KTRow(NSString *t, NSString *n) { KTItem *i = [KTItem new]; i.title = t; i.note = n; return i; }
KTItem *KTSwitch(KTFeature f, NSString *t, NSString *n) { KTItem *i = KTRow(t, n); i.feature = f; i.needsSites = !(f == KTAds || f == KTWebAds || f == KTShortAds || f == KTBrowser || f == KTPhotoInfo || f == KTReadTimes || f == KTLogging || f == KTHideGift || f == KTHideBadges || f == KTNoSentry); return i; }
KTItem *KTLink(NSString *icon, UIColor *color, NSString *t, NSString *n, UIViewController *(^open)(void)) { KTItem *i = KTRow(t, n); i.icon = icon; i.color = color; i.open = open; return i; }
KTSection *KTGroup(NSString *h, NSArray<KTItem *> *items, NSString *f) { KTSection *s = [KTSection new]; s.header = h; s.items = items; s.footer = f; return s; }
// A sheet at half height and one at full height have different greys, and rows made in one keep theirs in the other. So take the greys of a raised view always.
static UIColor *raised(UIColor *c) { return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) { return [c resolvedColorWithTraitCollection:[t traitCollectionByModifyingTraits:^(id<UIMutableTraits> m) { m.userInterfaceLevel = UIUserInterfaceLevelElevated; }]]; }]; }
void KTPaint(UITableViewCell *c) {
    c.configurationUpdateHandler = ^(UITableViewCell *x, UICellConfigurationState *s) { UIBackgroundConfiguration *b = [UIBackgroundConfiguration.listCellConfiguration updatedConfigurationForState:s]; b.backgroundColor = s.highlighted || s.selected ? raised(UIColor.systemGray4Color) : raised(UIColor.secondarySystemGroupedBackgroundColor); x.backgroundConfiguration = b; };
}
void KTPaintList(UITableView *t) { t.backgroundColor = raised(UIColor.systemGroupedBackgroundColor); }
static UIImage *tile(NSString *name, UIColor *color) {   // a white symbol on a colored tile, as in iOS settings
    static NSCache *c; if (!c) c = [NSCache new]; NSArray *key = @[name, color ?: NSNull.null]; UIImage *m = [c objectForKey:key]; if (m) return m;
    UIImage *s = [[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal]; CGRect r = CGRectMake(0, 0, 30, 30);
    m = [[[UIGraphicsImageRenderer alloc] initWithBounds:r] imageWithActions:^(UIGraphicsImageRendererContext *x) { [color setFill]; [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:7] fill]; CGSize z = s.size; [s drawAtPoint:CGPointMake((30 - z.width) / 2, (30 - z.height) / 2)]; }];
    m = [m imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal]; [c setObject:m forKey:key]; return m;
}
BOOL KTMatches(NSString *in, NSArray<NSString *> *terms) {   // all of them, whatever the case and the spaces
    NSString *h = [in stringByReplacingOccurrencesOfString:@" " withString:@""]; for (NSString *t in terms) if (t.length && [h rangeOfString:t options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location == NSNotFound) return NO; return YES;
}
// Bars from one color, the highest in full strength and with its number; the others step back.
@interface KTBars : UIView @property (nonatomic, copy) NSArray<NSNumber *> *bars; @property (nonatomic, copy) NSDictionary<NSNumber *, NSString *> *marks; @end
@implementation KTBars
- (void)drawRect:(CGRect)r {
    NSUInteger n = _bars.count; double top = 0; NSUInteger high = 0; for (NSUInteger i = 0; i < n; i++) if (_bars[i].doubleValue > top) { top = _bars[i].doubleValue; high = i; } if (!n) return;
    UIFont *f = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular]; CGFloat w = self.bounds.size.width / n, gap = MIN(4, MAX(1.5, w * .22)), base = self.bounds.size.height - 18, room = base - 18;
    void (^say)(NSString *, CGFloat, CGFloat, UIColor *) = ^(NSString *t, CGFloat x, CGFloat y, UIColor *c) { NSDictionary *a = @{NSFontAttributeName: f, NSForegroundColorAttributeName: c}; CGSize z = [t sizeWithAttributes:a]; [t drawAtPoint:CGPointMake(MIN(MAX(0, x - z.width / 2), self.bounds.size.width - z.width), y) withAttributes:a]; };
    for (NSUInteger i = 0; i < n; i++) {
        double v = _bars[i].doubleValue; CGFloat h = top > 0 && v > 0 ? MAX(2, room * v / top) : 0; [(i == high ? UIColor.systemBlueColor : [UIColor.systemBlueColor colorWithAlphaComponent:.4]) setFill];
        CGFloat q = MIN(3, MIN(h, w - gap) / 2); if (h > 0) [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(i * w + gap / 2, base - h, w - gap, h) byRoundingCorners:UIRectCornerTopLeft | UIRectCornerTopRight cornerRadii:CGSizeMake(q, q)] fill]; if (_marks[@(i)]) say(_marks[@(i)], i * w + w / 2, base + 4, UIColor.secondaryLabelColor);
    }
    [UIColor.separatorColor setFill]; UIRectFill(CGRectMake(0, base, self.bounds.size.width, 1 / self.traitCollection.displayScale));
    if (top > 0) say([NSNumberFormatter localizedStringFromNumber:_bars[high] numberStyle:NSNumberFormatterDecimalStyle], high * w + w / 2, base - room - 16, UIColor.labelColor);
}
@end
static void point(UITableViewCell *c, BOOL out) { c.accessoryView.subviews.firstObject.transform = out ? CGAffineTransformMakeRotation(M_PI) : CGAffineTransformIdentity; c.accessibilityValue = out ? @"펼쳐짐" : @"접힘"; }   // the arrow of a row that folds out
@interface KTPage () <UISearchResultsUpdating> @end
@implementation KTPage { NSArray<KTSection *> *(^_build)(void); NSArray<KTSection *> *_s; NSTimer *_timer; NSMutableSet<NSString *> *_out; }   // _out: the rows that are folded out, by title
- (NSArray<KTSection *> *)groups { return _build(); }
- (NSString *)asked { return [self.navigationItem.searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]; }
- (void)fold:(KTItem *)i at:(NSIndexPath *)p {   // only the rows below it come or go, the others stay as they are and make room
    if (!_out) _out = [NSMutableSet set]; BOOL out = ![_out containsObject:i.title]; if (out) [_out addObject:i.title]; else [_out removeObject:i.title]; NSArray<KTSection *> *was = _s; _s = [self now]; BOOL same = was.count == _s.count;
    for (NSInteger n = 0; same && n < (NSInteger)_s.count; n++) if (n != p.section && was[n].items.count != _s[n].items.count) same = NO; NSInteger more = same ? (NSInteger)_s[p.section].items.count - (NSInteger)was[p.section].items.count : 0;
    if (out ? more <= 0 : more >= 0) { [self.tableView reloadData]; return; } NSMutableArray *rows = [NSMutableArray array]; for (NSInteger n = 1; n <= labs(more); n++) [rows addObject:[NSIndexPath indexPathForRow:p.row + n inSection:p.section]];
    UITableViewCell *c = [self.tableView cellForRowAtIndexPath:p]; [UIView animateWithDuration:.3 animations:^{ point(c, out); }];
    [self.tableView performBatchUpdates:^{ if (out) [self.tableView insertRowsAtIndexPaths:rows withRowAnimation:UITableViewRowAnimationTop]; else [self.tableView deleteRowsAtIndexPaths:rows withRowAnimation:UITableViewRowAnimationTop]; } completion:nil];
}
- (NSArray<KTSection *> *)now {   // the rows to show, with those that are folded out
    NSArray<KTSection *> *all = self.within || self.hunt ? [self find] : _build(); if (!_out.count) return all; NSMutableArray *o = [NSMutableArray array];
    for (KTSection *s in all) { NSMutableArray *a = [NSMutableArray array]; for (KTItem *i in s.items) { [a addObject:i]; if (i.inside && [_out containsObject:i.title]) for (KTItem *x in i.inside()) { x.inner = YES; [a addObject:x]; } } [o addObject:KTGroup(s.header, a, s.footer)]; } return o;
}
- (NSArray<KTSection *> *)find {   // what is shown now: the page, or the rows that match, under the names of their pages. They work there as well
    NSString *q = self.asked; if (!q.length) return _build(); NSArray *terms = [q componentsSeparatedByString:@" "]; NSMutableArray *o = [NSMutableArray array]; if (self.hunt) return self.hunt(terms);
    for (KTPage *p in self.within()) { NSMutableArray *hit = [NSMutableArray array]; for (KTSection *s in p.groups) for (KTItem *i in s.items) if (KTMatches([@[p.title ?: @"", s.header ?: @"", i.title ?: @"", i.note ?: @"", i.words ?: @""] componentsJoinedByString:@"\n"], terms)) [hit addObject:i]; if (hit.count) [o addObject:KTGroup(p.title, hit, nil)]; }
    return o.count ? o : @[KTGroup(nil, @[KTRow(@"검색 결과가 없습니다", @"다른 검색어로 다시 시도해 주세요")], nil)];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)c { [self again]; }
+ (instancetype)title:(NSString *)t build:(NSArray<KTSection *> *(^)(void))b { KTPage *p = [[self alloc] initWithStyle:UITableViewStyleInsetGrouped]; p.title = t; p->_build = [b copy]; return p; }
- (void)viewDidLoad {
    [super viewDidLoad]; KTPaintList(self.tableView);   // the rows are made in viewWillAppear:
    if (self.navigationController.viewControllers.firstObject == self) self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    if (self.within || self.hunt) {
        UISearchController *c = [[UISearchController alloc] initWithSearchResultsController:nil]; c.searchResultsUpdater = self; c.obscuresBackgroundDuringPresentation = NO; c.searchBar.placeholder = self.seek ?: @"설정 검색"; self.navigationItem.searchController = c; self.navigationItem.hidesSearchBarWhenScrolling = NO; self.definesPresentationContext = YES;
        self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    }
    if (self.refresh) { self.refreshControl = [UIRefreshControl new]; [self.refreshControl addTarget:self action:@selector(pulled) forControlEvents:UIControlEventValueChanged]; }
}
// While searching, the search field is what this page presents, so anything else has to come from there.
- (void)presentViewController:(UIViewController *)v animated:(BOOL)a completion:(void (^)(void))f { UISearchController *s = self.navigationItem.searchController; if (s.active && s != v && s.presentingViewController) [s presentViewController:v animated:a completion:f]; else [super presentViewController:v animated:a completion:f]; }
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)pulled { self.refresh(self); [self.refreshControl endRefreshing]; }
- (void)again { _s = [self now]; [self.tableView reloadData]; }
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a]; [self again]; __weak KTPage *w = self; [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { if (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground) [w tick]; }];   // kept awake in the background, but nobody is looking there
}
- (void)viewDidDisappear:(BOOL)a { [super viewDidDisappear:a]; [_timer invalidate]; _timer = nil; }
- (void)tick { for (NSIndexPath *p in self.tableView.indexPathsForVisibleRows) { KTItem *i = [self at:p]; UITableViewCell *c = i.value ? [self.tableView cellForRowAtIndexPath:p] : nil; UIListContentConfiguration *k = (id)c.contentConfiguration; if (!k) continue; NSString *v = i.value(); if (![k.secondaryText isEqual:v]) { k.secondaryText = v; c.contentConfiguration = k; } } }
- (KTItem *)at:(NSIndexPath *)p { return p.section < (NSInteger)_s.count && p.row < (NSInteger)_s[p.section].items.count ? _s[p.section].items[p.row] : nil; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return _s.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _s[s].items.count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return _s[s].header; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return _s[s].footer; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    KTItem *i = [self at:p]; UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; BOOL can = i.tap || i.open || i.inside; c.selectionStyle = can ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (i.bars) {
        KTBars *b = [KTBars new]; b.bars = i.bars; b.marks = i.marks; b.backgroundColor = UIColor.clearColor; b.contentMode = UIViewContentModeRedraw; b.isAccessibilityElement = YES; b.accessibilityLabel = i.title; b.accessibilityValue = i.note; b.translatesAutoresizingMaskIntoConstraints = NO; [c.contentView addSubview:b]; UILayoutGuide *g = c.contentView.layoutMarginsGuide;
        NSLayoutConstraint *h = [b.heightAnchor constraintEqualToConstant:132]; h.priority = UILayoutPriorityDefaultHigh; [NSLayoutConstraint activateConstraints:@[[b.leadingAnchor constraintEqualToAnchor:g.leadingAnchor], [b.trailingAnchor constraintEqualToAnchor:g.trailingAnchor], [b.topAnchor constraintEqualToAnchor:c.contentView.topAnchor constant:12], [b.bottomAnchor constraintEqualToAnchor:c.contentView.bottomAnchor constant:-10], h]]; KTPaint(c); return c;
    }
    UIListContentConfiguration *k = i.value ? UIListContentConfiguration.valueCellConfiguration : UIListContentConfiguration.subtitleCellConfiguration;
    k.text = i.title; k.secondaryText = i.value ? i.value() : i.note; k.secondaryTextProperties.color = UIColor.secondaryLabelColor; if (!i.value) k.textToSecondaryTextVerticalPadding = 2;
    if (i.danger) k.textProperties.color = UIColor.systemRedColor; else if (i.choice) k.textProperties.color = UIColor.labelColor; else if (i.whole) k.textProperties.numberOfLines = 0; else if (i.opens) k.textProperties.numberOfLines = 4; else if (i.tap && !i.open) k.textProperties.color = self.view.tintColor;
    if (i.icon) { k.image = tile(i.icon, i.color); k.imageToTextPadding = 14; }
    if (i.state != KTPlain) { k.image = [UIImage systemImageNamed:i.state == KTGood ? @"checkmark.circle.fill" : i.state == KTWarn ? @"exclamationmark.triangle.fill" : @"questionmark.circle"]; k.imageProperties.tintColor = i.state == KTGood ? UIColor.systemGreenColor : i.state == KTWarn ? UIColor.systemOrangeColor : UIColor.secondaryLabelColor; k.image.accessibilityLabel = i.state == KTGood ? @"문제 없음" : i.state == KTWarn ? @"확인 필요" : @"알 수 없음"; }
    if (i.feature >= 0 || i.isOn) {
        UISwitch *s = [UISwitch new]; s.on = i.isOn ? i.isOn() : KTOn((KTFeature)i.feature); s.tag = i.feature; s.enabled = !i.needsSites || KTSitesReady(); s.accessibilityLabel = i.title; c.accessoryView = s; __weak KTPage *w = self;
        [s addAction:[UIAction actionWithHandler:^(UIAction *a) { UISwitch *x = a.sender; BOOL on = x.on; if (i.warning && on != i.warnsOff) { [x setOn:!on animated:YES]; NSString *b = on ? @"켜기" : @"끄기"; [w ask:[NSString stringWithFormat:@"'%@' %@ 전 확인", i.title, b] note:i.warning button:b then:^{ if (i.feature >= 0) KTSetOn((KTFeature)i.feature, on); if (i.flip) i.flip(on); [w again]; }]; return; }
            if (i.feature >= 0) KTSetOn((KTFeature)i.feature, on); if (i.flip) i.flip(on); if (i.isOn) [w again]; }] forControlEvents:UIControlEventValueChanged];
    }
    if (i.inside) { UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]]; v.tintColor = UIColor.tertiaryLabelColor; c.accessoryView = [[UIView alloc] initWithFrame:v.bounds]; [c.accessoryView addSubview:v]; point(c, [_out containsObject:i.title]); }
    if (i.inner) { NSDirectionalEdgeInsets m = k.directionalLayoutMargins; m.leading += 16; k.directionalLayoutMargins = m; }
    if (i.picked) c.accessoryType = UITableViewCellAccessoryCheckmark;
    if (i.open || i.opens) c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.contentConfiguration = k; KTPaint(c); return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p { [t deselectRowAtIndexPath:p animated:YES]; KTItem *i = [self at:p]; if (i.open) [self.navigationController pushViewController:i.open() animated:YES]; else if (i.inside) [self fold:i at:p]; else if (i.tap) i.tap(self); }
- (void)ask:(NSString *)t note:(NSString *)n button:(NSString *)b then:(void (^)(void))f {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:n preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; [a addAction:[UIAlertAction actionWithTitle:b style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { f(); }]]; [self presentViewController:a animated:YES completion:nil];
}
@end
