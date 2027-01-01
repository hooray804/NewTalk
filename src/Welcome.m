// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// The first start: when the main screen is there, after signing in, an opening screen (Intro.m) and eight pages. What to know, then how the app is signed, then the
// settings most people look for, one subject a page, with the details folded in, and a room to try the eye button in. Nothing is switched on without a tap. Shown once; closed before the end, it comes again at the next
// start. Whoever has used the settings before does not get it. The alert about the signature (Sign.m) waits until this is through.
#import "Page.h"
static NSString *place(NSString *n) { return [KTFolder() stringByAppendingPathComponent:n]; }   // beside the settings, not in them: a backup may be restored on another phone
static BOOL there(NSString *n) { return access(place(n).fileSystemRepresentation, F_OK) == 0; }
static void leave(NSString *n) { [NSData.data writeToFile:place(n) options:NSDataWritingFileProtectionNone error:nil]; }
static BOOL used(void) { if (KTEncrypting()) return YES; NSDictionary *d = KTAllSettings(); for (NSString *k in KTSwitchStates()) if (d[k]) return YES; return NO; }
BOOL KTWelcomed(void) {   // main thread
    static BOOL yes; if (yes || (yes = there(@"welcomed"))) return YES; if (there(@"welcoming") || !used()) return NO; leave(@"welcomed"); return yes = YES;
}
enum { kPages = 9 };
@interface KTStep : KTPage @property (nonatomic) int number; @property (nonatomic) UIView *top; @property (nonatomic) int tried; @property (nonatomic) BOOL sure, trial; @property (nonatomic, copy) NSString *word, *skip; @property (nonatomic, copy) void (^next)(UIViewController *v), (^end)(UIViewController *v); @end   // a page with one button that stays at the bottom
@implementation KTStep { UIView *_foot; UIButton *_go; CGFloat _wide; UIContentSizeCategory _fit; }   // _wide, _fit: what the top was measured for
- (void)viewDidLoad {
    [super viewDidLoad]; __weak KTStep *w = self; self.navigationItem.rightBarButtonItem = self.number == kPages - 1 ? nil : [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:self.skip image:nil identifier:nil handler:^(UIAction *a) { [w leave]; }]];
    UIButtonConfiguration *k = UIButtonConfiguration.filledButtonConfiguration; k.title = self.word; k.buttonSize = UIButtonConfigurationSizeLarge; k.cornerStyle = UIButtonConfigurationCornerStyleLarge; UIPageControl *d = [UIPageControl new]; d.numberOfPages = kPages; d.currentPage = self.number; d.userInteractionEnabled = NO; d.pageIndicatorTintColor = UIColor.tertiaryLabelColor; d.currentPageIndicatorTintColor = UIColor.labelColor;
    UIButton *b = [UIButton buttonWithConfiguration:k primaryAction:[UIAction actionWithHandler:^(UIAction *a) { KTStep *s = w; if (s) s.next(s); }]]; _go = b; [self ready]; _foot = [UIView new]; _foot.backgroundColor = self.tableView.backgroundColor; [_foot addSubview:d]; [_foot addSubview:b]; [self.tableView addSubview:_foot];
    _foot.translatesAutoresizingMaskIntoConstraints = b.translatesAutoresizingMaskIntoConstraints = d.translatesAutoresizingMaskIntoConstraints = NO; UILayoutGuide *f = self.tableView.frameLayoutGuide, *g = self.tableView.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[_foot.leadingAnchor constraintEqualToAnchor:f.leadingAnchor], [_foot.trailingAnchor constraintEqualToAnchor:f.trailingAnchor], [_foot.bottomAnchor constraintEqualToAnchor:f.bottomAnchor], [d.topAnchor constraintEqualToAnchor:_foot.topAnchor constant:4], [d.centerXAnchor constraintEqualToAnchor:_foot.centerXAnchor],
        [b.topAnchor constraintEqualToAnchor:d.bottomAnchor constant:4], [b.leadingAnchor constraintEqualToAnchor:_foot.leadingAnchor constant:20], [b.trailingAnchor constraintEqualToAnchor:_foot.trailingAnchor constant:-20], [b.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-10]]];
}
- (BOOL)waits { return self.trial && self.sure && self.tried != 3; }
- (void)ready { _go.enabled = !self.waits; }
- (void)leave {
    if (!self.sure) { self.end(self); return; } if (self.presentedViewController) return; __weak KTStep *w = self;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"온보딩을 건너뛰시겠습니까?" message:@"남은 안내와 권장 설정을 보지 않고 종료합니다. 이미 변경한 설정은 유지됩니다.\n\n나중에 채팅 목록 상단의 설정 버튼이나 카카오톡 설정 화면의 '트윅'을 누른 후 '온보딩 다시 보기'에서 다시 볼 수 있습니다." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"계속 보기" style:UIAlertActionStyleCancel handler:nil]]; [a addAction:[UIAlertAction actionWithTitle:@"건너뛰기" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { KTStep *s = w; if (s) s.end(s); }]]; [self presentViewController:a animated:YES completion:nil];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; NSArray<UIView *> *all = self.tableView.subviews; NSUInteger at = [all indexOfObjectIdenticalTo:_foot];   // only when a row has come over it: this is asked at every step of scrolling
    for (NSUInteger n = at + 1; at != NSNotFound && n < all.count; n++) if ([all[n] isKindOfClass:UITableViewCell.class] || [all[n] isKindOfClass:UITableViewHeaderFooterView.class]) { [self.tableView bringSubviewToFront:_foot]; break; }
    UIView *t = self.top; CGFloat w = self.tableView.bounds.size.width; UIContentSizeCategory z = self.traitCollection.preferredContentSizeCategory; if (t && w > 0 && (w != _wide || ![z isEqual:_fit])) { _wide = w; _fit = z; CGFloat h = ceil([t systemLayoutSizeFittingSize:CGSizeMake(w, 0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height); if (fabs(t.frame.size.height - h) > .5 || t.frame.size.width != w || !self.tableView.tableHeaderView) { t.frame = CGRectMake(0, 0, w, h); self.tableView.tableHeaderView = t; } }
    CGFloat h = _foot.bounds.size.height - self.view.safeAreaInsets.bottom; UIEdgeInsets i = self.tableView.contentInset;
    if (fabs(i.bottom - h) > .5) { i.bottom = h; self.tableView.contentInset = i; self.tableView.verticalScrollIndicatorInsets = i; }
}
@end

// The switches. Each does what its row in the settings does, and brings the rows that depend on it up to date.
static void after(KTFeature f, BOOL on) {
    switch (f) {
        case KTRead: KTRecount(); KTEyeChanged(); break; case KTReadButton: KTEyeChanged(); break; case KTKeepUnread: KTRecount(); break; case KTMark: case KTKeepHidden: KTRefreshMarks(); break; case KTBlockGone: KTGoneChanged(); break;
        case KTShowEdits: if (on) KTHistoryAgain(); KTRefreshMarks(); break; case KTHideGift: case KTHideShorts: KTTidyChanged(); break; case KTNoSentry: KTQuietChanged(); break; case KTBackground: KTBackgroundItem().flip(on); break; default: break; }
}
static BOOL works(KTFeature f) { return KTSitesReady() || !KTSwitch(f, nil, nil).needsSites; }
static void turn(KTFeature f, BOOL on) { if (works(f) && KTOn(f) != on) { KTSetOn(f, on); after(f, on); } }
static KTItem *one(KTFeature f, NSString *t, NSString *n) { KTItem *i = KTSwitch(f, t, n); i.isOn = ^{ return KTOn(f); }; i.flip = ^(BOOL on) { after(f, on); }; return i; }
static KTItem *with(KTItem *i, NSArray<NSNumber *> *too) { void (^was)(BOOL) = i.flip; i.flip = ^(BOOL on) { was(on); if (on) for (NSNumber *f in too) turn(f.intValue, YES); }; return i; }   // switched on along with it
static BOOL any(NSArray<NSNumber *> *a) { for (NSNumber *f in a) if (works(f.intValue)) return YES; return NO; }
static BOOL all(NSArray<NSNumber *> *a) { for (NSNumber *f in a) if (works(f.intValue) && !KTOn(f.intValue)) return NO; return any(a); }
static KTItem *many(NSString *t, NSString *n, NSArray<NSNumber *> *a) { KTItem *i = KTRow(t, n); i.needsSites = !any(a); i.isOn = ^{ return all(a); }; i.flip = ^(BOOL on) { for (NSNumber *f in a) turn(f.intValue, on); }; return i; }
static KTItem *folded(NSString *t, NSArray<KTItem *> *(^rows)(void)) { KTItem *i = KTRow(t, nil); i.inside = rows; return i; }
static KTSection *advised(NSString *what, NSArray<NSNumber *> *a) {
    if (!any(a)) { KTItem *no = KTRow(@"현재 설치된 앱에서는 사용할 수 없습니다", nil); no.state = KTWarn; return KTGroup(nil, @[no], nil); }
    BOOL done = all(a); KTItem *i = KTRow(done ? @"권장 설정이 적용되어 있습니다" : @"권장 설정 적용", what); if (done) i.state = KTGood; else i.tap = ^(KTPage *p) { for (NSNumber *f in a) turn(f.intValue, YES); [p again]; }; return KTGroup(nil, @[i], nil);
}
static KTItem *background(NSString *n) { KTItem *i = KTBackgroundItem(); i.isOn = ^{ return KTOn(KTBackground); }; i.note = n; return i; }

static NSArray<KTSection *> *know(void) {
    NSMutableArray *a = [NSMutableArray array]; if (!KTSitesReady()) { KTItem *i = KTRow(@"일부 기능을 사용할 수 없습니다", @"카카오톡 버전이 호환되지 않거나 실행 파일이 패치되지 않았습니다"); i.state = KTWarn; [a addObject:KTGroup(nil, @[i], nil)]; }
    KTItem *own = KTRow(@"비공식 트윅입니다", @"카카오와 무관한 개인 프로젝트입니다."), *risk = KTRow(@"카카오톡 이용이 제한될 수 있습니다", @"수정된 앱의 사용에 따른 책임은 사용자에게 있습니다."); own.whole = risk.whole = YES; own.state = risk.state = KTWarn; [a addObject:KTGroup(@"사용 시 주의", @[own, risk], nil)];
    KTItem *quiet = KTRow(@"외부 커뮤니티에서 언급을 자제해 주세요", @"인터넷 커뮤니티, 소셜 미디어, 오픈채팅 등에서 NewTalk을 홍보하거나 사용법을 질문하지 말아 주세요."); quiet.whole = YES; quiet.icon = @"megaphone"; quiet.color = UIColor.systemOrangeColor;
    [a addObject:KTGroup(@"이용 안내", @[quiet, KTWeb(@"questionmark.bubble", UIColor.systemBlueColor, @"질문과 버그 제보는 GitHub에서", @"GitHub Issues에 등록해 주세요", @KT_HOME "issues")], nil)]; return a;
}
static NSArray<KTSection *> *signing(void) {
    NSMutableArray *a = [NSMutableArray array];
    [a addObject:KTPushWorks() ? KTGroup(nil, @[KTSignItem()], nil) : KTGroup(nil, @[KTSignItem(), background(@"이 서명으로는 푸시 알림을 받을 수 없으므로 켜는 것을 권장합니다")], @"배터리 소모가 늘어나며, 앱을 강제 종료하면 동작이 중단됩니다.")];
    KTItem *back = KTRow(@"백업에서 복원", @"이전에 만든 트윅 백업 파일로 설정과 기록을 가져옵니다"); back.tap = ^(KTPage *p) { __weak KTPage *w = p; KTOpenBackup(p, ^{ [w again]; }); }; [a addObject:KTGroup(@"다시 설치하셨나요?", @[back], @"설정과 기록은 이 기기에만 저장되며, 트윅이 따로 연결하는 서버는 없습니다.")]; return a;
}
static NSArray<KTSection *> *reading(void) {
    return @[advised(@"읽음과 입력 중을 숨기고, 읽음 버튼을 누르거나 공감·메시지를 보낼 때만 읽음을 보냅니다", @[@(KTRead), @(KTReadButton), @(KTKeepUnread), @(KTReactRead), @(KTTyping)]),
        KTGroup(@"읽음", @[with(one(KTRead, @"읽음 숨기기", @"채팅방에 들어가도 상대방 화면에 안 읽음 표시(1)가 유지됩니다"), @[@(KTReadButton)]), folded(@"읽음 세부 설정", ^{ return @[one(KTReadButton, @"채팅방 읽음 버튼 표시", @"탭하여 읽음을 보내고, 길게 눌러 해당 채팅방의 설정을 변경합니다"),
            one(KTKeepUnread, @"내 화면에도 안 읽음 유지", @"읽음을 보내기 전까지 채팅 목록과 메시지 옆의 안 읽음 표시가 유지됩니다"), one(KTReactRead, @"공감·메시지 전송 시 읽음 보내기", @"끄면 메시지를 보낸 후에도 상대방에게 안 읽음 상태로 유지됩니다")]; })], @"읽음 숨기기를 켜면 읽음 버튼도 함께 켜집니다."),
        KTGroup(@"입력", @[one(KTTyping, @"입력 중 숨기기", @"메시지를 입력 중이라는 상태를 상대방에게 알리지 않습니다"), one(KTTypers, @"입력 중인 사람 모두 보기", @"'외 여러 명'으로 표시될 때 눌러 전체 목록을 확인합니다")], nil)];
}
static NSArray<KTSection *> *messages(void) {
    return @[advised(@"삭제·수정된 메시지와 읽은 사람을 확인하고, 안 읽음 수를 모두 표시합니다", @[@(KTKeepDeleted), @(KTMark), @(KTBlockGone), @(KTShowEdits), @(KTReaders), @(KTFullCount)]),
        KTGroup(@"삭제 및 수정", @[with(one(KTKeepDeleted, @"삭제된 메시지 유지", @"상대방이 모두에게서 삭제해도 화면에 남습니다"), @[@(KTMark)]), folded(@"삭제된 메시지 세부 설정", ^{ return @[one(KTMark, @"'삭제됨' 표시", @"유지된 삭제 메시지 옆에 '삭제됨'을 표시합니다"), one(KTBlockGone, @"공감·답장·댓글 차단", @"삭제된 메시지에 실수로 공감, 답장, 댓글을 남기지 못하도록 차단합니다")]; }),
            one(KTShowEdits, @"수정 전 내용 보기", @"메시지 옆 '수정 전'을 눌러 이전 내용을 확인합니다")], nil),
        KTGroup(@"읽은 사람", @[one(KTReaders, @"읽은 사람 확인", @"메시지 옆 시간 또는 안 읽음 숫자를 눌러 확인합니다"), one(KTFullCount, @"안 읽음 수 전체 표시", @"99+, 300+ 대신 실제 숫자를 표시합니다"), one(KTReadTimes, @"읽은 시각 기록", @"상대방이 메시지를 읽은 시각을 저장합니다")], nil),
        KTGroup(@"전송", @[one(KTPhotoInfo, @"사진·영상 촬영 정보 제거", @"위치와 촬영 정보를 제거하고 전송합니다"), one(KTBlank, @"공백 메시지 전송", @"띄어쓰기나 줄바꿈만 입력해도 전송할 수 있습니다"), one(KTMention, @"1:1 채팅 멘션 사용", @"@를 입력하면 상대방 이름이 표시됩니다")], nil)];
}
static NSArray<KTSection *> *openChats(void) {
    return @[advised(@"입장, 퇴장 등의 안내를 누르면 해당 사용자의 프로필이 열립니다", @[@(KTJoined)]),
        KTGroup(@"채팅방 안내", @[one(KTJoined, @"안내에서 프로필 열기", @"입장, 퇴장, 내보내기, 방장·부방장 변경 안내를 누르면 프로필이 열립니다"), one(KTKicker, @"내보낸 사람 표시", @"내보내기 안내에 내보낸 사람의 이름을 함께 표시합니다")], nil),
        KTGroup(@"가려진 메시지", @[one(KTKeepHidden, @"가려진 메시지 유지", @"방장이나 부방장이 가린 메시지가 화면에 남습니다. 옆의 '가려짐'을 누르면 가린 사람을 확인합니다")], @"설정을 켜기 전에 가려진 메시지는 복구할 수 없습니다. 유지된 메시지는 나중에 '오픈채팅 > 가려진 메시지 모아보기'에서 확인할 수 있습니다.")];
}
static NSArray<KTSection *> *friends(void) {
    return @[advised(@"친구 프로필과 게시물의 사진·영상을 저장할 수 있게 합니다", @[@(KTProfileSave)]),
        KTGroup(@"프로필", @[one(KTNoVisit, @"프로필 조회수 올리지 않기", @"프로필을 열어도 상대방의 TODAY 숫자가 늘어나지 않습니다"), one(KTCopyStatus, @"상태 메시지 복사", @"프로필의 상태 메시지를 길게 눌러 복사합니다"), one(KTProfileSave, @"프로필 사진·영상 저장", @"친구 프로필과 게시물 메뉴에 '저장' 항목을 추가합니다")], nil),
        KTGroup(@"펑 및 공감 스티커", @[one(KTPungQuiet, @"펑 조회 전송 차단", @"펑을 봐도 상대방에게 확인한 사람으로 표시되지 않습니다"), one(KTPungSave, @"펑 저장", @"펑 화면 상단에 사진·영상 저장 버튼을 추가합니다"), one(KTClicker, @"공감 스티커 횟수 입력", @"친구 프로필의 공감 스티커를 길게 눌러 원하는 횟수를 입력합니다")], nil)];
}
static NSArray<KTSection *> *screens(void) {
    NSArray *ads = @[@(KTAds), @(KTWebAds), @(KTShortAds)], *tabs = @[@(KTHideGift), @(KTHideShorts), @(KTHideAI), @(KTHideRecommend), @(KTFriendPosts), @(KTHidePosts), @(KTHideGames)];
    return @[advised(@"광고와 친구 탭 선물하기 버튼, 오픈채팅 탭 숏폼을 숨깁니다", [ads arrayByAddingObjectsFromArray:@[@(KTHideGift), @(KTHideShorts)]]),
        KTGroup(@"광고", @[many(@"광고 숨기기", @"목록 배너, 검색 화면, 숏폼 광고를 모두 숨깁니다", ads), folded(@"광고 세부 설정", ^{ return @[one(KTAds, @"목록 및 화면 배너", @"친구, 채팅, 더보기 탭 및 업데이트한 프로필 배너"), one(KTWebAds, @"검색 및 웹 화면 광고", nil), one(KTShortAds, @"숏폼 광고 및 이벤트 알림", @"하단 탭 위에 표시되는 작은 알림도 함께 숨깁니다")]; })], nil),
        KTGroup(@"탭 정리", @[one(KTHideGift, @"친구 탭 선물하기 버튼 숨기기", nil), one(KTHideShorts, @"오픈채팅 탭 숏폼 숨기기", nil), folded(@"탭 정리 세부 설정", ^{ return @[many(@"추천 및 부가 콘텐츠 모두 숨기기", @"위의 두 항목과 아래 항목을 모두 숨깁니다", tabs), one(KTHideAI, @"친구 탭 AI", nil), one(KTHideRecommend, @"친구 탭 추천 친구", nil), one(KTFriendPosts, @"소식에 친구 게시물만 표시", @"숏폼, 생일, 상태메시지, 추천 친구, 채널 게시물을 숨깁니다"), one(KTHidePosts, @"오픈채팅 탭 커뮤니티", nil), one(KTHideGames, @"더보기 탭 게임", nil)]; })],
            @"이미 표시된 항목은 앱을 재시작해야 사라질 수 있습니다. 하단 탭 순서는 나중에 '화면 > 하단 탭'에서 변경할 수 있습니다.")];
}
static NSArray<KTSection *> *running(void) {
    BOOL push = KTPushWorks(); return @[advised(push ? @"앱의 오류 보고 전송을 차단합니다" : @"푸시 알림 대신 연결을 유지하고, 앱의 오류 보고 전송을 차단합니다", push ? @[@(KTNoSentry)] : @[@(KTBackground), @(KTNoSentry)]),
        KTGroup(@"알림", @[background(@"백그라운드에서도 연결을 유지해 새 메시지 알림을 받습니다")], @"배터리 소모가 늘어나며, 앱을 강제 종료하면 동작이 중단됩니다."),
        KTGroup(@"편의 기능", @[one(KTNoSentry, @"오류 보고 차단", @"비정상 종료 및 성능 저하 기록을 Sentry로 전송하지 않습니다"), one(KTBrowser, @"링크를 기본 브라우저로 열기", @"카카오 관련 페이지는 앱 내에서 열립니다")],
            @"모든 설정은 나중에 채팅 목록 상단의 설정 버튼이나 카카오톡 설정 화면의 '트윅'에서 변경할 수 있습니다.")];
}
static KTItem *task(NSString *icon, NSString *t, NSString *n, BOOL done) { KTItem *i = KTRow(t, n); i.icon = done ? @"checkmark" : icon; i.color = done ? UIColor.systemGreenColor : UIColor.systemBlueColor; return i; }
static int gTried;   // 1 = tapped, 2 = held: stays when the page is left and opened again
static KTStep *eye(NSString *title, BOOL again) {   // the eye button in a room that is only drawn. What was tried gets a tick; the first time, going on takes both
    __block __weak KTStep *w; BOOL off = !KTOn(KTReadButton);
    KTStep *s = (KTStep *)[KTStep title:title build:^{
        KTItem *only = KTRow(@"원하는 채팅방에서만 읽음 숨기기", @"읽음 숨기기를 꺼도, 해당 채팅방에서 읽음 버튼을 길게 눌러 '항상 숨기기'를 선택하면 그 채팅방에서만 읽음을 숨깁니다"); only.icon = @"eye.slash"; only.color = UIColor.systemGrayColor;
        int d = w.tried; NSArray *a = @[KTGroup(nil, @[task(@"hand.tap", @"탭하기", @"상대방에게 읽음을 보냅니다", d & 1), task(@"hand.point.up.left", @"길게 누르기", @"채팅방별 설정을 엽니다", d & 2)], w.waits ? @"위 화면의 읽음 버튼으로 두 가지를 모두 해 보면 다음으로 넘어갈 수 있습니다." : nil), KTGroup(nil, @[only], nil)];
        return off ? [a arrayByAddingObject:KTGroup(nil, @[one(KTReadButton, @"채팅방 읽음 버튼 표시", nil)], nil)] : a; }];
    w = s; s.trial = YES; s.tried = again ? 0 : gTried; s.top = KTMakeTry(^(BOOL held) { KTStep *x = w; if (!x) return; int was = x.tried; x.tried |= held ? 2 : 1; if (x.tried != was) { if (!again) gTried = x.tried; [x ready]; [x again]; } }); return s;
}
static KTStep *step(int n, BOOL again, void (^end)(UIViewController *)) {
    static NSString *const t[kPages] = {@"시작하기 전에", @"서명 점검", @"읽음 및 입력 중", @"읽음 버튼 튜토리얼", @"메시지", @"오픈채팅", @"친구", @"화면", @"앱 동작"}; static NSArray<KTSection *> *(*const f[kPages])(void) = {know, signing, reading, NULL, messages, openChats, friends, screens, running};
    KTStep *s = f[n] ? (KTStep *)[KTStep title:t[n] build:^{ return f[n](); }] : eye(t[n], again); s.number = n; s.end = end; s.sure = !again; s.skip = again ? @"닫기" : @"건너뛰기"; s.word = n == kPages - 1 ? again ? @"완료" : @"시작하기" : n ? @"다음" : @"확인"; s.next = n == kPages - 1 ? end : ^(UIViewController *v) { if (v.navigationController.topViewController == v) [v.navigationController pushViewController:step(n + 1, again, end) animated:YES]; }; return s;   // once, however often it is tapped
}
// Nothing is typed here. The screen below may still ask for the keyboard, right after signing in for one, and it would come up over this.
@interface KTGuide : KTFrame @end
@implementation KTGuide
- (void)viewDidLoad { [super viewDidLoad]; [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keys:) name:UIKeyboardWillShowNotification object:nil]; }
- (void)keys:(NSNotification *)n { UIWindow *w = self.viewIfLoaded.window; if (w && !self.presentedViewController) for (UIWindow *x in w.windowScene.windows) [x endEditing:YES]; }
@end
UIViewController *KTMakeWelcome(BOOL again, void (^done)(void)) {
    void (^end)(UIViewController *) = ^(UIViewController *v) { if (!again) { leave(@"welcomed"); KTSignTold(); } KTLog(@"WELCOME done"); [v dismissViewControllerAnimated:YES completion:nil]; };
    KTGuide *n = [[KTGuide alloc] initWithRootViewController:KTMakeIntro(again, ^(UIViewController *v) { if (v.navigationController.topViewController == v) [v.navigationController pushViewController:step(0, again, end) animated:YES]; })]; n.closed = done; n.modalInPresentation = !again; return n;
}
static BOOL gWaiting; static __weak UIViewController *gTabs;   // main thread. gTabs: the newest main screen, another one after signing in again
static BOOL typing(UIView *v) { if (v.isFirstResponder && [v conformsToProtocol:@protocol(UITextInput)]) return YES; for (UIView *s in v.subviews) if (typing(s)) return YES; return NO; }
static BOOL atHome(UITabBarController *t) { UIViewController *v = [t isKindOfClass:UITabBarController.class] ? t.selectedViewController : nil; return ![v isKindOfClass:UINavigationController.class] || ((UINavigationController *)v).viewControllers.count < 2; }   // no room or other screen is open in the tab
static void whenQuiet(int calm) {   // until the main screen has been in front, with nothing over it and nobody typing, for 0.6 seconds: the app asks things of its own after signing in
    UIViewController *t = gTabs, *v = KTTop(); if (!t || KTWelcomed()) { gWaiting = NO; return; }
    BOOL quiet = UIApplication.sharedApplication.applicationState == UIApplicationStateActive && t.viewIfLoaded.window && [t.view isDescendantOfView:v.view] && !v.presentedViewController && !v.transitionCoordinator && !KTVaultState() && atHome((id)t) && !typing(t.view.window);
    if (quiet && calm >= 3) { gWaiting = NO; KTLog(@"WELCOME shown"); [v presentViewController:KTMakeWelcome(NO, nil) animated:YES completion:nil]; return; }
    BOOL here = UIApplication.sharedApplication.applicationState != UIApplicationStateBackground; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (quiet ? 200 : here ? 1000 : 2000) * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ whenQuiet(quiet ? calm + 1 : 0); });
}
void KTWelcomeSoon(UIViewController *tabs) { gTabs = tabs; if (gWaiting || KTWelcomed() || tabs.presentedViewController) return; gWaiting = YES; leave(@"welcoming"); KTSignReady(^{ whenQuiet(0); }); }   // each time the main screen is laid out
