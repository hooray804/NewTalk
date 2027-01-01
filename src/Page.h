// Copyright (c) 2027 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// A list screen made of rows, used by the settings and the diagnosis. The content is asked for anew each time the screen appears.
#import <UIKit/UIKit.h>
#import "KT.h"
typedef enum { KTPlain, KTGood, KTWarn, KTUnknown } KTState;
@class KTPage;
@interface KTItem : NSObject
@property (nonatomic, copy) NSString *title, *note;
@property (nonatomic, copy) NSString *(^value)(void);      // at the right, brought up to date while on screen
@property (nonatomic) int feature;                         // a switch of KTFeature, or -1
@property (nonatomic, copy) BOOL (^isOn)(void);            // a switch of its own
@property (nonatomic, copy) void (^flip)(BOOL on);
@property (nonatomic, copy) void (^tap)(KTPage *page);
@property (nonatomic, copy) UIViewController *(^open)(void);
@property (nonatomic, copy) NSString *icon; @property (nonatomic) UIColor *color;
@property (nonatomic) BOOL danger;                        // takes something away: red
@property (nonatomic) BOOL choice, picked;                // one of several, with a tick
@property (nonatomic) BOOL whole;                         // the full text, however long, in the usual color
@property (nonatomic) BOOL opens;                         // a tap leads somewhere: drawn like a link
@property (nonatomic, copy) NSString *words;               // more words the search finds it by
@property (nonatomic, copy) NSArray<NSNumber *> *bars;     // a small chart in place of the text; the title is read out for it
@property (nonatomic, copy) NSDictionary<NSNumber *, NSString *> *marks;   // names below some of the bars
@property (nonatomic, copy) NSString *warning;             // asked before the switch goes on
@property (nonatomic) KTState state;                       // a mark at the left
@property (nonatomic) BOOL warnsOff;                      // the warning is for switching off instead
@property (nonatomic, copy) NSArray<KTItem *> *(^inside)(void);   // a tap folds these rows out below it, and in again
@property (nonatomic) BOOL inner;                         // one of them
@property (nonatomic) BOOL needsSites;                     // of no use when the app is another version
@end
BOOL KTMatches(NSString *in, NSArray<NSString *> *terms);
KTItem *KTRow(NSString *title, NSString *note);
KTItem *KTSwitch(KTFeature f, NSString *title, NSString *note);
KTItem *KTLink(NSString *icon, UIColor *color, NSString *title, NSString *note, UIViewController *(^open)(void));
@interface KTSection : NSObject
@property (nonatomic, copy) NSString *header, *footer; @property (nonatomic, copy) NSArray<KTItem *> *items;
@end
KTSection *KTGroup(NSString *header, NSArray<KTItem *> *items, NSString *footer);
@interface KTPage : UITableViewController
+ (instancetype)title:(NSString *)t build:(NSArray<KTSection *> *(^)(void))build;
@property (nonatomic, copy) void (^refresh)(KTPage *page);   // pulled down
@property (nonatomic, copy) NSArray<KTPage *> *(^within)(void); // gives the page a search field over the rows of these pages
@property (nonatomic, copy) NSArray<KTSection *> *(^hunt)(NSArray<NSString *> *terms);   // instead of within: a search of the page's own
@property (nonatomic, copy) NSString *seek;                // what the search field says while empty
@property (nonatomic, readonly) NSArray<KTSection *> *groups;
- (void)again;
- (void)tick;                                              // brings the values on screen up to date
- (void)ask:(NSString *)t note:(NSString *)n button:(NSString *)b then:(void (^)(void))f;
@end
@interface KTFrame : UINavigationController @property (nonatomic, copy) void (^closed)(void); @end   // what the settings are shown in: on leaving, says when the app should be started again (Restart.m)
UIViewController *KTMakeIntro(BOOL again, void (^next)(UIViewController *v)); UIView *KTMakeTry(void (^did)(BOOL held));   // Intro.m: the opening screen, and the room to try the eye button in; held: a long press, else a tap
KTItem *KTBackgroundItem(void);                             // the switch for staying connected, which asks for notifications
KTItem *KTWeb(NSString *icon, UIColor *color, NSString *title, NSString *note, NSString *url);   // a row that opens a web page
KTSection *KTGameScores(void);                              // Games.m
KTItem *KTSignItem(void);                                   // what the signature limits, after KTSignReady
