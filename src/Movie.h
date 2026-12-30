// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

#import <Foundation/Foundation.h>
// 1 = cleaned, 0 = nothing to remove (or not a movie), -1 = could not. The file keeps its size; picture and sound are not touched.
int KTStripMovie(NSString *path, BOOL keepPair, NSString **how);
