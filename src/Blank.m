// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Messages made of spaces and line breaks only. The app takes such a text for an empty one: no send button shows and nothing goes out. The server takes the
// blanks off both ends of a text, so that an empty bubble would arrive. Hence: the text field says that it has something in it, and at the moment of sending
// the blanks get a character without any width (U+200C) at both ends, which is no blank to either of them.
#import "KT.h"
#import "Offsets.h"
#import <dlfcn.h>
#define INPUT "_TtC9KakaoTalk19ChatInputController"
#define PLUS "_TtC9KakaoTalk25PlusFriendInputController"   // channels: a button method of its own
#define FIELD "_TtC9KakaoTalk17ChatInputTextView"
static NSString *const kEdge = @"\u200c";
NSCharacterSet *KTBlanks(void) { static NSCharacterSet *s; static dispatch_once_t t; dispatch_once(&t, ^{ NSMutableCharacterSet *m = [NSMutableCharacterSet whitespaceAndNewlineCharacterSet]; [m addCharactersInString:kEdge]; s = [m copy]; }); return s; }
static BOOL blank(NSString *t) { return t.length && ![t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length; }
typedef bool (*HasFn)(__attribute__((swift_context)) void *self) __attribute__((swiftcall));
static HasFn o_has;   // BaseTextView.hasContents
static __attribute__((swiftcall)) bool n_has(__attribute__((swift_context)) void *self) { return o_has(self) || (KTOn(KTBlank) && ((__bridge UITextView *)self).text.length > 0); }
static UITextView *fieldIn(UIView *v) { if ([v isKindOfClass:objc_getClass(FIELD)]) return (id)v; for (UIView *s in v.subviews) { UITextView *f = fieldIn(s); if (f) return f; } return nil; }
static void put(UITextView *f, NSAttributedString *t) { f.attributedText = t; id<UITextViewDelegate> d = f.delegate; if ([d respondsToSelector:@selector(textViewDidChange:)]) [d textViewDidChange:f]; }
static void bare(UITextView *f) {
    NSMutableAttributedString *t = [f.attributedText mutableCopy]; NSRange at = f.selectedRange; BOOL had = NO; for (NSRange r; (r = [t.string rangeOfString:kEdge options:NSBackwardsSearch | NSLiteralSearch]).length; had = YES) { [t deleteCharactersInRange:r]; if (r.location < at.location) at.location--; else if (r.location < NSMaxRange(at)) at.length--; }
    if (had) { put(f, t); f.selectedRange = at; }
}
static BOOL alone(id self) { return KTSitesReady() && (((HasFn)((uintptr_t)KTAppHeader() + OFF_NO_EMOTICON))((__bridge void *)self) & 1); }   // an emoticon goes out by itself: nothing may be added to it
static void around(id self, void (^send)(void)) {
    Ivar i = KTOn(KTBlank) ? class_getInstanceVariable(objc_getClass(INPUT), "inputBaseContainerView") : NULL; UIView *bar = i ? object_getIvar(self, i) : nil; UITextView *f = [bar isKindOfClass:UIView.class] ? fieldIn(bar) : nil; if (!blank(f.text) || !alone(self)) { send(); return; }
    NSAttributedString *was = [f.attributedText copy]; NSMutableAttributedString *t = [was mutableCopy]; NSAttributedString *edge = [[NSAttributedString alloc] initWithString:kEdge attributes:[was attributesAtIndex:0 effectiveRange:NULL]]; [t insertAttributedString:edge atIndex:0]; [t appendAttributedString:edge];
    put(f, t); send(); KTLog(@"BLANK sending");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ bare(f); });   // still there, so it was not sent after all: as it was typed, with whatever was added since
}
static void (*o_send)(id, SEL, id, id), (*o_plus)(id, SEL, id, id), (*o_key)(id, SEL);
static void n_send(id self, SEL c, id bar, id button) { around(self, ^{ o_send(self, c, bar, button); }); }
static void n_plus(id self, SEL c, id bar, id button) { around(self, ^{ o_plus(self, c, bar, button); }); }
static void n_key(id self, SEL c) { around(self, ^{ o_key(self, c); }); }
void KTInstallBlank(void) {
    int n = KTHook(INPUT, "inputBarView:didTouchSendButton:", (IMP)n_send, (void **)&o_send) + KTHook(PLUS, "inputBarView:didTouchSendButton:", (IMP)n_plus, (void **)&o_plus) + KTHook(INPUT, "inputBarViewDidInputSendKeyCommand", (IMP)n_key, (void **)&o_key);
    // The entry in the class's own table of methods, only if it is the one expected.
    Class c = objc_getClass(FIELD); void **at = c ? (void **)((char *)(__bridge void *)c + OFF_INPUT_HAS_CONTENTS) : NULL, *want = dlsym(RTLD_DEFAULT, "$s14TalkSharedBase0C8TextViewC11hasContentsSbvg");
    BOOL ok = KTSitesReady() && at && want && *at == want; if (ok) { o_has = (HasFn)want; *at = (void *)n_has; } KTLog(@"BLANK installed %d/3 field=%d", n, ok);
}
