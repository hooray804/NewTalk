// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "특정 메시지까지 읽음 보내기": pick a message in the room on screen; only what came up to it is reported as read (see KTSendReadTo in SendRead.m).
#import "KT.h"
@interface KTReadPicker : NSObject <UIGestureRecognizerDelegate> @property (nonatomic, weak) UIViewController *room; @property (nonatomic, weak) UITableView *table; @property (nonatomic) UIView *bar; @property (nonatomic) UILabel *said; @property (nonatomic) UIButton *send; @property (nonatomic) UITapGestureRecognizer *tap; @property (nonatomic) int64_t log; @end
static KTReadPicker *gPicker; static const void *kLine = &kLine;
void KTPickLine(UITableViewCell *c, int64_t log) {   // each time a row is shown: the line below the chosen message
    UIView *l = objc_getAssociatedObject(c, kLine); BOOL want = gPicker.log && gPicker.log == log; if (!want) { if (l) { [l removeFromSuperview]; objc_setAssociatedObject(c, kLine, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } return; } if (l.superview) return;
    l = [UIView new]; l.backgroundColor = UIColor.systemBlueColor; l.userInteractionEnabled = NO; l.translatesAutoresizingMaskIntoConstraints = NO; [c addSubview:l]; objc_setAssociatedObject(c, kLine, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [NSLayoutConstraint activateConstraints:@[[l.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:12], [l.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-12], [l.bottomAnchor constraintEqualToAnchor:c.bottomAnchor], [l.heightAnchor constraintEqualToConstant:2]]];
}
static UITableView *tableIn(UIView *v) {   // the one with the messages
    if ([v isKindOfClass:UITableView.class]) for (UITableViewCell *c in ((UITableView *)v).visibleCells) if (KTLogOf(c) > 0) return (id)v; for (UIView *s in v.subviews) { UITableView *t = tableIn(s); if (t) return t; } return nil;
}
// Pictures, links and buttons in a message take the touch for themselves, and a button does not even let a tap on the table begin. So while picking, whatever is
// touched in the table is the table: it can be scrolled and tapped, and nothing in it opens.
static UIView *(*o_hit)(id, SEL, CGPoint, UIEvent *);
static UIView *n_hit(UIView *t, SEL s, CGPoint p, UIEvent *e) { UIView *v = o_hit(t, s, p, e); return v && gPicker && gPicker.table == t ? t : v; }
static void takeTouches(void) { if (o_hit) return; SEL s = @selector(hitTest:withEvent:); Method m = class_getInstanceMethod(UITableView.class, s); o_hit = (void *)method_getImplementation(m); class_replaceMethod(UITableView.class, s, (IMP)n_hit, method_getTypeEncoding(m)); }
@implementation KTReadPicker
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t { return ![t.view isDescendantOfView:self.bar]; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o { return [o isKindOfClass:UITapGestureRecognizer.class]; }   // a tap picks and does nothing else
- (void)picked:(UITapGestureRecognizer *)g {
    CGPoint p = [g locationInView:self.table]; NSIndexPath *i = [self.table indexPathForRowAtPoint:p]; int64_t l = i ? KTLogOf([self.table cellForRowAtIndexPath:i]) : 0; if (l <= 0) { self.said.text = @"선택할 수 없는 항목입니다. 메시지를 선택해 주세요"; return; }
    self.log = l; self.send.enabled = YES; self.said.text = @"파란 선 위치까지 읽음 표시를 보냅니다"; UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.said.text); KTRefreshMarks();
}
- (void)go {
    UIViewController *v = self.room; int64_t l = self.log; if (!v || !l) { [self end]; return; } self.send.enabled = NO; self.tap.enabled = NO; self.said.text = @"전송 중입니다"; __weak KTReadPicker *w = self;
    KTSendReadTo(v, l, ^(int r) { [w end]; if (r != 3) KTSay(r == 1 ? @"선택한 메시지까지 읽음 표시를 보냈습니다" : r == 2 ? @"보낼 읽음 표시가 없습니다" : @"전송에 실패했습니다. 네트워크 연결을 확인한 뒤 다시 시도해 주세요"); });
}
- (void)end { [self.bar removeFromSuperview]; [self.tap.view removeGestureRecognizer:self.tap]; self.log = 0; if (gPicker == self) gPicker = nil; KTRefreshMarks(); }
@end
void KTPickReadIn(UIViewController *v) {
    [gPicker end]; UITableView *t = tableIn(v.view); if (!t || !KTSitesReady()) { KTSay(@"메시지가 화면에 표시된 상태에서 다시 시도해 주세요"); return; } [v.view endEditing:YES]; takeTouches();
    KTReadPicker *p = gPicker = [KTReadPicker new]; p.room = v; p.table = t; p.tap = [[UITapGestureRecognizer alloc] initWithTarget:p action:@selector(picked:)]; p.tap.delegate = p; [t addGestureRecognizer:p.tap];
    UIVisualEffectView *b = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]]; b.layer.cornerRadius = 14; b.layer.cornerCurve = kCACornerCurveContinuous; b.clipsToBounds = YES; b.translatesAutoresizingMaskIntoConstraints = NO; p.bar = b;
    UILabel *s = p.said = [UILabel new]; s.text = @"읽음 처리할 마지막 메시지를 선택해 주세요"; s.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline]; s.numberOfLines = 0; [s setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal]; __weak KTReadPicker *w = p;
    UIButton *no = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"취소" image:nil identifier:nil handler:^(UIAction *a) { [w end]; }]], *go = p.send = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"보내기" image:nil identifier:nil handler:^(UIAction *a) { [w go]; }]]; go.enabled = NO; go.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    UIStackView *k = [[UIStackView alloc] initWithArrangedSubviews:@[s, no, go]]; k.spacing = 14; k.alignment = UIStackViewAlignmentCenter; k.translatesAutoresizingMaskIntoConstraints = NO; [b.contentView addSubview:k]; [v.view addSubview:b]; UILayoutGuide *g = v.view.safeAreaLayoutGuide;
    for (UIButton *x in @[no, go]) { [x setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; [x setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; }
    [NSLayoutConstraint activateConstraints:@[[k.leadingAnchor constraintEqualToAnchor:b.contentView.leadingAnchor constant:14], [k.trailingAnchor constraintEqualToAnchor:b.contentView.trailingAnchor constant:-14], [k.topAnchor constraintEqualToAnchor:b.contentView.topAnchor constant:8], [k.bottomAnchor constraintEqualToAnchor:b.contentView.bottomAnchor constant:-8], [k.heightAnchor constraintGreaterThanOrEqualToConstant:36],
        [b.topAnchor constraintEqualToAnchor:g.topAnchor constant:8], [b.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:12], [b.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-12]]];
}
void KTPickOver(UIViewController *v) { if (gPicker && (!v || gPicker.room == v)) [gPicker end]; }   // the room goes away
