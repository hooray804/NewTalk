// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "메시지 전송 차단", the ways around the input bar: a reply from a notification, a message forwarded or shared into the room, a retry. Every
// message leaves through LocoSession.writePacket(_:); patch.py asks there. A request that sends something into a locked room is not written. The app
// would wait for its answer for ever, and with it every message after it, so its task is cancelled the app's own way: it ends with an error at once.
#import "KT.h"
#import "Offsets.h"
#import <UserNotifications/UserNotifications.h>
#import <dlfcn.h>
static const char *const kSends[] = {"WRITE", "WRITEMEDIA", "FORWARD", "SWRITE", "POST", "MPOST", "SPOST", "SHIP", "MSHIP", "SSHIP"};
static int64_t numberAt(const uint8_t *p, size_t n, const char *a, const char *b, int64_t none, const uint8_t **where) {   // BSON: a number of the outermost document, under either name; where: its place, only when it has 8 bytes
    if (n < 5) return none; size_t i = 4;
    while (i < n && p[i]) {
        uint8_t t = p[i++]; const char *k = (const char *)p + i; while (i < n && p[i]) i++; if (i++ >= n) return none; size_t left = n - i, z; int32_t l = 0; if (left >= 4) memcpy(&l, p + i, 4);
        BOOL is = !strcmp(k, a) || (b && !strcmp(k, b));
        switch (t) {
            case 0x12: if (left < 8) return none; if (is) { int64_t v; memcpy(&v, p + i, 8); if (where) *where = p + i; return v; } z = 8; break;
            case 0x10: if (left < 4) return none; if (is) return l; z = 4; break;
            case 0x01: case 0x09: case 0x11: z = 8; break; case 0x02: case 0x0D: case 0x0E: z = 4 + (size_t)MAX(l, 0); break; case 0x03: case 0x04: z = (size_t)MAX(l, 4); break;
            case 0x05: z = 5 + (size_t)MAX(l, 0); break; case 0x07: z = 12; break; case 0x08: z = 1; break; case 0x0A: case 0xFF: case 0x7F: z = 0; break; case 0x13: z = 16; break; default: return none;
        }
        if (z > left) return none; i += z;
    }
    return none;
}
static int64_t numberIn(const uint8_t *p, size_t n, const char *a, const char *b, int64_t none) { return numberAt(p, n, a, b, none, NULL); }
static NSData *bodyOf(const uint8_t *p) {   // LocoPacket.body, a Data, at +0x30 (26.11.2)
    static void *(*bridge)(uint64_t, uint64_t) __attribute__((swiftcall)); static dispatch_once_t t; dispatch_once(&t, ^{ bridge = dlsym(RTLD_DEFAULT, "$s10Foundation4DataV19_bridgeToObjectiveCSo6NSDataCyF"); });
    return bridge ? CFBridgingRelease(bridge(*(const uint64_t *)(p + OFF_PACKET_BODY), *(const uint64_t *)(p + OFF_PACKET_BODY + 8))) : nil;
}
static void tellHeld(void) {   // any thread
    dispatch_async(dispatch_get_main_queue(), ^{
        static double last; double now = CFAbsoluteTimeGetCurrent(); if (now - last < 3) return; last = now;   // the app may try again by itself
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground) { KTSay(@"전송이 차단된 채팅방이므로 보내지 않았습니다"); return; }
        UNMutableNotificationContent *c = [UNMutableNotificationContent new]; c.title = @"전송이 차단되었습니다"; c.body = @"메시지 전송이 차단된 채팅방입니다. 채팅방의 읽음 버튼을 길게 눌러 차단을 해제할 수 있습니다.";
        [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:[UNNotificationRequest requestWithIdentifier:@"kt.held" content:c trigger:nil] withCompletionHandler:nil];
    });
}
// CarriageController.cancelRequest(withID:): takes the task out of the queue and calls its completion with an error. The controller is found from the
// session: session.client (weak) .carriageController, and it must be the one that has this session. All of it belongs to the main actor.
static void *part(void *o, const char *cls, const char *name) { Ivar i = class_getInstanceVariable(objc_getClass(cls), name); return o && i ? (char *)o + ivar_getOffset(i) : NULL; }
typedef void (*CancelFn)(uint32_t, __attribute__((swift_context)) void *self) __attribute__((swiftcall));
static void giveUp(void *session, uint32_t packet) {
    static void *(*load)(void *), (*keep)(void *); static void (*drop)(void *); static dispatch_once_t t; dispatch_once(&t, ^{ load = dlsym(RTLD_DEFAULT, "swift_weakLoadStrong"); keep = dlsym(RTLD_DEFAULT, "swift_retain"); drop = dlsym(RTLD_DEFAULT, "swift_release"); });
    if (!session || !load || !keep || !drop) return; keep(session);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 200 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{   // when the queue has noted it as being sent
        void *w = part(session, "_TtC9Messaging11LocoSession", "client"), *client = w ? load(w) : NULL, **c = part(client, "_TtC9Messaging10LocoClient", "carriageController"), **s = c ? part(*c, "_TtC9Messaging14LocoController", "session") : NULL; BOOL ok = s && *s == session;
        if (ok) ((CancelFn)((uintptr_t)KTAppHeader() + OFF_CANCEL_REQUEST))(packet, *c); KTLog(@"GATE request ended=%d", ok); if (client) drop(client); drop(session);
    });
}
static _Atomic uint32_t gHeld; NSUInteger KTHeldNow(void) { return gHeld; }   // since the app was started
static void held(void) { gHeld++; KTUse(@"b:send", 1); tellHeld(); }
int KTHoldPacket(const uint8_t *p, const char *name, void *session) {   // any thread. LocoPacket: header, then body (Data) at +0x30. 1 = do not write it (26.11.2)
    if (!KTLockedRooms().count) return 0; BOOL sends = NO; for (size_t i = 0; i < sizeof kSends / sizeof *kSends; i++) if (!strcmp(name, kSends[i])) sends = YES; if (!sends) return 0;
    @autoreleasepool {
        NSData *d = bodyOf(p); int64_t room = numberIn(d.bytes, d.length, "chatId", "c", 0); BOOL hold = KTNoSend(room); if (!room) KTLog(@"GATE no room in %s", name);
        if (hold) { KTLog(@"GATE held %s", name); held(); giveUp(session, *(const uint32_t *)(p + OFF_PACKET_ID)); } return hold;
    }
}
// "특정 메시지까지 읽음 보내기": a sync says with "cur" and "max" which messages this phone has, and the server takes that as read. Put the chosen message in their
// place, in the request itself, just before it is written. The app counts on nothing in it afterwards, only on the answer.
int KTLimitSync(const uint8_t *p, void *session, int64_t room, int64_t upTo) {
    @autoreleasepool {
        NSData *d = bodyOf(p); if (numberIn(d.bytes, d.length, "chatId", "c", 0) != room) return 0; static const char *const k[] = {"max", "cur"}; BOOL ok = YES;
        for (int i = 0; i < 2; i++) { const uint8_t *w = NULL; int64_t v = numberAt(d.bytes, d.length, k[i], NULL, 0, &w); if (w && v > upTo) memcpy((void *)w, &upTo, 8); else if (!w) ok = NO; }
        d = bodyOf(p); for (int i = 0; i < 2; i++) if (numberIn(d.bytes, d.length, k[i], NULL, INT64_MAX) > upTo) ok = NO;   // read it again: is it really in the request?
        KTLog(@"GATE sync limited=%d", ok); if (!ok) giveUp(session, *(const uint32_t *)(p + OFF_PACKET_ID)); return ok ? 1 : 2;
    }
}
// A reply typed into a notification: stop it before the app makes a message of it.
static BOOL names(id o, int64_t room, int depth) {
    if (depth > 6) return NO; if ([o isKindOfClass:NSNumber.class]) return [o longLongValue] == room; if ([o isKindOfClass:NSString.class]) return [o containsString:@(room).stringValue];
    if ([o isKindOfClass:NSDictionary.class]) { for (id k in o) if (names(o[k], room, depth + 1)) return YES; } else if ([o isKindOfClass:NSArray.class]) for (id x in o) if (names(x, room, depth + 1)) return YES;
    return NO;
}
BOOL KTHoldReply(NSDictionary *info, NSString *thread) { for (NSNumber *r in KTLockedRooms()) if (names(info, r.longLongValue, 0) || [thread containsString:r.stringValue]) return YES; return NO; }
static void (*o_response)(id, SEL, id, UNNotificationResponse *, void (^)(void));
static void n_response(id s, SEL c, id center, UNNotificationResponse *r, void (^done)(void)) {
    UNNotificationContent *k = r.notification.request.content;
    if ([r isKindOfClass:UNTextInputNotificationResponse.class] && KTHoldReply(k.userInfo, k.threadIdentifier)) { KTLog(@"GATE held a reply from a notification"); held(); if (done) done(); return; }
    o_response(s, c, center, r, done);
}
void KTInstallGate(void) { KTLog(@"GATE installed %d/1", KTHook("_TtC9KakaoTalk15TalkAppDelegate", "userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:", (IMP)n_response, (void **)&o_response)); }
