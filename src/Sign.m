// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "서명 및 인증서": what this copy of the app is signed with, what KakaoTalk was signed with originally, and what does not work because of the difference.
// Read from the app's own files: the permissions in the signature of the executable, the profile beside it, Info.plist. Nothing is changed and nothing is
// sent. When something is limited, the page at the first start says so, and an alert later only when there is something new to say (the signature is about to end).
// Tools that renew a signature by themselves may only install a new profile. The one beside the app then keeps its old date, so an app that was started after that date has been renewed.
#import "Page.h"
#import <DeviceCheck/DeviceCheck.h>
#import <Security/Security.h>
#import <mach-o/loader.h>
#import <stdatomic.h>
#define KAKAO "com.iwilab.KakaoTalk"
static KTItem *line(NSString *t, NSString *v, KTState s) { KTItem *i = KTRow(t, v); i.state = s; return i; }

// What the app itself ran into since it was started. Only watched.
static _Atomic int gKeys, gKeysOK, gAttests, gAttestsOK, gSigns, gSignsOK;
static void (*o_key)(id, SEL, void (^)(NSString *, NSError *)), (*o_attest)(id, SEL, NSString *, NSData *, void (^)(NSData *, NSError *)), (*o_sign)(id, SEL, NSString *, NSData *, void (^)(NSData *, NSError *));
static void n_key(id s, SEL c, void (^d)(NSString *, NSError *)) { gKeys++; o_key(s, c, ^(NSString *k, NSError *e) { if (k) gKeysOK++; if (d) d(k, e); }); }
static void n_attest(id s, SEL c, NSString *k, NSData *h, void (^d)(NSData *, NSError *)) { gAttests++; o_attest(s, c, k, h, ^(NSData *a, NSError *e) { if (a) gAttestsOK++; if (d) d(a, e); }); }
static void n_sign(id s, SEL c, NSString *k, NSData *h, void (^d)(NSData *, NSError *)) { gSigns++; o_sign(s, c, k, h, ^(NSData *a, NSError *e) { if (a) gSignsOK++; if (d) d(a, e); }); }

static uint32_t be(const uint8_t *p) { return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
static NSDictionary *plist(NSData *d) { id p = d ? [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL] : nil; return [p isKindOfClass:NSDictionary.class] ? p : nil; }
// The permissions in a signature: a list of parts (0xfade0cc0), part 5 is a property list (0xfade7171).
static NSDictionary *permissions(NSData *sig) {
    const uint8_t *p = sig.bytes; size_t n = sig.length; if (n < 12 || be(p) != 0xfade0cc0) return nil; uint32_t parts = be(p + 8); if (parts > (n - 12) / 8) return nil;
    for (uint32_t i = 0; i < parts; i++) {
        if (be(p + 12 + 8 * i) != 5) continue; size_t at = be(p + 16 + 8 * i); if (at > n - 8 || be(p + at) != 0xfade7171) return nil;
        size_t z = be(p + at + 4); if (z < 8 || z > n - at) return nil; return plist([sig subdataWithRange:NSMakeRange(at + 8, z - 8)]);
    }
    return @{};   // signed without any
}
NSDictionary *KTPermissions(void) {   // of this app, in its signature; nil = could not be read
    const struct mach_header_64 *h = KTAppHeader(); const struct load_command *c = h ? (const void *)(h + 1) : NULL;
    for (uint32_t i = 0; h && i < h->ncmds; i++, c = (const void *)((const char *)c + c->cmdsize)) if (c->cmd == LC_CODE_SIGNATURE) {
        const struct linkedit_data_command *l = (const void *)c; NSFileHandle *f = [NSFileHandle fileHandleForReadingAtPath:NSBundle.mainBundle.executablePath]; NSData *d = [f seekToOffset:l->dataoff error:nil] ? [f readDataUpToLength:l->datasize error:nil] : nil; [f closeAndReturnError:nil]; return permissions(d);
    }
    return nil;
}
NSDictionary *KTProfile(void) {   // the profile beside the app; nil = none, as in an app from the App Store
    static NSDictionary *p; static dispatch_once_t t; dispatch_once(&t, ^{
        NSData *d = [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"embedded" ofType:@"mobileprovision"] ?: @""]; if (!d) return; NSRange all = NSMakeRange(0, d.length), a = [d rangeOfData:[@"<plist" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:all], b = [d rangeOfData:[@"</plist>" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:all];
        p = (a.length && b.length && b.location > a.location ? plist([d subdataWithRange:NSMakeRange(a.location, NSMaxRange(b) - a.location)]) : nil) ?: @{}; });
    return p;
}
static NSDate *gStart;   // when this run began
static NSDate *certificateEnd(NSDictionary *profile) {   // the first one to end
    NSDate *first = nil; NSArray *l = profile[@"DeveloperCertificates"]; if (![l isKindOfClass:NSArray.class]) return nil;
    for (NSData *d in l) { SecCertificateRef c = [d isKindOfClass:NSData.class] ? SecCertificateCreateWithData(NULL, (__bridge CFDataRef)d) : NULL; if (!c) continue; NSDate *e = CFBridgingRelease(SecCertificateCopyNotValidAfterDate(c)); CFRelease(c); if (e && (!first || [e compare:first] == NSOrderedAscending)) first = e; }
    return first;
}
static NSDictionary *facts(void) {   // everything the judgement below needs, read once
    static NSDictionary *f; static dispatch_once_t t; dispatch_once(&t, ^{
        NSBundle *b = NSBundle.mainBundle; NSMutableDictionary *m = [NSMutableDictionary dictionary]; m[@"ents"] = KTPermissions(); m[@"profile"] = KTProfile(); m[@"cert"] = certificateEnd(KTProfile()); m[@"info"] = b.infoDictionary; m[@"start"] = gStart;
        m[@"plugins"] = @([NSFileManager.defaultManager contentsOfDirectoryAtPath:b.builtInPlugInsPath ?: @"" error:nil].count); f = m.copy; });
    return f;
}
static NSArray<NSString *> *column(NSArray<NSArray<NSString *> *> *a, int i) { NSMutableArray *o = [NSMutableArray array]; for (NSArray *x in a) [o addObject:x[i]]; return o; }
static NSArray *list(id v) { return [v isKindOfClass:NSArray.class] ? v : @[]; }
static NSString *dayOf(NSDate *d) { return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]; }

// The rows, and in `bad` what the user should know: [name, sentence].
static NSArray<KTSection *> *judge(NSDictionary *f, NSDate *now, NSMutableArray<NSArray<NSString *> *> *bad) {
    NSDictionary *e = f[@"ents"], *p = f[@"profile"], *info = f[@"info"], *may = [p[@"Entitlements"] isKindOfClass:NSDictionary.class] ? p[@"Entitlements"] : nil; NSString *bundle = info[@"CFBundleIdentifier"] ?: @"?", *app = e[@"application-identifier"];
    NSRange dot = [app isKindOfClass:NSString.class] ? [app rangeOfString:@"."] : NSMakeRange(NSNotFound, 0); NSString *team = e[@"com.apple.developer.team-identifier"] ?: (dot.length ? [app substringToIndex:dot.location] : nil);
    BOOL store = !p && [team isEqual:@"L75WVXX68A"], same = [bundle isEqual:@KAKAO], dev = [e[@"get-task-allow"] boolValue], fits = dot.length && [[app substringFromIndex:dot.location + 1] isEqual:bundle];
    void (^tell)(NSString *, NSString *) = ^(NSString *k, NSString *t) { [bad addObject:@[k, t]]; }; BOOL week = [p[@"TimeToLive"] intValue] > 0 && [p[@"TimeToLive"] intValue] <= 8; NSString *renews = week ? @" 자동 갱신을 사용 중이라면 무시해도 됩니다." : @"";   // a free account signs for a week only
    KTItem *(^ends)(NSString *, NSDate *, NSString *, NSString *) = ^KTItem *(NSString *t, NSDate *d, NSString *key, NSString *what) {
        if (![d isKindOfClass:NSDate.class]) return line(t, @"만료일을 확인할 수 없습니다", KTUnknown); double left = [d timeIntervalSinceDate:now]; int days = (int)(left / 86400), early = week ? 1 : 14;
        if ([f[@"start"] isKindOfClass:NSDate.class] && [d compare:f[@"start"]] != NSOrderedDescending) return line(t, [NSString stringWithFormat:@"설치할 때의 만료일(%@)이 지났지만 앱이 실행되므로 갱신된 것으로 보입니다. 현재 만료일은 서명 도구에서 확인해 주세요", dayOf(d)], KTUnknown);
        NSString *in = days > 0 ? [NSString stringWithFormat:@"%d일 후", days] : @"하루 이내에"; if (left > 0 && days >= early) return line(t, [NSString stringWithFormat:@"%@까지 유효합니다 (%d일 남음)", dayOf(d), days], KTGood);
        tell(key, left <= 0 ? [NSString stringWithFormat:@"%@ 이미 만료되었습니다. 다시 서명해 설치해 주세요.%@", what, renews] : [NSString stringWithFormat:@"%@ %@ 만료됩니다. 만료되면 앱이 실행되지 않을 수 있으므로 그 전에 다시 서명해 주세요.%@", what, in, renews]); return line(t, left <= 0 ? [NSString stringWithFormat:@"%@에 만료되었습니다", dayOf(d)] : [NSString stringWithFormat:@"%@ 만료 (%@)", in, dayOf(d)], KTWarn); };
    NSString *left = @". 프로파일에는 포함되어 있으나 서명 과정에서 누락되었습니다"; NSString *(^no)(NSString *, NSString *) = ^(NSString *key, NSString *t) { return may[key] ? [t stringByAppendingString:left] : t; };
    BOOL (^has)(NSString *, NSString *) = ^BOOL(NSString *key, NSString *what) { for (id x in list(e[key])) if ([x isKindOfClass:NSString.class] && [x hasSuffix:what]) return YES; return NO; };
    NSMutableArray *sign = [NSMutableArray array], *need = [NSMutableArray array], *nice = [NSMutableArray array], *parts = [NSMutableArray array];

    // The signature
    if (!e) [sign addObject:line(@"서명 정보", @"정보를 읽지 못했습니다. 아래의 '없음' 표시는 정확하지 않을 수 있습니다", KTUnknown)];
    if (p) { [sign addObject:ends(@"프로파일", p[@"ExpirationDate"], @"profile", @"앱 서명이")]; [sign addObject:ends(@"인증서", f[@"cert"], @"cert", @"서명 인증서가")]; }
    if (e && !fits) { [sign addObject:line(@"식별자 일치", [NSString stringWithFormat:@"앱(%@)과 서명(%@)의 식별자가 다릅니다", bundle, app ?: @"비어 있음"], KTWarn)]; tell(@"mismatch", @"앱 식별자와 서명 정보가 일치하지 않아 키체인 접근 및 로그인 유지에 문제가 생길 수 있습니다."); }
    [sign addObject:line(@"앱 식별자", same ? bundle : [NSString stringWithFormat:@"%@\n원본 식별자: %s. 등록된 앱만 허용하는 카카오 서버 요청이 거절됩니다 (로그인 공유, KOE009)", bundle, KAKAO], same ? KTGood : KTWarn)];
    [sign addObject:line(@"서명 유형", store ? @"App Store 배포" : !p ? @"프로파일 없이 서명됨" : dev ? @"개발용 서명 (카카오페이 보안 검사 대상 항목)" : [p[@"ProvisionsAllDevices"] boolValue] ? @"기업용 서명" : @"등록 기기 전용 배포 서명", store ? KTGood : KTWarn)];
    if (team) [sign addObject:line(@"팀", team, KTPlain)];

    // Permissions whose lack is felt
    BOOL push = e[@"aps-environment"] != nil; [need addObject:line(@"푸시 알림", push ? same ? @"있음" : @"있음. 단, 카카오 서버는 원본 식별자의 앱으로만 알림을 전송합니다" : no(@"aps-environment", @"없음. 앱이 종료된 상태에서는 메시지 및 통화 알림을 받을 수 없으며, '백그라운드 연결 유지' 기능이 일부를 대신합니다"), push && same ? KTGood : KTWarn)];
    if (!push || !same) tell(@"push", KTOn(KTBackground) ? @"앱을 완전히 종료하면 새 메시지 알림을 받을 수 없습니다." : @"앱을 백그라운드로 전환하면 새 메시지 알림을 받을 수 없습니다. '앱 동작'의 '백그라운드 연결 유지'를 켜면 앱을 종료하기 전까지 알림을 받을 수 있습니다.");
    // The app asks for its group by its identifier in some places, by APP_GROUPS_IDENTIFIER in others
    NSString *byID = [@"group." stringByAppendingString:bundle], *byKey = [info[@"APP_GROUPS_IDENTIFIER"] isKindOfClass:NSString.class] ? info[@"APP_GROUPS_IDENTIFIER"] : byID; NSArray *given = list(e[@"com.apple.security.application-groups"]); BOOL one = [given containsObject:byID], two = [given containsObject:byKey];
    [need addObject:line(@"앱 그룹", one && two ? @"있음" : one || two ? [NSString stringWithFormat:@"%@만 있고 %@이(가) 없습니다. 데이터가 두 곳에 나뉘어 저장되어 공유 메뉴에서 로그인 상태를 확인하지 못할 수 있습니다", one ? byID : byKey, one ? byKey : byID] :
        [NSString stringWithFormat:@"없음. %@ 저장소는 트윅이 앱 내부 폴더로 대체하지만, 공유 메뉴와 위젯 등 확장 프로그램과의 데이터 공유는 지원되지 않습니다", same ? @"카카오 팀 전용 식별자이므로 포함할 수 없습니다." : [NSString stringWithFormat:@"서명에 %@이(가) 포함되어야 합니다.", byID]], one && two ? KTGood : KTWarn)];
    int a, w, z; KTKeychainCounts(&a, &w, &z); BOOL keys = has(@"keychain-access-groups", @".com.kakao.Talk"), some = list(e[@"keychain-access-groups"]).count || app; [need addObject:line(@"키체인", keys ? @"있음" : !some && e ? @"키체인 권한이 없어 로그인이 유지되지 않을 수 있습니다" : a - w - z > 0 ? @"카카오 키체인 대신 앱 자체 키체인을 사용 중이나 실패 이력이 있습니다" : @"카카오 키체인은 없으나 트윅이 앱 자체 키체인을 사용하도록 대체하고 있습니다", keys || (some && a - w - z <= 0) ? KTGood : KTWarn)];
    if (!keys && !some && e) tell(@"keychain", @"키체인 권한이 없어 로그인이 유지되지 않을 수 있습니다.");
    BOOL links = has(@"com.apple.developer.associated-domains", @"kakao.com"); [need addObject:line(@"연결된 웹 주소", links ? @"있음" : @"없음. 카카오 웹 링크를 눌러도 이 앱으로 연결되지 않습니다", links ? KTGood : KTWarn)];
    BOOL attest = same && [team isEqual:@"L75WVXX68A"]; [need addObject:line(@"App Attest", attest ? @"원본 앱의 확인서를 발급받을 수 있습니다" : @"확인서에 이 앱의 팀과 식별자가 기록되므로 이를 검증하는 서버에서 거절될 수 있습니다", attest ? KTGood : KTWarn)];
    if (!store) tell(@"pay", @"카카오페이처럼 앱 서명을 검증하는 기능은 제한될 수 있습니다.");

    // What else the original has. Missing ones are only listed
    struct { __unsafe_unretained NSString *t, *key, *use; } k[] = {{@"메시지 알림 스타일", @"com.apple.developer.usernotifications.communication", @"알림에 발신자 프로필 사진이 크게 표시됩니다"}, {@"긴급 알림", @"com.apple.developer.usernotifications.time-sensitive", @"집중 모드에서도 알림이 표시됩니다"},
        {@"Siri", @"com.apple.developer.siri", @"Siri로 메시지를 보내거나 통화할 수 있습니다"}, {@"CarPlay", @"com.apple.developer.carplay-communication", @"차량 화면에서 메시지와 통화를 사용할 수 있습니다"}, {@"다중 경로 연결", @"com.apple.developer.networking.multipath", @"Wi-Fi와 셀룰러를 함께 사용해 연결 안정성을 높입니다"},
        {@"결제 화면 겹침 방지", @"com.apple.developer.passkit.pass-presentation-suppression", @"결제 중 Apple 지갑이 실행되지 않도록 방지합니다"}, {@"사용자 설치 글꼴", @"com.apple.developer.user-fonts", @"기기에 설치한 글꼴을 사용할 수 있습니다"}, {@"연령 확인", @"com.apple.developer.declared-age-range", @"iOS에 등록된 연령대를 확인합니다"}, };
    for (size_t i = 0; i < sizeof k / sizeof *k; i++) { BOOL y = e[k[i].key] != nil; [nice addObject:line(k[i].t, y ? [@"있음. " stringByAppendingString:k[i].use] : no(k[i].key, [NSString stringWithFormat:@"없음. 권한이 있으면 %@", k[i].use]), y ? KTGood : KTPlain)]; }

    // Not listed: iCloud. The original has the permission, but the app does not seem to use it.
    // Parts of the app that signing tools take away
    BOOL plug = [f[@"plugins"] intValue] > 0, url = NO; for (id x in list(info[@"CFBundleURLTypes"])) if ([x isKindOfClass:NSDictionary.class] && [list(x[@"CFBundleURLSchemes"]) containsObject:@"kakaotalk"]) url = YES; NSArray *modes = list(info[@"UIBackgroundModes"]); BOOL audio = [modes containsObject:@"audio"];
    [parts addObject:line(@"확장 프로그램", plug ? [NSString stringWithFormat:@"%@개 있음", f[@"plugins"]] : @"없음. 공유 메뉴와 위젯에 이 앱이 표시되지 않습니다", plug ? KTGood : KTWarn)];
    [parts addObject:line(@"다른 앱에서 열기", url ? @"kakaotalk:// 주소를 지원합니다" : @"등록된 주소가 없습니다. 다른 앱의 카카오톡 공유나 로그인 버튼으로 열리지 않습니다", url ? KTGood : KTWarn)];
    [parts addObject:line(@"백그라운드 실행", audio ? @"오디오 재생 모드가 포함되어 '백그라운드 연결 유지'를 사용할 수 있습니다" : @"오디오 재생 모드가 누락되어 '백그라운드 연결 유지'를 사용할 수 없습니다", audio ? KTGood : KTWarn)];
    if (!plug || !url) tell(@"parts", !plug && !url ? @"공유 메뉴와 위젯을 사용할 수 없으며, 다른 앱에서 이 앱을 열 수 없습니다." : !plug ? @"공유 메뉴와 위젯을 사용할 수 없습니다." : @"다른 앱에서 이 앱을 열 수 없습니다."); if (!audio) tell(@"audio", @"'백그라운드 연결 유지'를 사용할 수 없습니다.");
    return @[KTGroup(@"서명", sign, week ? @"만료일은 앱을 설치할 때의 정보입니다. 자동 갱신 도구가 앱을 다시 설치하지 않고 갱신하면 이 날짜는 바뀌지 않습니다." : nil), KTGroup(@"주요 권한", need, @"원본 카카오톡의 서명 정보와 비교한 결과입니다."), KTGroup(@"추가 권한", nice, @"없어도 기본 대화 이용에는 문제가 없습니다. 대부분 유료 개발자 계정에서만 포함할 수 있는 권한입니다."), KTGroup(@"앱 구성", parts, @"재서명 과정에서 누락될 수 있는 항목입니다.")];
}
static NSString *times(int all, int ok) { return all ? [NSString stringWithFormat:@"앱이 %d회 요청해 %d회 성공했습니다", all, ok] : @"앱 실행 이후 아직 요청 기록이 없습니다"; }
static KTState some(int all, int ok) { return !all ? KTUnknown : all == ok ? KTGood : KTWarn; }
static KTItem *summary(NSArray<NSArray<NSString *> *> *bad) { return bad.count ? line([NSString stringWithFormat:@"제한되는 기능이 %lu개 있습니다", (unsigned long)bad.count], [column(bad, 1) componentsJoinedByString:@"\n"], KTWarn) : line(@"제한되는 기능이 없습니다", @"원본 카카오톡과 동일한 권한으로 서명되었습니다", KTGood); }
static NSArray<KTSection *> *groups(void) {
    NSMutableArray *bad = [NSMutableArray array]; NSArray *g = judge(facts(), NSDate.date, bad); BOOL push = UIApplication.sharedApplication.registeredForRemoteNotifications, can = DCAppAttestService.sharedService.supported;
    KTItem *top = summary(bad);
    int n, own, gone; KTGroupCounts(&n, &own, &gone);
    NSArray *seen = @[line(@"앱 그룹 저장소", !n ? @"앱 실행 이후 아직 조회 기록이 없습니다" : gone ? [NSString stringWithFormat:@"%d회 조회 중 %d회 누락으로 확인되었습니다", n, gone] : own ? [NSString stringWithFormat:@"%d회 조회 중 %d회 앱 내부 폴더로 대체되었습니다", n, own] : [NSString stringWithFormat:@"%d회 조회 모두 정상 확인되었습니다", n], some(n, n - gone)), line(@"푸시 등록", push ? @"Apple에 등록된 앱으로 인식됩니다" : @"Apple에 등록되지 않은 앱으로 인식됩니다", push ? KTGood : KTWarn),
        line(@"App Attest 지원", can ? @"지원 기기로 인식됩니다" : @"미지원 기기로 인식됩니다", can ? KTGood : KTWarn), line(@"App Attest 키", times(gKeys, gKeysOK), some(gKeys, gKeysOK)), line(@"App Attest 확인서", times(gAttests, gAttestsOK), some(gAttests, gAttestsOK)), line(@"App Attest 서명", times(gSigns, gSignsOK), some(gSigns, gSignsOK))];
    return [[@[KTGroup(nil, @[top], nil)] arrayByAddingObjectsFromArray:g] arrayByAddingObject:KTGroup(@"실행 중 확인 결과", seen, @"앱이 직접 요청한 결과입니다.")];
}
UIViewController *KTMakeSign(void) { return [KTPage title:@"서명 및 인증서" build:^{ return groups(); }]; }

// The alert. What was told last is kept in a file of its own, not in the settings: a backup may be restored on another phone, or in an app signed another way.
static NSString *told(void) { return [KTFolder() stringByAppendingPathComponent:@"sign-told"]; }
static void setTold(NSString *keys) { [[keys dataUsingEncoding:NSUTF8StringEncoding] writeToFile:told() options:NSDataWritingAtomic | NSDataWritingFileProtectionNone error:nil]; }
static NSArray<NSArray<NSString *> *> *news(NSArray<NSArray<NSString *> *> *bad) {   // what was not told yet. What is over is forgotten, so that it is told when it comes again
    NSString *before = [NSString stringWithContentsOfFile:told() encoding:NSUTF8StringEncoding error:nil] ?: @"", *left; NSArray<NSString *> *was = [before componentsSeparatedByString:@","], *now = column(bad, 0); NSMutableArray *still = [NSMutableArray array], *o = [NSMutableArray array];
    for (NSString *k in was) if ([now containsObject:k]) [still addObject:k]; left = [still componentsJoinedByString:@","]; if (facts()[@"ents"] && ![left isEqual:before]) setTold(left);
    for (NSArray<NSString *> *b in bad) if (![was containsObject:b[0]]) [o addObject:b]; return o;
}
static UIAlertController *notice(NSArray<NSArray<NSString *> *> *bad, NSString *keys) {   // keys: everything that is known then
    BOOL ending = [bad[0][0] isEqual:@"profile"] || [bad[0][0] isEqual:@"cert"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ending ? @"앱 서명을 확인해 주세요" : @"서명 문제로 제한되는 기능이 있습니다" message:[column(bad, 1) componentsJoinedByString:@"\n\n"] preferredStyle:UIAlertControllerStyleAlert];
    void (^done)(void) = ^{ setTold(keys); };
    [a addAction:[UIAlertAction actionWithTitle:@"자세히 보기" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { done(); [KTTop() presentViewController:[[UINavigationController alloc] initWithRootViewController:KTMakeSign()] animated:YES completion:nil]; }]];
    UIAlertAction *ok = [UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { done(); }]; [a addAction:ok]; a.preferredAction = ok; return a;
}
static BOOL gAsking;   // main thread
// The same at the first start, as a row of the page shown then (Welcome.m)
static NSArray *wrong(void) { NSMutableArray *bad = [NSMutableArray array]; judge(facts(), NSDate.date, bad); return bad; }
void KTSignReady(void (^then)(void)) { dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ facts(); dispatch_async(dispatch_get_main_queue(), then); }); }
KTItem *KTSignItem(void) { KTItem *i = summary(wrong()); i.open = ^{ return KTMakeSign(); }; return i; }
BOOL KTPushWorks(void) { NSDictionary *f = facts(); return f[@"ents"][@"aps-environment"] && [f[@"info"][@"CFBundleIdentifier"] isEqual:@KAKAO]; }
void KTSignTold(void) { setTold([column(wrong(), 0) componentsJoinedByString:@","]); }
static void look(void) {   // main thread, each time the app comes to the front
    static double last; double now = CFAbsoluteTimeGetCurrent(); if (gAsking || !KTWelcomed() || now - last < 3600) return; last = now; gAsking = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ facts(); dispatch_async(dispatch_get_main_queue(), ^{
        NSArray *bad = wrong(), *new = news(bad); if (!new.count) { gAsking = NO; return; }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ KTWhenQuiet(60, ^UIViewController *{ gAsking = NO; KTLog(@"SIGN told %lu", (unsigned long)new.count); return notice(new, [column(bad, 0) componentsJoinedByString:@","]); }, ^{ gAsking = NO; }); }); }); });
}
void KTInstallSign(void) {
    gStart = NSDate.date;
    const char *n = class_getName(object_getClass(DCAppAttestService.sharedService));
    int ok = KTHook(n, "generateKeyWithCompletionHandler:", (IMP)n_key, (void **)&o_key) + KTHook(n, "attestKey:clientDataHash:completionHandler:", (IMP)n_attest, (void **)&o_attest) + KTHook(n, "generateAssertion:clientDataHash:completionHandler:", (IMP)n_sign, (void **)&o_sign);
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { look(); }];
    KTLog(@"SIGN installed %d/3", ok);
}
