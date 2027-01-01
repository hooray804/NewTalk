// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Made-up conversations: typed in here, or begun as a copy of a real room (Copy.m). They are kept apart from the app's own data and nothing of them goes
// to a server.
#import <UIKit/UIKit.h>
#import "KT.h"
enum { KTMe = -1, KTNotice = -2 };                         // who, when it is none of the people
enum { KTTalk, KTSet, KTFilm, KTSticker, KTQuote, KTCard, KTKinds };   // words or one picture; several pictures (none at all: one that is not on this phone); a video; an emoticon; an answer; a box with a sign, a title and a detail
@interface KTPic : NSObject                                 // a picture, in a file of its own and read only when it is shown
+ (instancetype)of:(NSData *)d;                            // nil when there is nothing in it
+ (instancetype)none;                                      // one that is not on this phone
@property (nonatomic, readonly) UIImage *image;
@end
@interface KTPerson : NSObject @property (nonatomic, copy) NSString *name; @property (nonatomic) KTPic *photo; @end
@interface KTLine : NSObject
@property (nonatomic) NSInteger who, unread;               // unread: the small number beside it, 0 = none
@property (nonatomic, copy) NSString *text; @property (nonatomic) KTPic *photo; @property (nonatomic) NSDate *at;
@property (nonatomic) NSInteger kind; @property (nonatomic, copy) NSString *title, *detail, *mark;   // a video: title = its length; an answer: whom and what it answers; mark: the name of a system symbol
@property (nonatomic, copy) NSArray<KTPic *> *photos;
@end
@interface KTScene : NSObject
@property (nonatomic, copy) NSString *title;               // empty: the names of the people
@property (nonatomic) NSInteger badge, back, look, crowd;  // unread messages of other rooms beside the back arrow; colour of the background; 0 as the phone, 1 light, 2 dark; how many are in the room, 0 = the people and me
@property (nonatomic) NSMutableArray<KTPerson *> *people; @property (nonatomic) NSMutableArray<KTLine *> *lines;
@property (nonatomic, readonly) NSString *shown;
@property (nonatomic, readonly) BOOL group;
- (instancetype)again;                                     // a copy of its own
@end
NSMutableArray<KTScene *> *KTScenes(void);
void KTSaveScenes(void);
UIViewController *KTMakeStage(KTScene *s);                 // Stage.m: the room itself
UIViewController *KTMakeLine(KTScene *s, KTLine *l);       // the page to change one message
UIViewController *KTMakeCopy(void (^made)(KTScene *s));    // Copy.m: choose a real room; made: the copy, on top of the page's navigation
NSString *KTKindName(KTLine *l);
BOOL KTIsFile(KTLine *l);                                  // a box for a file: title = its name, detail = how big, text = until when
