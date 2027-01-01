// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "사용량": how much the app talks to its servers, and what of it is there, or missing, because of the tweak. Library/NewTalk/usage.plist: a few
// numbers for each day, by kind of request or name of server, and for whole months once they are older. No rooms, no people, no addresses.
#import "Page.h"
static NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSNumber *> *> *gDays; static dispatch_queue_t gQ; static BOOL gDirty; static long gMinute; static int gInMinute;   // on gQ
static NSString *today(void) { static NSDateFormatter *f; static dispatch_once_t t; dispatch_once(&t, ^{ f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.dateFormat = @"yyyy-MM-dd"; }); return [f stringFromDate:NSDate.date]; }
static void add(NSString *k, long n) { NSString *d = today(); if (!gDays[d]) gDays[d] = [NSMutableDictionary dictionary]; gDays[d][k] = @(gDays[d][k].longValue + n); gDirty = YES; }
static void beat(NSString *k) { long m = (long)(CFAbsoluteTimeGetCurrent() / 60); if (m != gMinute) { gMinute = m; gInMinute = 0; } gInMinute++; NSString *d = today(); if (gInMinute > gDays[d][k].intValue) { if (!gDays[d]) add(k, 0); gDays[d][k] = @(gInMinute); gDirty = YES; } }
// What the patched code held back, by kind; it counts by itself, so the difference since the last look is added.
static const struct { int site; __unsafe_unretained NSString *k; } kHeld[] = {{KTSiteSyncMessages, @"b:read"}, {KTSiteReply, @"b:reply"}, {KTSiteRefresh, @"b:read"}, {KTSiteLaunchBadge, @"b:read"}, {KTSiteTyping, @"b:typing"}, {KTSitePosts, @"b:posts"}};
static void look(void) { static uint32_t was[sizeof kHeld / sizeof *kHeld]; for (size_t i = 0; i < sizeof kHeld / sizeof *kHeld; i++) { uint32_t n = KTHits(kHeld[i].site); if (n > was[i]) add(kHeld[i].k, n - was[i]); was[i] = n; } }
static void fold(void) {   // days of more than two months ago become one entry a month, with the same totals, so that the file stays small however long it is used
    NSString *t = today(); int now = [t substringToIndex:4].intValue * 12 + [t substringWithRange:NSMakeRange(5, 2)].intValue;
    for (NSString *k in gDays.allKeys) {
        if (k.length != 10 || now - ([k substringToIndex:4].intValue * 12 + [k substringWithRange:NSMakeRange(5, 2)].intValue) <= 2) continue; NSString *m = [k substringToIndex:7]; NSMutableDictionary *to = gDays[m] ?: (gDays[m] = [NSMutableDictionary dictionary]);
        for (NSString *x in gDays[k]) to[x] = [x isEqual:@"m:peak"] ? @(MAX([to[x] longValue], gDays[k][x].longValue)) : @([to[x] longValue] + gDays[k][x].longValue); [gDays removeObjectForKey:k]; gDirty = YES; }
}
static BOOL gRead;   // the file has been read. Encrypted, it cannot be before the first unlock: then nothing is written over it either
static void merge(void) {
    if (gRead) return; KTFound how; NSDictionary *d = KTReadList(@"usage.plist", NSDictionary.class, &how); if (how == KTShut) return; gRead = YES; if (how == KTBroken) KTDamaged(@"usage.plist", nil);
    for (NSString *k in d) { NSDictionary *x = d[k]; if (![x isKindOfClass:NSDictionary.class]) continue; NSMutableDictionary *m = gDays[k] ?: (gDays[k] = [NSMutableDictionary dictionary]); for (NSString *y in x) if ([x[y] isKindOfClass:NSNumber.class]) m[y] = [y isEqual:@"m:peak"] ? @(MAX([m[y] longValue], [x[y] longValue])) : @([m[y] longValue] + [x[y] longValue]); }
}
static void save(void) { merge(); look(); fold(); if (!gDirty || !gRead) return; gDirty = NO; NSData *d = [NSPropertyListSerialization dataWithPropertyList:gDays format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]; KTWriteData(@"usage.plist", d); }
BOOL KTUsageRewrite(void) { __block BOOL ok; dispatch_sync(gQ, ^{ merge(); look(); gDirty = NO; ok = gRead && KTWriteData(@"usage.plist", [NSPropertyListSerialization dataWithPropertyList:gDays format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]); }); return ok; }
void KTUse(NSString *k, long n) {   // any thread. "s:" a request over the chat connection, "h:" to a web server, "x:" caused by the tweak, "b:" held back by it
    if (!gQ) return; dispatch_async(gQ, ^{
        add(k, n); if ([k hasPrefix:@"s:"] || [k hasPrefix:@"h:"]) beat(@"m:peak");
        static BOOL waiting; if (waiting) return; waiting = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_SEC), gQ, ^{ waiting = NO; save(); }); });
}
static NSDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *days(void) { __block NSDictionary *r; dispatch_sync(gQ, ^{ merge(); look(); NSMutableDictionary *m = [NSMutableDictionary dictionary]; for (NSString *k in gDays) m[k] = gDays[k].copy; r = m; }); return r; }
static long sum(NSDictionary<NSString *, NSNumber *> *d, NSString *p) { long n = 0; for (NSString *k in d) if ([k hasPrefix:p]) n += d[k].longValue; return n; }
static NSString *times(long n) { return [NSString stringWithFormat:@"%@회", [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]]; }
static KTItem *count(NSString *t, NSString *p) { KTItem *i = KTRow(t, nil); i.value = ^{ return times(sum(days()[today()], p)); }; return i; }
static UIViewController *kinds(NSString *title, NSString *p, NSString *note) {
    return [KTPage title:title build:^{
        NSMutableDictionary<NSString *, NSNumber *> *all = [NSMutableDictionary dictionary]; NSDictionary *d = days(); for (NSString *x in d) for (NSString *k in d[x]) if ([k hasPrefix:p]) all[k] = @(all[k].longValue + [d[x][k] longValue]); NSMutableArray *a = [NSMutableArray array];
        for (NSString *k in [all keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *x, NSNumber *y) { return [y compare:x]; }]) { KTItem *i = KTRow([k substringFromIndex:2], nil); NSString *v = times(all[k].longValue); i.value = ^{ return v; }; [a addObject:i]; }
        return @[KTGroup(@"전체 기간", a.count ? a : @[KTRow(@"기록이 없습니다", nil)], note)]; }];
}
UIViewController *KTMakeUsage(void) {
    return [KTPage title:@"사용량" build:^{
        NSDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *d = days(); NSMutableArray *week = [NSMutableArray array]; NSArray<NSString *> *keys = [d.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [b compare:a]; }];
        for (NSUInteger i = 0; i < MIN(7, keys.count) && keys[i].length == 10; i++) { NSDictionary *x = d[keys[i]]; [week addObject:KTRow([keys[i] isEqual:today()] ? @"오늘" : [keys[i] substringFromIndex:5], [NSString stringWithFormat:@"채팅 %@ · 웹 %@ · 추가 %@ · 차단 %@", times(sum(x, @"s:")), times(sum(x, @"h:")), times(sum(x, @"x:")), times(sum(x, @"b:"))])]; }
        KTItem *peak = KTRow(@"분당 최대 요청", nil); peak.value = ^{ return times([days()[today()][@"m:peak"] longValue]); };
        return @[KTGroup(@"오늘 전송된 요청", @[count(@"채팅 서버", @"s:"), count(@"웹 서버", @"h:"), peak], @"앱이 기본적으로 전송하는 요청을 모두 포함한 수치이며, 앱이 실행 중인 동안만 집계합니다."),
            KTGroup(@"오늘 트윅이 추가한 요청", @[count(@"읽음 보내기", @"x:read"), count(@"백그라운드 연결 확인", @"x:ping"), count(@"백그라운드 재연결", @"x:login")], @"읽음 보내기 실행 시 한 번에 3~4개의 요청이 전송됩니다."),
            KTGroup(@"오늘 트윅이 차단한 요청", @[count(@"읽음", @"b:read"), count(@"수신 메시지 읽음 응답", @"b:reply"), count(@"입력 중", @"b:typing"), count(@"커뮤니티 글", @"b:posts"), count(@"전송 차단 채팅방", @"b:send")], @"'수신 메시지 읽음 응답'은 요청 자체는 전송하되 읽음 표시만 제외합니다."),
            KTGroup(@"최근 7일", week.count ? week : @[KTRow(@"기록이 없습니다", nil)], nil),
            KTGroup(@"상세 내역", @[KTLink(@"list.bullet", UIColor.systemGrayColor, @"요청 유형", @"채팅 서버로 전송한 명령별 횟수", ^{ return kinds(@"요청 유형", @"s:", @"카카오톡이 채팅 서버로 전송하는 명령 이름입니다."); }), KTLink(@"network", UIColor.systemGrayColor, @"웹 서버", @"접속한 서버별 횟수", ^{ return kinds(@"웹 서버", @"h:", @"서버 이름만 기록하며 세부 주소나 내용은 저장하지 않습니다."); })], nil)]; }];
}
void KTInstallUsage(void) {
    gQ = dispatch_queue_create("kt.usage", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0)); gDays = [NSMutableDictionary dictionary]; dispatch_async(gQ, ^{ merge(); });
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification *n) { dispatch_async(gQ, ^{ save(); }); }];
}
