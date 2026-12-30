// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Removes the place and shooting information from a movie file (MP4, MOV), in place. No KakaoTalk code involved.
// Such a file is a tree of boxes. The information sits in small boxes inside 'moov', next to the tables that locate picture and sound.
// Unwanted boxes are overwritten with empty 'free' boxes of the same size, so nothing moves and nothing is encoded again.
#import "Movie.h"
#import <fcntl.h>
#import <unistd.h>
#import <sys/stat.h>
typedef struct { uint8_t *p; size_t n; } Box;   // whole box, header included
typedef struct { int fd; off_t size; BOOL write, keepPair, changed, bad, fragments; } Job;
static uint32_t r32(const uint8_t *p) { return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
static uint64_t r64(const uint8_t *p) { return (uint64_t)r32(p) << 32 | r32(p + 4); }
static void w32(uint8_t *p, uint32_t v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; }
static BOOL is(const uint8_t *type, const char *t) { return !memcmp(type, t, 4); }
// The box at *at inside [.., end); moves *at behind it. The payload starts at p + 8 (moov never holds a box of 4 GB).
static BOOL next(uint8_t **at, uint8_t *end, Box *b) {
    if (end - *at < 8) return NO; size_t n = r32(*at); if (n == 0) n = end - *at;
    if (n < 8 || n > (size_t)(end - *at)) return NO;
    b->p = *at; b->n = n; *at += n; return YES;
}
static void blank(Job *j, Box b) {
    if (is(b.p + 4, "free") || is(b.p + 4, "skip")) return;
    j->changed = YES; memcpy(b.p + 4, "free", 4); memset(b.p + 8, 0, b.n - 8);
}
static void clearTimes(Job *j, Box b) {   // mvhd, tkhd, mdhd: version and flags, then the times of creation and change
    size_t w = b.n > 12 && b.p[8] == 1 ? 16 : 8; if (b.n < 12 + w) return;
    for (size_t i = 0; i < w; i++) if (b.p[12 + i]) { j->changed = YES; memset(b.p + 12, 0, w); return; }
}
// Names that say how to play the movie, or tie a Live Photo together. Everything else goes.
static BOOL wanted(const uint8_t *s, size_t n, BOOL pair) {
    static const char *const keep[] = {"com.apple.quicktime.live-photo.auto", "com.apple.quicktime.live-photo.vitality-score", "com.apple.quicktime.live-photo.vitality-scoring-version",
        "com.apple.quicktime.full-frame-rate-playback-intent", "com.apple.quicktime.still-image-time", "com.apple.quicktime.live-photo-info", "com.apple.quicktime.video-orientation"};
    for (size_t i = 0; i < sizeof keep / sizeof *keep; i++) if (strlen(keep[i]) == n && !memcmp(keep[i], s, n)) return YES;
    static const char id[] = "com.apple.quicktime.content.identifier"; return pair && n == sizeof id - 1 && !memcmp(id, s, n);
}
// 'meta' holds a list of names ('keys') and a list of values that point into it ('ilst').
static void cleanMeta(Job *j, Box b) {
    size_t head = b.n >= 16 && is(b.p + 12, "hdlr") ? 8 : b.n >= 20 && is(b.p + 16, "hdlr") ? 12 : 0;   // QuickTime form, ISO form
    if (!head) { blank(j, b); return; }
    uint8_t *at = b.p + head, *end = b.p + b.n; Box x, hdlr = {0}, keys = {0}, ilst = {0}; BOOL more = NO;
    while (next(&at, end, &x)) { if (is(x.p + 4, "hdlr")) hdlr = x; else if (is(x.p + 4, "keys")) keys = x; else if (is(x.p + 4, "ilst")) ilst = x; else if (!is(x.p + 4, "free")) more = YES; }
    if (!hdlr.p || hdlr.n < 20 || !is(hdlr.p + 16, "mdta") || !keys.p || keys.n < 16) { blank(j, b); return; }
    NSMutableData *k = [NSMutableData dataWithLength:16], *v = [NSMutableData dataWithLength:8]; NSMutableDictionary<NSNumber *, NSNumber *> *to = [NSMutableDictionary dictionary];
    uint32_t kept = 0, all = 0, count = r32(keys.p + 12); uint8_t *q = keys.p + 16; Box e; BOOL drop = more;
    while (all < count && next(&q, keys.p + keys.n, &e)) { all++; if (wanted(e.p + 8, e.n - 8, j->keepPair)) { [k appendBytes:e.p length:e.n]; to[@(all)] = @(++kept); } else drop = YES; }
    if (ilst.p) { q = ilst.p + 8; while (next(&q, ilst.p + ilst.n, &e)) { NSNumber *i = to[@(r32(e.p + 4))]; if (!i) { drop = YES; continue; } size_t o = v.length; [v appendBytes:e.p length:e.n]; w32((uint8_t *)v.mutableBytes + o + 4, i.unsignedIntValue); } }
    if (!drop) return;
    size_t now = head + hdlr.n + k.length + v.length; if (!kept || now + 8 > b.n) { blank(j, b); return; }
    uint8_t *kp = k.mutableBytes, *vp = v.mutableBytes; w32(kp, (uint32_t)k.length); memcpy(kp + 4, "keys", 4); w32(kp + 12, kept); w32(vp, (uint32_t)v.length); memcpy(vp + 4, "ilst", 4);
    NSMutableData *o = [NSMutableData dataWithBytes:b.p length:head]; [o appendBytes:hdlr.p length:hdlr.n]; [o appendData:k]; [o appendData:v]; w32(o.mutableBytes, (uint32_t)now);
    memcpy(b.p, o.bytes, now); memset(b.p + now, 0, b.n - now); w32(b.p + now, (uint32_t)(b.n - now)); memcpy(b.p + now + 4, "free", 4); j->changed = YES;
}
static Box find(Box in, const char *type) { if (!in.p) return in; uint8_t *at = in.p + 8; Box x; while (next(&at, in.p + in.n, &x)) if (is(x.p + 4, type)) return x; return (Box){0}; }
static BOOL kindIs(Box trak, const char *t) { Box h = find(find(trak, "mdia"), "hdlr"); return h.p && h.n >= 20 && is(h.p + 16, t); }
// A track of timed notes (place, faces, motion) that runs along with the picture. Keep it only if every name in it is wanted.
static BOOL notesWanted(Box trak, BOOL pair) {
    Box d = find(find(find(find(trak, "mdia"), "minf"), "stbl"), "stsd"); if (!d.p || d.n < 16) return NO;
    uint8_t *at = d.p + 16; Box e; int names = 0;
    while (next(&at, d.p + d.n, &e)) {
        if (!is(e.p + 4, "mebx") || e.n < 24) return NO;
        uint8_t *q = e.p + 16; Box x; while (next(&q, e.p + e.n, &x)) if (is(x.p + 4, "keys")) {
            uint8_t *r = x.p + 8; Box k; while (next(&r, x.p + x.n, &k)) { Box n = find(k, "keyd"); if (!n.p || n.n < 12 || !wanted(n.p + 12, n.n - 12, pair)) return NO; names++; }
        }
    }
    return names > 0;
}
static BOOL put(Job *j, const void *p, size_t n, off_t at) {
    if (!j->write) return YES;
    while (n) { ssize_t w = pwrite(j->fd, p, n, at); if (w <= 0) { j->bad = YES; return NO; } p = (const char *)p + w; n -= w; at += w; }
    return YES;
}
static void zero(Job *j, uint64_t at, uint64_t n) {
    static uint8_t none[65536]; if (at > (uint64_t)j->size || n > (uint64_t)j->size - at) { j->bad = YES; return; }
    while (n) { size_t c = MIN(n, sizeof none); if (!put(j, none, c, (off_t)at)) return; at += c; n -= c; }
}
static void wipeSamples(Job *j, Box trak) {   // the notes themselves lie between picture and sound; the track's tables say where
    Box s = find(find(find(trak, "mdia"), "minf"), "stbl"), sz = find(s, "stsz"), sc = find(s, "stsc"), co = find(s, "stco"), c8 = find(s, "co64"); BOOL big = c8.p != NULL; if (big) co = c8;
    if (!sz.p || !sc.p || !co.p || sz.n < 20 || sc.n < 16 || co.n < 16) return;
    uint32_t same = r32(sz.p + 12), total = r32(sz.p + 16), runs = r32(sc.p + 12), chunks = r32(co.p + 12), i = 0;
    if ((!same && total > (sz.n - 20) / 4) || runs > (sc.n - 16) / 12 || chunks > (co.n - 16) / (big ? 8 : 4)) { j->bad = YES; return; }
    for (uint32_t c = 0, r = 0; c < chunks && i < total && !j->bad; c++) {
        while (r + 1 < runs && r32(sc.p + 16 + 12 * (r + 1)) <= c + 1) r++;
        uint32_t per = runs ? r32(sc.p + 16 + 12 * r + 4) : 0; uint64_t n = 0;
        for (uint32_t k = 0; k < per && i < total; k++, i++) n += same ?: r32(sz.p + 20 + 4 * i);
        zero(j, big ? r64(co.p + 16 + 8 * c) : r32(co.p + 16 + 4 * c), n);
    }
}
static void cleanTrack(Job *j, Box t) {
    if ((kindIs(t, "meta") || kindIs(t, "camm") || kindIs(t, "gpmd")) && !notesWanted(t, j->keepPair)) {
        if (j->fragments) { j->bad = YES; return; }   // its notes would be spread over the file
        wipeSamples(j, t); if (!j->bad) blank(j, t); return;
    }
    uint8_t *at = t.p + 8; Box x;
    while (next(&at, t.p + t.n, &x)) {
        if (is(x.p + 4, "tkhd")) clearTimes(j, x); else if (is(x.p + 4, "udta") || is(x.p + 4, "uuid")) blank(j, x); else if (is(x.p + 4, "meta")) cleanMeta(j, x);
        else if (is(x.p + 4, "mdia")) { uint8_t *q = x.p + 8; Box y; while (next(&q, x.p + x.n, &y)) { if (is(y.p + 4, "mdhd")) clearTimes(j, y); else if (is(y.p + 4, "udta")) blank(j, y); } }
    }
}
static void cleanMoov(Job *j, uint8_t *p, size_t n, BOOL *video) {
    uint8_t *at = p + 8; Box x; Box whole = {p, n};
    while (next(&at, p + n, &x)) if (is(x.p + 4, "trak") && kindIs(x, "vide")) *video = YES;
    if (find(whole, "cmov").p) { *video = YES; j->bad = YES; return; }   // packed; not made since the 1990s
    if (!*video) return;
    j->fragments = find(whole, "mvex").p != NULL; at = p + 8;
    while (next(&at, p + n, &x) && !j->bad) {
        if (is(x.p + 4, "mvhd")) clearTimes(j, x); else if (is(x.p + 4, "udta") || is(x.p + 4, "uuid")) blank(j, x);
        else if (is(x.p + 4, "meta")) cleanMeta(j, x); else if (is(x.p + 4, "trak")) cleanTrack(j, x);
    }
}
static const uint8_t kXMP[16] = {0xBE, 0x7A, 0xCF, 0xCB, 0x97, 0xA9, 0x42, 0xE8, 0x9C, 0x71, 0x99, 0x94, 0x91, 0xE3, 0xAF, 0xAC};
static int run(NSString *path, BOOL write, BOOL keepPair, NSString **how) {
    Job j = {.fd = open(path.fileSystemRepresentation, (write ? O_RDWR : O_RDONLY) | O_CLOEXEC), .write = write, .keepPair = keepPair}; struct stat st;
    if (j.fd < 0) { *how = errno == ENOENT ? @"no file" : @"cannot open"; return -1; }
    if (fstat(j.fd, &st) || !S_ISREG(st.st_mode)) { close(j.fd); *how = @"not a file"; return -1; }
    j.size = st.st_size; off_t at = 0, xmpAt = 0; uint64_t xmpSize = 0; BOOL video = NO, seen = NO; uint8_t h[32];
    static const char *const first[] = {"ftyp", "moov", "mdat", "wide", "free", "skip", "pnot"};
    for (int boxes = 0; at + 8 <= j.size && boxes < 200000 && !j.bad; boxes++) {
        ssize_t got = pread(j.fd, h, sizeof h, at); if (got < 8) break;
        uint64_t n = r32(h); size_t head = 8; if (n == 1 && got >= 16) { n = r64(h + 8); head = 16; } else if (n == 0) n = j.size - at;
        if (!boxes) { BOOL ok = NO; for (int i = 0; i < 7; i++) ok |= is(h + 4, first[i]); if (!ok) break; }
        if (n < head) break;
        if (n > (uint64_t)(j.size - at)) { if (is(h + 4, "moov")) j.bad = YES; break; }
        if (is(h + 4, "uuid") && got >= (ssize_t)head + 16 && !memcmp(h + head, kXMP, 16)) { xmpAt = at + head; xmpSize = n - head; }
        if (is(h + 4, "moov")) {
            if (head != 8 || n > 256 << 20) { j.bad = YES; break; }
            uint8_t *m = malloc(n); if (!m || pread(j.fd, m, n, at) != (ssize_t)n) { free(m); j.bad = YES; break; }
            BOOL before = j.changed; j.changed = NO; seen = YES; w32(m, (uint32_t)n);
            cleanMoov(&j, m, n, &video); if (j.changed && !j.bad) put(&j, m, n, at);
            j.changed |= before; free(m);
        }
        at += n;
    }
    if (video && xmpSize && !j.bad) {   // description text beside 'moov'
        uint8_t b[64]; BOOL any = NO; ssize_t g = pread(j.fd, b, MIN(sizeof b, xmpSize), xmpAt); for (ssize_t i = 16; i < g; i++) any |= b[i] != 0;
        if (any) { zero(&j, xmpAt + 16, xmpSize - 16); j.changed = YES; }
    }
    close(j.fd);
    if (!video) { *how = seen ? @"no picture" : @"not a movie"; return 0; }
    if (j.bad) { *how = @"failed"; return -1; }
    *how = j.changed ? @"cleaned" : @"clean"; return j.changed;
}
int KTStripMovie(NSString *path, BOOL keepPair, NSString **how) {
    int r = run(path, NO, keepPair, how); if (r <= 0) return r;   // look first, so a file with nothing to remove is never written to
    r = run(path, YES, keepPair, how); if (r != 1) return r;
    NSString *again; if (run(path, NO, keepPair, &again) == 0) return 1;
    *how = @"left over"; return -1;
}
