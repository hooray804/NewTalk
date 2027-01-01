// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "대화 분석": what the messages of one room say about it. Counted on this phone from the app's own store; nothing is stored, logged or sent.
#import "Page.h"
#import "Collect.h"
@interface KTWho : NSObject @property (nonatomic) int64_t user; @property (nonatomic) NSUInteger n, photos, stickers, laughs, starts; @property (nonatomic) NSMutableArray<NSNumber *> *waits; @end
@implementation KTWho - (instancetype)init { if ((self = [super init])) _waits = [NSMutableArray array]; return self; } @end
@interface KTTally : NSObject {
@public NSUInteger all, hours[24], days[7], texts, photos, videos, stickers, files, links, voices, laughs, cries, starts; }
@property (nonatomic) NSMutableDictionary<NSNumber *, KTWho *> *who; @property (nonatomic) NSCountedSet<NSString *> *words, *dates, *months; @property (nonatomic) NSDate *first, *last; @property (nonatomic) KTGoneItem *before; @end
@implementation KTTally - (instancetype)init { if ((self = [super init])) { _who = [NSMutableDictionary dictionary]; _words = [NSCountedSet set]; _dates = [NSCountedSet set]; _months = [NSCountedSet set]; } return self; } @end

static NSString *num(NSUInteger n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }
static NSCalendar *cal(void) { static NSCalendar *c; if (!c) c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; return c; }
static NSUInteger runs(NSString *t, NSString *of) {   // how many times two or more of these letters stand together
    static NSMutableDictionary *k; if (!k) k = [NSMutableDictionary dictionary]; NSRegularExpression *r = k[of]; if (!r) k[of] = r = [NSRegularExpression regularExpressionWithPattern:[NSString stringWithFormat:@"[%@]{2,}", of] options:0 error:nil]; return [r numberOfMatchesInString:t options:0 range:NSMakeRange(0, t.length)];
}
static NSString *stem(NSString *w) {   // without the ending that marks its part in the sentence, when enough is left
    static NSArray *e; if (!e) e = @[@"에서는", @"에서", @"에게", @"한테", @"까지", @"부터", @"처럼", @"보다", @"으로", @"이랑", @"이나", @"에는", @"은", @"는", @"이", @"가", @"을", @"를", @"에", @"도", @"로", @"만", @"랑", @"의", @"와", @"과"];
    for (NSString *x in e) if ([w hasSuffix:x] && w.length >= x.length + 2) return [w substringToIndex:w.length - x.length]; return w;
}
static void words(NSString *t, NSCountedSet *into) {
    static NSSet *skip; static NSCharacterSet *split; if (!skip) {
        skip = [NSSet setWithArray:[@"그리고 그래서 그런데 근데 그냥 진짜 정말 너무 이거 그거 저거 이건 그건 이게 그게 오늘 내일 어제 지금 이제 아니 아직 우리 나는 너는 내가 네가 니가 그럼 그래 이런 그런 저런 어떻게 어디 언제 뭐야 하고 해서 하는 하면 있는 있어 있음 없는 없어 없음 같은 같아 같이 때문 때문에 이렇게 그렇게 저렇게 많이 조금 다시 the and you for that this" componentsSeparatedByString:@" "]];
        split = NSCharacterSet.alphanumericCharacterSet.invertedSet; }
    if ([t rangeOfString:@"://"].location != NSNotFound) t = [t stringByReplacingOccurrencesOfString:@"\\S+://\\S+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, t.length)];
    for (NSString *raw in [t componentsSeparatedByCharactersInSet:split]) {
        if (raw.length < 2 || raw.length > 20) continue; unichar a = [raw characterAtIndex:0]; if ((a >= 0x3131 && a <= 0x318E) || (a >= '0' && a <= '9')) continue;   // ㅋㅋ, ㅠㅠ and numbers are not words
        NSString *w = stem(raw.lowercaseString); if (w.length >= 2 && ![skip containsObject:w] && ![skip containsObject:raw]) [into addObject:w];
    }
}
static void add(KTTally *y, NSArray<KTGoneItem *> *a) {   // the next stretch of time, any order
    a = [a sortedArrayUsingComparator:^NSComparisonResult(KTGoneItem *p, KTGoneItem *q) { NSComparisonResult r = [p.at compare:q.at]; return r ?: [@(p.log) compare:@(q.log)]; }];
    for (KTGoneItem *g in a) {
        int t = g.type & 0x3FFF; if (!t || !g.at || (g.type & 0x4000)) continue; NSDateComponents *c = [cal() components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitWeekday fromDate:g.at];
        KTWho *w = y.who[@(g.author)]; if (!w) { y.who[@(g.author)] = w = [KTWho new]; w.user = g.author; }
        y->all++; w.n++; y->hours[c.hour]++; y->days[c.weekday - 1]++; [y.dates addObject:[NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)c.year, (long)c.month, (long)c.day]]; [y.months addObject:[NSString stringWithFormat:@"%04ld-%02ld", (long)c.year, (long)c.month]];
        if (!y.first) y.first = g.at; y.last = g.at;
        BOOL sticker = t == 6 || t == 12 || t == 20 || t == 22 || t == 25; if (t == 2 || t == 27) { y->photos++; w.photos++; } else if (t == 3) y->videos++; else if (sticker) { y->stickers++; w.stickers++; } else if (t == 18) y->files++; else if (t == 5) y->voices++; else if (t == 1 || t == 26) y->texts++;
        if (t == 1 || t == 26) { NSString *s = g.text ?: @""; NSUInteger l = runs(s, @"ㅋㅎ"); y->laughs += l; w.laughs += l; y->cries += runs(s, @"ㅠㅜ"); if ([s containsString:@"://"]) y->links++; words(s, y.words); }
        double gap = y.before ? [g.at timeIntervalSinceDate:y.before.at] : 1e9; if (gap > 6 * 3600) { w.starts++; y->starts++; } else if (y.before.author != g.author && gap >= 0) [w.waits addObject:@(gap)]; y.before = g;
    }
}
static NSUInteger streak(NSCountedSet *dates) {   // days in a row
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; f.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0]; f.dateFormat = @"yyyy-MM-dd"; NSUInteger best = 0, now = 0; long was = -9;
    for (NSString *d in [dates.allObjects sortedArrayUsingSelector:@selector(compare:)]) { long n = lround([f dateFromString:d].timeIntervalSinceReferenceDate / 86400); now = n == was + 1 ? now + 1 : 1; was = n; best = MAX(best, now); } return best;
}
static NSArray *top(NSCountedSet *s, NSUInteger most) { NSArray *a = [s.allObjects sortedArrayUsingComparator:^NSComparisonResult(id p, id q) { NSUInteger m = [s countForObject:p], n = [s countForObject:q]; return m == n ? [p compare:q] : m > n ? NSOrderedAscending : NSOrderedDescending; }]; return a.count > most ? [a subarrayWithRange:NSMakeRange(0, most)] : a; }
static NSString *spanOf(double s) { return s < 60 ? @"1분 미만" : s < 3600 ? [NSString stringWithFormat:@"%.0f분", s / 60] : [NSString stringWithFormat:@"%.1f시간", s / 3600]; }
static KTItem *value(NSString *t, NSString *v) { KTItem *i = KTRow(t, nil); i.value = ^{ return v; }; return i; }
static KTItem *bars(NSString *t, const NSUInteger *v, NSUInteger n, NSDictionary *marks, NSString *(^name)(NSUInteger)) {
    NSMutableArray *a = [NSMutableArray array]; NSUInteger h = 0; for (NSUInteger i = 0; i < n; i++) { [a addObject:@(v[i])]; if (v[i] > v[h]) h = i; } KTItem *i = KTRow(t, [NSString stringWithFormat:@"최다: %@ (%@개)", name(h), num(v[h])]); i.bars = a; i.marks = marks; return i;
}
static NSDateFormatter *day(void) { static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.dateStyle = NSDateFormatterLongStyle; } return f; }
static NSArray<KTSection *> *shown(KTTally *y, id chat) {
    NSMutableArray *o = [NSMutableArray array]; NSUInteger n = y.dates.count; NSArray *busy = top(y.dates, 1); NSDateFormatter *p = [NSDateFormatter new]; p.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; p.dateFormat = @"yyyy-MM-dd"; NSDate *b = [p dateFromString:busy.firstObject];
    [o addObject:KTGroup(@"요약", @[value(@"주고받은 메시지", [num(y->all) stringByAppendingString:@"개"]), value(@"대화 일수", [num(n) stringByAppendingString:@"일"]), value(@"대화한 날 일평균", [num((NSUInteger)lround((double)y->all / MAX(1, n))) stringByAppendingString:@"개"]),
        value(@"대화가 가장 많았던 날", [NSString stringWithFormat:@"%@ · %@개", b ? [day() stringFromDate:b] : @"", num([y.dates countForObject:busy.firstObject])]), value(@"최장 연속 대화", [NSString stringWithFormat:@"%lu일 연속", (unsigned long)streak(y.dates)])], [NSString stringWithFormat:@"%@ ~ %@", [day() stringFromDate:y.first], [day() stringFromDate:y.last]])];
    [o addObject:KTGroup(@"시간대", @[bars(@"시간대별 메시지", y->hours, 24, @{@0: @"0시", @6: @"6시", @12: @"12시", @18: @"18시", @23: @"23시"}, ^(NSUInteger i) { return [NSString stringWithFormat:@"%lu시", (unsigned long)i]; })], nil)];
    NSArray *w = @[@"일", @"월", @"화", @"수", @"목", @"금", @"토"]; NSMutableDictionary *wm = [NSMutableDictionary dictionary]; for (NSUInteger i = 0; i < 7; i++) wm[@(i)] = w[i]; [o addObject:KTGroup(@"요일", @[bars(@"요일별 메시지", y->days, 7, wm, ^(NSUInteger i) { return [w[i] stringByAppendingString:@"요일"]; })], nil)];
    NSArray<NSString *> *ms = [y.months.allObjects sortedArrayUsingSelector:@selector(compare:)]; if (ms.count > 1) {   // every month from the first to the last, also the empty ones
        int a = ms.firstObject.intValue * 12 + [ms.firstObject substringFromIndex:5].intValue - 1, z = ms.lastObject.intValue * 12 + [ms.lastObject substringFromIndex:5].intValue - 1; if (z - a >= 36) a = z - 35; NSUInteger k = z - a + 1, v[36]; NSMutableDictionary *mm = [NSMutableDictionary dictionary]; NSUInteger step = k <= 12 ? 1 : k <= 24 ? 3 : 6;
        for (NSUInteger i = 0; i < k; i++) { int q = a + (int)i; v[i] = [y.months countForObject:[NSString stringWithFormat:@"%04d-%02d", q / 12, q % 12 + 1]]; if (i % step == 0) mm[@(i)] = [NSString stringWithFormat:k <= 12 ? @"%d월" : @"%2$d.%1$d", q % 12 + 1, q / 12 % 100]; }
        [o addObject:KTGroup(@"월별", @[bars(@"월별 메시지", v, k, mm, ^(NSUInteger i) { int q = a + (int)i; return [NSString stringWithFormat:@"%d년 %d월", q / 12, q % 12 + 1]; })], nil)]; }
    NSMutableArray *pe = [NSMutableArray array]; NSArray<KTWho *> *who = [y.who.allValues sortedArrayUsingComparator:^NSComparisonResult(KTWho *a, KTWho *c) { return a.n == c.n ? [@(a.user) compare:@(c.user)] : a.n > c.n ? NSOrderedAscending : NSOrderedDescending; }];
    for (KTWho *q in who) { if (pe.count == 20) break; NSMutableArray *s = [NSMutableArray array]; [s addObject:[NSString stringWithFormat:@"%@개(%.0f%%)", num(q.n), 100.0 * q.n / y->all]]; if (q.waits.count >= 5) { [q.waits sortUsingSelector:@selector(compare:)]; [s addObject:[@"답장 중앙값 " stringByAppendingString:spanOf(q.waits[q.waits.count / 2].doubleValue)]]; }
        if (q.starts) [s addObject:[NSString stringWithFormat:@"대화 시작 %@회", num(q.starts)]]; if (q.laughs) [s addObject:[NSString stringWithFormat:@"웃음 %@회", num(q.laughs)]]; if (q.photos) [s addObject:[NSString stringWithFormat:@"사진 %@", num(q.photos)]]; if (q.stickers) [s addObject:[NSString stringWithFormat:@"이모티콘 %@", num(q.stickers)]];
        KTItem *i = KTRow(KTNameOf(chat, q.user), [s componentsJoinedByString:@" · "]); [pe addObject:i]; }
    [o addObject:KTGroup(@"참여자별", pe, [NSString stringWithFormat:@"대화 시작은 6시간 넘게 대화가 없다가 처음 보낸 메시지를 집계합니다. 답장 시간은 중앙값 기준입니다.%@", who.count > 20 ? [NSString stringWithFormat:@" 전체 %lu명 중 20명을 표시합니다.", (unsigned long)who.count] : @""])];
    NSMutableArray *ws = [NSMutableArray array]; for (NSString *t in top(y.words, 15)) { NSUInteger c = [y.words countForObject:t]; if (c > 1) [ws addObject:value(t, [num(c) stringByAppendingString:@"회"])]; } if (ws.count) [o addObject:KTGroup(@"자주 쓴 단어", ws, nil)];
    struct { NSString *__unsafe_unretained t; NSUInteger n; NSString *__unsafe_unretained u; } k[] = {{@"텍스트", y->texts, @"개"}, {@"사진", y->photos, @"개"}, {@"동영상", y->videos, @"개"}, {@"이모티콘", y->stickers, @"개"}, {@"파일", y->files, @"개"}, {@"음성 메시지", y->voices, @"개"}, {@"링크", y->links, @"개"}, {@"웃음(ㅋㅋ, ㅎㅎ)", y->laughs, @"회"}, {@"울음(ㅠㅠ, ㅜㅜ)", y->cries, @"회"}};
    NSMutableArray *ks = [NSMutableArray array]; for (size_t i = 0; i < sizeof k / sizeof *k; i++) if (k[i].n) [ks addObject:value(k[i].t, [num(k[i].n) stringByAppendingString:k[i].u])]; if (ks.count) [o addObject:KTGroup(@"메시지 유형", ks, @"이 기기에 저장된 메시지만 집계합니다. 분석은 기기 내에서만 처리되며 결과를 저장하거나 외부로 전송하지 않습니다.")]; return o;
}
// Reading, piece by piece so that the screen stays alive: stretches of time that grow or shrink with how long the last one took.
static NSString *probeFile(void) { return [KTFolder() stringByAppendingPathComponent:@"report-probe"]; }
static void next(int64_t room, double from, double to, double step, KTTally *y, BOOL (^alive)(double), void (^done)(void)) {
    if (from >= to) { done(); return; } double end = MIN(to, from + step), t = CACurrentMediaTime(); @autoreleasepool { NSArray *a = KTMessages([NSString stringWithFormat:@"chatId = %lld AND sentAt >= %.3f AND sentAt < %.3f AND scope IN (1, 3) AND userId > 0", room, from, end]); add(y, a); }
    t = CACurrentMediaTime() - t; if (!alive(end)) return; double s = t > .06 ? step / 3 : t < .015 ? MIN(step * 3, 86400 * 120) : step; dispatch_async(dispatch_get_main_queue(), ^{ next(room, end, to, MAX(s, 3600), y, alive, done); });
}
static double yearStart(NSInteger y) { NSDateComponents *c = [NSDateComponents new]; c.year = y; c.month = 1; c.day = 1; return [cal() dateFromComponents:c].timeIntervalSinceReferenceDate; }
UIViewController *KTMakeReport(int64_t room) {
    __block KTTally *y = nil; __block double part = 0; __block int turn = 0; __block NSInteger pick = 0; __block BOOL started = NO; id chat = KTChatWith(room); double now = CFAbsoluteTimeGetCurrent(); NSInteger year = [cal() component:NSCalendarUnitYear fromDate:NSDate.date]; __block __weak KTPage *me;
    NSArray *(^span)(NSInteger) = ^NSArray *(NSInteger i) { return @[@[[NSString stringWithFormat:@"%ld년", (long)year], @(yearStart(year)), @(now + 60)], @[[NSString stringWithFormat:@"%ld년", (long)year - 1], @(yearStart(year - 1)), @(yearStart(year))], @[@"최근 30일", @(now - 30 * 86400), @(now + 60)], @[@"전체", @(yearStart(2010)), @(now + 60)]][i]; };
    void (^start)(void) = ^{
        started = YES; int mine = ++turn; y = nil; part = 0; double a = [span(pick)[1] doubleValue], z = [span(pick)[2] doubleValue]; KTTally *t = [KTTally new]; [KT_VERSION writeToFile:probeFile() atomically:NO encoding:NSUTF8StringEncoding error:nil];
        next(room, a, z, 86400 * 7, t, ^BOOL(double at) { part = (at - a) / (z - a); BOOL go = mine == turn && me; if (!go && mine == turn) unlink(probeFile().fileSystemRepresentation); return go; }, ^{ unlink(probeFile().fileSystemRepresentation); y = t; KTLog(@"REPORT done messages=%lu", (unsigned long)t->all); [me again]; });
    };
    KTPage *p = [KTPage title:@"대화 분석" build:^NSArray<KTSection *> *{
        if (!started) { if (!KTSitesReady()) return @[KTGroup(nil, @[KTRow(@"표시할 수 없습니다", @"카카오톡 버전이 호환되지 않거나 실행 파일이 패치되지 않았습니다")], nil)];
            if ([NSFileManager.defaultManager fileExistsAtPath:probeFile()]) { KTItem *i = KTRow(@"다시 시도", @"이전 분석 중 앱이 종료되어 일시 중지되었습니다"); i.tap = ^(KTPage *x) { unlink(probeFile().fileSystemRepresentation); dispatch_async(dispatch_get_main_queue(), ^{ start(); [x again]; }); }; return @[KTGroup(nil, @[i], nil)]; }
            started = YES; dispatch_async(dispatch_get_main_queue(), ^{ start(); }); }
        NSMutableArray *c = [NSMutableArray array]; for (NSInteger i = 0; i < 4; i++) { KTItem *k = KTRow(span(i)[0], nil); k.choice = YES; k.picked = i == pick; k.tap = ^(KTPage *x) { if (pick == i && y) return; pick = i; start(); [x again]; }; [c addObject:k]; } KTSection *when = KTGroup(@"기간", c, nil);
        if (!y) { KTItem *i = KTRow(@"분석 중", nil); i.value = ^{ return [NSString stringWithFormat:@"%.0f%%", part * 100]; }; return @[KTGroup(nil, @[i], nil), when]; }
        if (!y->all) return @[KTGroup(nil, @[KTRow(@"메시지가 없습니다", @"선택한 기간에 이 기기에 저장된 메시지가 없습니다. 다른 기간을 선택해 주세요")], nil), when];
        return [shown(y, chat) arrayByAddingObject:when]; }];
    me = p; return p;
}
UIViewController *KTMakeReports(void) {
    return [KTPage title:@"대화 분석" build:^NSArray<KTSection *> *{
        NSMutableArray *a = [NSMutableArray array];
        for (id c in KTAllChats(300)) { int64_t r = KTIDOf(c); SEL s = sel_registerName("displayTitle"); NSString *t = [c respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(c, s) : nil; if (!r || ![t isKindOfClass:NSString.class] || !t.length) continue; KTItem *i = KTRow(t, nil); i.open = ^{ return KTMakeReport(r); }; [a addObject:i]; }
        return @[KTGroup(@"채팅방", a.count ? a : @[KTRow(@"채팅방이 없습니다", nil)], @"채팅방의 읽음 버튼을 길게 눌러서도 열 수 있습니다.")]; }];
}
