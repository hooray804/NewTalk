// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "세부 점검 및 디버깅" in the diagnosis: each of the wallet's checks on its own, what surrounds the app, and what the app takes itself for.
// The checks can only be made stricter, never made to pass. All of it stays on the phone, and the switches here are off again after a restart.
#import "Page.h"
#import "Probe.h"
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <pthread.h>
#import <sys/sysctl.h>
static KTItem *line(NSString *t, NSString *v, KTState s) { KTItem *i = KTRow(t, v ?: @"응답 없음"); i.state = s; return i; }
static UIViewController *(^opener(NSString *t, NSArray<KTSection *> *(^groups)(void)))(void) { return ^{ return (UIViewController *)[KTPage title:t build:groups]; }; }
static NSString *hour(double t) { static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.dateFormat = @"HH:mm:ss"; } return [f stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:t]]; }

// The wallet's checks, watched where they are asked. good: the answer when nothing is wrong.
typedef struct { const char *cls, *sel; BOOL good; __unsafe_unretained NSString *title, *about; } Check;
static const Check kChecks[] = {
    {"NSImagePathUtil", "commonPath", YES, @"탈옥 종합 판정", @"아래 네 가지 검사를 모두 통과하면 정상으로 판정합니다"},
    {"CFImagePathUtil", "versionPath", YES, @"탈옥 파일", @"탈옥 도구가 설치하는 파일 9개가 있는지 확인합니다"},
    {"CFImagePathUtil", "modelPath", YES, @"변경된 시스템 폴더", @"시스템 폴더 7개가 심볼릭 링크로 바뀌었는지 확인합니다"},
    {"CFImagePathUtil", "datePath", YES, @"시스템 폴더 쓰기", @"/private/test_ks.txt 파일을 만들 수 있는지 확인합니다"},
    {"CFImagePathUtil", "softwarePath", YES, @"새 프로세스 생성", @"fork 호출이 차단되는지 확인합니다"},
    {"NSImagePathUtil", "relativePath", NO, @"디버거 연결", @"sysctl로 프로세스가 추적되고 있는지 확인합니다. 현재 버전에서는 앱이 직접 호출하지 않는 함수입니다"}};
enum { kCount = sizeof kChecks / sizeof *kChecks };
static struct { IMP was; _Atomic int calls, bad; _Atomic double last; _Atomic BOOL answer, strict; } gChecks[kCount];
static pthread_key_t gOwn;                                 // set on a thread that asks for the page: not counted
void KTProbeOwn(BOOL on) { if (gOwn) pthread_setspecific(gOwn, on ? "" : NULL); }
static BOOL answer(int i, id s, SEL c) {
    BOOL r = ((BOOL (*)(id, SEL))gChecks[i].was)(s, c); if (gChecks[i].strict) r = !kChecks[i].good; if (gOwn && pthread_getspecific(gOwn)) return r;
    gChecks[i].calls++; if (r != kChecks[i].good) gChecks[i].bad++; gChecks[i].last = CFAbsoluteTimeGetCurrent(); gChecks[i].answer = r; return r;
}
static Method method(int i) { Class k = objc_getClass(kChecks[i].cls); return k ? class_getClassMethod(k, sel_registerName(kChecks[i].sel)) : NULL; }
static BOOL gForks;                                       // a new process could be made: once is enough
static BOOL now(int i) {
    if (i == 0) return !gChecks[0].strict && now(1) && now(2) && now(3) && now(4); if (i == 4 && gForks) return NO; KTProbeOwn(YES); BOOL r = ((BOOL (*)(id, SEL))objc_msgSend)(objc_getClass(kChecks[i].cls), sel_registerName(kChecks[i].sel)); KTProbeOwn(NO);
    if (i == 4 && !r && !gChecks[4].strict) gForks = YES; return r;
}
static int strictOnes(void) { int n = 0; for (int i = 0; i < kCount; i++) n += gChecks[i].strict; return n; }
static NSArray<KTSection *> *checkPage(int i) {
    Method m = method(i); if (!m) return @[KTGroup(nil, @[line(@"확인할 수 없습니다", @"현재 카카오톡 버전에는 해당 검사가 없습니다", KTUnknown)], nil)]; BOOL r = now(i), ok = r == kChecks[i].good; int n = gChecks[i].calls; Dl_info d; BOOL in = gChecks[i].was && dladdr((void *)gChecks[i].was, &d);
    KTItem *again = KTRow(@"다시 실행", @"앱의 검사 함수를 지금 한 번 더 호출합니다"); again.tap = ^(KTPage *p) { [p again]; KTSay(now(i) == kChecks[i].good ? @"이상 없음" : @"감지됨"); };
    KTItem *s = KTRow(@"감지된 것으로 응답하기", @"이 함수가 항상 '감지됨' 결과를 반환합니다"); s.isOn = ^{ return (BOOL)gChecks[i].strict; }; s.flip = ^(BOOL on) { gChecks[i].strict = on; KTLog(@"PROBE strict %s=%d", kChecks[i].sel, on); }; s.warning = @"지갑이 이 기기를 안전하지 않다고 판단하여 MY 비밀번호 등을 차단할 수 있으며, 앱이 실패 기록을 오류 수집 도구(Firebase)에 남길 수 있습니다. 앱을 재시작하면 자동으로 해제됩니다.";
    return @[KTGroup(@"결과", @[line(ok ? @"이상 없음" : @"감지됨", kChecks[i].about, ok ? KTGood : KTWarn)], nil),
        KTGroup(@"함수", @[KTRow(@"이름", [NSString stringWithFormat:@"+[%s %s]", kChecks[i].cls, kChecks[i].sel]), KTRow(@"위치", in ? [NSString stringWithFormat:@"%@ + 0x%lx", @(d.dli_fname).lastPathComponent, (unsigned long)((uintptr_t)gChecks[i].was - (uintptr_t)d.dli_fbase)] : @"확인할 수 없습니다"), KTRow(@"반환값", [NSString stringWithFormat:@"%@ (정상: %@)", r ? @"YES" : @"NO", kChecks[i].good ? @"YES" : @"NO"])], nil),
        KTGroup(@"앱이 호출한 기록", @[KTRow(@"호출 횟수", n ? [NSString stringWithFormat:@"%d회 (감지 %d회)", n, (int)gChecks[i].bad] : @"앱 실행 이후 호출하지 않았습니다"), KTRow(@"마지막 호출", n ? [NSString stringWithFormat:@"%@, %@", hour(gChecks[i].last), gChecks[i].answer == kChecks[i].good ? @"이상 없음" : @"감지됨"] : @"없음")], nil), KTGroup(@"테스트", @[again, s], @"검사를 통과시키는 기능은 제공하지 않습니다.")];
}
// The paths the wallet looks for, each asked through its own two functions.
static NSString *const kFiles[] = {@"/bin/bash", @"/usr/sbin/sshd", @"/Applications/Cydia.app", @"/private/var/lib/apt", @"/pangueaxe", @"/System/Library/LaunchDaemons/io.pangu.axe.untether.plist", @"/Library/MobileSubstrate/MobileSubstrate.dylib", @"/usr/libexec/sftp-server", @"/private/var/stash"}, *const kLinks[] = {@"/Library/Ringtones", @"/Library/Wallpaper", @"/usr/arm-apple-darwin9", @"/usr/include", @"/usr/libexec", @"/usr/share", @"/Applications"};
static NSArray<KTSection *> *pathsPage(void) {
    Class k = objc_getClass("CFImagePathUtil"); SEL f = sel_registerName("isExistPath:"), g = sel_registerName("isExistLink:"); if (![k respondsToSelector:f] || ![k respondsToSelector:g]) return @[KTGroup(nil, @[line(@"확인할 수 없습니다", @"현재 카카오톡 버전에는 해당 검사가 없습니다", KTUnknown)], nil)]; NSMutableArray *a = [NSMutableArray array], *b = [NSMutableArray array];
    for (size_t i = 0; i < sizeof kFiles / sizeof *kFiles; i++) { BOOL y = ((BOOL (*)(id, SEL, id))objc_msgSend)(k, f, kFiles[i]); [a addObject:line(kFiles[i], y ? @"있음" : @"없음", y ? KTWarn : KTGood)]; } for (size_t i = 0; i < sizeof kLinks / sizeof *kLinks; i++) { BOOL y = ((BOOL (*)(id, SEL, id))objc_msgSend)(k, g, kLinks[i]); [b addObject:line(kLinks[i], y ? @"심볼릭 링크" : @"링크 아님", y ? KTWarn : KTGood)]; }
    return @[KTGroup(@"탈옥 파일", a, @"앱의 isExistPath: 함수로 하나씩 확인한 결과입니다."), KTGroup(@"변경된 시스템 폴더", b, @"앱의 isExistLink: 함수로 하나씩 확인한 결과입니다.")];
}
static NSArray<KTSection *> *checksPage(void) {
    int all = 0, bad = 0; NSMutableArray *a = [NSMutableArray array]; for (int i = 0; i < kCount; i++) { BOOL there = method(i) != NULL, ok = there && now(i) == kChecks[i].good; all += there; bad += there && !ok; int n = gChecks[i].calls; KTItem *x = line(kChecks[i].title, !there ? @"현재 버전에 없음" : [NSString stringWithFormat:@"%@%@ · %@", ok ? @"이상 없음" : @"감지됨", gChecks[i].strict ? @" (테스트)" : @"", n ? [NSString stringWithFormat:@"앱이 %d회 호출", n] : @"호출 기록 없음"], !there ? KTUnknown : ok ? KTGood : KTWarn); x.open = opener(kChecks[i].title, ^{ return checkPage(i); }); [a addObject:x]; }
    KTItem *p = KTRow(@"경로별 결과", @"검사 대상 경로 16개를 하나씩 확인합니다"); p.open = opener(@"경로별 결과", ^{ return pathsPage(); }); KTItem *off = KTRow(@"테스트 스위치 모두 끄기", nil); off.tap = ^(KTPage *q) { for (int i = 0; i < kCount; i++) gChecks[i].strict = NO; [q again]; };
    KTItem *sum = line(@"종합 결과", !all ? @"현재 버전에서는 확인할 수 없습니다" : bad ? [NSString stringWithFormat:@"%d개 중 %d개 감지%@", all, bad, strictOnes() ? @" (테스트 포함)" : @""] : [NSString stringWithFormat:@"%d개 모두 이상 없음", all], !all ? KTUnknown : bad ? KTWarn : KTGood);
    NSMutableArray *o = [NSMutableArray arrayWithObjects:KTGroup(nil, @[sum], nil), KTGroup(@"지갑 검사 함수", a, @"항목을 누르면 함수 이름, 반환값, 앱이 호출한 기록을 확인하고 다시 실행할 수 있습니다."), KTGroup(nil, @[p], nil), nil]; if (strictOnes()) [o addObject:KTGroup(nil, @[off], nil)]; return o;
}

// What surrounds the app: the state of its signature as the system keeps it, a debugger, code that was loaded into it.
static NSArray<KTSection *> *aroundPage(void) {
    NSMutableArray *a = [NSMutableArray array], *b = [NSMutableArray array]; int (*cs)(pid_t, unsigned, void *, size_t) = dlsym(RTLD_DEFAULT, "csops"); uint32_t f = 0;
    if (cs && !cs(getpid(), 0, &f, sizeof f)) {
        struct { uint32_t bit; __unsafe_unretained NSString *t, *y, *n; int bad; } k[] = {{0x1, @"서명 상태", @"유효", @"유효하지 않음", 0}, {0x4, @"디버거 연결 허용", @"허용 (개발용 서명)", @"허용 안 함", 1}, {0x10000000, @"디버깅 이력", @"있음", @"없음", 1}, {0x100, @"변조된 페이지 불러오기", @"차단", @"차단 안 함", -1}, {0x200, @"서명이 무효가 되면 종료", @"예", @"아니요", -1}, {0x1000, @"서명 강제 적용", @"예", @"아니요", -1}};
        for (int i = 0; i < 6; i++) { BOOL y = f & k[i].bit; [a addObject:line(k[i].t, y ? k[i].y : k[i].n, k[i].bad < 0 ? KTPlain : y == k[i].bad ? KTWarn : KTGood)]; } [a addObject:line(@"원본 값", [NSString stringWithFormat:@"0x%08x", f], KTPlain)];
    } else [a addObject:line(@"서명 상태", @"확인할 수 없습니다", KTUnknown)];
    struct kinfo_proc q; size_t z = sizeof q; int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()}; BOOL known = !sysctl(mib, 4, &q, &z, NULL, 0), traced = known && (q.kp_proc.p_flag & P_TRACED); [b addObject:line(@"디버거", !known ? nil : traced ? @"연결됨" : @"연결 안 됨", !known ? KTUnknown : traced ? KTWarn : KTGood)];
    const char *env = getenv("DYLD_INSERT_LIBRARIES"); [b addObject:line(@"삽입된 라이브러리 (환경 변수)", env ? @(env) : @"없음", env ? KTWarn : KTGood)];
    NSString *home = NSBundle.mainBundle.bundlePath.stringByStandardizingPath; NSMutableArray *mine = [NSMutableArray array], *other = [NSMutableArray array], *tools = [NSMutableArray array];
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *c = _dyld_get_image_name(i); if (!c) continue; NSString *p = [@(c) stringByStandardizingPath], *n = p.lastPathComponent; BOOL own = NO; for (NSString *s in @[@"/System/", @"/usr/lib/system/", @"/usr/lib/swift/", @"/private/preboot/Cryptexes/", @"/Developer/"]) own |= [p hasPrefix:s]; if (own) continue;
        for (NSString *w in @[@"substrate", @"substitute", @"ellekit", @"frida", @"cycript", @"libflex", @"libhooker", @"sslkillswitch", @"revealserver"]) if ([n rangeOfString:w options:NSCaseInsensitiveSearch].length) { [tools addObject:n]; break; }
        if ([p hasPrefix:home]) [mine addObject:n]; else if (![p hasPrefix:@"/usr/lib/"]) [other addObject:p];
    }
    [b addObject:line(@"앱 외부 라이브러리", other.count ? [other componentsJoinedByString:@"\n"] : @"없음", other.count ? KTWarn : KTGood)]; [b addObject:line(@"후킹 및 분석 도구", tools.count ? [tools componentsJoinedByString:@", "] : @"없음", tools.count ? KTWarn : KTGood)];
    KTItem *m = KTRow(@"앱에 포함된 라이브러리", [NSString stringWithFormat:@"%lu개", (unsigned long)mine.count]); [mine sortUsingSelector:@selector(localizedStandardCompare:)]; m.open = opener(@"앱에 포함된 라이브러리", ^{ NSMutableArray *r = [NSMutableArray array]; for (NSString *n in mine) [r addObject:KTRow(n, nil)]; return @[KTGroup(nil, r, @"NewTalk.dylib는 이 트윅입니다.")]; }); [b addObject:m];
    return @[KTGroup(@"코드 서명", a, @"iOS가 이 프로세스에 대해 보관하는 서명 상태입니다."), KTGroup(@"실행 환경", b, @"앱이 검사하는 항목이 아니라 참고용으로 직접 확인한 값입니다.")];
}

// What the app takes itself for, from its own functions. They are found by their exported names.
typedef struct { uint64_t a, b; } Two;
typedef Two (*TextFn)(void) __attribute__((swiftcall));
typedef bool (*FlagFn)(void) __attribute__((swiftcall));
static void *swift(NSString *n) { return dlsym(RTLD_DEFAULT, [@"$s" stringByAppendingString:n].UTF8String); }
static NSString *own(Two t) { if (!t.b) return nil; NSString *s = KTText(t.a, t.b); uint64_t q[2] = {t.a, t.b}; KTDropString(q); return s; }
static NSArray<KTSection *> *selfPage(void) {
    NSMutableArray *a = [NSMutableArray array], *b = [NSMutableArray array]; NSString *const B = @"10TalkCommon18BuildConfigurationO", *const E = @"10TalkCommon0A11EnvironmentC";
    void (^flag)(NSMutableArray *, NSString *, NSString *, NSString *, int) = ^(NSMutableArray *to, NSString *t, NSString *in, NSString *n, int good) { FlagFn f = (FlagFn)swift([in stringByAppendingString:n]); if (!f) return; BOOL y = f(); [to addObject:line(t, y ? @"예" : @"아니요", good < 0 ? KTPlain : y == good ? KTGood : KTWarn)]; };
    void (^text)(NSMutableArray *, NSString *, NSString *, NSString *) = ^(NSMutableArray *to, NSString *t, NSString *in, NSString *n) { TextFn f = (TextFn)swift([in stringByAppendingString:n]); if (f) [to addObject:line(t, own(f()) ?: @"없음", KTPlain)]; };
    flag(a, @"실서비스 빌드", B, @"6isRealSbvgZ", 1); flag(a, @"디버그 빌드", B, @"7isDebugSbvgZ", 0); flag(a, @"개발 빌드", B, @"13isDevelopmentSbvgZ", 0); flag(a, @"베타 빌드", B, @"6isBetaSbvgZ", 0); flag(a, @"사내 빌드", B, @"9isInhouseSbvgZ", 0); flag(a, @"샌드박스 빌드", B, @"9isSandboxSbvgZ", 0); flag(a, @"시뮬레이터", B, @"11isSimulatorSbvgZ", 0); text(a, @"단계", B, @"12currentPhaseSSvgZ"); text(a, @"빌드 표시", B, @"21buildFlagsDescriptionSSvgZ");
    flag(b, @"App Store에서 설치", E, @"10isAppStoreSbvgZ", 1); text(b, @"영수증 파일", E, @"32appStoreReceiptLastPathComponentSSvgZ"); flag(b, @"심사 모드", E, @"16isInspectionModeSbvgZ", 0); flag(b, @"보조 기기 모드", E, @"15isSubdeviceModeSbvgZ", -1); flag(b, @"Mac에서 실행", E, @"13isiOSAppOnMacSbvgZ", -1);
    text(b, @"기기 모델", E, @"5modelSSvgZ"); text(b, @"iOS", E, @"19deviceSystemVersionSSvgZ"); text(b, @"앱 버전", E, @"10appVersionSSvgZ"); text(b, @"화면 크기", E, @"10resolutionSSvgZ");
    KTItem *none = line(@"확인할 수 없습니다", @"현재 카카오톡 버전에서 찾지 못했습니다", KTUnknown); return @[KTGroup(@"빌드", a.count ? a : @[none], nil), KTGroup(@"환경", b.count ? b : @[none], @"앱이 자신의 상태를 판단할 때 사용하는 함수를 호출한 결과입니다.")];
}
// The switches the servers set for the app.
typedef Two (*FlagNameFn)(uint8_t flag) __attribute__((swiftcall));
typedef bool (*FlagOnFn)(uint8_t flag) __attribute__((swiftcall));
static NSArray<KTSection *> *flagsPage(void) {
    const uint8_t *(*all)(void) = (const uint8_t *(*)(void))swift(@"11TalkAppBase12FeatureFlagsO8allCasesSayACGvgZ"); FlagNameFn name = (FlagNameFn)swift(@"11TalkAppBase12FeatureFlagsO8rawValueSSvg"); FlagOnFn on = (FlagOnFn)swift(@"11TalkAppBase12FeatureFlagsO4isOnSbvg"); const uint8_t *l = all && name && on ? all() : NULL; if (!l) return @[KTGroup(nil, @[line(@"확인할 수 없습니다", @"현재 카카오톡 버전에서 찾지 못했습니다", KTUnknown)], nil)];
    NSMutableArray<NSString *> *y = [NSMutableArray array], *n = [NSMutableArray array]; uint64_t c = *(const uint64_t *)(l + 16); for (uint64_t i = 0; i < c && i < 200; i++) { NSString *t = own(name(l[32 + i])); if (t) [on(l[32 + i]) ? y : n addObject:t]; }
    NSArray *(^rows)(NSMutableArray<NSString *> *) = ^(NSMutableArray<NSString *> *s) { NSMutableArray *r = [NSMutableArray array]; for (NSString *t in [s sortedArrayUsingSelector:@selector(compare:)]) [r addObject:KTRow(t, nil)]; return r.count ? r : [NSMutableArray arrayWithObject:KTRow(@"없음", nil)]; };
    return @[KTGroup([NSString stringWithFormat:@"켜짐 %lu개", (unsigned long)y.count], rows(y), nil), KTGroup([NSString stringWithFormat:@"꺼짐 %lu개", (unsigned long)n.count], rows(n), @"카카오톡 서버가 정하는 값입니다. 이름이 disabled로 끝나는 항목은 켜져 있으면 해당 기능이 비활성화된 상태입니다.")];
}

static KTItem *entry(NSString *icon, UIColor *color, NSString *t, NSString *n, NSString *words, UIViewController *(^open)(void)) { KTItem *i = KTLink(icon, color, t, n, open); i.words = words; return i; }
NSArray<KTItem *> *KTProbeRows(void) {   // the checks run only once their page is opened
    int s = strictOnes(), o = KTOptionsChanged();
    return @[entry(@"checklist", UIColor.systemGreenColor, @"검사 함수", s ? [NSString stringWithFormat:@"테스트 스위치 %d개 켜짐", s] : @"지갑의 탈옥 및 디버거 검사를 하나씩 실행합니다", @"탈옥 디버거 지갑 MY 비밀번호 테스트", opener(@"검사 함수", ^{ return checksPage(); })), entry(@"cpu", UIColor.systemTealColor, @"실행 환경", @"코드 서명, 디버거, 불러온 라이브러리", @"dylib 후킹", opener(@"실행 환경", ^{ return aroundPage(); })),
        entry(@"hammer", UIColor.systemBrownColor, @"앱 빌드 정보", @"앱이 판단한 빌드 종류와 설치 경로", @"버전 환경", opener(@"앱 빌드 정보", ^{ return selfPage(); })), entry(@"flag", UIColor.systemOrangeColor, @"기능 플래그", @"서버가 켜거나 끈 기능 목록", @"feature flag", opener(@"기능 플래그", ^{ return flagsPage(); })),
        entry(@"wrench.and.screwdriver", UIColor.systemPurpleColor, @"개발자 옵션", o ? [NSString stringWithFormat:@"%d개 변경됨", o] : @"앱에 숨겨진 내부 옵션을 변경합니다", @"숨겨진 실험 디버그", ^{ return KTMakeOptions(); })];
}
void KTInstallProbe(void) {
    if (pthread_key_create(&gOwn, NULL)) return; int n = 0; for (int i = 0; i < kCount; i++) { Method m = method(i); const char *t = m ? method_getTypeEncoding(m) : NULL; if (!t || (*t != 'B' && *t != 'c')) continue; SEL s = method_getName(m); gChecks[i].was = method_getImplementation(m); method_setImplementation(m, imp_implementationWithBlock(^BOOL(id o) { return answer(i, o, s); })); n++; }
    KTLog(@"PROBE checks=%d/%d", n, kCount);
}
