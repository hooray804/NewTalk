// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "가상 대화": the list of made-up conversations and the pages to write them. How they look: Stage.m.
#import "Page.h"
#import "Scenes.h"
#import <PhotosUI/PhotosUI.h>
static NSString *const kFile = @"scenes.plist";
static NSString *str(id o) { return [o isKindOfClass:NSString.class] ? o : @""; }
static NSInteger num(id o) { return [o isKindOfClass:NSNumber.class] ? [o integerValue] : 0; }
static NSArray *arr(id o) { return [o isKindOfClass:NSArray.class] ? o : @[]; }
// The pictures: "scene-….pic" beside the list, which only has their names.
@interface KTPic () @property (nonatomic, copy) NSString *name; @property (atomic) NSData *fresh; @end   // fresh: not in its file yet
@implementation KTPic
+ (instancetype)named:(id)n { if (![n isKindOfClass:NSString.class]) return nil; KTPic *p = [self new]; p.name = n; return p; }
+ (instancetype)of:(NSData *)d { if (!d.length) return nil; KTPic *p = [self named:NSUUID.UUID.UUIDString]; p.fresh = d; return p; }
+ (instancetype)none { return [self named:@""]; }
- (NSString *)file { return [NSString stringWithFormat:@"scene-%@.pic", _name]; }
- (UIImage *)image {
    static NSCache<NSString *, UIImage *> *c; static dispatch_once_t once; dispatch_once(&once, ^{ c = [NSCache new]; c.totalCostLimit = 48 << 20; }); if (!_name.length) return nil; UIImage *m = [c objectForKey:_name]; if (m) return m;
    NSData *d = self.fresh ?: KTReadData(self.file, &(KTFound){0}); if (d && (m = [UIImage imageWithData:d])) [c setObject:m forKey:_name cost:(NSUInteger)(m.size.width * m.scale * m.size.height * m.scale * 4)]; return m;
}
@end
static NSArray<NSString *> *picFiles(void) { return [[NSFileManager.defaultManager contentsOfDirectoryAtPath:KTFolder() error:nil] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF BEGINSWITH 'scene-' AND SELF ENDSWITH '.pic'"]]; }
static KTPic *pic(id name) { return [name isKindOfClass:NSString.class] && [name length] ? [KTPic named:name] : nil; }
@implementation KTPerson
- (NSDictionary *)out { return @{@"name": _name ?: @"", @"photo": _photo.name ?: @""}; }
+ (instancetype)from:(NSDictionary *)d { KTPerson *p = [self new]; p.name = str(d[@"name"]); p.photo = pic(d[@"photo"]); return p; }
@end
@implementation KTLine
- (NSDictionary *)out { return @{@"who": @(_who), @"unread": @(_unread), @"text": _text ?: @"", @"photo": _photo.name ?: @"", @"at": _at ?: NSDate.date, @"kind": @(_kind), @"title": _title ?: @"", @"detail": _detail ?: @"", @"mark": _mark ?: @"", @"photos": [_photos valueForKey:@"name"] ?: @[]}; }
+ (instancetype)from:(NSDictionary *)d { KTLine *l = [self new]; l.who = num(d[@"who"]); l.unread = num(d[@"unread"]); l.text = str(d[@"text"]); l.photo = pic(d[@"photo"]); l.at = [d[@"at"] isKindOfClass:NSDate.class] ? d[@"at"] : NSDate.date; l.kind = MAX(0, MIN(KTKinds - 1, num(d[@"kind"]))); l.title = str(d[@"title"]); l.detail = str(d[@"detail"]); l.mark = str(d[@"mark"]); NSMutableArray *a = [NSMutableArray array]; for (id p in arr(d[@"photos"])) { KTPic *x = [KTPic named:p]; if (x) [a addObject:x]; } l.photos = a; return l; }
@end
@implementation KTScene
- (instancetype)init { if ((self = [super init])) { _people = [NSMutableArray array]; _lines = [NSMutableArray array]; } return self; }
- (BOOL)group { return _people.count > 1 || _crowd > 2; }
- (NSString *)shown { if (_title.length) return _title; NSMutableArray *a = [NSMutableArray array]; for (KTPerson *p in _people) [a addObject:p.name.length ? p.name : @"이름 없음"]; return a.count ? [a componentsJoinedByString:@", "] : @"이름 없음"; }
- (NSDictionary *)out { return @{@"title": _title ?: @"", @"badge": @(_badge), @"back": @(_back), @"look": @(_look), @"crowd": @(_crowd), @"people": [_people valueForKey:@"out"], @"lines": [_lines valueForKey:@"out"]}; }
+ (instancetype)from:(NSDictionary *)d {
    KTScene *s = [self new]; s.title = str(d[@"title"]); s.badge = num(d[@"badge"]); s.back = num(d[@"back"]); s.look = num(d[@"look"]); s.crowd = num(d[@"crowd"]);
    for (id p in arr(d[@"people"])) if ([p isKindOfClass:NSDictionary.class]) [s.people addObject:[KTPerson from:p]];
    for (id l in arr(d[@"lines"])) if ([l isKindOfClass:NSDictionary.class]) { KTLine *x = [KTLine from:l]; if (x.who >= KTNotice && x.who < (NSInteger)s.people.count) [s.lines addObject:x]; }
    return s;
}
- (instancetype)again { return [KTScene from:self.out]; }
@end
static NSMutableArray<KTScene *> *gScenes;
NSMutableArray<KTScene *> *KTScenes(void) {
    if (gScenes) return gScenes; NSMutableArray *a = [NSMutableArray array]; KTFound how; id all = KTReadList(kFile, NSArray.class, &how); if (how == KTShut) return a;   // do not keep, nor save, an empty list
    if (how == KTBroken) KTDamaged(kFile, @"가상 대화: 복구하지 못해 새로 시작합니다."); for (id s in arr(all)) if ([s isKindOfClass:NSDictionary.class]) [a addObject:[KTScene from:s]];
    return gScenes = a;
}
static dispatch_queue_t line(void) { static dispatch_queue_t q; static dispatch_once_t once; dispatch_once(&once, ^{ q = dispatch_queue_create("NewTalk.scenes", DISPATCH_QUEUE_SERIAL); }); return q; }
void KTSaveScenes(void) {   // main thread; what is saved is taken now. New pictures first, then the list, then the pictures it no longer has are removed
    static _Atomic int turn; if (!gScenes) return; NSArray *a = [gScenes valueForKey:@"out"]; int mine = ++turn; NSMutableSet<NSString *> *used = [NSMutableSet set]; NSMutableArray<KTPic *> *new = [NSMutableArray array];
    void (^see)(KTPic *) = ^(KTPic *p) { if (!p.name.length) return; [used addObject:p.file]; if (p.fresh) [new addObject:p]; };
    for (KTScene *s in gScenes) { for (KTPerson *p in s.people) see(p.photo); for (KTLine *l in s.lines) { see(l.photo); for (KTPic *p in l.photos) see(p); } }
    dispatch_async(line(), ^{
        if (mine != turn) return; BOOL ok = YES; for (KTPic *p in new) @autoreleasepool { NSData *d = p.fresh; if (d && KTWriteData(p.file, d)) p.fresh = nil; else if (d) ok = NO; }
        NSData *d = [NSPropertyListSerialization dataWithPropertyList:a format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]; ok = d && KTWriteData(kFile, d) && ok;
        if (ok) for (NSString *f in picFiles()) if (![used containsObject:f]) unlink([KTFolder() stringByAppendingPathComponent:f].fileSystemRepresentation); if (!ok) dispatch_async(dispatch_get_main_queue(), ^{ KTSay(@"저장하지 못했습니다"); });
    });
}
static BOOL again(void) {
    BOOL ok = YES; for (NSString *f in [@[kFile] arrayByAddingObjectsFromArray:picFiles()]) @autoreleasepool { KTFound how; NSData *d = KTReadData(f, &how); if (d ? !KTWriteData(f, d) : how == KTShut) ok = NO; else if (how == KTBroken) KTDamaged(f, [f isEqual:kFile] ? @"가상 대화: 복구하지 못했습니다." : nil); } return ok;
}
BOOL KTScenesRewrite(void) { __block BOOL ok; dispatch_sync(line(), ^{ ok = again(); }); return ok; }

// Asking for a text, and for a picture out of the photo library (the system's picker: the app sees only what is picked).
static void type(KTPage *p, NSString *t, NSString *old, NSString *hint, UIKeyboardType k, void (^then)(NSString *)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:nil preferredStyle:UIAlertControllerStyleAlert]; __weak UIAlertController *w = a;
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = old; f.placeholder = hint; f.keyboardType = k; f.clearButtonMode = UITextFieldViewModeWhileEditing; }];
    [a addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]]; [a addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { then([w.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @""); KTSaveScenes(); [p again]; }]];
    [p presentViewController:a animated:YES completion:nil];
}
static const void *kPick = &kPick;
@interface KTPick : NSObject <PHPickerViewControllerDelegate> @property (nonatomic, copy) void (^then)(KTPic *); @property (nonatomic) CGFloat most; @end
@implementation KTPick
- (void)picker:(PHPickerViewController *)v didFinishPicking:(NSArray<PHPickerResult *> *)r {
    [v dismissViewControllerAnimated:YES completion:nil]; NSItemProvider *i = r.firstObject.itemProvider; if (![i canLoadObjectOfClass:UIImage.class]) return; CGFloat most = _most; void (^then)(KTPic *) = _then;
    [i loadObjectOfClass:UIImage.class completionHandler:^(UIImage *m, NSError *e) {
        if (![m isKindOfClass:UIImage.class] || m.size.width < 1 || m.size.height < 1) return; CGFloat k = MIN(1, most / MAX(m.size.width, m.size.height)); CGSize z = CGSizeMake(MAX(1, round(m.size.width * k)), MAX(1, round(m.size.height * k))); UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new]; f.scale = 1; f.opaque = YES;
        KTPic *d = [KTPic of:UIImageJPEGRepresentation([[[UIGraphicsImageRenderer alloc] initWithSize:z format:f] imageWithActions:^(UIGraphicsImageRendererContext *x) { [m drawInRect:CGRectMake(0, 0, z.width, z.height)]; }], .85)];
        dispatch_async(dispatch_get_main_queue(), ^{ if (d) then(d); }); }];
}
@end
static void pick(KTPage *p, CGFloat most, void (^then)(KTPic *)) {
    PHPickerConfiguration *c = [PHPickerConfiguration new]; c.filter = PHPickerFilter.imagesFilter; PHPickerViewController *v = [[PHPickerViewController alloc] initWithConfiguration:c]; KTPick *k = [KTPick new]; k.most = most; __weak KTPage *w = p;
    k.then = ^(KTPic *d) { then(d); KTSaveScenes(); [w again]; }; v.delegate = k; objc_setAssociatedObject(v, kPick, k, OBJC_ASSOCIATION_RETAIN_NONATOMIC); [p presentViewController:v animated:YES completion:nil];
}
static KTItem *row(NSString *t, NSString *(^v)(void), void (^f)(KTPage *)) { KTItem *i = KTRow(t, nil); i.value = v; i.opens = YES; i.tap = f; return i; }
static KTItem *act(NSString *t, NSString *n, void (^f)(KTPage *)) { KTItem *i = KTRow(t, n); i.tap = f; return i; }
static KTItem *drop(NSString *t, NSString *ask, void (^f)(void)) { KTItem *i = KTRow(t, nil); i.danger = YES; i.tap = ^(KTPage *p) { [p ask:ask note:@"삭제한 항목은 복구할 수 없습니다." button:@"삭제" then:^{ f(); KTSaveScenes(); if (p.navigationController.viewControllers.count > 1) [p.navigationController popViewControllerAnimated:YES]; else [p dismissViewControllerAnimated:YES completion:nil]; }]; }; return i; }
static NSString *stamp(NSDate *d) { static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"]; f.dateFormat = @"M월 d일 a h:mm"; } return [f stringFromDate:d]; }
static NSString *nameOf(KTScene *s, NSInteger who) { return who == KTMe ? @"나" : who == KTNotice ? @"안내 문구" : who < (NSInteger)s.people.count && s.people[who].name.length ? s.people[who].name : @"이름 없음"; }

// When: a page with the system's date and time wheel.
@interface KTWhen : UIViewController @property (nonatomic) KTLine *line; @end
@implementation KTWhen
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"전송 시각"; self.view.backgroundColor = UIColor.systemGroupedBackgroundColor; UIDatePicker *d = [UIDatePicker new]; d.preferredDatePickerStyle = UIDatePickerStyleWheels; d.datePickerMode = UIDatePickerModeDateAndTime; d.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"]; d.date = _line.at; KTLine *l = _line;
    [d addAction:[UIAction actionWithHandler:^(UIAction *a) { l.at = ((UIDatePicker *)a.sender).date; KTSaveScenes(); }] forControlEvents:UIControlEventValueChanged]; d.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:d];
    [NSLayoutConstraint activateConstraints:@[[d.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor], [d.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20]]];
}
@end
// The words of a message: as long as one likes, with line breaks.
@interface KTWords : UIViewController <UITextViewDelegate> @property (nonatomic) KTLine *line; @end
@implementation KTWords { UITextView *_t; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"내용"; self.view.backgroundColor = UIColor.systemBackgroundColor; _t = [[UITextView alloc] initWithFrame:self.view.bounds]; _t.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; _t.font = [UIFont systemFontOfSize:17]; _t.textContainerInset = UIEdgeInsetsMake(16, 12, 16, 12); _t.text = _line.text; _t.delegate = self; _t.alwaysBounceVertical = YES; [self.view addSubview:_t];
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; [_t becomeFirstResponder]; }
- (void)textViewDidChange:(UITextView *)t { _line.text = t.text; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; KTSaveScenes(); }
@end
static NSString *const kKinds[] = {@"텍스트 또는 사진", @"사진 묶음", @"동영상", @"이모티콘", @"답장", @"카드"}, *const kAbout[] = {nil, @"여러 장의 사진을 묶어서 표시합니다", @"사진 위에 재생 버튼과 길이를 표시합니다", @"말풍선 없이 이미지만 표시합니다", @"답장 대상과 원본 메시지를 함께 표시합니다", @"파일, 위치, 투표, 통화, 공유 등을 제목과 설명으로 표시합니다"};
NSString *KTKindName(KTLine *l) { return l.kind == KTTalk ? (l.photo ? @"사진" : @"텍스트") : l.kind == KTSet && l.photos.count < 2 ? @"사진" : kKinds[MAX(0, MIN(KTKinds - 1, l.kind))]; }
BOOL KTIsFile(KTLine *l) { return l.kind == KTCard && [l.mark isEqual:@"doc"]; }
static KTPage *kindPage(KTLine *l) { return [KTPage title:@"메시지 형식" build:^{
    NSMutableArray *a = [NSMutableArray array]; for (NSInteger k = 0; k < KTKinds; k++) { KTItem *i = KTRow(kKinds[k], kAbout[k]); i.choice = YES; i.picked = l.kind == k; i.tap = ^(KTPage *p) { l.kind = k; KTSaveScenes(); [p again]; }; [a addObject:i]; } return @[KTGroup(nil, a, nil)]; }]; }
static KTPage *marksPage(KTLine *l) { return [KTPage title:@"아이콘" build:^{
    NSMutableArray *a = [NSMutableArray array]; for (NSArray *m in @[@[@"doc", @"파일"], @[@"waveform", @"음성 메시지"], @[@"mappin.and.ellipse", @"위치"], @[@"person.crop.circle", @"연락처 또는 프로필"], @[@"checklist", @"투표"], @[@"calendar", @"일정"], @[@"phone", @"통화"], @[@"video", @"영상통화"], @[@"list.bullet.rectangle", @"톡게시판"], @[@"magnifyingglass", @"샵검색"], @[@"link", @"링크"], @[@"square.and.arrow.up", @"공유"], @[@"gift", @"선물"], @[@"bubble.left", @"기타"]]) { KTItem *i = KTRow(m[1], nil); i.choice = YES; i.picked = [l.mark isEqual:m[0]]; i.tap = ^(KTPage *p) { l.mark = m[0]; KTSaveScenes(); [p again]; }; [a addObject:i]; } return @[KTGroup(nil, a, nil)]; }]; }
UIViewController *KTMakeLine(KTScene *s, KTLine *l) { return [KTPage title:@"메시지" build:^{
    NSMutableArray *who = [NSMutableArray array]; NSMutableArray<NSNumber *> *all = [NSMutableArray arrayWithObject:@(KTMe)]; for (NSUInteger k = 0; k < s.people.count; k++) [all addObject:@(k)]; [all addObject:@(KTNotice)];
    for (NSNumber *n in all) { NSInteger w = n.integerValue; KTItem *i = KTRow(nameOf(s, w), w == KTNotice ? @"가운데에 작게 표시됩니다" : nil); i.choice = YES; i.picked = l.who == w; i.tap = ^(KTPage *p) { l.who = w; KTSaveScenes(); [p again]; }; [who addObject:i]; }
    KTItem *text = KTRow(l.text.length ? l.text : @"내용 입력", nil); text.open = ^{ KTWords *v = [KTWords new]; v.line = l; return (UIViewController *)v; };
    NSMutableArray *what = [NSMutableArray arrayWithObject:text];
    if (l.who != KTNotice) {
        KTItem *(^edit)(NSString *, NSString *, void (^)(NSString *), NSString *(^)(void)) = ^(NSString *t, NSString *hint, void (^set)(NSString *), NSString *(^now)(void)) { return row(t, ^{ NSString *v = now(); return v.length > 24 ? [[v substringToIndex:[v rangeOfComposedCharacterSequenceAtIndex:24].location] stringByAppendingString:@"…"] : v.length ? v : @"없음"; }, ^(KTPage *p) { type(p, t, now(), hint, UIKeyboardTypeDefault, set); }); };
        KTItem *form = KTRow(@"메시지 형식", nil); form.value = ^{ return KTKindName(l); }; form.open = ^{ return kindPage(l); }; [what insertObject:form atIndex:0]; if (l.kind == KTSet || l.kind == KTFilm || l.kind == KTSticker || KTIsFile(l)) [what removeObject:text];
        if (l.kind == KTFilm || l.kind == KTQuote || l.kind == KTCard) [what addObject:edit(l.kind == KTFilm ? @"동영상 길이" : l.kind == KTQuote ? @"답장 대상" : KTIsFile(l) ? @"파일 이름" : @"제목", l.kind == KTFilm ? @"예: 0:15" : KTIsFile(l) ? @"예: 회의록.pdf" : @"내용을 입력하세요", ^(NSString *t) { l.title = t; }, ^{ return l.title; })];
        if (l.kind == KTQuote || l.kind == KTCard) [what addObject:edit(l.kind == KTQuote ? @"원본 메시지" : KTIsFile(l) ? @"용량" : @"설명", KTIsFile(l) ? @"예: 1.2 MB" : @"내용을 입력하세요", ^(NSString *t) { l.detail = t; }, ^{ return l.detail; })];
        if (KTIsFile(l)) [what addObject:edit(@"유효기간", @"예: 2026. 1. 31.", ^(NSString *t) { l.text = t; }, ^{ return l.text; })];
        if (l.kind == KTCard) { KTItem *m = KTRow(@"아이콘", @"사진이 있으면 사진이 대신 표시됩니다"); m.open = ^{ return marksPage(l); }; [what addObject:m]; }
        if (l.kind == KTSet) { [what addObject:act(@"묶음에 사진 추가", [NSString stringWithFormat:@"현재 %lu장", (unsigned long)l.photos.count], ^(KTPage *p) { pick(p, 800, ^(KTPic *d) { l.photos = [l.photos ?: @[] arrayByAddingObject:d]; }); })]; if (l.photos.count) [what addObject:act(@"마지막 사진 제거", nil, ^(KTPage *p) { l.photos = [l.photos subarrayWithRange:NSMakeRange(0, l.photos.count - 1)]; KTSaveScenes(); [p again]; })]; }
    }
    if (l.who != KTNotice && l.kind != KTSet && l.kind != KTQuote) { [what addObject:act(l.photo ? @"사진 변경" : @"사진 추가", l.photo || l.kind != KTTalk ? nil : @"사진을 추가하면 텍스트 대신 사진이 표시됩니다", ^(KTPage *p) { pick(p, 1200, ^(KTPic *d) { l.photo = d; }); })]; if (l.photo) [what addObject:act(@"사진 제거", nil, ^(KTPage *p) { l.photo = nil; KTSaveScenes(); [p again]; })]; }
    KTItem *when = KTRow(@"전송 시각", nil); when.value = ^{ return stamp(l.at); }; when.open = ^{ KTWhen *v = [KTWhen new]; v.line = l; return (UIViewController *)v; };
    KTItem *left = row(@"안 읽은 사람 수", ^{ return l.unread ? [NSString stringWithFormat:@"%ld", (long)l.unread] : @"없음"; }, ^(KTPage *p) { type(p, @"안 읽은 사람 수", l.unread ? @(l.unread).stringValue : @"", @"0으로 설정하면 숫자가 표시되지 않습니다", UIKeyboardTypeNumberPad, ^(NSString *t) { l.unread = MAX(0, MIN(99999, t.integerValue)); }); });
    void (^move)(KTPage *, NSInteger) = ^(KTPage *p, NSInteger d) { NSInteger i = [s.lines indexOfObjectIdenticalTo:l], to = i + d; if (i == NSNotFound || to < 0 || to >= (NSInteger)s.lines.count) return; [s.lines exchangeObjectAtIndex:i withObjectAtIndex:to]; KTSaveScenes(); KTSay(d < 0 ? @"위로 이동했습니다" : @"아래로 이동했습니다"); };
    KTItem *copy = act(@"메시지 복제", nil, ^(KTPage *p) { NSUInteger i = [s.lines indexOfObjectIdenticalTo:l]; if (i == NSNotFound) return; [s.lines insertObject:[KTLine from:l.out] atIndex:i + 1]; KTSaveScenes(); KTSay(@"바로 아래에 복제했습니다"); });
    return @[KTGroup(@"보낸 사람", who, nil), KTGroup(@"내용", what, nil), KTGroup(nil, l.who == KTNotice ? @[when] : @[when, left], nil),
        KTGroup(nil, @[act(@"위로 이동", nil, ^(KTPage *p) { move(p, -1); }), act(@"아래로 이동", nil, ^(KTPage *p) { move(p, 1); }), copy], nil), KTGroup(nil, @[drop(@"메시지 삭제", @"이 메시지를 삭제하시겠습니까?", ^{ [s.lines removeObjectIdenticalTo:l]; })], nil)]; }]; }
static KTPage *personPage(KTScene *s, KTPerson *q) { return [KTPage title:@"인물" build:^{
    NSMutableArray *a = [NSMutableArray arrayWithObject:row(@"이름", ^{ return q.name.length ? q.name : @"이름 없음"; }, ^(KTPage *p) { type(p, @"이름", q.name, @"이름을 입력하세요", UIKeyboardTypeDefault, ^(NSString *t) { q.name = t; }); })];
    [a addObject:act(q.photo ? @"프로필 사진 변경" : @"프로필 사진 추가", nil, ^(KTPage *p) { pick(p, 300, ^(KTPic *d) { q.photo = d; }); })]; if (q.photo) [a addObject:act(@"기본 프로필로 변경", nil, ^(KTPage *p) { q.photo = nil; KTSaveScenes(); [p again]; })];
    KTItem *gone = drop(@"인물 삭제", @"이 인물과 해당 인물이 보낸 메시지를 모두 삭제하시겠습니까?", ^{ NSInteger i = [s.people indexOfObjectIdenticalTo:q]; if (i == NSNotFound) return; [s.lines filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(KTLine *l, id b) { return l.who != i; }]]; for (KTLine *l in s.lines) if (l.who > i) l.who--; [s.people removeObjectAtIndex:i]; });
    return @[KTGroup(nil, a, nil), KTGroup(nil, @[gone], nil)]; }]; }
static NSArray<NSString *> *backs(void) { return @[@"기본 하늘색", @"흰색", @"검은색", @"초록색", @"분홍색"]; }
static KTPage *linesPage(KTScene *s) { return [KTPage title:@"메시지" build:^{
    NSMutableArray *a = [NSMutableArray array];
    for (KTLine *l in s.lines) { BOOL plain = l.who == KTNotice || (l.kind == KTTalk && !l.photo); NSString *words = plain || l.kind == KTQuote ? l.text : l.kind == KTCard ? l.title : KTKindName(l); KTItem *i = KTRow(words.length ? words : plain ? @"(내용 없음)" : KTKindName(l), [NSString stringWithFormat:@"%@ · %@%@", nameOf(s, l.who), stamp(l.at), l.unread && l.who != KTNotice ? [NSString stringWithFormat:@" · %ld", (long)l.unread] : @""]); i.open = ^{ return KTMakeLine(s, l); }; [a addObject:i]; }
    KTItem *more = act(@"메시지 추가", nil, ^(KTPage *p) { KTLine *l = [KTLine new], *last = s.lines.lastObject; l.who = last && last.who != KTMe ? KTMe : s.people.count ? 0 : KTMe; l.text = @""; l.at = last ? [last.at dateByAddingTimeInterval:60] : NSDate.date; [s.lines addObject:l]; KTSaveScenes(); [p.navigationController pushViewController:KTMakeLine(s, l) animated:YES]; });
    return a.count ? @[KTGroup(nil, a, nil), KTGroup(nil, @[more], nil)] : @[KTGroup(nil, @[more], @"채팅방 화면에서 직접 입력한 내용도 내 메시지로 추가됩니다.")]; }]; }
static KTPage *scenePage(KTScene *s) { return [KTPage title:@"대화 편집" build:^{
    KTItem *show = act(@"채팅방 화면 보기", s.people.count ? @"뒤로 가기 버튼을 누르면 이 화면으로 돌아옵니다" : @"먼저 인물을 추가해 주세요", ^(KTPage *p) { if (!s.people.count) return; UIViewController *v = KTMakeStage(s); v.modalPresentationStyle = UIModalPresentationFullScreen; [p presentViewController:v animated:YES completion:nil]; });
    NSMutableArray *who = [NSMutableArray array]; for (KTPerson *q in s.people) { KTItem *i = KTRow(q.name.length ? q.name : @"이름 없음", nil); i.open = ^{ return personPage(s, q); }; [who addObject:i]; }
    [who addObject:act(@"인물 추가", nil, ^(KTPage *p) { type(p, @"인물 추가", @"", @"이름을 입력하세요", UIKeyboardTypeDefault, ^(NSString *t) { if (!t.length) return; KTPerson *q = [KTPerson new]; q.name = t; [s.people addObject:q]; }); })];
    KTItem *lines = KTRow(@"메시지", nil); lines.value = ^{ return [NSString stringWithFormat:@"%lu개", (unsigned long)s.lines.count]; }; lines.open = ^{ return linesPage(s); };
    KTItem *name = row(@"채팅방 이름", ^{ return s.title.length ? s.title : @"인물 이름 사용"; }, ^(KTPage *p) { type(p, @"채팅방 이름", s.title, @"비워 두면 인물 이름이 표시됩니다", UIKeyboardTypeDefault, ^(NSString *t) { s.title = t; }); });
    KTItem *badge = row(@"뒤로 가기 버튼 옆 숫자", ^{ return s.badge ? @(s.badge).stringValue : @"없음"; }, ^(KTPage *p) { type(p, @"뒤로 가기 버튼 옆 숫자", s.badge ? @(s.badge).stringValue : @"", @"다른 채팅방의 안 읽은 메시지 수", UIKeyboardTypeNumberPad, ^(NSString *t) { s.badge = MAX(0, MIN(9999, t.integerValue)); }); });
    KTItem *back = row(@"배경", ^{ return backs()[MAX(0, MIN(4, s.back))]; }, ^(KTPage *p) { s.back = (s.back + 1) % 5; KTSaveScenes(); [p again]; });
    KTItem *copy = act(@"대화 복제", @"원본은 그대로 두고 복제한 대화를 수정할 수 있습니다", ^(KTPage *p) { NSMutableArray *a = KTScenes(); NSUInteger i = [a indexOfObjectIdenticalTo:s]; KTScene *n = s.again; if (n.title.length) n.title = [n.title stringByAppendingString:@" 2"]; [a insertObject:n atIndex:i == NSNotFound ? a.count : i + 1]; KTSaveScenes(); [p.navigationController popViewControllerAnimated:YES]; KTSay(@"복제했습니다"); });
    KTItem *crowd = row(@"참여 인원", ^{ return s.crowd ? [NSString stringWithFormat:@"%ld명", (long)s.crowd] : @"인물 수 사용"; }, ^(KTPage *p) { type(p, @"참여 인원", s.crowd ? @(s.crowd).stringValue : @"", @"비워 두면 인물 수로 계산합니다", UIKeyboardTypeNumberPad, ^(NSString *t) { s.crowd = MAX(0, MIN(99999, t.integerValue)); }); });
    KTItem *look = row(@"화면 모드", ^{ return @[@"시스템 설정 따르기", @"라이트 모드", @"다크 모드"][MAX(0, MIN(2, s.look))]; }, ^(KTPage *p) { s.look = (s.look + 1) % 3; KTSaveScenes(); [p again]; });
    return @[KTGroup(nil, @[show], nil), KTGroup(@"인물", who, nil), KTGroup(@"대화", @[lines], nil), KTGroup(@"스타일", @[name, crowd, badge, back, look], nil), KTGroup(nil, @[copy], nil), KTGroup(nil, @[drop(@"대화 삭제", @"이 가상 대화를 삭제하시겠습니까?", ^{ [KTScenes() removeObjectIdenticalTo:s]; })], nil)]; }]; }
static __weak KTPage *gList;
UIViewController *KTMakeScenes(void) { KTPage *page = [KTPage title:@"가상 대화" build:^{
    NSMutableArray *a = [NSMutableArray array]; for (KTScene *s in KTScenes()) { KTItem *i = KTRow(s.shown, [NSString stringWithFormat:@"인물 %lu명 · 메시지 %lu개", (unsigned long)s.people.count, (unsigned long)s.lines.count]); i.open = ^{ return scenePage(s); }; [a addObject:i]; }
    KTItem *more = act(@"새 대화 만들기", nil, ^(KTPage *p) { NSMutableArray *all = KTScenes(); if (all != gScenes) { KTSay(@"저장된 대화를 열 수 없습니다"); return; } KTScene *s = [KTScene new]; [all addObject:s]; KTSaveScenes(); [p.navigationController pushViewController:scenePage(s) animated:YES]; }); KTItem *real = KTRow(@"실제 채팅방에서 가져오기", @"최근 대화를 복제해 편집할 수 있는 가상 대화로 만듭니다"); real.needsSites = YES; real.open = ^{ return KTMakeCopy(^(KTScene *s) { NSMutableArray *all = KTScenes(); if (all != gScenes) { KTSay(@"저장된 대화를 열 수 없습니다"); return; } [all addObject:s]; KTSaveScenes(); UINavigationController *n = (id)gList.navigationController; if (gList) { [n popToViewController:gList animated:NO]; [n pushViewController:scenePage(s) animated:YES]; } }); };
    KTSection *add = KTGroup(nil, @[more, real], @"실제 채팅방에 영향을 주지 않으며, 트윅 백업에는 포함되지 않습니다.");
    return a.count ? @[KTGroup(nil, a, nil), add] : @[add]; }]; gList = page; return page; }
