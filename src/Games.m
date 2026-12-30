// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Mini games. The draws, the ladder, the wheel, the teams and the order are decided by the server: the page only sends who takes part. In the games of
// skill the page works out the score itself and sends the bare number, so there a chosen score can go out instead, when it is kept and when it is shared.
#import "Page.h"
#import <WebKit/WebKit.h>
static NSString *const kStore = @"gameScores";
static const struct { __unsafe_unretained NSString *key, *name; int most, digits; } kGames[] = {{@"circle", @"원·하트 그리기", 100, 1}, {@"absolute-color", @"절대색감", 1000, 0}, {@"perfect-pitch", @"절대음감", 1000, 0}};   // key: in the address of the request
enum { kCount = sizeof kGames / sizeof *kGames };
static BOOL fits(NSNumber *n, int i) { return [n isKindOfClass:NSNumber.class] && n.doubleValue >= 0 && n.doubleValue <= kGames[i].most; }
static NSString *text(NSNumber *n, int i) { NSString *s = [NSString stringWithFormat:@"%.*f", kGames[i].digits, n.doubleValue]; return [s hasSuffix:@".0"] ? [s substringToIndex:s.length - 2] : s; }   // as the page writes it
static NSNumber *chosen(int i) { NSDictionary *d = KTGet(kStore); NSNumber *n = [d isKindOfClass:NSDictionary.class] ? d[kGames[i].key] : nil; return fits(n, i) ? n : nil; }
static void choose(int i, NSNumber *n) { NSDictionary *was = KTGet(kStore); NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:[was isKindOfClass:NSDictionary.class] ? was : @{}]; d[kGames[i].key] = n; KTPut(kStore, d.count ? d : nil); }

// Runs in the page before its own code. The request is only changed where it is one of the three games, and goes out as it was if anything is unexpected.
// The number on the screen was worked out before, so it is brought in line, until the page writes something else there:
// a new round begins on the same screen. The body is changed as text: the page writes numbers that JavaScript would round.
static NSString *const kScript = @"(() => { if (!/^([a-z]+-)?mini-game\\.(devel\\.)?kakao\\.com$/.test(location.hostname)) return; const set = %@, send = window.fetch; let eyes;"
    "const paint = (was, now) => { if (eyes) eyes.disconnect(); if (was === now) return; const at = location.pathname, done = new Map(), find = t => { const m = /^\\s*(\\d+(?:\\.\\d+)?)\\s*(점|点)?\\s*$/.exec(t); return m && m[1] === was; };"
    " const fix = () => { let over = location.pathname !== at; for (const [n, t] of done) if (n.isConnected && n.data !== t && !find(n.data)) over = true; if (over) { eyes.disconnect(); return; } const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT); for (let n; n = w.nextNode();) if (find(n.data)) { n.data = n.data.replace(was, now); done.set(n, n.data); } };"
    " eyes = new MutationObserver(fix); fix(); eyes.observe(document.body, {childList: true, characterData: true, subtree: true}); };"
    "window.fetch = async function (q, o) { let r = q, seen; try { if (q instanceof Request && q.method === 'POST') { const u = new URL(q.url), g = u.host === location.host && /\\/(circle|absolute-color|perfect-pitch)\\/chats\\/\\d+(\\/share)?$/.exec(u.pathname), now = g && set[g[1]];"
    " if (now) { const b = await q.clone().text(), s = /\"score\":(\\d+(?:\\.\\d+)?)(?=[,}])/.exec(b); if (s) { r = new Request(q, {body: b.replace(s[0], '\"score\":' + now)}); if (!g[2]) seen = [s[1], now]; } } } } catch (e) { r = q; }"
    " const a = send.call(window, r, o); if (seen) paint(...seen); return a; }; })()";
static NSString *script(void) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (int i = 0; i < kCount; i++) if (chosen(i)) d[kGames[i].key] = text(chosen(i), i); if (!d.count) return nil;
    return [NSString stringWithFormat:kScript, [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:d options:0 error:nil] encoding:NSUTF8StringEncoding]];
}
static void (*o_add)(id, SEL, id, WKContentWorld *, NSString *);
static void n_add(WKUserContentController *self, SEL c, id handler, WKContentWorld *world, NSString *name) {
    o_add(self, c, handler, world, name); if (world != WKContentWorld.pageWorld || ![name isEqualToString:@"minigameInit"]) return;   // only the page of the mini games has this one; the app adds it to two worlds
    NSString *s = script(); KTLog(@"GAMES page, score set %d", s != nil); if (s) [self addUserScript:[[WKUserScript alloc] initWithSource:s injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
}

static void edit(KTPage *p, int i) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:kGames[i].name message:[NSString stringWithFormat:@"0~%d 사이의 점수를 입력하세요.", kGames[i].most] preferredStyle:UIAlertControllerStyleAlert]; __weak UIAlertController *w = a; __weak KTPage *wp = p;
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.keyboardType = kGames[i].digits ? UIKeyboardTypeDecimalPad : UIKeyboardTypeNumberPad; f.text = chosen(i) ? text(chosen(i), i) : nil; f.placeholder = @"점수"; f.clearButtonMode = UITextFieldViewModeWhileEditing; }];
    [a addAction:[UIAlertAction actionWithTitle:@"취소" style:UIAlertActionStyleCancel handler:nil]];
    if (chosen(i)) [a addAction:[UIAlertAction actionWithTitle:@"지정 해제" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { choose(i, nil); [wp again]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"저장" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *t = [w.textFields.firstObject.text stringByReplacingOccurrencesOfString:@"," withString:@"."]; NSScanner *s = [NSScanner scannerWithString:t ?: @""]; double v; if (![s scanDouble:&v] || !s.atEnd || !fits(@(v), i)) { KTSay([NSString stringWithFormat:@"0~%d 사이의 숫자를 입력해 주세요", kGames[i].most]); return; }
        double k = kGames[i].digits ? 10 : 1; choose(i, @(round(v * k) / k)); [wp again]; }]];
    [p presentViewController:a animated:YES completion:nil];
}
KTSection *KTGameScores(void) {
    NSMutableArray *a = [NSMutableArray array]; for (int i = 0; i < kCount; i++) { KTItem *r = KTRow(kGames[i].name, nil); r.value = ^{ return chosen(i) ? [text(chosen(i), i) stringByAppendingString:@"점"] : @"실제 점수"; }; r.tap = ^(KTPage *p) { edit(p, i); }; r.words = @"미니게임 결과 조작 지정"; [a addObject:r]; }
    return KTGroup(@"미니게임 점수", a, @"게임이 끝나면 지정한 점수가 저장되고 공유됩니다. 미니게임을 다시 열면 적용됩니다. 뽑기, 사다리, 돌림판처럼 서버에서 결과를 정하는 게임은 지정할 수 없습니다.");
}
void KTInstallGames(void) { KTLog(@"GAMES installed %d", KTHook("WKUserContentController", "addScriptMessageHandler:contentWorld:name:", (IMP)n_add, (void **)&o_add)); }
