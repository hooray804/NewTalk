// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Parts of the diagnosis (Probe.m, Options.m).
#import "Page.h"
NSArray<KTItem *> *KTProbeRows(void);                      // main thread
void KTProbeOwn(BOOL on);                                  // what this thread asks from here on is not the app asking
UIViewController *KTMakeOptions(void);                     // "개발자 옵션"
int KTOptionsChanged(void);                                // how many are not at their default
