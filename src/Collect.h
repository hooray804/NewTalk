// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// A stored message, read through the app's own store (Collect.m).
#import "KT.h"
@interface KTGoneItem : NSObject @property (nonatomic) int64_t log, room, author; @property (nonatomic) int type; @property (nonatomic, copy) NSString *text; @property (nonatomic) NSDate *at; @property (nonatomic) BOOL hollow; @end
NSArray<KTGoneItem *> *KTMessages(NSString *where);   // main thread; SQL for a WHERE; both the usual and the open chat rooms
NSString *KTNameOf(id chat, int64_t user);           // "(이름 없음)" when it is not known
int64_t KTChatOf(void *message);                      // the number of its room, 0 = not known
KTGoneItem *KTFacts(void *message);                    // nil = not one the server knows
void KTEachMessage(NSString *where, BOOL open, void (^f)(void *message));   // the same, with the app's own object, which lives as long as f runs
NSArray *KTAllChats(NSUInteger most);                 // the latest first
