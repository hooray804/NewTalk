// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// "읽은 시각 기록": the server tells the app how far each member of a room has read, at the moment they read while the app is connected (also in the
// background, when it is kept awake). Written down here, on this phone only: room, member, message number, time. No names, no text.
#import "KT.h"
#import "Offsets.h"
#import <CoreData/CoreData.h>
#import <sqlite3.h>
#import <dlfcn.h>
#import <sys/clonefile.h>
#import <sys/time.h>
static sqlite3 *gDB; static dispatch_queue_t gQ; static NSMutableDictionary<NSNumber *, NSMutableDictionary<NSNumber *, NSNumber *> *> *gKnown;   // on gQ
static BOOL gNew;   // on gQ; while the file that replaces the other is being made
static NSString *place(BOOL new) { return [KTFolder() stringByAppendingPathComponent:new ? @"reads.db.new" : @"reads.db"]; }
static NSString *file(void) { return place(gNew); }   // on gQ
static id get(id o, const char *s) { return ((id (*)(id, SEL))objc_msgSend)(o, sel_registerName(s)); }
static BOOL yes(id o, const char *s) { return ((BOOL (*)(id, SEL))objc_msgSend)(o, sel_registerName(s)); }
// The same calls in two libraries: the system's SQLite, and the SQLCipher that comes with the app, for the encrypted file.
#define ALL(X) X(open_v2) X(busy_timeout) X(exec) X(errcode) X(close) X(prepare_v2) X(bind_int64) X(bind_int) X(bind_double) X(step) X(finalize) X(reset) X(column_int64) X(column_int) X(column_double) X(total_changes) X(changes)
#define X(n) __typeof__(&sqlite3_##n) n;
static struct { ALL(X) } Q;
#undef X
static BOOL pick(BOOL cipher) {
    if (!cipher) {
#define X(n) Q.n = sqlite3_##n;
        ALL(X)
#undef X
        return YES;
    }
    void *h = dlopen([NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"SQLCipher.framework/SQLCipher"].fileSystemRepresentation, RTLD_LAZY); BOOL ok = h != NULL;
#define X(n) Q.n = h ? (__typeof__(&sqlite3_##n))dlsym(h, "sqlite3_" #n) : NULL; ok = ok && Q.n;
    ALL(X)
#undef X
    return ok;
}
static _Atomic int64_t gCount = -1;   // changed on gQ; -1 = to be counted. The settings ask every second
static BOOL gSick;   // on gQ; a damaged place was met. After that the app's SQLCipher refuses everything until the file is opened anew
static int step(sqlite3_stmt *s) { int c = Q.step(s) & 0xff; if (c == SQLITE_CORRUPT || c == SQLITE_NOTADB) gSick = YES; return c; }
static BOOL soon(double s, dispatch_block_t f) { dispatch_block_t b = dispatch_block_create(0, f); dispatch_async(gQ, b); if (!dispatch_block_wait(b, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)))) return YES; dispatch_block_cancel(b); return NO; }   // main thread, which must not wait long. NO = f may still be running
typedef struct { int64_t room, user, log; double at; int64_t live; } Row;   // 40 bytes each in a backup
static void mend(void);
static int enter(void) {   // on gQ; opens the file, or makes it
    char head[16] = {0}; FILE *f = fopen(file().fileSystemRepresentation, "rb"); size_t n = f ? fread(head, 1, 16, f) : 0; if (f) fclose(f);
    BOOL cipher = n == 16 ? memcmp(head, "SQLite format 3", 16) != 0 : KTEncrypting(); NSString *key = cipher ? KTVaultKeyForReads() : nil; if (cipher && !key) return KTEncrypting() ? SQLITE_AUTH : SQLITE_NOTADB;   // not before the first unlock
    if (!pick(cipher)) return SQLITE_ERROR; int c = Q.open_v2(file().fileSystemRepresentation, &gDB, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | (cipher ? 0 : SQLITE_OPEN_FILEPROTECTION_COMPLETEUNTILFIRSTUSERAUTHENTICATION), NULL);
    if (c == SQLITE_OK) {
        Q.busy_timeout(gDB, 2000); if (cipher) Q.exec(gDB, [NSString stringWithFormat:@"PRAGMA key = \"x'%@'\"", key].UTF8String, NULL, NULL, NULL);
        c = Q.exec(gDB, "PRAGMA auto_vacuum=INCREMENTAL; PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA journal_size_limit=1048576; CREATE TABLE IF NOT EXISTS reads(room INTEGER, user INTEGER, log INTEGER, at REAL, live INTEGER, PRIMARY KEY(room, user, log)) WITHOUT ROWID", NULL, NULL, NULL); if (c == SQLITE_OK) return c;
    }
    static BOOL once; if (!once) { once = YES; KTLog(@"READS cannot open cipher=%d code=%d", cipher, c); } Q.close(gDB); gDB = NULL; return c & 0xff;
}
static BOOL ready(void) {   // on gQ, with no statement open
    if (gSick) mend(); if (gDB) return YES; int c = enter(); if (c != SQLITE_CORRUPT && c != SQLITE_NOTADB) return c == SQLITE_OK; mend(); return gDB || enter() == SQLITE_OK;
}
static NSMutableDictionary *known(int64_t room) {   // member -> how far
    NSMutableDictionary *d = gKnown[@(room)]; if (d) return d; d = [NSMutableDictionary dictionary]; sqlite3_stmt *s = NULL;
    if (Q.prepare_v2(gDB, "SELECT user, max(log) FROM reads WHERE room = ? GROUP BY user", -1, &s, NULL) == SQLITE_OK) { Q.bind_int64(s, 1, room); while (step(s) == SQLITE_ROW) d[@(Q.column_int64(s, 0))] = @(Q.column_int64(s, 1)); }
    Q.finalize(s); return gKnown[@(room)] = d;
}
// How long the times are kept. Of what is older, the furthest message of each member stays, without its time and with live = 2: everything up to there was read
// at a time no longer known. Without it, the next newer time would be given for those messages.
static NSString *const kDays = @"readDays"; static double gPruned;   // on gQ
int KTReadDays(void) { id n = KTGet(kDays); return [n isKindOfClass:NSNumber.class] ? MAX(0, [n intValue]) : 0; }   // 0 = for ever
static void prune(int64_t after, double before) {   // on gQ, a room at a time, so that nobody waits long
    if (!ready()) return; sqlite3_stmt *s = NULL; int64_t room = 0; if (Q.prepare_v2(gDB, "SELECT min(room) FROM reads WHERE room > ?", -1, &s, NULL) == SQLITE_OK) { Q.bind_int64(s, 1, after); if (step(s) == SQLITE_ROW) room = Q.column_int64(s, 0); } Q.finalize(s); s = NULL;
    if (room <= after) { Q.exec(gDB, "PRAGMA incremental_vacuum", NULL, NULL, NULL); return; }
    NSMutableArray<NSArray<NSNumber *> *> *a = [NSMutableArray array]; if (Q.prepare_v2(gDB, "SELECT user, max(log) FROM reads WHERE room = ? AND at < ? GROUP BY user HAVING count(*) > 1 OR max(live) < 2", -1, &s, NULL) == SQLITE_OK) { Q.bind_int64(s, 1, room); Q.bind_double(s, 2, before); while (step(s) == SQLITE_ROW) [a addObject:@[@(Q.column_int64(s, 0)), @(Q.column_int64(s, 1))]]; } Q.finalize(s);
    if (a.count) {
        Q.exec(gDB, "BEGIN", NULL, NULL, NULL); for (NSString *q in @[@"DELETE FROM reads WHERE room = ? AND user = ? AND log < ?", @"UPDATE reads SET at = 1, live = 2 WHERE room = ? AND user = ? AND log = ?"]) { s = NULL; if (Q.prepare_v2(gDB, q.UTF8String, -1, &s, NULL) == SQLITE_OK) for (NSArray<NSNumber *> *u in a) { Q.bind_int64(s, 1, room); Q.bind_int64(s, 2, u[0].longLongValue); Q.bind_int64(s, 3, u[1].longLongValue); step(s); Q.reset(s); } Q.finalize(s); }
        if (Q.exec(gDB, "COMMIT", NULL, NULL, NULL) != SQLITE_OK) Q.exec(gDB, "ROLLBACK", NULL, NULL, NULL); gCount = -1;
    }
    dispatch_async(gQ, ^{ prune(room, before); });
}
static void tidy(BOOL now) { double t = NSDate.date.timeIntervalSince1970; int d = KTReadDays(); if (!d || (!now && fabs(t - gPruned) < 86400) || !ready()) return; gPruned = t; KTLog(@"READS older than %d days go", d); prune(0, t - d * 86400.0); }   // on gQ
void KTSetReadDays(int d) { KTPut(kDays, @(d)); dispatch_async(gQ, ^{ tidy(YES); }); }
static int put(int64_t room, NSArray<NSNumber *> *ids, NSArray<NSNumber *> *marks, double at, BOOL live) {   // on gQ
    if (!ready()) return 0;
    NSMutableDictionary *k = known(room); sqlite3_stmt *s = NULL; int n = 0;
    for (NSUInteger i = 0; i < ids.count; i++) {
        int64_t m = [marks[i] longLongValue]; if (m <= 0 || m <= [k[ids[i]] longLongValue] || KTIsMe([ids[i] longLongValue]) == 1) continue;
        if (!s) { if (Q.prepare_v2(gDB, "INSERT OR IGNORE INTO reads VALUES(?, ?, ?, ?, ?)", -1, &s, NULL) != SQLITE_OK) break; Q.exec(gDB, "BEGIN", NULL, NULL, NULL); }
        Q.bind_int64(s, 1, room); Q.bind_int64(s, 2, [ids[i] longLongValue]); Q.bind_int64(s, 3, m); Q.bind_double(s, 4, at); Q.bind_int(s, 5, live);
        if (step(s) == SQLITE_DONE) { k[ids[i]] = @(m); n++; if (gCount >= 0) gCount += Q.changes(gDB); } Q.reset(s);
    }
    if (s) { Q.finalize(s); Q.exec(gDB, "COMMIT", NULL, NULL, NULL); } tidy(NO); return n;
}
static void (*o_marks)(id, SEL, NSArray *);
static void n_marks(id c, SEL sel, NSArray *marks) {   // any thread, the one the room belongs to
    uintptr_t from = (uintptr_t)__builtin_return_address(0) - (uintptr_t)KTAppHeader(); NSArray *was = KTOn(KTReadTimes) ? [get(c, "readMarks") copy] : nil; o_marks(c, sel, marks);
    if (!KTOn(KTReadTimes) || !marks.count || yes(c, "isMemoChat") || yes(c, "isPlusChat")) return;
    int64_t room = KTIDOf(c); if (room <= 0) return; double at = NSDate.date.timeIntervalSince1970;
    BOOL live = KTSitesReady() && from > OFF_READ_NOW_FROM && from <= OFF_READ_NOW_TO;   // handle(decunreadResponses:): somebody read just now. Everything else brings older news
    if (!live) {   // and may bring other members too, which the app sets after the marks: look once it is through with the room
        NSManagedObject *o = c; NSManagedObjectContext *x = o.managedObjectContext; if (x.concurrencyType == NSPrivateQueueConcurrencyType || x.concurrencyType == NSMainQueueConcurrencyType) [x performBlock:^{
            if (o.isDeleted || !o.managedObjectContext) return; NSArray *ids = [get(o, "activeMemberIDs") copy], *m = [get(o, "readMarks") copy]; if (!m.count || ids.count != m.count) return;
            dispatch_async(gQ, ^{ int n = put(room, ids, m, at, NO); if (n) KTLog(@"READS live=0 new=%d of %lu", n, (unsigned long)ids.count); }); }];
        return;
    }
    NSArray *ids = [get(c, "activeMemberIDs") copy], *m = marks.copy; if (ids.count != m.count) return;   // the list is being changed; the next one fits again
    dispatch_async(gQ, ^{ if (was.count == ids.count) put(room, ids, was, at, NO);   // had read that far some time before, so the new time is not about those messages
        int n = put(room, ids, m, at, YES); if (n) KTLog(@"READS live=1 new=%d of %lu", n, (unsigned long)ids.count); });
}
NSDictionary<NSNumber *, NSArray<NSNumber *> *> *KTReadAt(int64_t room, NSArray<NSNumber *> *users, int64_t log) {   // member -> [time, seen as it happened]: the first time they were known to have read this far
    NSMutableDictionary *o = [NSMutableDictionary dictionary]; if (!gQ) return o;
    BOOL all = soon(1, ^{
        sqlite3_stmt *s = NULL; if (!ready() || Q.prepare_v2(gDB, "SELECT at, live FROM reads WHERE room = ? AND user = ? AND log >= ? ORDER BY log LIMIT 1", -1, &s, NULL) != SQLITE_OK) return;
        for (NSNumber *u in users) { Q.bind_int64(s, 1, room); Q.bind_int64(s, 2, u.longLongValue); Q.bind_int64(s, 3, log); if (step(s) == SQLITE_ROW && Q.column_int(s, 1) != 2) o[u] = @[@(Q.column_double(s, 0)), @(Q.column_int(s, 1))]; Q.reset(s); }
        Q.finalize(s);
    }); return all ? o : @{};
}
int64_t KTReadCount(void) {   // main thread; while gQ is busy the number of before
    static int64_t last; if (gCount < 0) soon(0.2, ^{ sqlite3_stmt *s = NULL; if (gCount >= 0 || !ready()) return; if (Q.prepare_v2(gDB, "SELECT count(*) FROM reads", -1, &s, NULL) == SQLITE_OK && step(s) == SQLITE_ROW) gCount = Q.column_int64(s, 0); Q.finalize(s); });
    int64_t n = gCount; return n < 0 ? last : (last = n);
}
int64_t KTReadSize(void) { int64_t n = 0; for (NSString *x in @[@"", @"-wal", @"-shm"]) n += (int64_t)[NSFileManager.defaultManager attributesOfItemAtPath:[place(NO) stringByAppendingString:x] error:nil].fileSize; return n; }
static int some(NSMutableData *d, int most) {   // on gQ; adds the next rows after the last one in d; -1 = failed
    Row r = {INT64_MIN, 0, 0, 0, 0}; if (d.length) [d getBytes:&r range:NSMakeRange(d.length - sizeof r, sizeof r)]; sqlite3_stmt *s = NULL; int c, n = 0;
    if (!ready() || Q.prepare_v2(gDB, "SELECT room, user, log, at, live FROM reads WHERE (room, user, log) > (?, ?, ?) ORDER BY room, user, log LIMIT ?", -1, &s, NULL) != SQLITE_OK) return -1; Q.bind_int64(s, 1, r.room); Q.bind_int64(s, 2, r.user); Q.bind_int64(s, 3, r.log); Q.bind_int(s, 4, most);
    while ((c = step(s)) == SQLITE_ROW) { r = (Row){Q.column_int64(s, 0), Q.column_int64(s, 1), Q.column_int64(s, 2), Q.column_double(s, 3), Q.column_int(s, 4)}; [d appendBytes:&r length:sizeof r]; n++; } Q.finalize(s); return c == SQLITE_DONE ? n : -1;
}
static NSData *out(void) { for (int i = 0; i < 2; i++) { NSMutableData *d = [NSMutableData data]; if (some(d, INT_MAX) >= 0) return d; if (!gSick) break; } return nil; }   // on gQ; nil = could not be read. Damaged, it is mended and read again
static int64_t in(NSData *d) {   // on gQ; adds what is not here yet, all of it or nothing; -1 = failed
    sqlite3_stmt *s = NULL; if (!ready() || Q.prepare_v2(gDB, "INSERT OR IGNORE INTO reads VALUES(?, ?, ?, ?, ?)", -1, &s, NULL) != SQLITE_OK) return -1;
    BOOL ok = Q.exec(gDB, "BEGIN", NULL, NULL, NULL) == SQLITE_OK; const uint8_t *p = d.bytes; int64_t before = Q.total_changes(gDB);
    for (NSUInteger i = 0; ok && i + sizeof(Row) <= d.length; i += sizeof(Row)) { Row r; memcpy(&r, p + i, sizeof r); if (r.room <= 0 || r.log <= 0 || !(r.at > 0 && r.at < 1e11)) continue; Q.bind_int64(s, 1, r.room); Q.bind_int64(s, 2, r.user); Q.bind_int64(s, 3, r.log); Q.bind_double(s, 4, r.at); Q.bind_int(s, 5, r.live == 2 ? 2 : r.live != 0); ok = step(s) == SQLITE_DONE; Q.reset(s); }
    int64_t n = Q.total_changes(gDB) - before; Q.finalize(s); if (!ok || Q.exec(gDB, "COMMIT", NULL, NULL, NULL) != SQLITE_OK) { Q.exec(gDB, "ROLLBACK", NULL, NULL, NULL); n = -1; } if (gNew) return n; [gKnown removeAllObjects]; if (n > 0 && gCount >= 0) gCount += n; return n;
}
// In parts for a backup, so that whoever asks meanwhile is not kept waiting.
NSData *KTReadsOut(void) {   // nil = cannot be read now
    for (int i = 0; i < 2; i++) { NSMutableData *d = [NSMutableData data]; __block int n; __block BOOL sick; do dispatch_sync(gQ, ^{ n = some(d, 20000); sick = gSick; }); while (n == 20000); if (n >= 0) return d; if (!sick) break; } return nil;
}
int64_t KTReadsIn(NSData *d) {
    __block int64_t n = 0; NSUInteger most = 5000 * sizeof(Row); for (NSUInteger i = 0; i < d.length; i += most) @autoreleasepool { NSData *x = [d subdataWithRange:NSMakeRange(i, MIN(most, d.length - i))]; __block int64_t m; dispatch_sync(gQ, ^{ m = in(x); }); if (m < 0) return -1; n += m; } return n;
}
static BOOL shut(void) {   // on gQ; closes with everything in the one file, so that it can be moved or replaced alone. NO = something is still beside it
    if (gDB) { Q.exec(gDB, "PRAGMA journal_mode=DELETE", NULL, NULL, NULL); Q.close(gDB); gDB = NULL; }
    for (NSString *x in @[@"-wal", @"-journal"]) if ([NSFileManager.defaultManager attributesOfItemAtPath:[file() stringByAppendingString:x] error:nil].fileSize) return NO; return YES;
}
static void wipe(void) { for (NSString *x in @[@"", @"-wal", @"-shm", @"-journal"]) unlink([file() stringByAppendingString:x].fileSystemRepresentation); }   // on gQ, closed
static BOOL replace(NSData *d, int64_t *got) {   // on gQ, the old one closed. The new one is made beside it and takes its place in one step, so the app may be closed at any moment
    NSString *f = file(); gNew = YES; wipe(); int64_t n = in(d); BOOL ok = n >= 0 && out().length == n * sizeof(Row); ok = shut() && ok; if (got) *got = n;
    if (ok) { for (NSString *x in @[@"-wal", @"-shm", @"-journal"]) unlink([f stringByAppendingString:x].fileSystemRepresentation); ok = !rename(file().fileSystemRepresentation, f.fileSystemRepresentation); } if (!ok) wipe(); gNew = NO; gCount = -1; [gKnown removeAllObjects]; return ok;
}
BOOL KTReadsConvert(void) { __block BOOL ok = NO; dispatch_sync(gQ, ^{ NSData *d = out(); if (d && shut()) ok = replace(d, NULL); }); return ok; }   // into a file of the kind KTEncrypting() asks for

// Damage. A plain file is read page by page, past SQLite, so that one bad place takes nothing else with it. An encrypted one can only be read through SQLCipher:
// from the front and from the end, as far as that goes.
static int64_t number(const uint8_t *p, int w) { int64_t v = w && *p & 0x80 ? -1 : 0; while (w--) v = (int64_t)((uint64_t)v << 8 | *p++); return v; }
static int leaf(const uint8_t *g, Row *o) {   // the rows of one page of 4096 bytes, at most 512; 0 when it is any other page
    if (*g != 10 && *g != 2) return 0; int lead = *g == 2 ? 12 : 8, cells = g[3] << 8 | g[4], k = 0;
    for (int i = 0; i < cells && lead + 2 * i + 2 <= 4096 && k < 512; i++) {
        int at = (g[lead + 2 * i] << 8 | g[lead + 2 * i + 1]) + (lead == 12 ? 4 : 0); if (at + 7 > 4096 || g[at] < 6 || g[at] > 46 || at + 1 + g[at] > 4096 || g[at + 1] != 6) continue;   // length, then the header: its own length and five types, all of one byte
        const uint8_t *t = g + at + 2, *b = t + 5, *end = g + at + 1 + g[at]; int64_t v[5]; double d = 0; int c = 0;
        for (; c < 5; c++) { static const int8_t wide[] = {-1, 1, 2, 3, 4, 6, 8, 8, 0, 0}; int w = t[c] < 10 ? wide[t[c]] : -1; if (w < 0 || b + w > end || (t[c] == 7 && c != 3)) break; v[c] = w ? number(b, w) : t[c] == 9; if (c == 3) { if (t[c] == 7) memcpy(&d, &v[c], 8); else d = v[c]; } b += w; }
        if (c == 5 && b == end) o[k++] = (Row){v[0], v[1], v[2], d, v[4]};
    }
    return k;
}
static NSData *rescue(NSString *f) {   // on gQ, closed
    NSMutableData *o = [NSMutableData data]; NSString *key = KTVaultKeyForReads(); NSData *head = [NSData dataWithContentsOfFile:f];   // not mapped: a place the storage cannot read would end the app
    if (key && pick(YES) && (head.length < 16 || memcmp(head.bytes, "SQLite format 3", 16))) {
        for (int back = 0, c = 0; back < 2 && c != SQLITE_DONE; back++) {   // each on its own: after the first error nothing more can be read
            sqlite3 *b = NULL; sqlite3_stmt *s = NULL; if (Q.open_v2(f.fileSystemRepresentation, &b, SQLITE_OPEN_READWRITE, NULL) == SQLITE_OK) {
                Q.exec(b, [NSString stringWithFormat:@"PRAGMA key = \"x'%@'\"", key].UTF8String, NULL, NULL, NULL);
                if (Q.prepare_v2(b, back ? "SELECT room, user, log, at, live FROM reads ORDER BY room DESC, user DESC, log DESC" : "SELECT room, user, log, at, live FROM reads ORDER BY room, user, log", -1, &s, NULL) == SQLITE_OK) while ((c = Q.step(s)) == SQLITE_ROW) { Row r = {Q.column_int64(s, 0), Q.column_int64(s, 1), Q.column_int64(s, 2), Q.column_double(s, 3), Q.column_int(s, 4)}; [o appendBytes:&r length:sizeof r]; }
                Q.finalize(s); } Q.close(b); }
        return o;
    }
    static Row r[512]; for (int wal = 0; wal < 2; wal++) {   // the -wal file has whole pages too, each after 24 bytes of its own
        NSData *d = wal ? [NSData dataWithContentsOfFile:[f stringByAppendingString:@"-wal"]] : head; const uint8_t *p = d.bytes; for (NSUInteger i = wal ? 56 : 0; i + 4096 <= d.length; i += wal ? 4120 : 4096) { int n = leaf(p + i, r); if (n) [o appendBytes:r length:n * sizeof(Row)]; } } return o;
}
static void mend(void) {   // on gQ
    static BOOL once; gSick = NO; if (gNew) return; if (gDB) Q.close(gDB); gDB = NULL; if (once) return; once = YES; NSString *f = file(); NSData *d = rescue(f); int64_t n = 0; NSString *bad = [f stringByAppendingString:@".bad"];
    unlink(bad.fileSystemRepresentation); BOOL kept = !clonefile(f.fileSystemRepresentation, bad.fileSystemRepresentation, 0); if (!replace(d, &n)) { unlink(bad.fileSystemRepresentation); KTLog(@"READS damaged, not mended"); return; }   // no space: at the next start again
    if (kept && n) unlink(bad.fileSystemRepresentation); else utimes(bad.fileSystemRepresentation, NULL); KTLog(@"READS damaged, saved=%lld", n);
    KTDamaged(nil, n ? [NSString stringWithFormat:@"읽은 시각: 읽을 수 있는 기록 %@건을 복구했습니다.", [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]] : @"읽은 시각: 복구하지 못해 새로 기록합니다.");
}
void KTForgetReads(void) { gCount = 0; dispatch_async(gQ, ^{ if (gDB) Q.close(gDB); gDB = NULL; gSick = NO; wipe(); unlink([file() stringByAppendingString:@".bad"].fileSystemRepresentation); gCount = 0; [gKnown removeAllObjects]; }); }   // the file itself goes, so this also works with a damaged one
void KTInstallReads(void) {
    gQ = dispatch_queue_create("kt.reads", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0)); gKnown = [NSMutableDictionary dictionary]; dispatch_async(gQ, ^{ gNew = YES; wipe(); gNew = NO; });   // the app was closed in the middle of making one
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), gQ, ^{ tidy(NO); });
    KTLog(@"READS installed %d/1", KTHook("Chat", "setReadMarks:", (IMP)n_marks, (void **)&o_marks));
}
