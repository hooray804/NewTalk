// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

#import <Foundation/Foundation.h>
// The same data when there is nothing to remove; nil when it could not be removed.
NSData *KTStripPhoto(NSData *in, BOOL keepPair, NSString **how);
