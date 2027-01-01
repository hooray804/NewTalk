// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Settings screen, opened from a "트윅" button on KakaoTalk's own settings screen, or from the list of rooms. One page for each subject.
#import "Page.h"
#import "Probe.h"
static KTItem *sw(KTFeature f, NSString *t, NSString *n, void (^then)(BOOL)) { KTItem *i = KTSwitch(f, t, n); i.flip = then; return i; }
static KTItem *button(NSString *t, NSString *n, void (^f)(KTPage *)) { KTItem *i = KTRow(t, n); i.tap = f; return i; }
static KTItem *shows(NSString *t, NSString *(^v)(void)) { KTItem *i = KTRow(t, nil); i.value = v; return i; }
static KTItem *also(KTItem *i, NSString *words) { i.words = words; return i; }   // found by these too
static NSString *const kRestart = @"변경 사항은 앱을 재시작해야 적용됩니다.";
static KTItem *erase(NSString *t, NSString *ask, NSString *note, void (^f)(void)) { KTItem *i = KTRow(t, nil); i.danger = YES; i.tap = ^(KTPage *p) { [p ask:ask note:note button:@"삭제" then:^{ f(); [p again]; }]; }; return i; }
static NSString *bytes(int64_t n) { return [NSByteCountFormatter stringFromByteCount:n countStyle:NSByteCountFormatterCountStyleFile]; }
// The rooms with settings of their own: a list, and for each room the same choices as in the menu of the eye button.
static NSString *titleOf(int64_t room) { id c = KTChatWith(room); NSString *t = [c respondsToSelector:sel_registerName("displayTitle")] ? ((id (*)(id, SEL))objc_msgSend)(c, sel_registerName("displayTitle")) : nil; return [t isKindOfClass:NSString.class] && t.length ? t : @"나간 채팅방"; }
static KTPage *roomPage(int64_t room) { return [KTPage title:titleOf(room) build:^{
    KTItem *(^pick)(NSString *, NSString *, int) = ^(NSString *t, NSString *n, int to) { KTItem *i = KTRow(t, n); i.choice = YES; i.picked = KTRoomHide(room) == to; i.tap = ^(KTPage *p) { KTSetRoomHide(room, to); KTEyeChanged(); KTRecount(); [p again]; }; return i; };
    KTItem *lock = KTRow(@"메시지 전송 차단", @"입력창을 잠그고 알림 답장 및 메시지 전달을 차단합니다"); lock.isOn = ^{ return KTNoSend(room); }; lock.flip = ^(BOOL on) { KTSetNoSend(room, on); };
    KTItem *go = KTRow(@"채팅방 열기", nil); go.tap = ^(KTPage *p) { void (^move)(void) = ^{ if (!KTOpenAt(room, 0)) KTSay(@"채팅방을 찾을 수 없습니다"); }; UIViewController *r = p.view.window.rootViewController; if (r.presentedViewController) [r dismissViewControllerAnimated:YES completion:move]; else move(); };
    KTItem *none = erase(@"이 채팅방 설정 삭제", @"이 채팅방의 개별 설정을 삭제하시겠습니까?", @"기본 설정이 적용되며, 메시지 전송 차단도 해제됩니다.", ^{ KTSetRoomHide(room, -1); KTSetNoSend(room, NO); KTEyeChanged(); KTRecount(); });
    return @[KTGroup(@"읽음", @[pick(@"기본 설정 따르기", KTOn(KTRead) ? @"현재 기본값: 읽음 숨기기" : @"현재 기본값: 읽음 보내기", -1), pick(@"항상 숨기기", nil, 1), pick(@"항상 보내기", @"읽음을 숨긴 상태로 확인한 메시지도 읽음 처리됩니다", 0)], nil), KTGroup(@"전송", @[lock], nil), KTGroup(nil, KTRoomHide(room) >= 0 || KTNoSend(room) ? @[go, none] : @[go], nil)]; }]; }
static KTPage *roomsPage(void) { return [KTPage title:@"채팅방별 설정" build:^{
    NSMutableArray *a = [NSMutableArray array];
    for (NSNumber *n in KTOwnRooms()) { int64_t r = n.longLongValue; int h = KTRoomHide(r); NSMutableArray *w = [NSMutableArray array]; if (h >= 0) [w addObject:h ? @"읽음 항상 숨기기" : @"읽음 항상 보내기"]; if (KTNoSend(r)) [w addObject:@"전송 차단"]; KTItem *i = KTRow(titleOf(r), [w componentsJoinedByString:@" · "]); i.open = ^{ return roomPage(r); }; [a addObject:i]; }
    if (!a.count) return @[KTGroup(nil, @[KTRow(@"설정된 채팅방이 없습니다", @"채팅방의 읽음 버튼을 길게 눌러 방별 읽음 및 전송 설정을 변경할 수 있습니다")], nil)];
    return @[KTGroup(nil, a, nil), KTGroup(nil, @[erase(@"모두 삭제", @"모든 채팅방별 설정을 삭제하시겠습니까?", @"모든 채팅방에 기본 설정이 적용되며, 메시지 전송 차단도 해제됩니다.", ^{ KTForgetRooms(); })], nil)]; }]; }
static KTItem *roomsRow(void) { KTItem *i = shows(@"채팅방별 설정", ^{ return [NSString stringWithFormat:@"%lu개", (unsigned long)KTRoomSettings()]; }); i.open = ^{ return roomsPage(); }; return i; }
static KTItem *readsRow(void) { return shows(@"읽은 시각", ^{ return [NSString stringWithFormat:@"%lld건 · %@", KTReadCount(), bytes(KTReadSize())]; }); }
static KTItem *keepReads(int days, NSString *t) {
    KTItem *i = KTRow(t, nil); i.choice = YES; i.picked = KTReadDays() == days;
    i.tap = ^(KTPage *p) { int was = KTReadDays(); void (^set)(void) = ^{ KTSetReadDays(days); [p again]; }; if (!days || (was && days >= was) || !KTReadCount()) set(); else [p ask:@"보관 기간을 변경하시겠습니까?" note:[NSString stringWithFormat:@"%@보다 오래된 기록은 바로 삭제되며 복구할 수 없습니다.", t] button:@"변경" then:set]; }; return i;
}
static KTItem *eraseReads(void) { return erase(@"읽은 시각 기록 모두 삭제", @"읽은 시각 기록을 모두 삭제하시겠습니까?", @"삭제된 기록은 복구할 수 없습니다.", ^{ KTForgetReads(); }); }
static int64_t allBytes(void) { int64_t n = 0; for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:KTFolder() error:nil]) n += (int64_t)[NSFileManager.defaultManager attributesOfItemAtPath:[KTFolder() stringByAppendingPathComponent:f] error:nil].fileSize; return n; }
// The log files: looked at here, the newest lines first in view, or taken out.
@interface KTLogView : UIViewController @property (nonatomic, copy) NSString *file; @end
@implementation KTLogView
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor = UIColor.systemBackgroundColor; UITextView *t = [[UITextView alloc] initWithFrame:self.view.bounds]; t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; t.editable = NO; t.alwaysBounceVertical = YES; t.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular]; t.textColor = UIColor.labelColor; t.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12); [self.view addSubview:t];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(out)]; self.navigationItem.rightBarButtonItem.accessibilityLabel = @"내보내기"; NSString *f = self.file; __weak UITextView *w = t;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *d = [NSData dataWithContentsOfFile:f options:NSDataReadingMappedIfSafe error:nil]; NSUInteger most = 200000, from = d.length > most ? d.length - most : 0; NSString *s = nil; for (int i = 0; i < 4 && !s && d; i++) s = [[NSString alloc] initWithData:[d subdataWithRange:NSMakeRange(MIN(from + i, d.length), d.length - MIN(from + i, d.length))] encoding:NSUTF8StringEncoding];
        NSMutableArray *l = [[s componentsSeparatedByString:@"\n"] mutableCopy]; if (from && l.count) [l removeObjectAtIndex:0]; NSDateFormatter *c = [NSDateFormatter new]; c.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; c.dateFormat = @"HH:mm:ss";
        for (NSUInteger i = 0; i < l.count; i++) { NSString *x = l[i]; NSRange g = [x rangeOfString:@" "]; double at = g.length ? [x substringToIndex:g.location].doubleValue : 0; if (at > 1e8) l[i] = [[c stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:at]] stringByAppendingString:[x substringFromIndex:g.location]]; }
        NSString *o = [l componentsJoinedByString:@"\n"]; if (from) o = [@"(앞부분이 생략되었습니다. 전체 내용은 내보내기로 확인할 수 있습니다.)\n" stringByAppendingString:o];
        dispatch_async(dispatch_get_main_queue(), ^{ UITextView *v = w; v.text = o.length ? o : @"기록된 내용이 없습니다."; [v layoutIfNeeded]; [v scrollRangeToVisible:NSMakeRange(v.text.length, 0)]; }); });
}
- (void)out { KTExportFiles(self, @[self.file], self.file.lastPathComponent); }
@end
static KTPage *logPage(void) { return [KTPage title:@"진단 기록" build:^{
    NSArray<NSString *> *f = KTLogFiles(); NSMutableArray *a = [NSMutableArray array];
    for (NSString *p in f) { NSString *t = [p.lastPathComponent isEqual:@"kt.log"] ? @"현재 실행" : @"이전 실행"; KTItem *i = shows(t, ^{ return bytes((int64_t)[NSFileManager.defaultManager attributesOfItemAtPath:p error:nil].fileSize); }); i.open = ^{ KTLogView *v = [KTLogView new]; v.file = p; v.title = t; return (UIViewController *)v; }; [a addObject:i]; }
    if (!a.count) return @[KTGroup(nil, @[KTRow(@"진단 기록이 없습니다", KTOn(KTLogging) ? @"잠시 후 다시 확인해 주세요" : @"'진단 기록 저장'을 켜면 기록됩니다")], nil)];
    KTItem *out = button(@"모두 내보내기", @"모든 기록을 하나의 압축 파일로 내보냅니다", ^(KTPage *p) { KTExportFiles(p, f, @"NewTalk 진단 기록"); });
    return @[KTGroup(@"기록 목록", a, nil), KTGroup(nil, @[out], @"메시지 내용과 대화 상대 정보는 포함되지 않습니다. 앱을 두 번 재시작하면 오래된 기록은 자동으로 삭제됩니다.")]; }]; }
static KTPage *readPage(void) { return [KTPage title:@"읽음" build:^{ return @[
    KTGroup(@"읽음 및 입력 중", @[also(sw(KTRead, @"읽음 숨기기", @"채팅방에 들어가도 상대방 화면에 안 읽음 표시(1)가 유지됩니다", ^(BOOL on) { KTRecount(); KTEyeChanged(); }), @"안읽음 1 확인"), also(sw(KTTyping, @"입력 중 숨기기", @"메시지를 입력 중이라는 상태를 상대방에게 알리지 않습니다", nil), @"타이핑"), also(sw(KTTypers, @"입력 중인 사람 모두 보기", @"'외 여러 명'으로 표시될 때 눌러 전체 목록을 확인합니다", nil), @"타이핑 입력중 누가")], @"읽음 숨기기를 끄면 그동안 읽음을 숨긴 상태로 확인한 메시지도 읽음 처리될 수 있습니다. 채팅 목록에서 스와이프 메뉴를 통해 직접 '읽음'을 선택하면 항상 읽음이 전송됩니다."),
    KTGroup(@"읽음 보내기", @[also(sw(KTReadButton, @"채팅방 읽음 버튼 표시", @"탭하여 읽음을 보내고, 길게 눌러 해당 채팅방의 설정을 변경합니다", ^(BOOL on) { KTEyeChanged(); }), @"방별 전송 차단 끄기 잠금"), also(sw(KTReactRead, @"공감·메시지 전송 시 읽음 보내기", @"끄면 메시지를 보낸 후에도 상대방에게 안 읽음 상태로 유지됩니다", nil), @"반응 하트 답글 답장")], nil),
    KTGroup(@"내 화면", @[sw(KTKeepUnread, @"내 화면에도 안 읽음 유지", @"읽음을 보내기 전까지 채팅 목록과 메시지 옆의 안 읽음 표시가 유지됩니다", ^(BOOL on) { KTRecount(); })], nil),
    KTGroup(@"개별 설정", @[roomsRow()], @"채팅방의 읽음 버튼을 길게 누르면 해당 채팅방의 읽음 및 전송 설정을 개별적으로 변경할 수 있습니다.")]; }]; }
static KTPage *messagePage(void) { return [KTPage title:@"메시지" build:^{
    KTItem *edits = sw(KTShowEdits, @"수정 전 내용 보기", @"메시지 옆 '수정 전'을 눌러 이전 내용을 확인합니다", ^(BOOL on) { if (on) KTHistoryAgain(); KTRefreshMarks(); });
    if (KTHistoryStopped()) { edits.note = @"표시 중 앱이 종료되어 일시 중지되었습니다. 다시 켜면 재시도합니다"; edits.feature = -1; edits.isOn = ^{ return (BOOL)(KTOn(KTShowEdits) && !KTHistoryStopped()); }; edits.flip = ^(BOOL on) { KTSetOn(KTShowEdits, on); if (on) KTHistoryAgain(); KTRefreshMarks(); }; }
    KTItem *list = also(KTLink(@"tray.full", UIColor.systemRedColor, @"삭제된 메시지 모아보기", @"유지된 메시지를 채팅방별로 모아 보고 검색합니다", ^{ return KTMakeCollect(NO); }), @"지운 메시지 찾기");
    return @[KTGroup(nil, @[list], nil), KTGroup(@"삭제된 메시지", @[also(sw(KTKeepDeleted, @"삭제된 메시지 유지", @"상대방이 모두에게서 삭제해도 화면에 남습니다. 내 기기에서 직접 삭제하면 함께 지워집니다", nil), @"지운 메시지 복구"), also(sw(KTMark, @"'삭제됨' 표시", @"유지된 삭제 메시지 옆에 '삭제됨'을 표시합니다", ^(BOOL on) { KTRefreshMarks(); }), @"지운 메시지"), sw(KTBlockGone, @"공감·답장·댓글 차단", @"삭제된 메시지에 실수로 공감, 답장, 댓글을 남기지 못하도록 차단합니다", ^(BOOL on) { KTGoneChanged(); })], nil),
    KTGroup(@"수정된 메시지", @[also(edits, @"수정 기록 전체 이력 히스토리")], @"메시지가 수정될 때마다 이전 내용을 저장합니다. 이 설정을 꺼도 저장됩니다."),
    KTGroup(@"메시지 전송", @[also(sw(KTPhotoInfo, @"사진·영상 촬영 정보 제거", @"위치와 촬영 정보를 제거하고 전송합니다", nil), @"위치 GPS EXIF 개인정보"), also(sw(KTBlank, @"공백 메시지 전송", @"띄어쓰기나 줄바꿈만 입력해도 전송할 수 있습니다. 서버에서 공백이 지워지지 않도록 앞뒤에 보이지 않는 문자가 추가됩니다", nil), @"스페이스 빈 메시지"), sw(KTMention, @"1:1 채팅 멘션 사용", @"@를 입력하면 상대방 이름이 표시됩니다", nil)], @"사진을 파일 형식으로 전송하면 촬영 정보가 그대로 포함됩니다. 멘션 설정은 채팅방을 다시 열면 적용됩니다.")]; }]; }
static KTPage *openPage(void) { return [KTPage title:@"오픈채팅" build:^{ return @[
    KTGroup(nil, @[also(KTLink(@"tray.full", UIColor.systemOrangeColor, @"가려진 메시지 모아보기", @"유지된 메시지를 채팅방별로 모아 보고 검색합니다", ^{ return KTMakeCollect(YES); }), @"가린 메시지 찾기")], nil),
    KTGroup(@"가려진 메시지", @[also(sw(KTKeepHidden, @"가려진 메시지 유지", @"방장이나 부방장이 가린 메시지가 화면에 남습니다. 옆의 '가려짐'을 누르면 가린 사람을 확인합니다", ^(BOOL on) { KTRefreshMarks(); }), @"가리기 관리자 삭제 누가")], @"설정을 켜기 전에 가려진 메시지는 복구할 수 없습니다."),
    KTGroup(@"채팅방 안내", @[also(sw(KTKicker, @"내보낸 사람 표시", @"'○○님을 내보냈습니다' 안내에 내보낸 사람의 이름을 함께 표시합니다", nil), @"강퇴 누가 관리자"), also(sw(KTJoined, @"안내에서 프로필 열기", @"입장, 퇴장, 내보내기, 방장·부방장 변경 안내를 누르면 해당 사용자의 프로필이 열립니다. 이미 가려진 메시지를 누르면 가린 사람을 확인합니다", nil), @"들어왔습니다 나갔습니다 내보냈습니다 부방장 오픈프로필 강퇴")], @"내보낸 사람 표시는 채팅방을 다시 열면 적용됩니다.")]; }]; }
static KTPage *readersPage(void) { return [KTPage title:@"읽은 사람" build:^{ return @[
    KTGroup(nil, @[sw(KTReaders, @"읽은 사람 확인", @"메시지 옆 시간 또는 안 읽음 숫자를 눌러 확인합니다", nil), also(sw(KTReadTimes, @"읽은 시각 기록", @"상대방이 메시지를 읽은 시각을 저장합니다", nil), @"언제 시간"), also(sw(KTFullCount, @"안 읽음 수 전체 표시", @"99+, 300+ 대신 실제 숫자를 표시합니다", nil), @"안읽음 개수 99 300")], @"1:1 채팅방에서는 내가 보낸 메시지 옆을 눌러 확인합니다. 읽은 시각은 상대방이 읽을 때 앱이 연결되어 있던 경우에만 정확하며, '백그라운드 연결 유지'를 켜면 백그라운드 상태에서도 기록됩니다."),
    KTGroup(@"읽은 시각 보관 기간", @[keepReads(0, @"무제한"), keepReads(365, @"1년"), keepReads(90, @"90일"), keepReads(30, @"30일"), keepReads(7, @"7일")], @"기간이 지난 기록은 자동으로 삭제되며, 해당 메시지의 읽은 시각은 표시되지 않습니다."),
    KTGroup(@"저장된 기록", KTReadCount() ? @[readsRow(), eraseReads()] : @[readsRow()], nil)]; }]; }
static KTPage *friendPage(void) { return [KTPage title:@"친구" build:^{ return @[
    KTGroup(@"프로필", @[also(sw(KTNoVisit, @"프로필 조회수 올리지 않기", @"프로필을 열어도 상대방의 TODAY 숫자가 늘어나지 않습니다", nil), @"방문자 투데이 조회 몰래 기록"), also(sw(KTCopyStatus, @"상태 메시지 복사", @"프로필의 상태 메시지를 길게 눌러 복사합니다", nil), @"상메 상태메시지"), also(sw(KTProfileSave, @"프로필 사진·영상 저장", @"친구 프로필과 게시물 메뉴에 '저장' 항목을 추가합니다", nil), @"다운로드 배경")], @"상태 메시지 복사는 프로필을 다시 열면 적용됩니다."),
    KTGroup(@"펑", @[also(sw(KTPungQuiet, @"펑 조회 전송 차단", @"펑을 봐도 상대방에게 확인한 사람으로 표시되지 않습니다", nil), @"스토리 몰래 보기 읽음 기록"), also(sw(KTPungSave, @"펑 저장", @"펑 화면 상단에 사진·영상 저장 버튼을 추가합니다", nil), @"스토리 다운로드")], @"펑에 공감하거나 답장하면 상대방이 확인할 수 있습니다."),
    KTGroup(@"공감 스티커", @[also(sw(KTClicker, @"공감 스티커 횟수 입력", @"친구 프로필의 공감 스티커를 길게 눌러 원하는 횟수를 입력합니다", nil), @"클릭커 자동 클릭 매크로 연타")], @"서버 제한에 따라 100회씩 나누어 전송하며, 전송 중에 다시 길게 누르면 중지할 수 있습니다. 프로필을 다시 열면 적용됩니다.")]; }]; }
static KTPage *screenPage(void) { return [KTPage title:@"화면" build:^{ return @[
    KTGroup(@"광고 숨기기", @[also(sw(KTAds, @"목록 및 화면 배너", @"친구, 채팅, 더보기 탭 및 업데이트한 프로필 배너", nil), @"광고 제거 배너 프로필 통화 채널"), also(sw(KTWebAds, @"검색 및 웹 화면 광고", nil, nil), @"광고 제거 배너 검색창"),
        also(sw(KTShortAds, @"숏폼 광고 및 이벤트 알림", @"하단 탭 위에 표시되는 작은 알림도 함께 숨깁니다", nil), @"광고 제거 숏폼 하단바")], kRestart),
    KTGroup(@"화면 요소 숨기기", @[also(sw(KTHideBadges, @"하단 탭 알림 배지", @"안 읽음 숫자와 빨간 점을 모두 숨깁니다", ^(BOOL on) { KTTabsChanged(); }), @"안 읽음 안읽음 배지 뱃지 숫자"),
        also(sw(KTHideGift, @"친구 탭 선물하기 버튼", nil, ^(BOOL on) { KTTidyChanged(); }), @"상단 버튼"), also(sw(KTHideAI, @"친구 탭 AI", nil, nil), @"카나나 에이아이"), also(sw(KTHideRecommend, @"친구 탭 추천 친구", nil, nil), @"추천친구"),
        sw(KTHideShorts, @"오픈채팅 탭 숏폼", nil, ^(BOOL on) { KTTidyChanged(); }), sw(KTHidePosts, @"오픈채팅 탭 커뮤니티", nil, nil),
        also(sw(KTFriendPosts, @"소식에 친구 게시물만 표시", @"숏폼, 생일, 상태메시지, 추천 친구, 채널 게시물을 숨깁니다", nil), @"피드 소식 탭 친구 탭 숨기기"),
        also(sw(KTHideGames, @"더보기 탭 게임", nil, nil), @"칩")], kRestart),
    KTGroup(@"화면 구성", @[also(KTLink(@"dock.rectangle", UIColor.systemIndigoColor, @"하단 탭", @"탭 표시 여부, 순서 및 Liquid Glass 설정", ^{ return KTMakeTabSettings(); }), @"탭바 순서 쇼핑 리퀴드 글래스 Liquid Glass"), also(KTLink(@"square.grid.2x2", UIColor.systemTealColor, @"더보기 탭 메뉴", @"라이프, 쇼핑 등 메뉴 순서 설정", ^{ return KTMakeMoreSettings(); }), @"정렬 지갑 AI서비스"), also(sw(KTSnow, @"채팅방 눈 내리는 효과 항상 켜기", @"채팅방을 다시 열면 적용됩니다", nil), @"겨울 테마 배경"), sw(KTQuick, @"채팅 목록 설정 버튼 표시", @"채팅 목록 상단에서 트윅 설정을 바로 엽니다", ^(BOOL on) { KTExtrasChanged(); })], nil)]; }]; }
KTItem *KTBackgroundItem(void) { return also(sw(KTBackground, @"백그라운드 연결 유지", @"백그라운드에서도 연결을 유지해 새 메시지 알림을 받습니다", ^(BOOL on) { if (on) KTAskNotifications(^(BOOL ok) { if (!ok) KTSay([NSString stringWithFormat:@"iOS 설정에서 %@ 알림을 허용해야 알림을 받을 수 있습니다", [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?: @"이 앱의"]); }); }), @"알림 푸시 배터리 연결"); }
static KTPage *appPage(void) { return [KTPage title:@"앱 동작" build:^{
    return @[KTGroup(@"백그라운드", @[KTBackgroundItem()], @"끄면 백그라운드 전환 후 약 30초 뒤에 연결이 종료되어 알림을 받을 수 없습니다. 켜면 연결이 끊겨도 자동으로 다시 연결하지만 배터리 소모가 늘어나며, 앱을 강제 종료하면 동작이 중단됩니다."),
    KTGroup(@"링크", @[also(sw(KTBrowser, @"링크를 기본 브라우저로 열기", @"카카오 관련 페이지는 앱 내에서 열립니다", nil), @"사파리 웹 인앱")], nil),
    KTGroup(@"오류 보고", @[also(sw(KTNoSentry, @"오류 보고 차단", @"비정상 종료 및 성능 저하 기록을 Sentry로 전송하지 않습니다", ^(BOOL on) { KTQuietChanged(); }), @"센트리 크래시 수집")], @"오류 보고를 다시 허용하려면 이 설정을 끈 뒤 앱을 재시작해야 합니다."), KTGameScores()]; }]; }
static KTPage *front(void) { UIViewController *v = KTTop(); if ([v isKindOfClass:UISearchController.class]) v = v.presentingViewController; if ([v isKindOfClass:UINavigationController.class]) v = ((UINavigationController *)v).topViewController; return [v isKindOfClass:KTPage.class] ? (KTPage *)v : nil; }
static KTPage *dataPage(void) { return [KTPage title:@"백업 및 기록" build:^{
    KTItem *seal = KTRow(@"트윅 데이터 암호화", @"데이터를 AES-256으로 암호화하며, 키는 이 기기의 키체인에만 보관합니다"); seal.isOn = ^{ return KTEncrypting(); }; seal.flip = ^(BOOL on) { __block BOOL ok = NO; KTWork(on ? @"암호화" : @"암호화 해제", ^{ ok = KTSetEncrypting(on); }, ^{ if (!ok) KTSay(on ? @"암호화에 실패했습니다" : @"암호화 해제에 실패했습니다"); [front() again]; }); };
    NSMutableArray *bad = [NSMutableArray array]; if (KTAsideSize()) [bad addObject:KTGroup(@"손상된 파일", @[shows(@"분리된 파일", ^{ return bytes(KTAsideSize()); }), erase(@"손상된 파일 삭제", @"손상된 파일을 삭제하시겠습니까?", @"현재 사용 중인 설정과 기록에는 영향이 없습니다.", ^{ KTDropAside(); })], @"읽을 수 없어 따로 옮겨 둔 파일입니다. 30일이 지나거나 암호화 설정을 변경하면 자동으로 삭제됩니다.")];
    return [@[
    KTGroup(@"백업", @[also(button(@"백업 만들기", @"트윅 데이터를 하나의 파일로 저장합니다", ^(KTPage *p) { KTSaveBackup(p); }), @"저장"), also(button(@"백업에서 복원", @"설정은 백업 파일로 덮어쓰며, 기록은 기존 데이터에 병합됩니다", ^(KTPage *p) { __weak KTPage *w = p; KTOpenBackup(p, ^{ [w again]; }); }), @"불러오기")], @"트윅 설정, 채팅방별 설정, 삭제되거나 가려진 메시지 표시, 수정 기록, 읽은 시각이 포함됩니다. 수정 기록에는 메시지 원문이 포함되므로 백업 파일을 타인과 공유하지 마세요. 삭제되거나 가려진 메시지의 본문은 카카오톡에 저장되어 있어 백업에 포함되지 않습니다."),
    KTGroup(@"보안", @[also(seal, @"보안 AES 잠금 키체인")], @"설정, 삭제되거나 가려진 메시지 표시, 수정 기록, 읽은 시각, 가상 대화, 사용량 데이터가 암호화됩니다. 진단 기록과 백업 파일은 암호화되지 않습니다. 앱을 삭제하면 데이터도 함께 삭제되고, 암호화된 데이터는 다른 기기에서 열 수 없으니 미리 백업해 주세요."),
    KTGroup(@"파일", @[also(KTLink(@"square.and.arrow.up", UIColor.systemBlueColor, @"앱 데이터 내보내기", @"카카오톡 앱의 폴더와 파일을 선택해 내보냅니다", ^{ return KTMakeExport(); }), @"파일 컨테이너 폴더 zip 추출 데이터베이스")], nil),
    KTGroup(@"저장된 기록", @[shows(@"삭제된 메시지", ^{ NSUInteger all = KTMarkCount(), hid = KTHiddenCount(); return [NSString stringWithFormat:@"%lu건", (unsigned long)(all > hid ? all - hid : 0)]; }), shows(@"가려진 메시지", ^{ return [NSString stringWithFormat:@"%lu건", (unsigned long)KTHiddenCount()]; }), shows(@"수정 기록", ^{ return [NSString stringWithFormat:@"%lu건", (unsigned long)KTEditCount()]; }), readsRow(), roomsRow(), shows(@"트윅 데이터 전체", ^{ return bytes(allBytes()); }), erase(@"수정 기록 모두 삭제", @"저장된 수정 기록을 모두 삭제하시겠습니까?", @"삭제된 기록은 복구할 수 없습니다.", ^{ KTForgetEdits(); KTRefreshMarks(); })], @"내 기기에서 메시지를 삭제하면 해당 메시지의 표시와 수정 기록도 함께 삭제됩니다. 카카오톡 자체에 저장된 메시지는 전체 용량에 포함되지 않습니다.")] arrayByAddingObjectsFromArray:bad]; }]; }
static KTPage *countPage(void) { return [KTPage title:@"차단 횟수" build:^{
    KTItem *(^row)(NSString *, NSUInteger (^)(void)) = ^(NSString *s, NSUInteger (^n)(void)) { return shows(s, ^{ return [NSString stringWithFormat:@"%lu회", (unsigned long)n()]; }); };
    return @[KTGroup(@"읽음 및 입력 중", @[row(@"읽음 동기화 차단", ^{ return (NSUInteger)KTHits(KTSiteSyncMessages); }), row(@"수신 메시지 읽음 차단", ^{ return (NSUInteger)KTHits(KTSiteReply); }), row(@"주기적 읽음 전송 차단", ^{ return (NSUInteger)KTHits(KTSiteRefresh); }), row(@"앱 실행 시 읽음 동기화 차단", ^{ return (NSUInteger)KTHits(KTSiteLaunchBadge); }), row(@"입력 중 표시 차단", ^{ return (NSUInteger)KTHits(KTSiteTyping); })], nil),
        KTGroup(@"메시지", @[row(@"메시지 삭제 차단", ^{ return KTKeptNow(NO); }), row(@"메시지 가리기 차단", ^{ return KTKeptNow(YES); }), row(@"메시지 전송 차단", ^{ return KTHeldNow(); })], @"같은 메시지가 여러 번 차단되어도 삭제와 가리기는 1회로 계산합니다."),
        KTGroup(@"친구", @[row(@"프로필 조회 차단", ^{ return (NSUInteger)KTHits(KTSiteVisit) + KTHits(KTSiteVisitLater); }), row(@"펑 조회 전송 차단", ^{ return (NSUInteger)KTHits(KTSitePungSeen); })], @"앱을 실행한 이후의 누적 횟수입니다.")]; }]; }
static KTPage *checkPage(void) { return [KTPage title:@"진단" build:^{
    KTItem *log = sw(KTLogging, @"진단 기록 저장", @"문제 원인을 확인할 때만 활성화하세요", ^(BOOL on) { if (!on) KTDropLogs(); }); log.warning = @"활성화한 동안 용량 제한 없이 기록이 쌓여 저장 공간을 많이 차지할 수 있으며, 기록 파일은 암호화되지 않습니다. 문제 확인 후에는 반드시 꺼 주세요.";
    return @[
    KTGroup(nil, @[also(KTLink(@"checkmark.shield", UIColor.systemGreenColor, @"기기 보안 상태", @"MY 비밀번호, 카카오페이, 탈옥 감지 등의 상태를 확인합니다", ^{ return KTMakeView(); }), @"보안 점검 탈옥 페이 키체인 데이터베이스"), also(KTLink(@"signature", UIColor.systemBlueColor, @"서명 및 인증서", @"서명 만료일, 누락된 권한 및 제한 기능을 확인합니다", ^{ return KTMakeSign(); }), @"만료 프로파일 번들 ID 앱 그룹 푸시 App Attest entitlement 식별자"), also(KTLink(@"chart.bar", UIColor.systemPurpleColor, @"사용량", @"서버 요청 및 트윅 차단 요청 횟수를 확인합니다", ^{ return KTMakeUsage(); }), @"API 요청 횟수 서버 차단"), KTLink(@"number", UIColor.systemGrayColor, @"차단 횟수", @"읽음, 삭제, 전송, 프로필 조회 등을 차단한 횟수를 확인합니다", ^{ return countPage(); })], nil),
    KTGroup(@"세부 점검 및 디버깅", KTProbeRows(), nil),
    KTGroup(@"문제 해결", @[also(log, @"로그"), also(KTLink(@"doc.text", UIColor.systemGrayColor, @"진단 기록 보기", @"저장된 기록을 확인하거나 파일로 내보냅니다", ^{ return logPage(); }), @"로그 내보내기")], @"메시지 내용과 대화 상대 정보는 기록되지 않습니다. 기능을 끄면 저장된 기록 파일도 함께 삭제됩니다.")]; }]; }
// Where to ask, at the very bottom.
KTItem *KTWeb(NSString *icon, UIColor *color, NSString *t, NSString *n, NSString *url) { KTItem *i = KTRow(t, n); i.icon = icon; i.color = color; i.opens = YES; i.tap = ^(KTPage *p) { [UIApplication.sharedApplication openURL:[NSURL URLWithString:url] options:@{} completionHandler:^(BOOL ok) { if (!ok) KTSay(@"페이지를 열 수 없습니다"); }]; }; return i; }
static KTSection *helpGroup(void) { return KTGroup(@"문의", @[also(KTWeb(@"ladybug", UIColor.systemRedColor, @"버그 제보 및 문의", @"GitHub Issues 등록", @KT_HOME "issues"), @"깃허브 오류 신고 질문 건의"), also(KTWeb(@"star.fill", UIColor.systemYellowColor, @"GitHub에서 Star 누르기", @"도움이 되었다면 Star로 응원해 주세요", @KT_HOME), @"깃허브 별 스타 저장소")],
    [NSString stringWithFormat:@"%s\n\n디시인사이드 리밴스드 갤러리를 포함한 GitHub 외 모든 사이트에서 NewTalk을 언급하거나 사용법을 질문하지 말아 주세요. 트윅 개발에 지장을 줄 수 있습니다.\n\nNewTalk %@", KT_HOME, KT_VERSION]); }
static KTSection *guideGroup(void) {
    KTItem *i = KTLink(@"hand.wave", UIColor.systemBlueColor, @"온보딩 다시 보기", @"사용 시 주의 사항, 서명 점검, 권장 설정", nil); i.opens = YES; i.words = @"초기 안내 빠른 설정 추천"; i.tap = ^(KTPage *p) { __weak KTPage *w = p; KTSignReady(^{ if (w.viewIfLoaded.window) [w presentViewController:KTMakeWelcome(YES, ^{ [w again]; }) animated:YES completion:nil]; }); }; return KTGroup(@"도움말", @[i], nil);
}
UIViewController *KTMakeSettings(void) {
    KTPage *top = [KTPage title:@"트윅 설정" build:^{
        NSMutableArray *a = [NSMutableArray array]; if (!KTSitesReady()) { KTItem *i = KTRow(@"일부 기능을 사용할 수 없습니다", @"카카오톡 버전이 호환되지 않거나 실행 파일이 패치되지 않았습니다. 비활성화된 항목은 동작하지 않습니다"); i.state = KTWarn; [a addObject:KTGroup(nil, @[i], nil)]; }
        if (KTVaultState() == 2) { KTItem *i = KTRow(@"암호화된 데이터를 열 수 없습니다", @"이 기기에 암호화 키가 없습니다. 초기화하면 기존 설정과 기록이 삭제되고 새로 시작합니다"); i.state = KTWarn; i.tap = ^(KTPage *p) { [p ask:@"트윅 데이터를 초기화하시겠습니까?" note:@"암호화된 설정과 기록이 모두 삭제됩니다. 백업 파일이 있다면 초기화 후 복원할 수 있습니다." button:@"초기화" then:^{ KTVaultReset(); [p again]; }]; }; [a addObject:KTGroup(nil, @[i], nil)]; }
        [a addObject:KTGroup(@"일반", @[KTLink(@"person", UIColor.systemMintColor, @"친구", @"프로필 조회수, 펑, 공감 스티커, 상태 메시지", ^{ return friendPage(); }), KTLink(@"eye", UIColor.systemBlueColor, @"읽음", KTOn(KTRead) ? @"읽음 숨기기 켜짐" : @"읽음 숨기기 꺼짐", ^{ return readPage(); }),
            KTLink(@"bubble.left", UIColor.systemYellowColor, @"메시지", @"삭제·수정 메시지, 촬영 정보 제거, 멘션", ^{ return messagePage(); }), KTLink(@"quote.bubble", UIColor.systemGreenColor, @"오픈채팅", @"가려진 메시지, 내보낸 사람, 안내에서 프로필 열기", ^{ return openPage(); }), KTLink(@"person.2", UIColor.systemTealColor, @"읽은 사람", @"읽은 사람, 읽은 시각, 실제 안 읽음 수", ^{ return readersPage(); })], nil)];
        [a addObject:KTGroup(@"추가 기능", @[also(KTLink(@"chart.bar", UIColor.systemPinkColor, @"대화 분석", @"채팅방별 메시지 수, 시간대, 자주 쓴 단어", ^{ return KTMakeReports(); }), @"채팅방 리포트 리캡 결산 통계"),
            also(KTLink(@"bubble.left.and.bubble.right", UIColor.systemPurpleColor, @"가상 대화", @"가상 대화 화면 만들기", ^{ return KTMakeScenes(); }), @"가짜 채팅")], nil)];
        [a addObject:KTGroup(@"앱", @[KTLink(@"rectangle.3.group", UIColor.systemIndigoColor, @"화면", @"광고, 숏폼, 커뮤니티, 하단 탭", ^{ return screenPage(); }), KTLink(@"gearshape", UIColor.systemOrangeColor, @"앱 동작", @"백그라운드, 링크, 오류 보고, 미니게임", ^{ return appPage(); })], nil)];
        [a addObject:KTGroup(@"관리", @[KTLink(@"externaldrive", UIColor.systemBrownColor, @"백업 및 기록", @"백업, 앱 데이터 내보내기, 기록 삭제", ^{ return dataPage(); }), KTLink(@"stethoscope", UIColor.systemGreenColor, @"진단", @"보안 상태, 서명, 사용량, 개발자 옵션", ^{ return checkPage(); })], nil)]; [a addObject:guideGroup()]; [a addObject:helpGroup()]; return a; }];
    top.within = ^{ return (NSArray<KTPage *> *)@[friendPage(), readPage(), messagePage(), openPage(), readersPage(), screenPage(), appPage(), dataPage(), checkPage(), (KTPage *)KTMakeScenes(), [KTPage title:@"도움말 및 문의" build:^{ return @[guideGroup(), helpGroup()]; }]]; };
    return [[KTFrame alloc] initWithRootViewController:top];
}
static const void *kButton = &kButton;
static void addButton(UIViewController *v) {
    UIBarButtonItem *b = objc_getAssociatedObject(v, kButton);
    if (!b) {
        __weak UIViewController *w = v;
        b = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"트윅" image:nil identifier:nil handler:^(UIAction *a) { [w presentViewController:KTMakeSettings() animated:YES completion:nil]; }]];
        objc_setAssociatedObject(v, kButton, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSArray *now = v.navigationItem.rightBarButtonItems ?: @[];
    if (![now containsObject:b]) v.navigationItem.rightBarButtonItems = [now arrayByAddingObject:b];
    __weak UIViewController *me = v; KTKeepButtons(v.navigationItem, ^{ UIViewController *s = me; if (s) addButton(s); });   // coming back from a page of its settings, the app sets its own buttons again
}
static void (*o_will)(id, SEL, BOOL), (*o_did)(id, SEL, BOOL);
static void n_will(id self, SEL c, BOOL a) { o_will(self, c, a); addButton(self); }
static void n_did(id self, SEL c, BOOL a) { o_did(self, c, a); addButton(self); KTLog(@"SETTINGS button items=%lu", (unsigned long)((UIViewController *)self).navigationItem.rightBarButtonItems.count); }
void KTInstallSettings(void) {
    Class k = objc_getClass("_TtC9KakaoTalk26MainSettingsViewController"); unsigned n = 0; Method *ms = k ? class_copyMethodList(k, &n) : NULL; int ok = 0;
    for (unsigned i = 0; i < n; i++) {
        if (method_getName(ms[i]) == @selector(viewWillAppear:)) { o_will = (void *)method_setImplementation(ms[i], (IMP)n_will); ok++; }
        if (method_getName(ms[i]) == @selector(viewDidAppear:)) { o_did = (void *)method_setImplementation(ms[i], (IMP)n_did); ok++; }
    }
    free(ms); KTLog(@"SETTINGS installed %d/2", ok);
}
