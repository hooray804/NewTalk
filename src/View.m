// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "기기 보안 상태": what KakaoTalk's own code, and the libraries inside it, take this phone and this app for. Every line is the app's own answer, a call
// the app made itself and that was watched here, or a value the app reads too. What can be changed goes the strict way: let the app's jailbreak
// check, or one of the wallet's (Probe.m), say that something was found, to see what follows. No check is made to pass or hidden, neither the wallet's nor
// the payment module's: they are asked, or only watched. Nothing here is sent: the app's own data check, which uploads a report, is not used; its database questions are asked again here instead.
#import "Page.h"
#import "Offsets.h"
#import "Probe.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <CFNetwork/CFNetwork.h>
#import <stdatomic.h>
#import <sqlite3.h>
#import <sys/clonefile.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <mach-o/loader.h>
#import <mach-o/dyld.h>
#import <sys/socket.h>
#import <sys/stat.h>
static _Atomic BOOL gPretend;   // this run only
static int onCheck(void *x) { return gPretend; }
static _Atomic int gOwn;
static NSString *word(NSString *s) { NSDictionary *d = @{@"app store": @"App Store 앱", @"adhoc": @"별도 배포용 서명 앱", @"enterprise": @"기업용 서명 앱", @"test": @"테스트 앱", @"debug": @"개발용 서명 앱", @"simulator": @"시뮬레이터", @"unknown": @"알 수 없음"}; return d[s] ? [NSString stringWithFormat:@"%@ (%@)", d[s], s] : s; }
static BOOL ask(Class k, NSString *s, BOOL *a) { SEL c = NSSelectorFromString(s); if (![k respondsToSelector:c]) return NO; *a = ((BOOL (*)(id, SEL))objc_msgSend)(k, c); return YES; }
static id val(id o, NSString *s) { @try { return o ? [o valueForKey:s] : nil; } @catch (NSException *e) { return nil; } }   // a property that is not there any more
static NSString *yesNo(id v, NSString *yes, NSString *no) { return [v isKindOfClass:NSNumber.class] ? ([v boolValue] ? yes : no) : @"응답 없음"; }
// What the app's jailbreak check looks for, in its order (0x637d40). Any one of them is enough. The last one tries to write there; asked here without writing. (26.11.2)
static NSString *const kPaths[] = {@"/Applications/Cydia.app", @"/Library/MobileSubstrate/MobileSubstrate.dylib", @"/bin/bash", @"/usr/sbin/sshd", @"/etc/apt", @"/pangueaxe", @"/System/Library/LaunchDaemons/io.pangu.axe.untether.plist", @"/private/var/stash", @"/private/var/lib/apt/"};
static NSString *thermal(NSProcessInfoThermalState t) { return t == NSProcessInfoThermalStateNominal ? @"정상" : t == NSProcessInfoThermalStateFair ? @"약간 높음" : t == NSProcessInfoThermalStateSerious ? @"높음" : @"매우 높음"; }
static BOOL tunnel(void) {   // an address on a tunnel that is up; link-local ones are always there
    struct ifaddrs *l = NULL; BOOL y = NO; if (getifaddrs(&l)) return NO;
    for (struct ifaddrs *i = l; i; i = i->ifa_next) if (i->ifa_addr && (i->ifa_flags & IFF_UP) && i->ifa_addr->sa_family == AF_INET && (!strncmp(i->ifa_name, "utun", 4) || !strncmp(i->ifa_name, "ipsec", 5) || !strncmp(i->ifa_name, "ppp", 3))) y = YES;
    freeifaddrs(l); return y;
}

static KTItem *line(NSString *t, NSString *v, KTState s) { KTItem *i = KTRow(t, v ?: @"응답 없음"); i.state = s; return i; }
static BOOL gRunning; static int gDamaged; static NSArray *gData;   // main thread

// The wallet, where the MY password lives. Before it goes on it asks three things, in this order (0x5e7a5ac, 0x5e7a6e0, 0x5e7a98c), through a class named as if it were about pictures:
// is the phone jailbroken; is the app's file still encrypted by the App Store, or else do its pages match its signature (option 2, as the app asks: a file without encryption fails); and only when that fails, is this the receipt of an App Store app (then it stops).
// The same methods are called here. One more, which shuts debuggers out, would change something and is left alone. (26.11.2)
typedef struct { BOOL done, there, files, links, writing, forking, safe, hash; long value; } Wallet;
static Wallet gWallet; static NSString *gReceipt;   // main thread
static BOOL tell(Class c, const char *s) { SEL q = sel_registerName(s); return [c respondsToSelector:q] && ((BOOL (*)(id, SEL))objc_msgSend)(c, q); }
static Wallet askWallet(void) {   // background: reads the whole app file
    Wallet w = {.done = YES, .value = -9}; Class a = objc_getClass("NSImagePathUtil"), b = objc_getClass("CFImagePathUtil"); SEL q = sel_registerName("serialize:options:result:"); if (![a respondsToSelector:q] || ![b respondsToSelector:sel_registerName("versionPath")]) return w;
    KTProbeOwn(YES); w.there = YES; w.files = tell(b, "versionPath"); w.links = tell(b, "modelPath"); w.writing = tell(b, "datePath"); w.forking = tell(b, "softwarePath"); w.safe = tell(a, "commonPath");   // each: YES = nothing wrong
    long r = -9; w.hash = ((BOOL (*)(id, SEL, NSString *, uint8_t, long *))objc_msgSend)(a, q, NSBundle.mainBundle.executablePath, 2, &r); w.value = r; KTProbeOwn(NO); return w;
}
static BOOL storeReceipt(void) { return [NSBundle.mainBundle.appStoreReceiptURL.lastPathComponent isEqual:@"receipt"]; }
static BOOL walletPasses(void) { return gWallet.safe && (gWallet.hash || !storeReceipt()); }
static KTState keyState(void) { int a, w, e, all, ok; long c; KTKeychainCounts(&a, &w, &e); KTKeysMade(&all, &ok, &c); return a - w - e > 0 || all > ok ? KTWarn : KTGood; }

// The servers of the wallet and of KakaoPay: how they answered since the app was started. Only the name of the server and the code are kept.
static NSMutableArray<NSURLSessionTask *> *gTasks; static void (*o_resume)(id, SEL);
static void n_resume(NSURLSessionTask *t, SEL c) {
    if (KTRefuseAd(t)) return; KTClicksSent(t);
    NSURL *u = t.originalRequest.URL; NSString *h = u.host.lowercaseString; if (h.length && t.state == NSURLSessionTaskStateSuspended) KTUse([@"h:" stringByAppendingString:h], 1);
    if (h && ([h containsString:@"pay"] || [h containsString:@"wallet"] || [u.path hasPrefix:@"/moat/"])) @synchronized (gTasks) { if (![gTasks containsObject:t]) { [gTasks addObject:t]; if (gTasks.count > 200) [gTasks removeObjectAtIndex:0]; } }
    o_resume(t, c);
}
static NSArray<KTItem *> *servers(NSString *part, int *bad) {
    NSArray<NSURLSessionTask *> *all; @synchronized (gTasks) { all = gTasks.copy; } NSMutableDictionary<NSString *, NSCountedSet *> *d = [NSMutableDictionary dictionary]; *bad = 0;
    for (NSURLSessionTask *t in all) {
        NSURL *u = t.originalRequest.URL; NSString *h = u.host.lowercaseString; BOOL moat = [u.path hasPrefix:@"/moat/"]; if (![h containsString:part] && !(moat && [part isEqual:@"pay"])) continue; if (moat) h = [h stringByAppendingString:@" (보안 모듈)"];
        NSInteger c = [t.response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)t.response).statusCode : 0; if (!d[h]) d[h] = [NSCountedSet set]; [d[h] addObject:@(c ? c : t.error ? -1 : 0)]; if (c >= 400) (*bad)++;
    }
    NSMutableArray *o = [NSMutableArray array];
    for (NSString *h in [d.allKeys sortedArrayUsingSelector:@selector(compare:)]) { NSMutableArray *p = [NSMutableArray array]; BOOL w = NO; for (NSNumber *c in [d[h].allObjects sortedArrayUsingSelector:@selector(compare:)]) { [p addObject:[NSString stringWithFormat:@"%@ %lu회", c.intValue < 0 ? @"연결 실패" : c.intValue == 0 ? @"응답 대기 중" : c.intValue < 400 ? [NSString stringWithFormat:@"정상(%@)", c] : [NSString stringWithFormat:@"거절(%@)", c], (unsigned long)[d[h] countForObject:c]]]; if (c.intValue >= 400) w = YES; } [o addObject:line(h, [p componentsJoinedByString:@", "], w ? KTWarn : KTGood)]; }
    return o.count ? o : @[line(@"요청", @"앱 실행 이후 요청 기록이 없습니다", KTUnknown)];
}

// KakaoPay's security module (Moat). It reports what it finds to its server, so it is never started from here. When the app starts it, it is handed lists of
// what to look for; those are kept and compared with this app.
static id gTamper, gRoot, gTools;   // the lists; atomic enough: written once per start, read on the main thread
static id (*o_tamper)(id, SEL, int, int, int, int, int, int, id, id), (*o_root)(id, SEL, id, id, id, int, id, id), (*o_tools)(id, SEL, id, id, id);
static id n_tamper(id s, SEL c, int a, int b, int d, int e, int f, int g, id h, id i) { id r = o_tamper(s, c, a, b, d, e, f, g, h, i); dispatch_async(dispatch_get_main_queue(), ^{ gTamper = r; }); KTLog(@"VIEW pay checks slots=%d special=%d resources=%d crypt=%d dev=%d cert=%d", a, b, d, e, f, g); return r; }
static id n_root(id s, SEL c, id a, id b, id d, int e, id f, id g) { id r = o_root(s, c, a, b, d, e, f, g); dispatch_async(dispatch_get_main_queue(), ^{ gRoot = r; }); return r; }
static id n_tools(id s, SEL c, id a, id b, id d) { id r = o_tools(s, c, a, b, d); dispatch_async(dispatch_get_main_queue(), ^{ gTools = r; }); return r; }
static int cryptID(void) { const struct mach_header_64 *h = KTAppHeader(); const struct load_command *c = (const void *)(h + 1); for (uint32_t i = 0; i < h->ncmds; i++, c = (const void *)((const char *)c + c->cmdsize)) if (c->cmd == LC_ENCRYPTION_INFO_64) return ((const struct encryption_info_command_64 *)c)->cryptid; return -1; }
static BOOL devSigned(BOOL *profile) { NSDictionary *p = KTProfile(), *e = p[@"Entitlements"]; *profile = p != nil; return [e isKindOfClass:NSDictionary.class] && [e[@"get-task-allow"] boolValue]; }   // whether there is a profile beside the app, and whether it is one for development
static int found(NSArray *files) { int n = 0; for (NSString *p in files) if ([p isKindOfClass:NSString.class] && [NSFileManager.defaultManager fileExistsAtPath:p]) n++; return n; }
static int loaded(NSArray *names) { int n = 0; for (NSString *p in names) if ([p isKindOfClass:NSString.class] && p.length) for (uint32_t i = 0; i < _dyld_image_count(); i++) { const char *m = _dyld_get_image_name(i); if (m && strcasestr(m, p.UTF8String)) { n++; break; } } return n; }
static int flag(NSString *k) { id v = val(gTamper, k); return !gTamper ? -1 : [v intValue] != 0; }   // -1 = not known yet
static NSArray<KTItem *> *tampering(int *hits) {
    BOOL profile, dev = devSigned(&profile); int crypt = cryptID(); *hits = 0; NSMutableArray *o = [NSMutableArray array];
    struct { __unsafe_unretained NSString *t, *key, *good, *bad; int wrong; } k[] = {   // wrong: 1 = stands out, 0 = as in the App Store, -1 = cannot be told here
        {@"App Store 암호화", @"checkCryptId", @"암호화됨", @"암호화 해제됨 (App Store 원본과 다름)", crypt == 0 ? 1 : crypt < 0 ? 1 : 0},
        {@"개발용 앱 여부", @"checkDevApp", @"개발용 서명 아님", dev ? @"개발용 서명 앱" : @"서명 프로파일 포함됨", dev || profile},
        {@"개발 인증서", @"checkDevCertFingerprint", @"개발 인증서 아님", @"개발 인증서로 서명됨", dev},
        {@"실행 파일 서명", @"checkCodeSlots", @"서명과 내용 일치", @"서명과 내용 불일치", -1},
        {@"Info.plist 등 서명", @"checkSpecialSlots", nil, nil, -1}, {@"리소스 서명", @"checkResources", nil, nil, -1}};
    for (int i = 0; i < 6; i++) {
        int f = flag(k[i].key); NSString *v = k[i].wrong < 0 ? @"확인할 수 없습니다" : k[i].wrong ? k[i].bad : k[i].good; NSString *who = f < 0 ? @"카카오페이 검사 여부 미확인" : f ? @"카카오페이 검사 대상" : @"카카오페이 검사 대상 아님"; BOOL hit = f == 1 && k[i].wrong == 1; if (hit) (*hits)++;
        [o addObject:line(k[i].t, [NSString stringWithFormat:@"%@. %@", v, who], hit ? KTWarn : f == 0 || k[i].wrong == 0 ? KTGood : KTUnknown)];
    }
    return o;
}
static NSArray<KTItem *> *lists(int *hits) {
    struct { __unsafe_unretained NSString *t, *key; __unsafe_unretained id from; BOOL libs; } k[] = {{@"탈옥 파일", @"jailbreakFiles", gRoot, NO}, {@"탈옥 라이브러리", @"jailbreakDynamicLibraries", gRoot, YES}, {@"분석 도구 파일", @"iosFileSystemExist", gTools, NO}, {@"분석 도구 라이브러리", @"iosLoadedModuleExist", gTools, YES}};
    *hits = 0; NSMutableArray *o = [NSMutableArray array]; for (int i = 0; i < 4; i++) { NSArray *l = val(k[i].from, k[i].key); if (![l isKindOfClass:NSArray.class]) continue; int n = k[i].libs ? loaded(l) : found(l); *hits += n; [o addObject:line(k[i].t, [NSString stringWithFormat:@"목록 %lu개 중 %d개가 이 기기에서 감지되었습니다", (unsigned long)l.count, n], n ? KTWarn : KTGood)]; }
    return o;
}

// Everything the payment module was handed, item by item. Paths and libraries are looked for here, ports on this phone only.
static BOOL listens(int port) { int s = socket(AF_INET, SOCK_STREAM, 0); if (s < 0) return NO; struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_port = htons(port), .sin_addr = {htonl(INADDR_LOOPBACK)}}; BOOL y = !connect(s, (void *)&a, sizeof a); close(s); return y; }
static KTItem *asked(id x, NSString *key) {
    if (([x isKindOfClass:NSNumber.class] || [x isKindOfClass:NSString.class]) && [key rangeOfString:@"port" options:NSCaseInsensitiveSearch].length && [x intValue] > 0 && [x intValue] < 65536) { BOOL y = listens([x intValue]); return line([x description], y ? @"열려 있음" : @"닫혀 있음", y ? KTWarn : KTGood); }
    NSString *t = [x description]; if (![x isKindOfClass:NSString.class]) return KTRow(t, nil); if ([t hasPrefix:@"/"]) { struct stat q; BOOL link = [key rangeOfString:@"link" options:NSCaseInsensitiveSearch].length > 0, there = !lstat(t.fileSystemRepresentation, &q), y = there && (!link || S_ISLNK(q.st_mode)); return line(t, y ? (link ? @"심볼릭 링크" : @"있음") : link && there ? @"링크 아님" : @"없음", [key rangeOfString:@"restrictedPaths"].length ? KTPlain : y ? KTWarn : KTGood); }
    if ([key rangeOfString:@"librar" options:NSCaseInsensitiveSearch].length || [key rangeOfString:@"module" options:NSCaseInsensitiveSearch].length) { BOOL y = loaded(@[t]) > 0; return line(t, y ? @"불러옴" : @"없음", y ? KTWarn : KTGood); } return KTRow(t, nil);
}
static NSArray<KTSection *> *handed(id o) {
    NSMutableArray *one = [NSMutableArray array], *g = [NSMutableArray array]; NSMutableOrderedSet<NSString *> *keys = [NSMutableOrderedSet orderedSet]; unsigned n = 0; objc_property_t *p = class_copyPropertyList(object_getClass(o), &n); for (unsigned i = 0; i < n; i++) [keys addObject:@(property_getName(p[i]))]; free(p);
    Ivar *v = class_copyIvarList(object_getClass(o), &n); for (unsigned i = 0; i < n; i++) { NSString *k = @(ivar_getName(v[i]) ?: ""); if ([k hasPrefix:@"_"]) k = [k substringFromIndex:1]; if (k.length) [keys addObject:k]; } free(v);
    for (NSString *k in keys) { id x = val(o, k); if ([x isKindOfClass:NSArray.class]) { NSMutableArray *a = [NSMutableArray array]; for (id e in x) [a addObject:asked(e, k)]; [g addObject:KTGroup([NSString stringWithFormat:@"%@ (%lu)", k, (unsigned long)a.count], a.count ? a : @[KTRow(@"비어 있음", nil)], nil)]; } else if (x) [one addObject:KTRow(k, [x description])]; }
    if (one.count) [g insertObject:KTGroup(@"설정", one, nil) atIndex:0]; return g.count ? g : @[KTGroup(nil, @[KTRow(@"표시할 항목이 없습니다", nil)], nil)];
}

// The pages. Each returns its groups; the first screen shows one line for each.
static NSArray<KTSection *> *walletGroups(void) {
    if (!gWallet.done) return @[KTGroup(nil, @[line(@"확인 중", @"잠시만 기다려 주세요", KTUnknown)], nil)]; if (!gWallet.there) return @[KTGroup(nil, @[line(@"확인할 수 없습니다", @"현재 카카오톡 버전에는 해당 검사가 없습니다", KTUnknown)], nil)];
    int a, w, e, all, ok, bad; long code; KTKeychainCounts(&a, &w, &e); KTKeysMade(&all, &ok, &code); BOOL store = storeReceipt();
    NSString *(^yn)(BOOL, NSString *, NSString *) = ^(BOOL y, NSString *p, NSString *q) { return y ? p : q; };
    return @[KTGroup(@"결과", @[line(walletPasses() ? @"앱 내부 검사를 모두 통과했습니다" : @"앱 내부 검사에서 차단되었습니다", walletPasses() ? @"MY 비밀번호가 동작하지 않으면 서버 응답 또는 키 보관 항목을 확인해 주세요" : !gWallet.safe ? @"1단계 탈옥 검사에서 차단되었습니다" : @"3단계 영수증 확인에서 차단되었습니다", walletPasses() ? KTGood : KTWarn)], @"MY 비밀번호는 지갑 기능에 포함되어 있습니다. 지갑이 사용하는 검사 로직을 그대로 호출해 확인한 결과이며, 서버 측 별도 검증 결과는 여기에서 확인할 수 없습니다. '검사 함수'의 테스트 스위치를 켜면 결과에 함께 반영됩니다."),
        KTGroup(@"1단계: 탈옥 검사", @[line(@"탈옥 파일", yn(gWallet.files, @"없음으로 인식", @"있음으로 인식"), gWallet.files ? KTGood : KTWarn), line(@"변경된 시스템 폴더", yn(gWallet.links, @"없음으로 인식", @"있음으로 인식"), gWallet.links ? KTGood : KTWarn), line(@"시스템 폴더 쓰기", yn(gWallet.writing, @"차단됨으로 인식", @"가능으로 인식"), gWallet.writing ? KTGood : KTWarn), line(@"새 프로세스 생성", yn(gWallet.forking, @"차단됨으로 인식", @"가능으로 인식"), gWallet.forking ? KTGood : KTWarn)], @"하나라도 감지되면 이 단계에서 차단됩니다."),
        KTGroup(@"2단계: 실행 파일", @[line(@"App Store 원본 여부", gWallet.value == 0 ? @"원본으로 인식" : gWallet.value == -1 ? @"확인 정보를 찾지 못했으나 통과 처리됩니다" : gWallet.value == 1 && cryptID() == 0 ? @"원본 아님으로 인식 (App Store 암호화 해제됨)" : @"원본 아님으로 인식 (서명과 내용 불일치)", gWallet.hash ? KTGood : KTWarn)], gWallet.hash ? nil : @"이 단계에서 즉시 차단되지는 않으며, 3단계에서 영수증을 확인합니다."),
        KTGroup(@"3단계: 영수증", @[line(@"영수증 유형", gWallet.hash ? [NSString stringWithFormat:@"%@ (2단계 통과로 확인 생략)", store ? @"App Store 영수증" : @"테스트용 영수증"] : store ? @"App Store 영수증이나 원본 앱이 아니므로 차단됩니다" : @"테스트용 영수증이므로 차단되지 않습니다", gWallet.hash || !store ? KTGood : KTWarn)], nil),
        KTGroup(@"키 보관", @[line(@"키체인", !a ? @"거절 이력 없음" : [NSString stringWithFormat:@"%d회 거절되어 앱 자체 키체인으로 재시도했습니다 (성공 %d회, 저장된 값 없음 %d회, 실패 %d회)", a, w, e, a - w - e], a - w - e > 0 ? KTWarn : KTGood), line(@"보안 키 생성", !all ? @"앱 실행 이후 생성 기록 없음" : all == ok ? [NSString stringWithFormat:@"%d회 모두 성공", all] : [NSString stringWithFormat:@"%d회 중 %d회 실패 (코드 %ld)", all, all - ok, code], !all ? KTUnknown : all == ok ? KTGood : KTWarn)], @"재서명된 앱은 카카오 키체인에 접근할 수 없으므로 트윅이 앱 자체 키체인을 사용하도록 대체합니다."),
        KTGroup(@"지갑 서버 응답", servers(@"wallet", &bad), @"MY 비밀번호를 한 번 사용한 뒤 다시 확인하면 거절 여부를 알 수 있습니다.")];
}
static NSArray<KTSection *> *payGroups(void) {
    int hits, more, bad; NSArray *t = tampering(&hits), *l = lists(&more), *v = servers(@"pay", &bad); BOOL on = gTamper || gRoot || gTools;
    NSMutableArray *o = [NSMutableArray arrayWithObject:KTGroup(@"결과", @[!on ? line(@"보안 모듈이 아직 시작되지 않았습니다", @"카카오페이를 한 번 연 뒤 돌아오면 결과가 표시됩니다", KTUnknown) : hits + more ? line([NSString stringWithFormat:@"감지 가능성이 있는 항목이 %d개 있습니다", hits + more], @"카카오페이 검사 항목 중 App Store 원본과 다른 항목입니다", KTWarn) : line(@"감지 가능성이 있는 항목이 없습니다", @"카카오페이 검사 항목과 현재 앱 상태를 비교한 결과입니다", KTGood)], @"카카오페이 보안 모듈(Moat)은 결과를 서버로 전송하므로 트윅이 직접 실행하지 않습니다. 모듈이 시작될 때 전달받는 검사 목록과 현재 앱을 비교한 결과이며, 모듈의 실제 판정은 아닙니다.")];
    [o addObject:KTGroup(@"변조 검사", t, nil)]; if (l.count) [o addObject:KTGroup(@"탈옥 및 분석 도구", l, nil)];
    NSMutableArray *full = [NSMutableArray array]; for (NSArray *x in @[@[@"변조 검사 설정", gTamper ?: NSNull.null], @[@"탈옥 검사 목록", gRoot ?: NSNull.null], @[@"분석 도구 검사 목록", gTools ?: NSNull.null]]) if (x[1] != NSNull.null) { KTItem *i = KTRow(x[0], nil); id from = x[1]; i.open = ^{ return (UIViewController *)[KTPage title:x[0] build:^{ return handed(from); }]; }; [full addObject:i]; } if (full.count) [o addObject:KTGroup(@"전달받은 목록 전체", full, @"보안 모듈이 전달받은 원본 목록을 하나씩 이 기기와 비교합니다.")];
    [o addObject:KTGroup(@"카카오페이 서버 응답", v, @"거절 기록이 있다면 카카오페이 서버가 이 앱 또는 요청을 거부한 것입니다.")]; return o;
}
static NSString *jail(BOOL *y) { *y = NO; if (!KTSitesReady()) return @"카카오톡 버전이 호환되지 않거나 실행 파일이 패치되지 않아 확인할 수 없습니다"; gOwn++; *y = ((int (*)(void))((uintptr_t)KTAppHeader() + OFF_JAIL_CHECK))() & 1; int n = (int)(KTHits(KTSiteJail) + KTPasses(KTSiteJail)) - gOwn; return [NSString stringWithFormat:@"%@. %@", *y ? @"탈옥 기기로 인식" : @"탈옥 아님으로 인식", n > 0 ? [NSString stringWithFormat:@"앱이 직접 %d회 확인했습니다", n] : @"앱 실행 이후 직접 확인한 기록이 없습니다"]; }
static NSArray<KTSection *> *jailGroups(void) {
    BOOL y; NSString *v = jail(&y); NSMutableArray *a = [NSMutableArray array]; for (size_t i = 0; i < sizeof kPaths / sizeof *kPaths; i++) { BOOL is = [NSFileManager.defaultManager fileExistsAtPath:kPaths[i]]; [a addObject:line(kPaths[i], is ? @"있음" : @"없음", is ? KTWarn : KTGood)]; }
    BOOL w = !access("/private", W_OK); [a addObject:line(@"/private 경로 파일 쓰기", w ? @"가능" : @"불가", w ? KTWarn : KTGood)];
    KTItem *p = KTRow(@"탈옥 기기로 인식시키기", @"앱 본체의 탈옥 검사가 '탈옥' 결과를 반환합니다"); p.needsSites = YES; p.isOn = ^{ return (BOOL)gPretend; }; p.flip = ^(BOOL on) { gPretend = on; KTLog(@"VIEW pretend=%d", on); };
    return @[KTGroup(@"결과", @[line(@"앱 본체 탈옥 검사", v, !KTSitesReady() ? KTUnknown : y ? KTWarn : KTGood)], nil), KTGroup(@"검사 대상 항목", a, @"하나라도 감지되거나 쓰기가 가능하면 탈옥 기기로 판정합니다."), KTGroup(@"테스트", @[p], @"앱이 탈옥을 감지했을 때의 동작을 확인할 때 사용합니다. 이 결과는 앱이 전송하는 오류 보고에도 포함되며, 앱을 재시작하면 자동으로 해제됩니다.")];
}
static NSArray<KTSection *> *dataGroups(void) { NSMutableArray *a = [NSMutableArray array]; for (NSArray *x in gData ?: @[@[@"확인 중", @"잠시만 기다려 주세요"]]) [a addObject:line(x[0], x[1], KTPlain)]; return @[KTGroup(nil, a, @"복제본을 생성해 검사한 뒤 즉시 삭제하므로 앱 원본 파일에는 영향을 주지 않습니다.")]; }
static NSArray<KTSection *> *toolGroups(void) {
    NSMutableArray *o = [NSMutableArray array]; void (^add)(NSString *, NSString *) = ^(NSString *t, NSString *v) { [o addObject:line(t, v, KTPlain)]; };
        Class k = objc_getClass("SentryDependencyContainer"); id c = [k respondsToSelector:@selector(sharedInstance)] ? ((id (*)(id, SEL))objc_msgSend)(k, @selector(sharedInstance)) : nil; id s = val(c, @"crashReporter"), w = val(c, @"crashWrapper"); NSDictionary *d = val(s, @"systemInfo");
        if ([d isKindOfClass:NSDictionary.class]) {
            id b = d[@"buildType"]; add(@"Sentry: 탈옥", yesNo(d[@"isJailbroken"], @"탈옥 기기로 인식", @"탈옥 아님으로 인식")); add(@"Sentry: 앱 유형", [b isKindOfClass:NSString.class] ? word(b) : nil);
            for (NSArray *p in @[@[@"Sentry: 기기", @"machine"], @[@"Sentry: iOS", @"systemVersion"], @[@"Sentry: iOS 빌드", @"osVersion"], @[@"Sentry: 커널", @"kernelVersion"], @[@"Sentry: 기기 부팅 시각", @"bootTime"], @[@"Sentry: CPU", @"cpuArchitecture"]]) if (d[p[1]]) add(p[0], [d[p[1]] description]);
        } else add(@"Sentry", @"아직 실행되지 않았습니다");
        if (w) { add(@"Sentry: 디버거", yesNo(val(w, @"isBeingTraced"), @"연결됨으로 인식", @"연결 안 됨으로 인식")); add(@"Sentry: 시뮬레이터", yesNo(val(w, @"isSimulatorBuild"), @"시뮬레이터로 인식", @"실제 기기로 인식")); add(@"Sentry: 이전 실행", yesNo(val(w, @"crashedLastLaunch"), @"비정상 종료로 인식", @"정상으로 인식")); }
        id q = [objc_getClass("_TtC6Sentry27SentryMobileProvisionParser") new];
        if (q) { SEL h = sel_registerName("hasEmbeddedMobileProvisionProfile"); BOOL has = [q respondsToSelector:h] && ((BOOL (*)(id, SEL))objc_msgSend)(q, h); add(@"Sentry: 서명 프로파일", has ? @"포함됨으로 인식 (App Store 앱에는 없음)" : @"없음으로 인식"); if (has) add(@"Sentry: 프로파일 범위", yesNo(val(q, @"mobileProvisionProfileProvisionsAllDevices"), @"전체 기기용(기업용)으로 인식", @"등록 기기용으로 인식")); }
        Class g = objc_getClass("GULAppEnvironmentUtil"); BOOL a;
        if (ask(g, @"isFromAppStore", &a)) add(@"Firebase: App Store 앱 여부", a ? @"App Store 앱으로 인식" : @"App Store 앱 아님으로 인식");
        if (ask(g, @"isAppStoreReceiptSandbox", &a)) add(@"Firebase: 테스트용 영수증", a ? @"있음으로 인식" : @"테스트용 아님으로 인식");
        if (ask(g, @"isSimulator", &a)) add(@"Firebase: 시뮬레이터", a ? @"시뮬레이터로 인식" : @"실제 기기로 인식");
        if (ask(g, @"isAppExtension", &a)) add(@"Firebase: 확장 프로그램", a ? @"확장 프로그램으로 인식" : @"앱 본체로 인식");
        for (NSArray *p in @[@[@"Firebase: 기기", @"deviceModel"], @[@"Firebase: iOS", @"systemVersion"], @[@"Firebase: 플랫폼", @"applePlatform"], @[@"Firebase: 적용 방식", @"deploymentType"]]) { SEL e = NSSelectorFromString(p[1]); if (![g respondsToSelector:e]) continue; id v = ((id (*)(id, SEL))objc_msgSend)(g, e); if ([v isKindOfClass:NSString.class]) add(p[0], v); }
    NSMutableArray *one = [NSMutableArray array], *two = [NSMutableArray array]; for (KTItem *i in o) { BOOL f = [i.title hasPrefix:@"Firebase: "]; if (f) i.title = [i.title substringFromIndex:10]; else if ([i.title hasPrefix:@"Sentry: "]) i.title = [i.title substringFromIndex:8]; [f ? two : one addObject:i]; }
    return @[KTGroup(@"Sentry", one, nil), KTGroup(@"Firebase", two, @"앱에 포함된 오류 수집 도구가 자체적으로 판단한 값입니다.")];
}
static NSArray<KTSection *> *systemGroups(void) {
    NSMutableArray *o = [NSMutableArray array]; void (^add)(NSString *, NSString *) = ^(NSString *t, NSString *v) { [o addObject:line(t, v, KTPlain)]; };
        NSProcessInfo *p = NSProcessInfo.processInfo; NSError *e = nil; LAContext *x = [LAContext new]; BOOL can = [x canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:&e], code = [x canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:nil];
        add(@"생체 인증", [NSString stringWithFormat:@"%@%@", x.biometryType == LABiometryTypeFaceID ? @"Face ID" : x.biometryType == LABiometryTypeTouchID ? @"Touch ID" : @"없음", can ? @", 사용 가능" : @", 현재 사용 불가"]); add(@"기기 암호", code ? @"설정됨" : @"설정 안 됨");
        add(@"보호된 데이터", UIApplication.sharedApplication.protectedDataAvailable ? @"접근 가능" : @"잠김");
        NSDictionary *y = CFBridgingRelease(CFNetworkCopySystemProxySettings()); add(@"프록시", [y[@"HTTPEnable"] boolValue] || [y[@"ProxyAutoConfigEnable"] boolValue] ? @"사용 중" : @"사용 안 함"); add(@"VPN", tunnel() ? @"연결됨" : @"연결 안 됨");
        Class t = objc_getClass("ATTrackingManager"); SEL ts = sel_registerName("trackingAuthorizationStatus"); if ([t respondsToSelector:ts]) { NSUInteger n = ((NSUInteger (*)(id, SEL))objc_msgSend)(t, ts); add(@"광고 추적 허용", n == 0 ? @"미요청" : n == 1 ? @"제한됨" : n == 2 ? @"거부됨" : @"허용됨"); }
        add(@"Mac에서 실행", p.iOSAppOnMac ? @"예" : @"아니요"); add(@"저전력 모드", p.lowPowerModeEnabled ? @"켜짐" : @"꺼짐"); add(@"발열 상태", thermal(p.thermalState));
    return @[KTGroup(nil, o, @"앱이 iOS에 조회하는 것과 동일한 시스템 값을 확인한 결과입니다.")];
}
// The databases of the app. Its own check asks them the same, then uploads the answers. The app has these files open, some through its own copy of
// SQLite, and opening one here as well would drop its locks. So each is cloned first, which opens nothing, and the clone is checked and removed.
static NSURL *cloneFolder(void) { return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"kt-check"] isDirectory:YES]; }
static int64_t number(sqlite3 *db, const char *q) { sqlite3_stmt *s = NULL; int64_t n = -1; if (sqlite3_prepare_v2(db, q, -1, &s, NULL) == SQLITE_OK && sqlite3_step(s) == SQLITE_ROW) n = sqlite3_column_int64(s, 0); sqlite3_finalize(s); return n; }
static NSString *checkOne(NSString *path, int *state) {   // state: 0 fine, 1 damaged, 2 not known
    *state = 2; NSString *to = [cloneFolder().path stringByAppendingPathComponent:@"db"]; for (NSString *x in @[@"", @"-wal", @"-shm", @"-journal"]) unlink([to stringByAppendingString:x].fileSystemRepresentation);
    if (clonefile(path.fileSystemRepresentation, to.fileSystemRepresentation, 0)) return @"복제에 실패해 확인할 수 없습니다";
    clonefile([path stringByAppendingString:@"-wal"].fileSystemRepresentation, [to stringByAppendingString:@"-wal"].fileSystemRepresentation, 0);
    char head[16] = {0}; FILE *f = fopen(to.fileSystemRepresentation, "rb"); size_t n = f ? fread(head, 1, 16, f) : 0; if (f) fclose(f);
    if (n < 16) return @"비어 있음"; if (memcmp(head, "SQLite format 3", 16)) return @"암호화되어 앱에서만 열 수 있습니다";
    sqlite3 *db = NULL; sqlite3_stmt *s = NULL; NSString *r = @"확인할 수 없습니다";
    if (sqlite3_open_v2(to.fileSystemRepresentation, &db, SQLITE_OPEN_READWRITE, NULL) == SQLITE_OK && sqlite3_prepare_v2(db, "PRAGMA quick_check(1)", -1, &s, NULL) == SQLITE_OK) {
        int c = sqlite3_step(s); const char *t = c == SQLITE_ROW ? (const char *)sqlite3_column_text(s, 0) : NULL;
        if (t && !strcmp(t, "ok")) { *state = 0; r = @"손상 없음"; } else if (t || c == SQLITE_CORRUPT) { *state = 1; r = @"손상 감지됨"; }
    }
    sqlite3_finalize(s); s = NULL;
    if (*state == 0) { int64_t rooms = number(db, "SELECT COUNT(*) FROM ZCHAT"), badRooms = number(db, "SELECT COUNT(*) FROM ZCHAT WHERE ZID <= 0"), users = number(db, "SELECT COUNT(*) FROM ZUSER"), badUsers = number(db, "SELECT COUNT(*) FROM ZUSER WHERE ZID <= 0"); if (rooms >= 0 && users >= 0) r = [NSString stringWithFormat:@"%@. 채팅방 %lld개, 사용자 %lld명, 번호가 0 이하인 항목 %lld개가 확인되었습니다 (앱이 생성한 임시 항목일 수 있습니다)", r, rooms, users, badRooms + badUsers]; }
    sqlite3_close(db); return r;
}
static NSArray<NSArray<NSString *> *> *checkFiles(int *damaged) {   // background
    NSFileManager *m = NSFileManager.defaultManager; NSURL *tmp = cloneFolder(); [m removeItemAtURL:tmp error:nil]; [m createDirectoryAtURL:tmp withIntermediateDirectories:YES attributes:nil error:nil];
    NSMutableArray *o = [NSMutableArray array]; int count[3] = {0};
    for (NSNumber *dir in @[@(NSLibraryDirectory), @(NSDocumentDirectory)]) {
        NSString *top = NSSearchPathForDirectoriesInDomains(dir.unsignedIntegerValue, NSUserDomainMask, YES).firstObject; NSDirectoryEnumerator *e = [m enumeratorAtPath:top];
        for (NSString *p in e) {
            if ([@[@"Caches", @"WebKit", @"NewTalk", @"Cookies", @"HTTPStorages", @"SplashBoard"] containsObject:p]) { [e skipDescendants]; continue; }
            if (![@[@"sqlite", @"sqlite3", @"db"] containsObject:p.pathExtension.lowercaseString] || ![e.fileAttributes.fileType isEqual:NSFileTypeRegular]) continue;
            @autoreleasepool { int st; NSString *r = checkOne([top stringByAppendingPathComponent:p], &st); count[st]++; [o addObject:@[[NSString stringWithFormat:@"%@ (%@)", p.lastPathComponent, [NSByteCountFormatter stringFromByteCount:e.fileAttributes.fileSize countStyle:NSByteCountFormatterCountStyleFile]], r]]; }
        }
    }
    *damaged = count[1]; [m removeItemAtURL:tmp error:nil]; KTLog(@"VIEW databases fine=%d damaged=%d unknown=%d", count[0], count[1], count[2]);
    NSMutableArray<NSString *> *kinds = [NSMutableArray array]; NSMutableDictionary<NSString *, NSMutableArray *> *same = [NSMutableDictionary dictionary];   // one row for all with the same answer
    for (NSArray<NSString *> *x in o) { if (!same[x[1]]) { same[x[1]] = [NSMutableArray array]; [kinds addObject:x[1]]; } [same[x[1]] addObject:x[0]]; }
    NSMutableArray *rows = [NSMutableArray array]; for (NSString *k in kinds) { NSArray *n = [same[k] sortedArrayUsingSelector:@selector(localizedStandardCompare:)]; [rows addObject:n.count == 1 ? @[n[0], k] : @[[NSString stringWithFormat:@"%lu개", (unsigned long)n.count], [NSString stringWithFormat:@"%@\n%@", k, [n componentsJoinedByString:@", "]]]]; }
    return rows.count ? rows : @[@[@"데이터베이스", @"찾을 수 없습니다"]];
}

static void run(void (^done)(void)) {   // main thread. Asked again meanwhile: every one who asked is told at the end
    static NSMutableArray<void (^)(void)> *all; if (!all) all = [NSMutableArray array]; [all addObject:done]; if (gRunning) return; gRunning = YES; UIApplication *a = UIApplication.sharedApplication; __block UIBackgroundTaskIdentifier t = [a beginBackgroundTaskWithExpirationHandler:^{ [a endBackgroundTask:t]; t = UIBackgroundTaskInvalid; }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ Wallet w; @autoreleasepool { w = askWallet(); } int bad; NSArray *r = checkFiles(&bad); dispatch_async(dispatch_get_main_queue(), ^{ gWallet = w; gData = r; gDamaged = bad; gRunning = NO; if (t != UIBackgroundTaskInvalid) [a endBackgroundTask:t]; NSArray<void (^)(void)> *each = all.copy; [all removeAllObjects]; for (void (^f)(void) in each) f(); }); });
}
static UIViewController *page(NSString *t, NSArray<KTSection *> *(*groups)(void)) { return [KTPage title:t build:^{ return groups(); }]; }
static KTItem *entry(NSString *t, NSString *v, KTState s, NSArray<KTSection *> *(*groups)(void)) { KTItem *i = line(t, v, s); i.open = ^{ return page(t, groups); }; return i; }
static NSArray<KTSection *> *first(void) {
    int hits, more, badPay, badWallet, a, w, e; tampering(&hits); lists(&more); servers(@"pay", &badPay); servers(@"wallet", &badWallet); KTKeychainCounts(&a, &w, &e); BOOL y, on = gTamper || gRoot || gTools; jail(&y); hits += more; BOOL fine = walletPasses() && !badWallet && keyState() == KTGood;
    return @[KTGroup(@"보안 기능", @[
            entry(@"MY 비밀번호", !gWallet.done ? @"확인 중" : !gWallet.there ? @"현재 버전에서는 확인할 수 없습니다" : !walletPasses() ? @"앱 내부 검사에서 차단됨" : badWallet ? [NSString stringWithFormat:@"서버 거절 %d회", badWallet] : keyState() == KTWarn ? @"키 보관 실패 이력 있음" : @"앱 내부 검사 모두 통과", !gWallet.done || !gWallet.there ? KTUnknown : fine ? KTGood : KTWarn, walletGroups),
            entry(@"카카오페이", badPay ? [NSString stringWithFormat:@"서버 거절 %d회", badPay] : !on ? @"카카오페이를 한 번 열면 결과가 표시됩니다" : hits ? [NSString stringWithFormat:@"감지 가능 항목 %d개", hits] : @"감지 가능 항목 없음", badPay || hits ? KTWarn : !on ? KTUnknown : KTGood, payGroups),
            entry(@"탈옥 검사", !KTSitesReady() ? @"확인 불가" : y ? @"탈옥 기기로 인식" : @"탈옥 아님으로 인식", !KTSitesReady() ? KTUnknown : y ? KTWarn : KTGood, jailGroups)], nil),
        KTGroup(@"데이터", @[entry(@"데이터베이스", !gData ? @"확인 중" : gDamaged ? [NSString stringWithFormat:@"손상 감지 %d개", gDamaged] : @"손상 없음", !gData ? KTUnknown : gDamaged ? KTWarn : KTGood, dataGroups)], nil),
        KTGroup(@"참고", @[entry(@"오류 수집 도구", @"Sentry 및 Firebase 판단 결과", KTPlain, toolGroups), entry(@"시스템 정보", @"생체 인증, 프록시, VPN 등", KTPlain, systemGroups)], @"모든 항목은 기기 내에서만 확인하며 외부로 전송하지 않습니다. '진단 > 검사 함수'에서 테스트 스위치를 켜면 결과가 달라질 수 있습니다. 아래로 당겨 새로고침할 수 있습니다.")];
}
UIViewController *KTMakeView(void) {
    KTPage *p = [KTPage title:@"기기 보안 상태" build:^{ return first(); }]; __weak KTPage *w = p; p.refresh = ^(KTPage *x) { run(^{ [w again]; }); }; run(^{ [w again]; }); return p;
}
void KTInstallView(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{ [NSFileManager.defaultManager removeItemAtURL:cloneFolder() error:nil]; });   // the app was closed in the middle of a check
    KTSetCallback(KTSiteJail, (void *)onCheck);
    gTasks = [NSMutableArray array]; Method m = class_getInstanceMethod(objc_getClass("__NSCFLocalDataTask") ?: NSURLSessionTask.class, @selector(resume)); if (m) o_resume = (void *)method_setImplementation(m, (IMP)n_resume);
    int pay = KTHook("TamperingDetectorPattern", "initWithCheckCodeSlots:checkSpecialSlots:checkResources:checkCryptId:checkDevApp:checkDevCertFingerprint:devExtensionOids:iosFilterFileExtension:", (IMP)n_tamper, (void **)&o_tamper) + KTHook("RootingDetectorPattern", "initWithJailbreakFiles:restrictedPaths:restrictedSymbolicLinkPaths:enableDetectForkSuccess:jailbreakDynamicLibraries:iosMachoCodedirectoryIdentifier:", (IMP)n_root, (void **)&o_root)
        + KTHook("ReversingToolDetectorPattern", "initWithReversingToolFileSystemExist:LoadedModuleExist:ReversingToolSocketPort:", (IMP)n_tools, (void **)&o_tools);
    KTLog(@"VIEW installed pay=%d/3 requests=%d", pay, m != NULL);
}
