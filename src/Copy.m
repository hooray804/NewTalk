// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "실제 채팅방에서 가져오기": the latest messages of a room as a new made-up conversation (Scenes.m). The app finds and decodes them, as it does to show the
// room; pictures are taken only as far as they are on this phone. Nothing is requested, reported as read, or written into the app's own data.
#import "Page.h"
#import "Scenes.h"
#import "Collect.h"
#import <CoreData/CoreData.h>
#import <dlfcn.h>
typedef struct { uint64_t a, b; } Two;
#define SELF __attribute__((swift_context)) const void *
typedef Two (*TextFn)(SELF self) __attribute__((swiftcall));
typedef bool (*FlagFn)(SELF self) __attribute__((swiftcall));
typedef double (*TimeFn)(SELF self) __attribute__((swiftcall));
typedef void *(*AtFn)(long index, SELF self) __attribute__((swiftcall));
typedef Two (*PathFn)(uint64_t a, uint64_t b, uint64_t c, uint64_t d, SELF self) __attribute__((swiftcall));
typedef void *(*NamedFn)(uint64_t a, uint64_t b, SELF cls) __attribute__((swiftcall));
typedef void *(*LoadFn)(const void *resource, SELF self) __attribute__((swiftcall));
static id get(id o, const char *s) { SEL q = sel_registerName(s); return [o respondsToSelector:q] ? ((id (*)(id, SEL))objc_msgSend)(o, q) : nil; }
static NSString *str(id o) { return [o isKindOfClass:NSString.class] && [o length] ? o : nil; }
static NSDictionary *dic(id o) { return [o isKindOfClass:NSDictionary.class] ? o : nil; }
static NSArray *arr(id o) { return [o isKindOfClass:NSArray.class] ? o : nil; }
static double num(id o) { return [o isKindOfClass:NSNumber.class] || [o isKindOfClass:NSString.class] ? [o doubleValue] : 0; }
// The app's Swift functions are found by their exported names; one that is missing in another version only leaves its part out.
static void *swift(const char *n) { static NSMutableDictionary<NSString *, NSValue *> *d; if (!d) d = [NSMutableDictionary dictionary]; NSString *k = @(n); NSValue *v = d[k]; if (!v) d[k] = v = [NSValue valueWithPointer:dlsym(RTLD_DEFAULT, n)]; return v.pointerValue; }
static BOOL is(void *m, const char *cls) { char c[96]; snprintf(c, sizeof c, "_TtC11TalkAppBase%zu%s", strlen(cls), cls); Class k = objc_getClass(c); for (Class x = object_getClass((__bridge id)m); k && x; x = class_getSuperclass(x)) if (x == k) return YES; return NO; }
static NSString *own(Two t) { if (!t.b) return nil; NSString *s = KTText(t.a, t.b); uint64_t q[2] = {t.a, t.b}; KTDropString(q); return str(s); }
static void *member(void *m, const char *cls, const char *name) { if (!is(m, cls)) return NULL; char s[200]; if (!strcmp(cls, "LiveTalkMessage")) snprintf(s, sizeof s, "$s11TalkAppBase04LiveA7MessageC%s", name); else snprintf(s, sizeof s, "$s11TalkAppBase%zu%sC%s", strlen(cls), cls, name); return swift(s); }
static NSString *say(void *m, const char *cls, const char *name) { TextFn f = (TextFn)member(m, cls, name); return f ? own(f(m)) : nil; }
static NSUInteger items(void *m) { AtFn f = (AtFn)member(m, "CollageMessage", "11bundleItemsSay0a6SharedC005MediaE11BundleModel_pGvg"); void (*drop)(void *) = (void (*)(void *))swift("swift_release"); uint64_t *l = f && drop ? f(0, m) : NULL; if (!l) return 0; NSUInteger n = l[2]; drop(l); return n; }   // asking for a picture past the last one stops the app
static UIImage *shot(void *m, const char *cls, long i) { AtFn f = (AtFn)member(m, cls, "14thumbnailImage2atSo7UIImageCSgSi_tF"); id o = f ? CFBridgingRelease(f(i, m)) : nil; return [o isKindOfClass:UIImage.class] ? o : nil; }

static NSData *small(UIImage *m, CGFloat most, BOOL clear) {
    if (m.size.width < 1 || m.size.height < 1) return nil; CGFloat k = MIN(1, most / MAX(m.size.width, m.size.height)); CGSize z = CGSizeMake(MAX(1, round(m.size.width * k)), MAX(1, round(m.size.height * k))); UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new]; f.scale = 1; f.opaque = !clear;
    UIImage *o = [[[UIGraphicsImageRenderer alloc] initWithSize:z format:f] imageWithActions:^(UIGraphicsImageRendererContext *x) { [m drawInRect:CGRectMake(0, 0, z.width, z.height)]; }]; return clear ? UIImagePNGRepresentation(o) : UIImageJPEGRepresentation(o, .8);
}
static UIImage *kept(NSString *url) {   // what the app's picture caches have for this address
    if (!url.length) return nil; id sd = get((id)objc_getClass("SDImageCache"), "sharedImageCache"); SEL q = sel_registerName("imageFromCacheForKey:"); id o = [sd respondsToSelector:q] ? ((id (*)(id, SEL, id))objc_msgSend)(sd, q, url) : nil; if ([o isKindOfClass:UIImage.class]) return o;
    PathFn path = (PathFn)swift("$s10Kingfisher10ImageCacheC9cachePath6forKey19processorIdentifierS2S_SStF"); uint64_t k[2]; if (!path || !KTSwiftString(url, k)) return nil; UIImage *m = nil;
    for (NSString *n in @[@"14TalkSharedBaseE07profileC0ACvau", @"14TalkSharedBaseE017friendsTabProfileC0ACvau", @"7defaultACvau", @"14TalkSharedBaseE020singlePhotoThumbnailbC0ACvau"]) {
        void **(*at)(void) = (void **(*)(void))swift([@"$s10Kingfisher10ImageCacheC" stringByAppendingString:n].UTF8String); void **c = at ? at() : NULL; if (!c || !*c) continue;
        NSString *p = own(path(k[0], k[1], 0, 0xE000000000000000, *c)); NSData *d = p ? [NSData dataWithContentsOfFile:p] : nil; if (d && (m = [UIImage imageWithData:d])) break;
    }
    KTDropString(k); return m;
}
static UIImage *emoticon(NSString *path) {   // its first picture, from the files of the emoticons
    static id files; if (!files) files = [objc_getClass("_TtC11TalkAppBase18KDIResourceManager") new]; Class c = objc_getClass("_TtC14TalkSharedBase19KDIEmoticonResource"); NamedFn make = (NamedFn)swift("$s14TalkSharedBase19KDIEmoticonResourceC12resourceNameACSgSSSg_tcfC"); LoadFn load = (LoadFn)swift("$s11TalkAppBase18KDIResourceManagerC26animatedImageFromLocalFile8resourceAA011KDIAnimatedG0CSg0a6SharedC019KDIEmoticonResourceC_tF"); AtFn frame = (AtFn)swift("$s11TalkAppBase16KDIAnimatedImageC5frame5indexSo7UIImageCSgSi_tF");
    uint64_t k[2]; if (!path.length || !files || !c || !make || !load || !frame || !KTSwiftString(path, k)) return nil; id r = CFBridgingRelease(make(k[0], k[1], (__bridge const void *)c)), a = r ? CFBridgingRelease(load((__bridge const void *)r, (__bridge const void *)files)) : nil;   // make takes the name over
    id m = a ? CFBridgingRelease(frame(0, (__bridge const void *)a)) : nil; return [m isKindOfClass:UIImage.class] ? m : nil;
}
static NSString *span(double s) { long n = lround(s); return n <= 0 ? nil : n >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", n / 3600, n / 60 % 60, n % 60] : [NSString stringWithFormat:@"%ld:%02ld", n / 60, n % 60]; }

@interface KTCopy : NSObject @property (nonatomic) id chat; @property (nonatomic) KTScene *scene; @property (nonatomic) NSMutableDictionary<NSNumber *, NSNumber *> *who; @property (nonatomic) int missing, unknown, pictures; @property (nonatomic) int64_t room; @property (nonatomic) BOOL open; @property (nonatomic) NSArray<NSNumber *> *logs; @property (nonatomic) NSUInteger at; @end   // logs: the messages to take, at: how many are done
@implementation KTCopy
- (id)user:(int64_t)n { for (NSString *k in @[@"members", @"users"]) for (id u in get(_chat, k.UTF8String)) if ([u respondsToSelector:sel_registerName("id")] && ((int64_t (*)(id, SEL))objc_msgSend)(u, sel_registerName("id")) == n) return u; return nil; }
- (NSInteger)person:(int64_t)n {
    if (KTIsMe(n) == 1) return KTMe; NSNumber *i = _who[@(n)]; if (i) return i.integerValue; KTPerson *p = [KTPerson new]; NSString *t = KTNameOf(_chat, n); if ([t isEqual:@"(이름 없음)"]) t = @"알 수 없음"; NSInteger at = _scene.people.count;
    p.name = t; NSManagedObject *u = [self user:n]; if ([u isKindOfClass:NSManagedObject.class]) for (NSString *k in @[@"customThumbnailURL", @"thumbnailURL", @"largeThumbnailURL"]) if (!p.photo && u.entity.attributesByName[k]) { UIImage *m = kept(str([u valueForKey:k])); if (m) p.photo = [KTPic of:small(m, 200, NO)]; }
    [_scene.people addObject:p]; _who[@(n)] = @(at); return at;
}
- (NSString *)nameOf:(int64_t)n { NSInteger i = [self person:n]; return i == KTMe ? @"나" : _scene.people[i].name; }
- (KTPic *)picture:(UIImage *)m most:(CGFloat)z { if (!m || _pictures >= 150) { _missing++; return nil; } _pictures++; return [KTPic of:small(m, z, NO)]; }
- (void)card:(KTLine *)l mark:(NSString *)m title:(NSString *)t detail:(NSString *)d { l.kind = KTCard; l.mark = m; l.title = t ?: d ?: @"메시지"; l.detail = t ? d : nil; l.text = nil; }
- (void)shared:(KTLine *)l from:(NSDictionary *)j text:(NSString *)text {   // P: how it is shown, C: what is in it
    NSDictionary *c = dic(j[@"C"]), *p = dic(j[@"P"]), *td = dic(dic(c[@"TI"])[@"TD"]); NSString *t = str(td[@"T"]), *d = str(td[@"D"]); NSMutableArray *more = [NSMutableArray array], *keys = [NSMutableArray array];
    for (id i in arr(c[@"ITL"])) { NSDictionary *x = dic(dic(i)[@"TD"]); NSString *a = str(x[@"T"]), *b = str(x[@"D"]); if ((a || b) && more.count < 5) [more addObject:a && b ? [NSString stringWithFormat:@"%@ %@", a, b] : a ?: b]; } for (id i in arr(c[@"BUL"])) { NSString *x = str(dic(dic(i)[@"BU"])[@"T"]); if (x && keys.count < 3) [keys addObject:x]; }
    if (!t) { t = str(dic(dic(c[@"HD"])[@"TD"])[@"T"]) ?: text ?: str(p[@"ME"]); } if (more.count) d = d ? [d stringByAppendingFormat:@"\n%@", [more componentsJoinedByString:@"\n"]] : [more componentsJoinedByString:@"\n"];
    [self card:l mark:@"square.and.arrow.up" title:t ?: @"공유한 내용" detail:d]; l.text = keys.count ? [keys componentsJoinedByString:@"  ·  "] : str(p[@"SNM"]) ?: str(p[@"SN"]);
    NSDictionary *th = dic(dic(arr(c[@"THL"]).firstObject)[@"TH"]) ?: dic(dic(c[@"TI"])[@"TH"]); NSString *url = str(th[@"THU"]); UIImage *m = kept(url); if (m) l.photo = [self picture:m most:600]; else if (url) _missing++;
}
- (void)add:(void *)m fact:(KTGoneItem *)g {
    if (is(m, "HiddenMessage")) return; int t = g.type & 0x3FFF; KTLine *l = [KTLine new]; l.at = g.at ?: NSDate.date; l.text = g.text; l.kind = KTTalk; NSString *raw = say(m, "ChatMessage", "17attachmentRawJSONSSSgvg"); NSDictionary *j = dic(raw ? [NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil);
    if (t == 0 || is(m, "SystemMessage")) { FlagFn day = (FlagFn)member(m, "SystemMessage", "06isDateE0Sbvg"); NSString *s = say(m, "SystemMessage", "16messageForBackupSSSgvg"); if (!s || (day && day(m))) return; l.who = KTNotice; l.text = s; [_scene.lines addObject:l]; return; }
    l.who = [self person:g.author]; l.unread = KTUnreadBy(_chat, g.log, g.author); [_scene.lines addObject:l]; NSString *(^name)(NSString *) = ^(NSString *k) { return str(j[k]); };
    if ((g.type & 0x4000) || is(m, "DeletedMessage")) l.text = say(m, "DeletedMessage", "16messageForBackupSSSgvg") ?: @"삭제된 메시지입니다.";
    else if (t == 26 || is(m, "ReplyMessage")) { l.kind = KTQuote; id from = j[@"src_userId"]; int64_t to = [from isKindOfClass:NSNumber.class] || [from isKindOfClass:NSString.class] ? [from longLongValue] : 0; l.title = to ? [self nameOf:to] : @"알 수 없음"; l.detail = say(m, "ReplyMessage", "015localizedSourceE6StringSSSgvg") ?: say(m, "ReplyMessage", "010sourceTextE0SSSgvg") ?: name(@"src_message") ?: @"메시지"; if (!l.text.length) l.text = say(m, "ReplyMessage", "16messageForBackupSSSgvg") ?: @"(이모티콘)"; }
    else if (t == 27 || is(m, "CollageMessage")) { NSUInteger n = MIN(30, MAX(arr(j[@"imageUrls"]).count, arr(j[@"thumbnailUrls"]).count)); NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < n; i++) @autoreleasepool { [a addObject:[self picture:i < items(m) ? shot(m, "CollageMessage", i) : nil most:500] ?: KTPic.none]; } l.kind = KTSet; l.photos = a; l.text = nil; }
    else if (t == 2 || is(m, "PhotoMessage")) { l.photo = [self picture:shot(m, "PhotoMessage", 0) most:800]; l.kind = l.photo ? KTTalk : KTSet; l.text = nil; }
    else if (t == 3 || is(m, "MovieMessage")) { l.photo = [self picture:shot(m, "MovieMessage", 0) most:800]; l.kind = KTFilm; l.title = span(num(j[@"d"])); l.text = nil; }
    else if (t == 6 || t == 12 || t == 20 || t == 22 || t == 25 || is(m, "EmoticonMessage")) {
        UIImage *e = emoticon(name(@"path")); if (!e) _missing++; l.kind = KTSticker; l.photo = e ? [KTPic of:small(e, 360, YES)] : nil; NSString *said = g.text; l.text = name(@"name") ?: @"(이모티콘)";
        if (said.length && ![said isEqual:l.text] && is(m, "EmoticonMessage")) { KTLine *x = [KTLine new]; x.who = l.who; x.at = l.at; x.unread = l.unread; x.text = said; [_scene.lines addObject:x]; }   // words sent along with it
    }
    else if (t == 18 || is(m, "FileMessage")) { NSString *z = say(m, "FileMessage", "14fileSizeStringSSvg"); double b = num(j[@"size"]); if (!z && b > 0) z = [NSByteCountFormatter stringFromByteCount:(long long)b countStyle:NSByteCountFormatterCountStyleFile]; [self card:l mark:@"doc" title:say(m, "FileMessage", "8fileNameSSvg") ?: name(@"name") ?: @"파일" detail:z]; l.text = [say(m, "FileMessage", "15expiredAtStringSSvg") stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"~ "]]; }
    else if (t == 5 || is(m, "AudioMessage")) { TimeFn f = (TimeFn)member(m, "AudioMessage", "19getDurationInSecondSdyF"); [self card:l mark:@"waveform" title:@"음성 메시지" detail:f ? span(f(m)) : nil]; }
    else if (t == 4 || is(m, "ContactMessage")) [self card:l mark:@"person.crop.circle" title:say(m, "ContactMessage", "4nameSSSgvg") ?: name(@"name") ?: @"연락처" detail:@"연락처"];
    else if (t == 16 || is(m, "LocationMessage")) { NSString *a = say(m, "LocationMessage", "7addressSSSgvg") ?: name(@"a"), *b = say(m, "LocationMessage", "5titleSSSgvg") ?: name(@"t"); [self card:l mark:@"mappin.and.ellipse" title:b ?: a ?: @"위치" detail:b ? a : nil]; }
    else if (t == 17 || is(m, "ProfileMessage")) { [self card:l mark:@"person.crop.circle" title:say(m, "ProfileMessage", "8nickNameSSSgvg") ?: name(@"nickName") ?: @"프로필" detail:@"카카오톡 프로필"]; UIImage *p = kept(say(m, "ProfileMessage", "15profileImageUrlSSSgvg")); if (p) l.photo = [self picture:p most:400]; }
    else if (t == 14 || is(m, "VoteMessage") || is(m, "OpenVoteMessage")) [self card:l mark:@"checklist" title:say(m, "VoteMessage", "5titleSSSgvg") ?: name(@"title") ?: g.text ?: @"투표" detail:@"투표"];
    else if (is(m, "ScheduleMessage") || is(m, "OpenScheduleMessage")) [self card:l mark:@"calendar" title:say(m, "ScheduleMessage", "16messageForBackupSSSgvg") ?: name(@"title") ?: g.text ?: @"일정" detail:@"일정"];
    else if (t == 24 || is(m, "MoimMessage") || is(m, "OpenMoimMessage")) [self card:l mark:@"list.bullet.rectangle" title:say(m, "MoimMessage", "16messageForBackupSSvg") ?: g.text ?: @"새 글" detail:@"톡게시판"];
    else if (t == 51 || is(m, "MVoipMessage") || is(m, "LiveTalkMessage")) { NSString *s = say(m, "MVoipMessage", "16messageForBackupSSSgvg") ?: say(m, "LiveTalkMessage", "16messageForBackupSSSgvg") ?: g.text ?: @"통화"; [self card:l mark:[s containsString:@"페이스톡"] || [s containsString:@"라이브톡"] ? @"video" : @"phone" title:s detail:span(num(j[@"duration"]))]; }
    else if (t == 23 || is(m, "SearchMessage")) [self card:l mark:@"magnifyingglass" title:say(m, "SearchMessage", "16messageForBackupSSSgvg") ?: g.text ?: name(@"Q") ?: @"샵검색" detail:@"샵검색"];
    else if (dic(j[@"C"]) || is(m, "LeverageMessage") || is(m, "PlusLeverageMessage") || is(m, "AlimtalkMessage")) [self shared:l from:j text:g.text];
    else if (is(m, "LinkMessage")) { [self card:l mark:@"link" title:say(m, "LinkMessage", "08titleForD0SSSgvg") ?: g.text ?: @"링크" detail:say(m, "LinkMessage", "013detailTextForD0SSSgvg")]; }
    else if (is(m, "DigitalItemGiftMessage")) [self card:l mark:@"gift" title:g.text ?: @"이모티콘 선물" detail:@"선물"];
    else if (is(m, "UniversalMessage")) [self card:l mark:@"bubble.left" title:say(m, "UniversalMessage", "15alternativeTextSSSgvg") ?: say(m, "UniversalMessage", "16messageForBackupSSSgvg") ?: g.text ?: @"메시지" detail:nil];
    else if (!l.text.length) { _unknown++; [self card:l mark:@"bubble.left" title:@"지원하지 않는 메시지" detail:[NSString stringWithFormat:@"형식 번호 %d", t]]; }
}
@end

static NSString *probeFile(void) { return [KTFolder() stringByAppendingPathComponent:@"copy-probe"]; }
static NSString *titleOf(id chat) { return str(get(chat, "displayTitle")); }
// The app stopped inside of f: the pages stay closed until asked again.
static void guarded(void (^f)(void)) { [KT_VERSION writeToFile:probeFile() atomically:NO encoding:NSUTF8StringEncoding error:nil]; f(); unlink(probeFile().fileSystemRepresentation); }
// Main thread, where the app wants its messages read: first which ones, then a few at a time, so that the screen goes on.
static KTCopy *begin(int64_t room, NSUInteger most) {
    KTCopy *c = [KTCopy new]; c.chat = KTChatWith(room); if (!c.chat) return nil; c.room = room; c.scene = [KTScene new]; c.who = [NSMutableDictionary dictionary]; NSMutableDictionary<NSNumber *, NSNumber *> *logs = [NSMutableDictionary dictionary];
    for (int i = 0; i < 2 && !logs.count; i++) {   // the room is in one of the two stores
        c.open = i; KTEachMessage([NSString stringWithFormat:@"chatId = %lld AND serverLogId IN (SELECT serverLogId FROM %@ WHERE chatId = %lld AND scope IN (1, 3) AND serverLogId > 0 ORDER BY serverLogId DESC LIMIT %lu)", room, c.open ? @"OpenChatMessage" : @"Message", room, (unsigned long)most], c.open, ^(void *m) { int64_t l = KTLogID(m); if (l > 0) logs[@(l)] = @1; });
    }
    NSArray<NSNumber *> *all = [logs.allKeys sortedArrayUsingSelector:@selector(compare:)]; c.logs = all.count > most ? [all subarrayWithRange:NSMakeRange(all.count - most, most)] : all; return c;
}
static void go(KTCopy *c) {
    NSArray<NSNumber *> *part = [c.logs subarrayWithRange:NSMakeRange(c.at, MIN(8, c.logs.count - c.at))]; NSMutableDictionary<NSNumber *, NSArray *> *now = [NSMutableDictionary dictionary]; c.at += part.count;   // the store gives them in no certain order
    KTEachMessage([NSString stringWithFormat:@"chatId = %lld AND serverLogId IN (%@)", c.room, [part componentsJoinedByString:@", "]], c.open, ^(void *m) { @autoreleasepool { KTGoneItem *g = KTFacts(m); if (!g) return; NSMutableArray *was = c.scene.lines, *mine = [NSMutableArray array]; c.scene.lines = mine; [c add:m fact:g]; c.scene.lines = was; now[@(g.log)] = mine; } });
    for (NSNumber *n in part) if (now[n]) [c.scene.lines addObjectsFromArray:now[n]];
}
static void finish(KTCopy *c) {
    NSString *title = titleOf(c.chat); NSArray *ids = get(c.chat, "activeMemberIDs"); int count = [c.chat respondsToSelector:sel_registerName("activeMemberCount")] ? ((int (*)(id, SEL))objc_msgSend)(c.chat, sel_registerName("activeMemberCount")) : 0; count = MAX(count, (int)ids.count);
    for (NSNumber *n in ids) if (c.scene.people.count < (count > 2 ? 2 : 1) && KTIsMe(n.longLongValue) != 1) [c person:n.longLongValue];   // someone who said nothing yet
    if (!c.scene.people.count) { KTPerson *p = [KTPerson new]; p.name = title ?: @"알 수 없음"; [c.scene.people addObject:p]; }
    c.scene.crowd = count > 2 ? count : 0; c.scene.title = title && ![title isEqual:c.scene.shown] ? title : @"";
    NSCountedSet *kinds = [NSCountedSet set]; for (KTLine *l in c.scene.lines) [kinds addObject:l.who == KTNotice ? @"notice" : l.kind == KTCard ? l.mark ?: @"card" : @(l.kind).stringValue]; NSMutableArray *k = [NSMutableArray array]; for (NSString *x in kinds) [k addObject:[NSString stringWithFormat:@"%@:%lu", x, (unsigned long)[kinds countForObject:x]]];
    KTLog(@"COPY open=%d found=%lu lines=%lu pictures=%d missing=%d unknown=%d kinds=%@", c.open, (unsigned long)c.logs.count, (unsigned long)c.scene.lines.count, c.pictures, c.missing, c.unknown, [k componentsJoinedByString:@" "]);
}
static void later(void (^f)(void)) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_MSEC), dispatch_get_main_queue(), f); }
static void goOn(KTCopy *c, BOOL (^want)(void), void (^done)(void)) {   // ends without done() once nobody wants it any more
    later(^{ if (!want()) return; if (c.at < c.logs.count) { guarded(^{ @autoreleasepool { go(c); } }); goOn(c, want, done); } else { if (c.logs.count) guarded(^{ finish(c); }); done(); } });
}
static KTPage *roomPage(int64_t room, NSString *name, void (^made)(KTScene *)) {
    __block NSUInteger most = 100; __block BOOL busy = NO; __block KTCopy *copy = nil;
    return [KTPage title:@"가져오기" build:^{
        NSMutableArray *a = [NSMutableArray array]; for (NSNumber *n in @[@30, @100, @200, @300]) { KTItem *i = KTRow([NSString stringWithFormat:@"최근 %@개", n], nil); i.choice = YES; i.picked = most == n.unsignedIntegerValue; i.tap = ^(KTPage *p) { if (busy) return; most = n.unsignedIntegerValue; [p again]; }; [a addObject:i]; }
        KTItem *go = KTRow(busy ? @"가져오는 중" : @"가상 대화로 가져오기", nil); if (busy) go.value = ^{ return copy.logs.count ? [NSString stringWithFormat:@"%lu / %lu", (unsigned long)copy.at, (unsigned long)copy.logs.count] : @""; };
        go.tap = ^(KTPage *p) {
            if (busy) return; busy = YES; copy = nil; [p again]; __weak KTPage *w = p;
            later(^{ guarded(^{ copy = begin(room, most); }); goOn(copy, ^{ if (w.viewIfLoaded.window) { [w tick]; return YES; } busy = NO; copy = nil; return NO; }, ^{
                KTCopy *c = copy; busy = NO; copy = nil; if (!c.scene.lines.count) { [w again]; KTSay(@"가져올 메시지가 없습니다"); return; } NSMutableString *t = [NSMutableString stringWithFormat:@"메시지 %lu개를 가져왔습니다", (unsigned long)c.scene.lines.count]; if (c.missing) [t appendFormat:@"\n이 기기에 없는 이미지 %d개는 빈칸으로 표시됩니다", c.missing]; made(c.scene); KTSay(t); }); }); };
        return @[KTGroup(name, a, nil), KTGroup(nil, @[go], @"이 기기에 저장된 메시지와 이미지만 사용합니다. 원본 채팅방은 변경되지 않습니다.")];
    }];
}
UIViewController *KTMakeCopy(void (^made)(KTScene *s)) {
    return [KTPage title:@"채팅방 선택" build:^NSArray<KTSection *> *{
        if (!KTSitesReady()) return @[KTGroup(nil, @[KTRow(@"표시할 수 없습니다", @"카카오톡 버전이 호환되지 않거나 실행 파일이 패치되지 않았습니다")], nil)];
        if ([NSFileManager.defaultManager fileExistsAtPath:probeFile()]) { KTItem *i = KTRow(@"다시 시도", @"이전 가져오기 중 앱이 종료되어 일시 중지되었습니다"); i.tap = ^(KTPage *p) { unlink(probeFile().fileSystemRepresentation); [p again]; }; return @[KTGroup(nil, @[i], nil)]; }
        NSMutableArray *a = [NSMutableArray array]; for (id c in KTAllChats(300)) { int64_t r = KTIDOf(c); NSString *t = titleOf(c); if (!r || !t) continue; KTItem *i = KTRow(t, nil); i.open = ^{ return (UIViewController *)roomPage(r, t, made); }; [a addObject:i]; }
        return a.count ? @[KTGroup(nil, a, nil)] : @[KTGroup(nil, @[KTRow(@"채팅방이 없습니다", nil)], nil)];
    }];
}
