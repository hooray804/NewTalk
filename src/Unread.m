// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Unread numbers in the list of rooms: the real number instead of "300+", and, only when asked, rooms that stay unread here too while reads are hidden.
#import "KT.h"
#import "Offsets.h"
#import <CoreData/CoreData.h>
static int64_t num(id o, const char *s) { return ((int64_t (*)(id, SEL))objc_msgSend)(o, sel_registerName(s)); }
enum { kCap = 300 };   // the app also stores no more than this
static NSString *(*o_text)(id, SEL);
static NSString *n_text(id c, SEL s) {
    NSString *t = o_text(c, s); if (!KTOn(KTFullCount) || ![t hasSuffix:@"+"]) return t;
    int64_t n = num(c, "unreadCount"); return n > kCap ? [NSString stringWithFormat:@"%lld", n] : t;   // exactly 300 may have been cut off before
}
// Where the app says "seen" because a room was looked at. The last one before kMine is Siri reading messages out. Reads on another device, "mark as read" in the list and the server's own numbers come from elsewhere.
static const struct { uint32_t from, to; } kSeen[] = {OFF_SEEN, OFF_SEEN_SENDING};
enum { kMine = 7 };   // from here on: my own message went out. That is a read only when it was sent as one, see going() in SendRead.m
static BOOL bySeeing(id c, void *back) {
    if (!KTOn(KTKeepUnread) || !KTSitesReady()) return NO;
    uintptr_t a = (uintptr_t)back - (uintptr_t)KTAppHeader(); size_t n = KTOn(KTReactRead) ? kMine : sizeof kSeen / sizeof *kSeen;
    for (size_t i = 0; i < n; i++) if (a > kSeen[i].from && a <= kSeen[i].to) return KTHides(KTIDOf(c));
    return NO;
}
static BOOL memo(id c) { return ((BOOL (*)(id, SEL))objc_msgSend)(c, sel_registerName("isMemoChat")); }   // the room with oneself has nobody to hide from
static void (*o_count)(id, SEL, int64_t), (*o_last)(id, SEL, int64_t);
static void setCount(id c, SEL s, int64_t n) {
    o_count(c, s, n); if (n <= kCap || !KTOn(KTFullCount)) return;
    ((void (*)(id, SEL, int64_t))objc_msgSend)(c, sel_registerName("setUnreadCount:"), MIN(n, INT16_MAX)); KTLog(@"UNREAD more than the cap stored");   // a 16 bit field
}
// The app takes a sync as "read to the end". After one that went only up to a chosen message, hold it to that until the answer is through.
static _Atomic int64_t gLimitRoom, gLimit; static _Atomic double gLimitTill;
void KTLimitRead(int64_t room, int64_t upTo) { if (!upTo && room != gLimitRoom) return; gLimitRoom = upTo ? room : 0; gLimit = upTo; gLimitTill = CFAbsoluteTimeGetCurrent() + 30; }
static BOOL held(id c) { return gLimitRoom && CFAbsoluteTimeGetCurrent() < gLimitTill && KTIDOf(c) == gLimitRoom; }
static _Thread_local BOOL gClearing;   // KTReadUpTo is at work
static BOOL limited(id c) { return KTOn(KTKeepUnread) && !gClearing && held(c); }
// "Seen" is what the app compares to know whether there is something to report. Left at the end, reading the rest later would send nothing.
static void (*o_seen)(id, SEL, int64_t);
static void n_seen(id c, SEL s, int64_t n) { o_seen(c, s, n > gLimit && held(c) ? gLimit : n); }
static void n_count(id c, SEL s, int64_t n) { if (n < num(c, "unreadCount") && limited(c)) return; if (bySeeing(c, __builtin_return_address(0)) && n < num(c, "unreadCount") && !memo(c)) { KTLog(@"UNREAD kept count"); return; } setCount(c, s, n); }
// Open chats have a method of their own around that one, so there the caller is only seen here.
static void (*o_open)(id, SEL, int64_t);
static void n_open(id c, SEL s, int64_t n) { if (n < num(c, "unreadCount") && (limited(c) || bySeeing(c, __builtin_return_address(0)))) { KTLog(@"UNREAD kept count, open chat"); return; } o_open(c, s, n); }
static void n_last(id c, SEL s, int64_t n) { if (n > gLimit && limited(c)) return; if (bySeeing(c, __builtin_return_address(0)) && n > num(c, "lastReadMessageID") && !memo(c)) { KTLog(@"UNREAD kept place"); return; } o_last(c, s, n); }
// The numbers beside the messages in a room. The app gives somebody else's message in a one-to-one room no number at all, and in other rooms it adds
// me only when told to. patch.py has it count there as well, and asks here with the room and the author: x0 = up to where I have read, x1 = count me (0 = as the app does).
typedef struct { int64_t last, me; } Seen;
static Seen seen(void *chat, int64_t author) {
    id c = (__bridge id)chat; if (!KTHides(KTIDOf(c))) return (Seen){num(c, "lastReadMessageID"), 0};
    return (Seen){KTIsMe(author) != 0 || memo(c) ? INT64_MAX : num(c, "lastReadMessageID"), 1}; }   // any thread, the one the room belongs to
BOOL KTStillUnread(id c, int64_t log, int64_t author) { return KTOn(KTKeepUnread) && KTHides(KTIDOf(c)) && KTSitesReady() && KTIsMe(author) == 0 && !memo(c) && num(c, "lastReadMessageID") < log; }
void KTReadUpTo(id chat, int64_t last, int64_t count) {   // the read has really been sent, so show it here as well; what came after it stays unread
    if (!KTOn(KTKeepUnread) || !o_count || !o_last || ![chat isKindOfClass:objc_getClass("Chat")]) return;
    SEL u = sel_registerName("updateUnreadCount:"); int64_t left = MAX(0, num(chat, "unreadCount") - count); if (o_open && [chat isKindOfClass:objc_getClass("OpenChat")]) { gClearing = YES; o_open(chat, u, left); gClearing = NO; } else setCount(chat, u, left);
    if (last > num(chat, "lastReadMessageID")) o_last(chat, sel_registerName("setLastReadMessageID:"), last);
    NSManagedObjectContext *x = ((NSManagedObject *)chat).managedObjectContext; NSError *e = nil; BOOL ok = !x.hasChanges || [x save:&e]; KTLog(@"UNREAD cleared saved=%d", ok); KTRecount();
}
void KTSettle(id chat) {   // read to the end, and still a number: whatever left it there, it is wrong
    if ([chat isKindOfClass:objc_getClass("Chat")] && num(chat, "unreadCount") > 0 && num(chat, "lastMessageID") > 0 && num(chat, "lastReadMessageID") >= num(chat, "lastMessageID")) { KTLog(@"UNREAD number without messages"); KTReadUpTo(chat, 0, num(chat, "unreadCount")); }
}
void KTNowRead(id chat) { if ([chat isKindOfClass:objc_getClass("Chat")]) KTReadUpTo(chat, num(chat, "lastMessageID"), num(chat, "unreadCount")); }
static int countOpen(void *chat) { return KTHides(KTIDOf((__bridge id)chat)); }   // 1 = as if the room were not on screen, or like other rooms
void KTInstallUnread(void) {
    KTSetCallback(KTSiteOpenRoom, (void *)countOpen); KTSetCallback(KTSiteOneToOne, (void *)countOpen);
    KTSetCallback(KTSiteMyCount, (void *)seen);
    int ok = KTHook("Chat", "displayUnreadCount", (IMP)n_text, (void **)&o_text) + KTHook("Chat", "setLastSeenMessageID:", (IMP)n_seen, (void **)&o_seen) + KTHook("Chat", "updateUnreadCount:", (IMP)n_count, (void **)&o_count) + KTHook("Chat", "setLastReadMessageID:", (IMP)n_last, (void **)&o_last) + KTHook("OpenChat", "updateUnreadCount:", (IMP)n_open, (void **)&o_open);
    KTLog(@"UNREAD installed %d/5", ok);
}
