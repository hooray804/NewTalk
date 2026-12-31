// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "삭제된 메시지 모아보기" and "가려진 메시지 모아보기": the messages kept here although they were deleted for everyone, or hidden by the host, of all rooms on one screen, with a search; a tap opens the room at that message.
// Only their numbers are stored by the tweak. The app itself finds them in its store and decodes them, as it does to show a room; nothing of it is kept or logged.
#import "Page.h"
#import "Offsets.h"
#import "Collect.h"
#import <CoreData/CoreData.h>
#import <dlfcn.h>
@implementation KTGoneItem @end
typedef void (*FilterFn)(__attribute__((swift_indirect_result)) void *out, uint64_t a, uint64_t b, const void *record, const void *table, __attribute__((swift_context)) const void *self) __attribute__((swiftcall));
typedef void *(*FetchFn)(void *filter, const void *record, __attribute__((swift_context)) const void *cls) __attribute__((swiftcall));
static id get(id o, const char *s) { SEL q = sel_registerName(s); return [o respondsToSelector:q] ? ((id (*)(id, SEL))objc_msgSend)(o, q) : nil; }
static NSString *probeFile(void) { return [KTFolder() stringByAppendingPathComponent:@"collect-probe"]; }
int64_t KTChatOf(void *m) {
    Ivar r = class_getInstanceVariable(objc_getClass("_TtC11TalkAppBase11ChatMessage"), "record"); if (KTLogID(m) <= 0 || !r) return 0; char *o = *(char **)((char *)m + ivar_getOffset(r));
    Ivar i = class_getInstanceVariable(object_getClass((__bridge id)(void *)o), "chatID"); char *p = i ? o + ivar_getOffset(i) : NULL; return p && !p[8] ? *(int64_t *)p : 0;
}
static BOOL covered(id m) {   // hidden after all, by the host or by law: only the notice is left of it
    static Class k[2]; static dispatch_once_t o; dispatch_once(&o, ^{ k[0] = objc_getClass("_TtC11TalkAppBase24OpenChatRewrittenMessage"); k[1] = objc_getClass("_TtC11TalkAppBase27OpenChatIllegalBlindMessage"); });
    return (k[0] && [m isKindOfClass:k[0]]) || (k[1] && [m isKindOfClass:k[1]]);
}
KTGoneItem *KTFacts(void *m) {   // m: a TalkAppBase.ChatMessage
    KTGoneItem *g = [KTGoneItem new]; g.log = KTLogID(m); Ivar r = class_getInstanceVariable(objc_getClass("_TtC11TalkAppBase11ChatMessage"), "record"); if (g.log <= 0 || !r) return nil;   // a known kind of record from here on
    char *o = *(char **)((char *)m + ivar_getOffset(r)); Class c = object_getClass((__bridge id)(void *)o); char *(^at)(const char *) = ^char *(const char *n) { Ivar i = class_getInstanceVariable(c, n); return i ? o + ivar_getOffset(i) : NULL; };
    char *p = at("chatID"); if (p && !p[8]) g.room = *(int64_t *)p; p = at("userID"); if (p && !p[8]) g.author = *(int64_t *)p; p = at("type"); if (p && !p[4]) g.type = *(int32_t *)p; p = at("sentAt"); if (p && !p[8]) g.at = [NSDate dateWithTimeIntervalSinceReferenceDate:*(double *)p];
    NSString *t = get((__bridge id)m, "messageTextForTransmission"); g.text = [t isKindOfClass:NSString.class] ? t : nil;
    BOOL (^none)(const char *) = ^BOOL(const char *n) { uint64_t *s = (uint64_t *)at(n); return s && (!s[1] || s[1] == 0xE000000000000000); };   // String?: nil or ""
    g.hollow = covered((__bridge id)m) || (!g.text.length && ((g.type & 0x3FFF) == 1 || (none("message") && none("attachment")))); return g.room ? g : nil;
}
void KTEachMessage(NSString *where, BOOL open, void (^f)(void *)) {   // main thread. As at 0x5c18e8: ChatMessage.fetch(a filter on the kind of record) (26.11.2)
    uintptr_t h = (uintptr_t)KTAppHeader(); const void *cls = ((const void *(*)(long))(h + OFF_MESSAGE_CLASS))(0), *rec = ((const void *(*)(long))(h + (open ? OFF_RECORD_OPEN : OFF_RECORD)))(0), *table = *(const void **)(h + OFF_RECORD_TABLE); if (!cls || !rec || !table) return;
    uint64_t s[2]; if (!KTSwiftString(where, s)) return;
    _Alignas(16) uint8_t filter[1024] = {0}; ((FilterFn)(h + OFF_FILTER_MAKE))(filter, s[0], s[1], rec, table, rec); uint64_t *a = ((FetchFn)(h + OFF_MESSAGE_FETCH))(filter, rec, cls); ((void (*)(void *))(h + OFF_FILTER_DROP))(filter); KTDropString(s);
    if (!a) return; if (!((uintptr_t)a & 0xC000000000000001)) for (uint64_t i = 0; i < a[2]; i++) f((void *)a[4 + i]);
    ((void (*)(void *))dlsym(RTLD_DEFAULT, "swift_bridgeObjectRelease"))(a);
}
static void fetch(NSString *where, BOOL open, NSMutableDictionary<NSNumber *, KTGoneItem *> *into) { KTEachMessage(where, open, ^(void *m) { KTGoneItem *g = KTFacts(m); if (g) into[@(g.log)] = g; }); }
static NSArray<KTGoneItem *> *items(BOOL hidden, NSUInteger most, NSUInteger *total, NSUInteger *missing) {   // the newest ones; nil = it died here before
    NSData *d = KTGoneOut(); const int64_t *v = d.bytes; NSUInteger n = d.length / 8; int64_t who; NSMutableArray<NSNumber *> *ids = [NSMutableArray array]; for (NSUInteger i = 0; i < n; i++) if (KTHiddenBy(v[i], &who) == hidden) [ids addObject:@(v[i])]; n = ids.count;
    [ids sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }]; *total = n; *missing = 0; if (!n) return @[]; if (!KTSitesReady() || [NSFileManager.defaultManager fileExistsAtPath:probeFile()]) return nil;
    [KT_VERSION writeToFile:probeFile() atomically:NO encoding:NSUTF8StringEncoding error:nil]; NSMutableDictionary *found = [NSMutableDictionary dictionary]; NSArray *use = ids.count > most ? [ids subarrayWithRange:NSMakeRange(0, most)] : ids;
    for (NSUInteger i = 0; i < use.count; i += 100) { NSArray *part = [use subarrayWithRange:NSMakeRange(i, MIN(100, use.count - i))]; NSString *where = [NSString stringWithFormat:@"serverLogId IN (%@)", [part componentsJoinedByString:@", "]]; NSUInteger was = found.count; fetch(where, NO, found); if (found.count - was < part.count) fetch(where, YES, found); }
    // Hollow ones were deleted on this phone some other way.
    unlink(probeFile().fileSystemRepresentation); NSMutableArray *o = [NSMutableArray array]; NSMutableArray *lost = [NSMutableArray array]; for (NSNumber *k in use) { KTGoneItem *g = found[k]; if (g.hollow) [lost addObject:k]; else if (g) [o addObject:g]; } if (lost.count) { KTForgetGone(lost); *total -= lost.count; } *missing = use.count - o.count - lost.count; KTLog(@"COLLECT asked=%lu found=%lu", (unsigned long)use.count, (unsigned long)o.count); return o;
}
static NSString *kind(int t) {
    static NSDictionary *k; if (!k) k = @{@1: @"메시지", @2: @"사진", @3: @"동영상", @4: @"연락처", @5: @"음성 메시지", @6: @"이모티콘", @12: @"이모티콘", @14: @"투표", @16: @"위치", @17: @"프로필", @18: @"파일", @20: @"이모티콘", @22: @"이모티콘", @23: @"샵검색", @24: @"톡게시판", @25: @"이모티콘", @26: @"답장", @27: @"사진 묶음", @51: @"통화", @71: @"공유한 내용"}; return k[@(t & 0x3FFF)] ?: @"메시지";
}
// The rooms, from the app's main store: TalkDataManager.shared.viewContext.
static NSManagedObjectContext *context(void) {
    static NSManagedObjectContext *x; if (x || !KTSitesReady()) return x; uintptr_t h = (uintptr_t)KTAppHeader(); typedef void *(*Get)(__attribute__((swift_context)) const void *) __attribute__((swiftcall));
    const void *cls = ((const void *(*)(long))(h + OFF_DATA_CLASS))(0); void *one = cls ? ((Get)(h + OFF_DATA))(cls) : NULL, *c = one ? ((Get)(h + OFF_DATA_CONTEXT))(one) : NULL; id o = c ? CFBridgingRelease(c) : nil; return x = [o isKindOfClass:NSManagedObjectContext.class] ? o : nil;
}
id KTChatWith(int64_t room) {   // main thread
    NSManagedObjectContext *x = context(); NSEntityDescription *e = x ? [NSEntityDescription entityForName:@"Chat" inManagedObjectContext:x] : nil; NSString *key = e.attributesByName[@"id"] ? @"id" : e.attributesByName[@"chatID"] ? @"chatID" : nil; if (!key) return nil;
    NSFetchRequest *q = [NSFetchRequest fetchRequestWithEntityName:@"Chat"]; q.predicate = [NSPredicate predicateWithFormat:@"%K == %lld", key, room]; q.fetchLimit = 1; return [x executeFetchRequest:q error:nil].firstObject;
}
NSArray *KTAllChats(NSUInteger most) {
    NSManagedObjectContext *x = context(); NSEntityDescription *e = x ? [NSEntityDescription entityForName:@"Chat" inManagedObjectContext:x] : nil; if (!e.attributesByName[@"updatedAt"]) return @[];
    NSFetchRequest *q = [NSFetchRequest fetchRequestWithEntityName:@"Chat"]; q.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"updatedAt" ascending:NO]]; q.fetchLimit = most; return [x executeFetchRequest:q error:nil] ?: @[];
}
NSArray<KTGoneItem *> *KTMessages(NSString *where) { if (!KTSitesReady()) return @[]; NSMutableDictionary *d = [NSMutableDictionary dictionary]; fetch(where, NO, d); if (!d.count) fetch(where, YES, d); return d.allValues; }
int64_t KTCountOthers(int64_t room, int64_t after, int64_t upTo) {   // what the number beside a room counts
    int64_t n = 0; for (KTGoneItem *g in KTMessages([NSString stringWithFormat:@"chatId = %lld AND serverLogId > %lld AND serverLogId <= %lld AND scope IN (1, 3) AND userId > 0", room, after, upTo])) if ((g.type & 0x3FFF) && KTIsMe(g.author) == 0) n++; return n; }
// AppNavigator.moveToChatRoom(chat:threadID:params:isFromPush:animated:targetMessageID:forceScrollToMessage:pushMessageID:), what the app calls for a search result.
typedef void (*MoveFn)(void *chat, int64_t thread, uint8_t noThread, void *params, uint8_t push, uint8_t animated, int64_t target, uint8_t noTarget, uint8_t scroll, int64_t pushed, uint8_t noPushed, __attribute__((swift_context)) void *self) __attribute__((swiftcall));
BOOL KTOpenAt(int64_t room, int64_t log) {   // main thread, nothing presented
    if (!KTSitesReady()) return NO; uintptr_t h = (uintptr_t)KTAppHeader(); void **g = ((void **(*)(void))(h + OFF_NAVIGATOR))(), *nav = g ? *g : NULL; id c = KTChatWith(room); if (!nav || !c || object_getClass((__bridge id)nav) != objc_getClass("_TtC9KakaoTalk12AppNavigator")) return NO;
    ((MoveFn)(h + OFF_MOVE_TO_ROOM))((__bridge void *)c, 0, 1, NULL, 0, 1, log, log <= 0, log > 0, 0, 1, nav); return YES;   // 0 = just the room
}
NSString *KTNameOf(id chat, int64_t user) {
    if (KTIsMe(user) == 1) return @"나";
    for (id people in @[get(chat, "members") ?: @[], get(chat, "users") ?: @[]]) for (id u in people) if (((int64_t (*)(id, SEL))objc_msgSend)(u, sel_registerName("id")) == user) { NSString *t = get(u, "talkName"); if (![t isKindOfClass:NSString.class] || !t.length) t = get(u, "nickName"); if ([t isKindOfClass:NSString.class] && t.length) return t; }
    return @"(이름 없음)";
}
static void go(KTPage *p, KTGoneItem *g) {
    UIViewController *root = p.view.window.rootViewController; void (^move)(void) = ^{ if (!KTOpenAt(g.room, g.log)) KTSay(@"채팅방을 찾을 수 없습니다"); };
    if (root.presentedViewController) [root dismissViewControllerAnimated:YES completion:move]; else move();
}
// What was found out about rooms and people, for as long as one list is shown: a room can have many messages here.
@interface KTNames : NSObject @property (nonatomic) NSMutableDictionary *kept; @end
@implementation KTNames
- (instancetype)init { if ((self = [super init])) _kept = [NSMutableDictionary dictionary]; return self; }
- (id)get:(id)key make:(id (^)(void))f { id o = _kept[key]; if (!o) _kept[key] = o = f() ?: NSNull.null; return o == NSNull.null ? nil : o; }
- (id)chat:(int64_t)room { return [self get:@(room) make:^{ return KTChatWith(room); }]; }
- (NSString *)room:(int64_t)room { return [self get:[NSString stringWithFormat:@"t%lld", room] make:^{ NSString *t = get([self chat:room], "displayTitle"); return [t isKindOfClass:NSString.class] && t.length ? t : @"나간 채팅방"; }]; }
- (NSString *)person:(int64_t)user in:(int64_t)room { return [self get:[NSString stringWithFormat:@"%lld %lld", room, user] make:^{ return KTNameOf([self chat:room], user); }]; }
- (NSString *)hider:(int64_t)user in:(int64_t)room { return [self get:[NSString stringWithFormat:@"h%lld %lld", room, user] make:^{ return KTPersonIn([self chat:room], user); }]; }
@end
static NSString *shown(NSString *t, NSArray<NSString *> *terms) {   // at most 300 characters, those around the first word that was searched for
    NSUInteger from = 0; for (NSString *q in terms) { NSRange r = q.length ? [t rangeOfString:q options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch] : NSMakeRange(NSNotFound, 0); if (r.location == NSNotFound) continue; if (r.location > 60) from = [t rangeOfComposedCharacterSequenceAtIndex:r.location - 30].location; break; }
    if (from) t = [@"…" stringByAppendingString:[t substringFromIndex:from]]; return t.length > 300 ? [[t substringToIndex:[t rangeOfComposedCharacterSequenceAtIndex:300].location] stringByAppendingString:@"…"] : t;
}
static NSMutableArray<KTSection *> *listed(NSArray<KTGoneItem *> *all, NSArray<NSString *> *terms, KTNames *names) {   // under the names of their rooms. terms: only those that match, nil = all
    static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.dateStyle = NSDateFormatterMediumStyle; f.timeStyle = NSDateFormatterShortStyle; f.doesRelativeDateFormatting = YES; }
    NSMutableArray<NSNumber *> *rooms = [NSMutableArray array]; NSMutableDictionary<NSNumber *, NSMutableArray *> *by = [NSMutableDictionary dictionary]; NSMutableArray<KTSection *> *o = [NSMutableArray array];
    for (KTGoneItem *g in all) {
        int64_t who = 0; BOOL hid = KTHiddenBy(g.log, &who); NSString *k = kind(g.type), *name = [names person:g.author in:g.room], *t = [g.text stringByTrimmingCharactersInSet:KTBlanks()], *hider = hid && who > 0 ? [names hider:who in:g.room] : nil;
        if (g.text.length && !t.length && [k isEqual:@"메시지"]) k = @"공백 메시지"; NSString *why = !hid ? @"" : hider ? [NSString stringWithFormat:@" · %@님이 가림", hider] : @" · 가려짐"; if (terms && !KTMatches([@[[names room:g.room], name, k, why, t ?: @""] componentsJoinedByString:@"\n"], terms)) continue;
        KTItem *i = KTRow(t.length ? shown(t, terms) : k, [NSString stringWithFormat:@"%@ · %@%@%@", name, g.at ? [f stringFromDate:g.at] : @"시간 알 수 없음", t.length && ![k isEqual:@"메시지"] ? [@" · " stringByAppendingString:k] : @"", why]); i.opens = YES; i.tap = ^(KTPage *p) { go(p, g); };
        NSNumber *r = @(g.room); if (!by[r]) { by[r] = [NSMutableArray array]; [rooms addObject:r]; } [by[r] addObject:i];
    }
    for (NSNumber *r in rooms) [o addObject:KTGroup([names room:r.longLongValue], by[r], nil)]; return o;
}
static NSArray<KTSection *> *halted(void) {
    if (!KTSitesReady()) return @[KTGroup(nil, @[KTRow(@"표시할 수 없습니다", @"카카오톡 버전이 호환되지 않거나 실행 파일이 패치되지 않았습니다")], nil)];
    KTItem *i = KTRow(@"다시 시도", @"이전 불러오기 중 앱이 종료되어 일시 중지되었습니다"); i.tap = ^(KTPage *p) { unlink(probeFile().fileSystemRepresentation); [p again]; }; return @[KTGroup(nil, @[i], nil)];
}
UIViewController *KTMakeCollect(BOOL hidden) {
    __block NSUInteger most = 200; __block NSArray<KTGoneItem *> *known; __block KTNames *names;   // for the search: all of them, read once
    KTPage *page = [KTPage title:hidden ? @"가려진 메시지" : @"삭제된 메시지" build:^NSArray<KTSection *> *{
        known = nil; names = [KTNames new]; NSUInteger total, missing; NSArray<KTGoneItem *> *all = items(hidden, most, &total, &missing); if (!all) return halted();
        if (!all.count) return @[KTGroup(nil, @[KTRow(@"표시할 메시지가 없습니다", hidden ? @"방장이나 부방장이 가린 메시지가 이곳에 표시됩니다" : @"상대방이 모두에게서 삭제한 메시지가 이곳에 표시됩니다")], missing ? [NSString stringWithFormat:@"%lu건은 카카오톡에 내용이 남아 있지 않습니다.", (unsigned long)missing] : nil)];
        NSMutableArray<KTSection *> *o = listed(all, nil, names);
        if (total > most) { KTItem *i = KTRow(@"더 보기", [NSString stringWithFormat:@"전체 %lu건 중 최근 %lu건을 표시하고 있습니다", (unsigned long)total, (unsigned long)most]); i.tap = ^(KTPage *p) { most += 500; [p again]; }; [o addObject:KTGroup(nil, @[i], nil)]; }
        o.lastObject.footer = missing ? [NSString stringWithFormat:@"%lu건은 카카오톡에 내용이 남아 있지 않습니다. 채팅방을 나갔거나 대화를 삭제한 경우 표시되지 않습니다.", (unsigned long)missing] : @"메시지를 누르면 해당 채팅방 위치로 이동합니다."; return o;
    }];
    page.seek = @"내용, 이름, 채팅방 검색";
    page.hunt = ^NSArray<KTSection *> *(NSArray<NSString *> *terms) {
        NSUInteger total, missing; if (!known) known = items(hidden, NSUIntegerMax, &total, &missing); if (!known) return halted(); if (!names) names = [KTNames new];
        NSArray *o = listed(known, terms, names); return o.count ? o : @[KTGroup(nil, @[KTRow(@"검색 결과가 없습니다", @"다른 검색어로 다시 시도해 주세요")], nil)];
    };
    return page;
}
// "내 기기에서만 삭제" empties the text and the attachment of the message, or removes its record. A message kept by the tweak is forgotten with it. (When the
// other side deletes one, none of this runs: that is what is held back.)
static void lost(void *m) { int64_t l = KTLogID(m); KTForgetEdit(l); if (KTIsGone(l)) KTForgetGone(@[@(l)]); }
// Where the text changes because it was edited: both places also set the number of the edit. One takes what just arrived, the other the answer to a sync or to an own edit.
static BOOL byEdit(void *back) { uintptr_t a = (uintptr_t)back - (uintptr_t)KTAppHeader(); return a == OFF_EDIT_ARRIVED || a == OFF_EDIT_ANSWERED; }
static id (*o_text)(id, SEL, NSString *); static id n_text(id s, SEL c, NSString *t) { if (byEdit(__builtin_return_address(0))) KTEdited((__bridge void *)s, t); id r = o_text(s, c, t); if (!t.length) lost((__bridge void *)s); return r; }
static id (*o_type)(id, SEL, int); static id n_type(id s, SEL c, int t) { id r = o_type(s, c, t); if (t & 0x4000) lost((__bridge void *)s); return r; }
static BOOL (*o_drop)(id, SEL); static BOOL n_drop(id s, SEL c) { int64_t l = KTLogID((__bridge void *)s); BOOL r = o_drop(s, c); KTForgetEdit(l); if (KTIsGone(l)) KTForgetGone(@[@(l)]); return r; }
void KTInstallCollect(void) { const char *k = "_TtC11TalkAppBase11ChatMessage"; KTLog(@"COLLECT installed %d/3", KTHook(k, "updateMessage:", (IMP)n_text, (void **)&o_text) + KTHook(k, "updateType:", (IMP)n_type, (void **)&o_type) + KTHook(k, "deleteRecord", (IMP)n_drop, (void **)&o_drop)); }
