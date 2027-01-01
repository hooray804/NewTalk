// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// The groups of services in the More tab (life, shopping, wallet, ...) in an order of the user's own, and without the ones not wanted.
// The app makes the list from its server's answer; patch.py reports it each time the screen reads it. The rest of that tab (weather, news) is not a list.
#import "Page.h"
#import <malloc/malloc.h>
typedef struct { uint64_t name[2], about[2]; void *services; } Group;   // MoreTabServiceCategory, 40 bytes in the array
_Static_assert(sizeof(Group) == 40, "group size");
static NSArray<NSString *> *names(NSString *key) { NSMutableArray *o = [NSMutableArray array]; id a = KTGet(key); if ([a isKindOfClass:NSArray.class]) for (id s in a) if ([s isKindOfClass:NSString.class]) [o addObject:s]; return o; }
static NSArray<NSString *> *order(void) {   // all known ones: the user's order first, then those that came later, as the app has them
    NSMutableArray *o = [names(@"more.order") mutableCopy], *seen = [names(@"more.seen") mutableCopy]; NSMutableArray *gone = [NSMutableArray array]; for (NSString *s in o) if (![seen containsObject:s]) [gone addObject:s]; [o removeObjectsInArray:gone];
    for (NSString *s in seen) if (![o containsObject:s]) [o addObject:s]; return o;
}
static void onGroups(void *a, void *b, uint64_t *list) {   // list: a Swift array; the count is its third word, the elements start after the fourth
    if (!list || !NSThread.isMainThread || !list[2] || list[2] > 64 || !malloc_size(list)) return; uint64_t n = list[2]; Group *g = (Group *)(list + 4), out[64];
    NSMutableArray<NSString *> *now = [NSMutableArray array]; for (uint64_t i = 0; i < n; i++) { NSString *s = KTText(g[i].name[0], g[i].name[1]); [now addObject:s.copy ?: @""]; }
    NSArray<NSString *> *hidden = names(@"more.hidden"), *seen = names(@"more.seen"); NSMutableArray *all = [now mutableCopy]; for (NSString *s in seen) if (![all containsObject:s] && [hidden containsObject:s]) [all addObject:s];   // the list may be one that went through here before
    if (![[NSSet setWithArray:all] isEqualToSet:[NSSet setWithArray:seen]]) KTPut(@"more.seen", all);
    NSArray *want = order(); uint64_t k = 0; BOOL took[64] = {0};
    for (NSString *s in want) for (uint64_t i = 0; i < n; i++) if (!took[i] && [now[i] isEqual:s]) { took[i] = YES; if (![hidden containsObject:s]) out[k++] = g[i]; }
    for (uint64_t i = 0; i < n; i++) if (!took[i]) out[k++] = g[i];
    if (k == n && !memcmp(g, out, n * sizeof *g)) return;
    memcpy(g, out, k * sizeof *g); list[2] = k; static uint64_t was; if (was != n * 64 + k) KTLog(@"MORE groups=%llu shown=%llu", n, k); was = n * 64 + k;   // the screen reads it many times
}
@interface KTMoreSettings : UITableViewController @end
@implementation KTMoreSettings { NSMutableArray<NSString *> *_o; }
- (void)viewDidLoad { [super viewDidLoad]; self.title = @"더보기 탭 메뉴"; KTPaintList(self.tableView); _o = [order() mutableCopy]; self.tableView.editing = YES; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return MAX(1, (NSInteger)_o.count); }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @"표시할 메뉴 및 순서"; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return _o.count ? @"오른쪽 핸들을 끌어 순서를 변경할 수 있으며, 앱을 재시작하면 적용됩니다. 상단 아이콘, 카카오 나우, 날씨는 위치가 고정되어 있어 이동할 수 없습니다." : nil; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; c.selectionStyle = UITableViewCellSelectionStyleNone; UIListContentConfiguration *k = UIListContentConfiguration.subtitleCellConfiguration;
    if (!_o.count) { k.text = @"메뉴 목록이 없습니다"; k.secondaryText = @"더보기 탭을 한 번 연 뒤 다시 확인해 주세요"; k.secondaryTextProperties.color = UIColor.secondaryLabelColor; c.contentConfiguration = k; KTPaint(c); return c; }
    NSString *n = _o[p.row]; k.text = n; UISwitch *s = [UISwitch new]; s.on = ![names(@"more.hidden") containsObject:n]; s.accessibilityLabel = n;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) { NSMutableArray *h = [names(@"more.hidden") mutableCopy]; [h removeObject:n]; if (!((UISwitch *)a.sender).on) [h addObject:n]; KTPut(@"more.hidden", h); }] forControlEvents:UIControlEventValueChanged];
    c.contentConfiguration = k; c.editingAccessoryView = s; c.accessoryView = s; c.showsReorderControl = YES; KTPaint(c); return c;
}
- (UITableViewCellEditingStyle)tableView:(UITableView *)t editingStyleForRowAtIndexPath:(NSIndexPath *)p { return UITableViewCellEditingStyleNone; }
- (BOOL)tableView:(UITableView *)t shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)p { return NO; }
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)p { return _o.count > 1; }
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)a toIndexPath:(NSIndexPath *)b { NSString *k = _o[a.row]; [_o removeObjectAtIndex:a.row]; [_o insertObject:k atIndex:b.row]; KTPut(@"more.order", _o.copy); }
@end
UIViewController *KTMakeMoreSettings(void) { return [[KTMoreSettings alloc] initWithStyle:UITableViewStyleInsetGrouped]; }
void KTInstallMore(void) { KTSetCallback(KTSiteServices, (void *)onGroups); }
