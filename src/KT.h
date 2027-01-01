// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
void KTLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1,2);
NSString *KTClass(id o);
void KTDropLogs(void);
#define KT_VERSION @"1.3"
#define KT_HOME "https://github.com/hooray804/NewTalk/"
// Features the user can switch. Only the three about ads and the settings button are on by default, see startsOff().
typedef enum { KTKeepDeleted, KTTyping, KTRead, KTAds, KTBrowser, KTMark, KTReadButton, KTShowEdits, KTReaders, KTFullCount, KTPhotoInfo, KTMention, KTGlassTabs, KTProfileSave, KTBlockGone, KTQuick, KTReadTimes, KTHideShorts, KTHidePosts, KTReactRead, KTKeepUnread, KTBackground, KTLogging, KTHideGift, KTHideBadges, KTWebAds, KTShortAds, KTHideAI, KTHideRecommend, KTHideGames, KTSnow, KTNoSentry, KTJoined, KTFriendPosts, KTKeepHidden, KTBlank, KTKicker, KTNoVisit, KTPungQuiet, KTPungSave, KTClicker, KTCopyStatus, KTTypers, KTFeatureCount } KTFeature;
BOOL KTOn(KTFeature f);
void KTSetOn(KTFeature f, BOOL on);
// Sites patched into the app (same order as SITES in patch.py).
enum { KTSiteDeleted, KTSiteTyping, KTSiteReply, KTSiteEnter, KTSiteEnterAll, KTSiteRefresh, KTSiteLaunchBadge, KTSiteSyncMessages, KTSiteSyncBadge, KTSiteRow, KTSitePacket, KTSiteMention, KTSiteAnswer, KTSiteUpload, KTSiteUploadOld, KTSiteUploadSecret, KTSiteUploadShare, KTSiteProfileSave, KTSitePostImage, KTSitePostVideo, KTSiteSaveImage, KTSiteSaveVideo, KTSiteShorts, KTSiteCommunity, KTSiteRecommend, KTSitePosts, KTSiteReact, KTSiteReactOld, KTSiteReaction, KTSiteReplyStart, KTSiteComment, KTSiteOpenRoom, KTSiteOneToOne, KTSiteMyCount, KTSiteWrite, KTSiteForward, KTSiteMedia, KTSiteSecret, KTSitePost, KTSiteJail, KTSiteShortAd, KTSiteTabNotice, KTSiteMoreAd, KTSiteFriendsAI, KTSiteRecommendFriends, KTSiteGames, KTSiteGamesNext, KTSiteServices, KTSiteSnow, KTSiteSyncAsked, KTSiteQuickReply, KTSiteFeed, KTSiteHidden, KTSiteHiddenMany, KTSiteKickText, KTSiteVisit, KTSiteVisitLater, KTSitePungSeen, KTSiteTypers, KTSiteCount };
NSString *KTFolder(void);           // the tweak's own files
id KTGet(NSString *key);
void KTPut(NSString *key, id value);
void KTStoreReload(void);           // what is in the files now
// Encrypted files (Vault.m)
void KTInstallVault(void);
BOOL KTEncrypting(void);
BOOL KTSetEncrypting(BOOL on);
int KTVaultState(void);             // 0 = fine, 1 = the phone has not been unlocked yet, 2 = the key is gone
void KTVaultReset(void);
NSString *KTVaultKeyForReads(void);
typedef enum { KTThere, KTAbsent, KTShut, KTBroken } KTFound;   // read; no such file; cannot be opened now; damaged, or sealed with a key that is gone
NSData *KTReadData(NSString *name, KTFound *how);   // nil unless KTThere
BOOL KTWriteData(NSString *name, NSData *d);
BOOL KTStoreSave(void);              // now, not in a moment
BOOL KTStoreRewrite(void), KTMarksRewrite(void), KTUsageRewrite(void), KTScenesRewrite(void), KTReadsConvert(void);
// Damage, leftovers and long work (Files.m)
id KTReadList(NSString *name, Class kind, KTFound *how);
void KTDamaged(NSString *name, NSString *says);
int64_t KTAsideSize(void);           // bytes of the damaged files that were put aside
void KTDropAside(void);
BOOL KTSpaceFor(int64_t bytes);
NSString *KTDoing(void);             // what is going on, nil = nothing
BOOL KTWork(NSString *what, dispatch_block_t work, dispatch_block_t then);
void KTInstallFiles(void);
BOOL KTStoreLost(void);              // the settings were damaged and there was no copy
void KTMarksReload(void);
NSDictionary *KTSwitchStates(void);
void KTKeepButtons(UINavigationItem *n, void (^again)(void));
void KTPaint(UITableViewCell *c);   // the colors of a row and of a list, the same whatever height the sheet has
void KTPaintList(UITableView *t);
void KTLoadSwitches(void);
BOOL KTSitesReady(void);
uint32_t KTHits(int site);          // times the site ran since launch
uint32_t KTPasses(int site);      // times the original code ran instead
void KTSetCallback(int site, void *fn);
const void *KTAppHeader(void);
void KTInstallSwitches(void);
void KTInstallAds(void);
BOOL KTRefuseAd(NSURLSessionTask *t);   // YES: this was a request for an ad and is over
void KTInstallWebAds(void);
void KTInstallCollapse(void);
void KTInstallBrowser(void);
void KTInstallSettings(void);
void KTInstallSendRead(void);
void KTInstallMarks(void);
void KTRefreshMarks(void);
void KTInstallHistory(void);
NSArray<UIView *> *KTStatusStacks(UIView *in);   // time and unread count beside or below a bubble; the one with the time first
void KTCheckCount(UITableViewCell *cell);
void KTNeedCount(id table, UITableView *t);   // draw the unread numbers when the app will not do it by itself
void KTInstallPhotos(void);
void KTInstallVideos(void);
void KTInstallProfile(void);
void KTInstallFriend(void);
void KTClicksSent(NSURLSessionTask *t);   // any thread: each request before it starts
void KTInstallTypers(void);
void KTInstallTidy(void);
void KTTidyChanged(void);
void KTInstallGone(void);
void KTGoneChanged(void);
void KTInstallUnread(void);
void KTNowRead(id chat); void KTSettle(id chat);
void KTReadUpTo(id chat, int64_t last, int64_t count);   // main thread: `count` messages up to `last` were reported as read
UIViewController *KTOpenRoom(void);  // the room that appeared last, while it still exists
BOOL KTStillUnread(id chat, int64_t log, int64_t author);   // by me, shown so only here
int KTUnreadBy(id chat, int64_t log, int64_t author);   // by the app's own read marks
void KTRecount(void);                // the numbers beside the messages on screen
int KTIsMe(int64_t user);            // 1 = me, 0 = somebody else, -1 = not known
UIViewController *KTMakeView(void);  // "기기 보안 상태"
void KTInstallView(void);
void KTInstallProbe(void);
void KTInstallOptions(void);
void KTOptionsLeft(void);            // the app is ending in order
void KTInstallRestart(void);         // after KTLoadSwitches; what counts as "at the start"
void KTCloseApp(void);
void KTSwapSettings(void (^swap)(void));   // many change at once, perhaps after the settings were left: then the question of the restart comes now
void KTWhenQuiet(int seconds, UIViewController *(^make)(void), void (^gaveUp)(void));   // shows it once nothing else is going on; make may return nil
UIViewController *KTMakeSign(void);  // "서명 및 인증서"
NSDictionary *KTProfile(void);       // the profile beside the app, nil = none
NSDictionary *KTPermissions(void);   // of this app, in its signature; nil = could not be read
void KTInstallSign(void); void KTSignReady(void (^then)(void)); void KTSignTold(void); BOOL KTPushWorks(void);   // the last two after KTSignReady
BOOL KTWelcomed(void); void KTWelcomeSoon(UIViewController *tabs); UIViewController *KTMakeWelcome(BOOL again, void (^done)(void));   // again: from the settings
void KTInstallSiri(void);
void KTKeychainCounts(int *again, int *worked, int *empty);
void KTKeysMade(int *all, int *ok, long *code);
// Rooms with settings of their own (Rooms.m)
void KTLoadRooms(void);
void KTInstallRooms(void);
BOOL KTHides(int64_t room);          // are reads hidden there? any thread
int KTRoomHide(int64_t room);        // 1, 0, or -1 = as everywhere
void KTSetRoomHide(int64_t room, int hide);
BOOL KTNoSend(int64_t room);
void KTSetNoSend(int64_t room, BOOL on);
NSArray<NSNumber *> *KTLockedRooms(void);   // where sending is off; any thread
NSArray<NSNumber *> *KTOwnRooms(void);      // all of them
NSUInteger KTRoomSettings(void);     // how many rooms
void KTForgetRooms(void);
int64_t KTIDOf(id chat);
int64_t KTHere(void);                // the room looked at last
void KTRoomShown(UIViewController *v);
void KTLockChanged(void);
void KTEyeChanged(void);
UIMenu *KTRoomMenu(UIViewController *room);
NSArray<UIMenuElement *> *KTRoomChoices(int own, BOOL hides, BOOL lock, void (^set)(int to), void (^pick)(void), void (^report)(void), void (^shut)(void));   // what is in it; without a block a choice is grey
// When others read (Reads.m)
void KTInstallReads(void);
NSDictionary<NSNumber *, NSArray<NSNumber *> *> *KTReadAt(int64_t room, NSArray<NSNumber *> *users, int64_t log);
int64_t KTReadCount(void);
int64_t KTReadSize(void);            // bytes on this phone
void KTForgetReads(void);
int KTReadDays(void);                // how long they are kept, 0 = for ever
void KTSetReadDays(int days);
NSData *KTReadsOut(void);
int64_t KTReadsIn(NSData *d);
// Sending off (Gate.m), usage (Usage.m), deleted messages of all rooms (Collect.m), files (Export.m)
void KTInstallGate(void);
int KTHoldPacket(const uint8_t *packet, const char *name, void *session);
void KTInstallUsage(void);
void KTUse(NSString *what, long n);
UIViewController *KTMakeUsage(void);
UIViewController *KTMakeCollect(BOOL hidden);   // the messages the host hid, or those deleted for everyone
void KTInstallCollect(void);
BOOL KTForgetGone(NSArray<NSNumber *> *logs);   // no longer kept: the user deleted them here; YES = there were some
id KTChatWith(int64_t room);
BOOL KTOpenAt(int64_t room, int64_t log);
void KTInstallExport(void);
UIViewController *KTMakeExport(void);
void KTExportFiles(UIViewController *page, NSArray<NSString *> *paths, NSString *name);
NSArray<NSString *> *KTLogFiles(void);   // this launch, then the one before; only those that exist
void KTSaveFile(UIViewController *v, NSURL *file, NSURL *thenRemove, NSString *said);
// Backup (Backup.m)
NSDictionary *KTAllSettings(void);
void KTReplaceSettings(NSDictionary *d);
NSData *KTGoneOut(void);
int64_t KTGoneIn(NSData *d);
void KTSaveBackup(UIViewController *v);
void KTOpenBackup(UIViewController *v, void (^done)(void));
void KTInstallExtras(void);
void KTExtrasChanged(void);
void KTInstallStay(void);
void KTAskNotifications(void (^done)(BOOL ok));
UIViewController *KTTop(void);
int64_t KTLogID(void *msg);          // 0 = not a message the server knows
int64_t KTAuthorOf(void *msg);       // who sent it, 0 = not known
BOOL KTIsGone(int64_t log);          // deleted for everyone or hidden by the host, only kept here
void KTKeepGone(int64_t log);        // any thread
// Messages the host hid (Hidden.m)
void KTInstallHidden(void);
BOOL KTHiddenBy(int64_t log, int64_t *who);   // is it kept for that reason, and who hid it (0 = not known); any thread
void KTForgetHidden(NSArray<NSNumber *> *logs);
NSUInteger KTHiddenCount(void);
NSUInteger KTHeldNow(void);           // messages not sent in a room that is locked, since the app was started
NSUInteger KTKeptNow(BOOL hidden);   // messages kept since the app was started: hidden ones, or deleted ones
void KTHiddenReload(void);
BOOL KTHiddenRewrite(void);
NSData *KTHiddenOut(void);
BOOL KTHiddenIn(NSData *d);
void KTShowPerson(UIView *from, int64_t user, NSString *says);   // main thread: `says` with the name for %@, and a way to the profile
NSString *KTPersonIn(id chat, int64_t user);   // main thread; nil = not known
void KTOnScreen(const char *cls, void (^then)(UIView *v));   // `then` runs each time a view of this class comes on screen; once per class
int KTHook(const char *cls, const char *sel, IMP now, void **old);   // 1 = done; only when the class has the method itself
BOOL KTHistoryStopped(void);         // it died while decoding, so it stays off until asked again
void KTHistoryAgain(void);
BOOL KTCleanMovie(NSURL *file, BOOL keepPair, const char *from);   // in place; NO = the information could not be removed
void KTInfoFailed(BOOL video);
NSURL *KTCopyFolder(void);           // a new empty folder for one cleaned copy
NSString *KTText(uint64_t a, uint64_t b);   // Swift String (borrowed) -> NSString
void KTInstallCounts(void);
void KTInstallKeychain(void);
void KTInstallTabs(void);
void KTInstallGroup(void);
void KTGroupCounts(int *asked, int *replaced, int *missing);   // of the folder shared with the extensions
void KTSendReadTo(UIViewController *room, int64_t upTo, void (^done)(int));   // only up to this message; 0 = all of it. The same answers
int KTLimitSync(const uint8_t *packet, void *session, int64_t room, int64_t upTo);   // 0 = about another room, 1 = done, 2 = could not be changed: do not send it
void KTLimitRead(int64_t room, int64_t upTo);   // for a moment the app takes nothing after this message as read there; 0 = no limit there any more
int64_t KTCountOthers(int64_t room, int64_t after, int64_t upTo);
void KTPickReadIn(UIViewController *room);
void KTPickOver(UIViewController *room);   // the room goes away
void KTPickLine(UITableViewCell *cell, int64_t log);
int64_t KTLogOf(UITableViewCell *cell);
void KTInstallMore(void);
UIViewController *KTMakeMoreSettings(void);
void KTInstallGames(void);
void KTFeedShown(UICollectionView *v);
void KTInstallFeed(void);
void KTInstallQuiet(void);
void KTQuietChanged(void);
UIViewController *KTMakeReports(void);
UIViewController *KTMakeReport(int64_t room);
void KTSendRead(UIViewController *room, void (^done)(int));   // 0 = failed, 1 = sent, 2 = the app had nothing to report, 3 = the user left meanwhile
void KTSay(NSString *t);             // a short notice, main thread
BOOL KTSwiftString(NSString *s, uint64_t out[2]);
void KTDropString(uint64_t s[2]);
void KTCheckMembers(UIViewController *room);
id KTRoomOf(UIViewController *v);
extern volatile double KTSyncSent;   // when the app last sent a message sync
UIViewController *KTMakeTabSettings(void);
void KTTabsChanged(void);
void KTFullCounts(UITableViewCell *cell);
void KTSetReaders(UITableViewCell *cell, int64_t log, int64_t author);
void KTInstallJoined(void);
void KTInstallBlank(void);
NSCharacterSet *KTBlanks(void);      // blanks, and what is put around them
void KTSetJoined(UITableViewCell *cell, int64_t log);
NSArray<NSArray *> *KTHistory(void *msg);
void KTEdited(void *msg, NSString *now);   // before the text of a message changes, any thread
void KTForgetEdit(int64_t log);
void KTForgetEdits(void);
NSUInteger KTEditCount(void);
NSDictionary *KTEditsOut(void);
int64_t KTEditsIn(NSDictionary *d);
BOOL KTEditsRewrite(void);
void KTShowHistory(UIView *from, NSArray<NSArray *> *h);
NSUInteger KTMarkCount(void);
UIViewController *KTMakeScenes(void);   // "가상 대화"
UIViewController *KTMakeSettings(void);
