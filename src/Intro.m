// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Two pieces of the first start (Welcome.m): the opening screen, and a room to try the eye button in. The room is only drawn: the button looks and works like
// the one of SendRead.m and has the same menu, but no real room is read or changed.
#import "Page.h"
static UIColor *ink(void) { return [UIColor colorWithRed:.11 green:.10 blue:.09 alpha:1]; }
static UIColor *yellow(void) { return [UIColor colorWithRed:1 green:.90 blue:.10 alpha:1]; }
static UILabel *label(NSString *t, UIFont *f, UIColor *c) { UILabel *l = [UILabel new]; l.text = t; l.font = f; l.textColor = c; l.numberOfLines = 0; l.adjustsFontForContentSizeCategory = YES; return l; }
static UILabel *one(UIFontTextStyle s, UIColor *c) {   // the number beside a message that was not read
    UILabel *l = label(@"1", [UIFont preferredFontForTextStyle:s], c); for (int a = 0; a < 2; a++) { [l setContentHuggingPriority:UILayoutPriorityRequired forAxis:a]; [l setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:a]; } return l;
}
static UIView *bubble(UIView *in, UIColor *c, CGFloat x, CGFloat y, CGFloat r) {
    UIView *b = [UIView new]; b.backgroundColor = c; b.layer.cornerRadius = r; b.layer.cornerCurve = kCACornerCurveContinuous; in.translatesAutoresizingMaskIntoConstraints = NO; [b addSubview:in];
    [NSLayoutConstraint activateConstraints:@[[in.topAnchor constraintEqualToAnchor:b.topAnchor constant:y], [in.bottomAnchor constraintEqualToAnchor:b.bottomAnchor constant:-y], [in.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:x], [in.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-x]]]; return b;
}

// The name and the address, sent like two messages that nobody has read yet.
@interface KTIntro : UIViewController @property (nonatomic) BOOL again; @property (nonatomic, copy) void (^next)(UIViewController *v); @end
@implementation KTIntro { NSArray<UIView *> *_lines; BOOL _shown; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) { return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:.09 green:.10 blue:.12 alpha:1] : [UIColor colorWithRed:.70 green:.78 blue:.86 alpha:1]; }];
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal; UINavigationBarAppearance *clear = [UINavigationBarAppearance new]; [clear configureWithTransparentBackground]; self.navigationItem.standardAppearance = self.navigationItem.scrollEdgeAppearance = clear; __weak KTIntro *w = self;
    if (self.again) self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"닫기" image:nil identifier:nil handler:^(UIAction *a) { [w dismissViewControllerAnimated:YES completion:nil]; }]];
    UILabel *name = label(@"NewTalk", [UIFont systemFontOfSize:62 weight:UIFontWeightHeavy], ink()); name.numberOfLines = 1; name.adjustsFontSizeToFitWidth = YES; name.minimumScaleFactor = .4; name.accessibilityTraits = UIAccessibilityTraitHeader;
    UIButtonConfiguration *k = UIButtonConfiguration.plainButtonConfiguration; k.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16); k.titleLineBreakMode = NSLineBreakByCharWrapping; k.attributedTitle = [[NSAttributedString alloc] initWithString:@"github.com/hooray804/NewTalk" attributes:@{NSFontAttributeName: [UIFont preferredFontForTextStyle:UIFontTextStyleBody], NSForegroundColorAttributeName: ink(), NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)}];
    UIButton *repo = [UIButton buttonWithConfiguration:k primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [UIApplication.sharedApplication openURL:[NSURL URLWithString:@KT_HOME] options:@{} completionHandler:^(BOOL ok) { if (!ok) KTSay(@"페이지를 열 수 없습니다"); }]; }]]; repo.accessibilityTraits = UIAccessibilityTraitLink;
    UIStackView *(^line)(UIView *) = ^(UIView *b) { UILabel *n = one(UIFontTextStyleFootnote, yellow()); n.isAccessibilityElement = NO; UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[n, b]]; s.alignment = UIStackViewAlignmentBottom; s.spacing = 6; return s; };
    _lines = @[line(bubble(name, yellow(), 20, 10, 24)), line(bubble(repo, yellow(), 0, 0, 20))]; UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:_lines]; s.axis = UILayoutConstraintAxisVertical; s.alignment = UIStackViewAlignmentTrailing; s.spacing = 8; [self.view addSubview:s];
    UIButtonConfiguration *g = UIButtonConfiguration.filledButtonConfiguration; g.title = @"계속"; g.buttonSize = UIButtonConfigurationSizeLarge; g.cornerStyle = UIButtonConfigurationCornerStyleLarge; g.baseBackgroundColor = UIColor.labelColor; g.baseForegroundColor = UIColor.systemBackgroundColor; UIButton *go = [UIButton buttonWithConfiguration:g primaryAction:[UIAction actionWithHandler:^(UIAction *a) { KTIntro *x = w; if (x) x.next(x); }]]; [self.view addSubview:go];
    s.translatesAutoresizingMaskIntoConstraints = go.translatesAutoresizingMaskIntoConstraints = NO; UILayoutGuide *a = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[go.leadingAnchor constraintEqualToAnchor:a.leadingAnchor constant:20], [go.trailingAnchor constraintEqualToAnchor:a.trailingAnchor constant:-20], [go.bottomAnchor constraintEqualToAnchor:a.bottomAnchor constant:-10], [s.trailingAnchor constraintEqualToAnchor:go.trailingAnchor], [s.leadingAnchor constraintGreaterThanOrEqualToAnchor:go.leadingAnchor], [s.bottomAnchor constraintEqualToAnchor:go.topAnchor constant:-36]]];
    for (UIView *x in _lines) x.alpha = 0;
}
- (void)viewDidAppear:(BOOL)a {   // one after the other, once
    [super viewDidAppear:a]; if (_shown) return; _shown = YES; BOOL calm = UIAccessibilityIsReduceMotionEnabled();
    [_lines enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, BOOL *stop) { if (!calm) v.transform = CGAffineTransformMakeTranslation(0, 24); [UIView animateWithDuration:.35 delay:.1 + .45 * i options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ v.alpha = 1; v.transform = CGAffineTransformIdentity; } completion:nil]; }];
}
@end
UIViewController *KTMakeIntro(BOOL again, void (^next)(UIViewController *v)) { KTIntro *i = [KTIntro new]; i.again = again; i.next = next; return i; }

@interface KTEye : UIButton @property (nonatomic, copy) void (^opened)(void); @end
@implementation KTEye
- (void)contextMenuInteraction:(UIContextMenuInteraction *)i willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)c animator:(id<UIContextMenuInteractionAnimating>)a { [super contextMenuInteraction:i willDisplayMenuForConfiguration:c animator:a]; if (self.opened) self.opened(); }
@end
@interface KTTry : UIView @property (nonatomic, copy) void (^did)(BOOL held); @end
@implementation KTTry { KTEye *_eye; UILabel *_one; int _hide; }
- (BOOL)hides { return _hide < 0 ? KTOn(KTRead) : _hide; }
- (void)dress { BOOL h = self.hides; _eye.showsMenuAsPrimaryAction = !h; _eye.tintColor = h ? UIColor.labelColor : UIColor.tertiaryLabelColor; _eye.accessibilityLabel = h ? @"읽음 보내기" : @"이 채팅방 설정"; }
- (void)seen { UILabel *o = _one; [UIView animateWithDuration:.25 animations:^{ o.alpha = 0; }]; }
- (NSArray<UIMenuElement *> *)items { __weak KTTry *w = self; return KTRoomChoices(_hide, self.hides, NO, ^(int to) { KTTry *s = w; if (!s) return; s->_hide = to; [s dress]; if (!s.hides) [s seen]; }, nil, nil, nil); }
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return self; _hide = KTOn(KTRead) ? -1 : 1; __weak KTTry *w = self; UIImage *(^icon)(NSString *) = ^(NSString *n) { return [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightRegular]]; };
    UIImageView *(^idle)(NSString *) = ^(NSString *n) { UIImageView *v = [[UIImageView alloc] initWithImage:icon(n)]; v.tintColor = UIColor.quaternaryLabelColor; v.contentMode = UIViewContentModeCenter; [v.widthAnchor constraintEqualToConstant:32].active = YES; return v; };   // the app's own buttons
    _eye = [KTEye buttonWithType:UIButtonTypeSystem]; [_eye setImage:icon(@"eye") forState:UIControlStateNormal]; _eye.accessibilityHint = @"길게 누르면 이 채팅방의 설정을 변경할 수 있습니다"; [_eye.widthAnchor constraintEqualToConstant:40].active = YES; [_eye.heightAnchor constraintEqualToConstant:44].active = YES;
    [_eye addAction:[UIAction actionWithHandler:^(UIAction *a) { KTTry *s = w; if (!s.hides) return; [s seen]; if (s.did) s.did(NO); }] forControlEvents:UIControlEventPrimaryActionTriggered];
    _eye.menu = [UIMenu menuWithChildren:@[[UIDeferredMenuElement elementWithUncachedProvider:^(void (^done)(NSArray<UIMenuElement *> *)) { done([w items] ?: @[]); }]]]; _eye.opened = ^{ KTTry *s = w; if (s.hides && s.did) s.did(YES); };
    UILabel *name = label(@"홍길동", [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline], UIColor.labelColor); [name setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal]; UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[idle(@"chevron.left"), name, _eye, idle(@"magnifyingglass"), idle(@"line.3.horizontal")]]; bar.alignment = UIStackViewAlignmentCenter; bar.layoutMargins = UIEdgeInsetsMake(4, 8, 4, 8); bar.layoutMarginsRelativeArrangement = YES;
    UIView *rule = [UIView new]; rule.backgroundColor = UIColor.separatorColor; [rule.heightAnchor constraintEqualToConstant:.5].active = YES;
    _one = one(UIFontTextStyleCaption1, UIColor.systemOrangeColor); _one.accessibilityLabel = @"안 읽음 1"; UIView *room = [UIView new]; [room setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *talk = [[UIStackView alloc] initWithArrangedSubviews:@[bubble(label(@"내일 몇 시에 볼까요?", [UIFont preferredFontForTextStyle:UIFontTextStyleBody], UIColor.labelColor), UIColor.tertiarySystemGroupedBackgroundColor, 13, 9, 16), _one, room]]; talk.spacing = 6; talk.alignment = UIStackViewAlignmentBottom; talk.layoutMargins = UIEdgeInsetsMake(20, 16, 24, 16); talk.layoutMarginsRelativeArrangement = YES;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[bar, rule, talk]]; all.axis = UILayoutConstraintAxisVertical; UIView *card = bubble(all, UIColor.secondarySystemGroupedBackgroundColor, 0, 0, 18); [self addSubview:card]; card.translatesAutoresizingMaskIntoConstraints = NO;
    NSLayoutConstraint *right = [card.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20], *low = [card.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-20]; right.priority = low.priority = 999;   // the table begins with a size of its own
    [NSLayoutConstraint activateConstraints:@[[card.topAnchor constraintEqualToAnchor:self.topAnchor constant:12], [card.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20], right, low]]; [self dress]; return self;
}
@end
UIView *KTMakeTry(void (^did)(BOOL held)) { KTTry *t = [KTTry new]; t.did = did; return t; }
