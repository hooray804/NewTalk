// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// KakaoTalk keeps some of its data (notification settings, accounts, the calendar) in the folder it shares with its extensions. An app signed by
// someone else has no such folder, and what is written there is lost. Only then: a folder inside this app takes its place.
#import "KT.h"
#import <stdatomic.h>
static _Atomic int gAsked, gReplaced, gMissing;
void KTGroupCounts(int *asked, int *replaced, int *missing) { *asked = gAsked; *replaced = gReplaced; *missing = gMissing; }
static BOOL isMain(NSString *g) {
    static NSSet *names; static dispatch_once_t t; dispatch_once(&t, ^{
        NSBundle *b = NSBundle.mainBundle; NSString *n = [b objectForInfoDictionaryKey:@"APP_GROUPS_IDENTIFIER"];
        names = [NSSet setWithObjects:[@"group." stringByAppendingString:b.bundleIdentifier ?: @""], [n isKindOfClass:NSString.class] ? n : nil, nil]; });
    return g && [names containsObject:g];
}
static NSURL *inside(void) {
    static NSURL *u; static dispatch_once_t t; dispatch_once(&t, ^{
        NSString *d = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Group"];   // short: a socket's path may have 103 characters
        NSError *e = nil; if (d && [NSFileManager.defaultManager createDirectoryAtPath:[d stringByAppendingPathComponent:@"Library/Caches"] withIntermediateDirectories:YES attributes:nil error:&e]) u = [NSURL fileURLWithPath:d isDirectory:YES];
        KTLog(@"GROUP folder=%d code=%ld", u != nil, (long)e.code); });
    return u;
}
static NSURL *(*o_group)(id, SEL, NSString *);
static NSURL *n_group(id s, SEL c, NSString *g) {
    NSURL *u = o_group(s, c, g); gAsked++; if (u) return u;
    if (isMain(g)) u = inside();
    if (u) gReplaced++; else gMissing++;
    return u;
}
void KTInstallGroup(void) { KTLog(@"GROUP installed %d/1", KTHook("NSFileManager", "containerURLForSecurityApplicationGroupIdentifier:", (IMP)n_group, (void **)&o_group)); }
