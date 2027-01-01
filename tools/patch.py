# Copyright (c) 2027 hooray804
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.
# This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

"""patch.py [--check] <KakaoTalk binary>: switchable patches for KakaoTalk 26.11.2 (2026.12.22.1).
Each site branches to a small stub in the empty header padding. The stub reads a switch byte that the dylib owns
(0 = feature on, so a dylib problem never exposes a read), counts the hit, then either does the replacement or runs the original instruction.
Every site is verified against the original bytes first; nothing is written unless all match."""
import pathlib, re, struct, sys, types
try: numbers = (pathlib.Path(__file__).resolve().parent.parent / 'src' / 'Offsets.h').read_text(encoding='utf-8')
except OSError: sys.exit('STOP: src/Offsets.h not found. Keep this script in the folder it came in. Nothing written.')
OFF = types.SimpleNamespace(**{name: int(n, 0) for name, n in re.findall(r'^#define OFF_(\w+) +(0x[0-9a-f]+|\d+)\b', numbers, re.M)})   # all positions in the app
I = lambda h: struct.unpack('<I', bytes.fromhex(h))[0]
RET, MOV_W1_0, MOV_X23_X1 = 0xd65f03c0, 0x52800001, 0xaa0103f7
MOV_X22_X23, MOV_X25_X24, MOV_X25_X0, MOV_X19_X0, STUR_ZERO_FP_58 = 0xaa1703f6, 0xaa1803f9, 0xaa0003f9, 0xaa0003f3, 0xf81a83bf
TABLE, CODE, TEXT, SLOT, HITS, PASS, CALL, MOST = OFF.TABLE, OFF.CODE, OFF.TEXT, OFF.SLOT, OFF.SLOT_HITS, OFF.SLOT_PASS, OFF.SLOT_CALL, 64   # MOST: how many sites fit
# (name, site, original bytes, action, how to run the original instruction)
#   action: list of words, 'next' (go on after the site) and ('b', target), or one of ('b', target[, words]), ('ask', register, target[, words, second register, third register]), ('maybe', register, target[, words, second register]), ('replace', register, register[, words, target, third register]); None and 'report' only watch.
#   original: 'copy' or (inverted-condition word that skips 8 bytes, target)
SITES = [
  # updateChatRewriteMessage(_:byHost:): right after the app worked out which message to delete (x0 = its log ID).
  # Tell the dylib that ID, the notice (x21) and whether the host did it (x19). Unless it answers 0, take the app's own "no such message" exit, so the
  # stored original is kept.
  ('keep deleted messages', OFF.SITE_DELETED, None, ('ask', 0, OFF.EXIT_DELETED, [], 21, 19), 'copy'),
  # SendTypingActionUseCase.onTypingAction(type:): the only place that sends "typing".
  ('typing', OFF.SITE_TYPING, 'e923ba6dfa6701a9f85f02a9f65703a9', [RET], 'copy'),
  # Reply to each received message: encode notiRead = false. The request does not say which room, so the dylib goes by the room on screen.
  ('read: message reply', OFF.SITE_REPLY, '81024039b6ffff97fd7bc1a8', ('ask', 20, OFF.SITE_REPLY + 4, [MOV_W1_0]), 'copy'),
  # ensureChatOnRoomIfPossible(): the app's own "not needed" exit.
  ('read: room enter', OFF.SITE_ENTER, '010d0054f30314aab4300194a00c00b4', ('b', OFF.EXIT_ENTER), (0x54000040, OFF.EXIT_ENTER)),
  # updateChatRoom(_:): every room-enter report passes here. Take the app's own "could not enter" exit, which still tells the caller: a team room
  # asks for its details (old-message bar, host) after that, whether or not entering worked. The dylib lets the site above through, so only this one blocks.
  ('read: room enter (all paths)', OFF.SITE_ENTER_ALL, '280d00373a0f40f9200740ade08713ad', ('b', OFF.EXIT_ENTER_ALL), (0x36000048, OFF.ELSE_ENTER_ALL)),
  # requestUpdateSeen(withChatRoomID:completion:): the 10 second refresh; the app's own "not connected" exit. x25 = the room's ID.
  ('read: 10 s refresh', OFF.SITE_REFRESH, None, ('ask', 25, OFF.EXIT_REFRESH), (0x35000053, OFF.EXIT_REFRESH)),
  # Launch badge sync, once per room: the app's own "room not found" exit, which goes on to the next room. x0 = the room, owned here: the dylib
  # releases it when it says no.
  ('read: launch badge sync', OFF.SITE_LAUNCH_BADGE, '000500b4f40300aad95646a9', ('ask', 0, OFF.EXIT_LAUNCH_BADGE), (0xb5000040, OFF.EXIT_LAUNCH_BADGE)),
  # syncMessages(chat:byForce:_:): the app's own "this kind of room has nothing to sync" exit. The dylib is asked for each room (x25 = the chat)
  # and answers 0 to let this one go out; without an answer it is held back.
  ('read: message sync', OFF.SITE_SYNC_MESSAGES, '75908095e0080036e04d7f95', ('ask', 25, OFF.SITE_SYNC_MESSAGES + 4), (0x37000040, OFF.ELSE_SYNC_MESSAGES)),
  # Counted only, for diagnosis.
  ('count: syncBadge', OFF.SITE_SYNC_BADGE, None, None, 'copy'),
  # Chat table, cellForRow: x0 = the message for the row. Only reported to the dylib.
  ('report: cell message', OFF.SITE_ROW, None, 'report', 'copy'),
  # LocoSession.writePacket(_:): x0 = the packet about to be sent. The dylib counts it by its command name, and answers 1 for a message to a room
  # where sending is off: then the function returns without writing. Nothing but the prologue has run. x20 = the session, given as well.
  ('packet sent', OFF.SITE_PACKET, None, ('maybe', 0, OFF.EXIT_PACKET, [], 20), 'copy'),
  # Loading the names for the @ list: a one-to-one room skips its members (tbnz w0, #0, 0x15ef154). Go on as a group room does;
  # the next checks still leave out open one-to-one rooms and the room with oneself. (26.11.2)
  ('mention in one-to-one', OFF.SITE_MENTION, 'a0000037e00314aa1ee83495200a0036', ('b', OFF.SITE_MENTION + 4), (0x36000040, OFF.ELSE_MENTION)),
  # Inside handle(chatOnRoomResponse:for:in:), which only runs when the server let us in.
  ('report: enter answered', OFF.SITE_ANSWER, 'c2a645391f00026b', 'report', 'copy'),
  # Uploading a message's file: x0, x1 = its path (Swift String?), just worked out and not read yet. Reported with the message.
  ('report: upload', OFF.SITE_UPLOAD, 'f60300aaf90301aaa6877b95', ('report', 20), 'copy'),
  ('report: upload (older way)', OFF.SITE_UPLOAD_OLD, 'f50300aaf90301aae80240f9', ('report', 19), 'copy'),
  ('report: upload (secret chat)', OFF.SITE_UPLOAD_SECRET, 'f30300aaf80301aa680340f9', ('report', 23), 'copy'),
  ('report: upload (shared)', OFF.SITE_UPLOAD_SHARE, 'fb0300aafa0301aae80240f9', ('report', 23), 'copy'),
  # Viewer for a profile picture or background, as it appears: menu(edit: w0, save: w1), both "is it mine". Always offer save.
  ('save in profile viewer', OFF.SITE_PROFILE_SAVE, '01010012f40315aae20317aa', [0x52800021, 'next'], 'copy'),
  # Menu of a profile post with a picture or a video, at the common exit: x19 = the list to return, x21 = the post.
  ('save in picture post', OFF.SITE_POST_IMAGE, 'e00313aafd7b48a9f44f47a9', ('replace', 19, 21), 'copy'),
  ('save in video post', OFF.SITE_POST_VIDEO, 'e00313aafd7b48a9f44f47a9', ('replace', 19, 21), 'copy'),
  # Building the model of a picture or video post: the app's object that does the saving is made only for one's own posts (tbz w20 = is it mine).
  ('saving a picture post', OFF.SITE_SAVE_IMAGE, '94060036b703183848008052a8831638', ['next'], (0x37000054, OFF.ELSE_SAVE_IMAGE)),
  ('saving a video post', OFF.SITE_SAVE_VIDEO, '94080036b703183848008052a8831638', ['next'], (0x37000054, OFF.ELSE_SAVE_VIDEO)),
  # Open chat tab. The list of inner screens leaves out short form when it is not available (tbnz w0 = available): go on as if it is not.
  ('no short form', OFF.SITE_SHORTS, 'a0080037080080d2760a40f9df0208eb', ['next'], (0x36000040, OFF.ELSE_SHORTS)),
  # Building the community posts and the recommended posts below the rooms: the app's own "no posts" exits (tbz w0 = there are some).
  ('no community posts', OFF.SITE_COMMUNITY, '60030036f40313aa62faff97f40300aa', ('b', OFF.EXIT_COMMUNITY), (0x37000040, OFF.EXIT_COMMUNITY)),
  ('no recommended posts', OFF.SITE_RECOMMEND, '60140036662e0094f80300aa40470390', ('b', OFF.EXIT_RECOMMEND), (0x37000040, OFF.EXIT_RECOMMEND)),
  # fetchNextFeedItems(force:): the app's own "already loading" exit (tbnz w0 = is loading), when the dylib says so.
  ('fewer requests for posts', OFF.SITE_POSTS, '80000037d42a40f990400094e0000036', ('ask', 0, OFF.EXIT_POSTS), (0x36000040, OFF.EXIT_POSTS)),
  # A reaction is sent: x0 = the room's ID, x28 = what (0 add, 1 add as well, 2 remove). All arguments are saved by then.
  ('report: reaction', OFF.SITE_REACT, '880240f9c8a600f96f0e009408805ff8', ('report', 28), 'copy'),
  # The older way: x0 = which (0 = take back), x1 = the room's ID.
  ('report: reaction (older way)', OFF.SITE_REACT_OLD, 'fb0300aaec10e197f010e19790cf0390', ('report', 26), 'copy'),
  # A message was deleted for everyone and only kept here: no reactions, replies or comments on it. Asked with the message once x30 is saved;
  # each takes the function's own early exit. Every reaction, new or older way, first works out the room (x20 = the message);
  # answer "no room", and all six callers stop by themselves. Reply (x1), comment (x0).
  ('gone: reaction', OFF.SITE_REACTION, 'f30300aa80e3e39708d940f9', ('ask', 20, OFF.EXIT_REACTION), 'copy'),
  ('gone: reply', OFF.SITE_REPLY_START, 'f30301aa280040f97aa8d197', ('ask', 1, OFF.EXIT_REPLY_START), 'copy'),
  ('gone: comment', OFF.SITE_COMMENT, 'f50314aaaa40d497aaa0d197', ('ask', 0, OFF.EXIT_COMMENT), 'copy'),
  # showPush(...markRead:...): a message for the room on screen adds nothing to its unread count (w8 = is it on screen). Count it as well.
  ('count in an open room', OFF.SITE_OPEN_ROOM, 'c83641393b008052e8000037', ('ask', 21, OFF.SITE_OPEN_ROOM + 4, [0x52800008]), 'copy'),
  # The number beside a message: somebody else's message in a one-to-one room gets none (cbz w0 = other rooms): go on as in other rooms.
  ('count in one-to-one rooms', OFF.SITE_ONE_TO_ONE, '00010034e0031aaaac877f95', ('ask', 26, OFF.EXIT_ONE_TO_ONE), (0x35000040, OFF.EXIT_ONE_TO_ONE)),
  # Then it asks the room (x26) how far I have read, and adds me if told to (w23). The dylib answers both, knowing the author (x24); x1 = 0 leaves w23 as the app had it (cbz x1).
  ('count me as well', OFF.SITE_MY_COUNT, 'e0031aaa698e7f95e50300aa', ('replace', 26, 24, [0xb4000041, MOV_X23_X1], OFF.EXIT_MY_COUNT), 'copy'),
  # The requests that send a message (x24), where the value of "noSeen" is read for writing: text, forwarded, picture and video, secret chat, older upload.
  # Without it the server marks everything before my message as read. The dylib answers with the value to send.
  ('no read with: message', OFF.SITE_WRITE, '0093403988008052de25ff97', ('replace', 24, 24), 'copy'),
  ('no read with: forwarded', OFF.SITE_FORWARD, '0053403968008052a8c31b38', ('replace', 24, 24), 'copy'),
  ('no read with: media', OFF.SITE_MEDIA, '005340396800805294080094', ('replace', 24, 24), 'copy'),
  ('no read with: secret chat', OFF.SITE_SECRET, '00834139280180529a040094', ('replace', 24, 24), 'copy'),
  ('no read with: older upload', OFF.SITE_POST, '000341398801805237040094', ('replace', 24, 24), 'copy'),
  # The app's own jailbreak check, just after its start: its "yes" exit, only when the dylib says so (a test of what follows). Never without the dylib.
  ('jailbreak check', OFF.SITE_JAIL, '540280d21400faf2000080d2', ('maybe', 20, OFF.EXIT_JAIL), 'copy'),
  # Building the list of short forms: the branch for a place that waits for an ad (type "contentAD"). It would stay black, so take the exit the
  # other types have for an item without content, which goes on to the next one; that exit wants x22 and x25 set first.
  ('no ad places in short form', OFF.SITE_SHORT_AD, 'e00313aae10740f9e924ff96', ('b', OFF.EXIT_SHORT_AD, [MOV_X22_X23, MOV_X25_X24]), 'copy'),
  # addBottomBannerViewIfNeeded(): the notice above the tab bar about an event or an ad (tbz w0 = these notices are in use). Leave without one.
  ('no notice above the tabs', OFF.SITE_TAB_NOTICE, '600a0036d383c297f70300aa', ('b', OFF.EXIT_TAB_NOTICE), (0x37000040, OFF.ELSE_TAB_NOTICE)),
  # More tab: the ad's place starts with a guessed height of 217 until the answer is in (x8, stored for the first value). Start with 0, as its
  # sister above does, so nothing jumps.
  ('no guessed height in More', OFF.SITE_MORE_AD, 'a8831af8217702b0218047f9', [STUR_ZERO_FP_58, 'next'], 'copy'),
  # Friends tab. The group "AI" gets its people here (x26 = how many): go on as if there were none, which leaves the group out.
  ('no AI group in friends', OFF.SITE_FRIENDS_AI, 'ba0a40f939c00290399744f95a0700b4', [0xd280001a, 'next'], 'copy'),
  # The rows above the friends (birthdays, recommended friends, channels) are made when there is something to count: skip the recommended ones (x19 = how many).
  ('no recommended friends row', OFF.SITE_RECOMMEND_FRIENDS, '7f0600f1ab020054e00317aa9981e494', ('b', OFF.EXIT_RECOMMEND_FRIENDS), 'copy'),
  # More tab: its pages come from the server as names, and one function turns a name into a page: 2 = games, 4 = a name the app does not know (w8).
  # Make games such a name: no chip for it, and a link to it opens the first page, as for any unknown one.
  ('no games page in More', OFF.SITE_GAMES, '8032889afd7b41a9f44fc2a8c0035fd6', [0x9a883280, 0x7100081f, 0x1a800100, 'next'], 'copy'),
  # Tapping the tab again, at the top, goes to the next page (x21 = its place in the list), and to the first one when that is unknown. Step over it instead.
  ('More tapped again: skip games', OFF.SITE_GAMES_NEXT, '081c00121f110071e003801a02000014', [0x12001c08, 0x7100111f, 0x54000040, 'next', 0xaa1503f4, ('b', OFF.EXIT_GAMES_NEXT)], 'copy'),
  # The groups of services in the More tab (x0 = the list), each time the screen reads them. The dylib puts them into the user's order.
  ('report: services in More', OFF.SITE_SERVICES, 'fd7b43a9f44f42a9f65741a9ff030191', ('report', 0), 'copy'),
  # "May it snow in rooms now?" (a flag of the account and the setting under Lab): always yes.
  ('snow in rooms', OFF.SITE_SNOW, 'f657bda9f44f01a9fd7b02a9fd830091', [0x52800020, RET], 'copy'),
  # SyncMessageManager.sync(objectID:byForce:completion:): x0 = the room's object ID, with the frame set up, so the dylib can tell who called.
  ('report: sync asked for', OFF.SITE_SYNC_ASKED, 'f70300aaacffff97f60300aaf50301aa', 'report', 'copy'),
  # A reply typed into a notification, which goes out by HTTP: w25 = its "noSeen", x22 = the task (the room's ID at +0x130), x21 = 1 for an ordinary room. (26.11.2)
  ('no read with: reply in a notification', OFF.SITE_QUICK_REPLY, 'f9079f1ad5a640f9000080d206b57295', ('replace', 22, 21, [MOV_X25_X0], OFF.SITE_QUICK_REPLY + 4), 'copy'),
  # News in the friends tab: each entry of the answer has a type, read here (x0): 0 = a friend's post, 6 = one the server recommends, 7 = the friends' 24 hour
  # pictures; 1 to 5, 8 and 9 = status messages, birthdays, recommended friends, short form, ad, short video, channel; 10 = a type the app does not know,
  # which it leaves out by itself. Make all but 0, 6 and 7 such a type. An answer without any entry counts as an error, and nothing more is loaded: so the
  # last one (x27 of x26) stays as it is while the list made so far (x21) is empty. (26.11.2)
  ('only posts of friends', OFF.SITE_FEED, '081c409269ec01d029693a918a000010', [0x92401c08, 0xf94002a9, 0xf9400929, 0xcb1b034a, 0xaa0a0129, 0xb40000c9, 0x52801831, 0x1ac82631, 0x7200023f, 0x52800150, 0x9a901108, 'next'], 'copy'),
  # Open chats: the host or a co-host hid a message. x0 = its log ID, x19 = the notice: the app's own "no such message" exit, as above. (26.11.2)
  ('keep hidden messages', OFF.SITE_HIDDEN, 'fa0300aaf40313aacb340e9586a0eb97', ('ask', 0, OFF.EXIT_HIDDEN, [], 19), 'copy'),
  # Several hidden at once: a loop over the messages found. x26 = the log ID of this one, x21 = the notice: what the loop does with one that is hidden already.
  ('keep hidden messages (several)', OFF.SITE_HIDDEN_MANY, 'c00000b46507e09736e4df97080146f9', ('ask', 26, OFF.EXIT_HIDDEN_MANY, [], 21), (0xb5000040, OFF.ELSE_HIDDEN_MANY)),
  # The text of the notice that somebody was removed from an open chat, just made (x0, x1, owned; x19 = the notice, whose author did it). The dylib may give another. (26.11.2)
  ('who removed somebody', OFF.SITE_KICK_TEXT, 'f30300aaf40301aa', ('replace', 0, 1, [MOV_X19_X0], OFF.SITE_KICK_TEXT + 4, 19), 'copy'),
  # A friend's profile is loaded with one of two requests: one counts as a visit ("TODAY"), the other, which the app uses for a reload, does not.
  # Where the app takes the first, go on with the second. Where it sends the visit by itself later, leave before the request; that it was done is noted by then. (26.11.2)
  ('no visit to a profile', OFF.SITE_VISIT, '28008052c8e20539d49a40f9', ('b', OFF.EXIT_VISIT), 'copy'),
  ('no visit to a profile (later)', OFF.SITE_VISIT_LATER, '695241a9e8830091', ('b', OFF.EXIT_VISIT_LATER), 'copy'),
  # PungContentPilsnerService.consumeFriend(pungID:), which tells the author that I have seen the pung: done at once, without an error. An async function:
  # the next step is in the second word of its context (x22), the error goes in x20. Nothing was changed yet at its first instruction.
  ('pung not reported as seen', OFF.SITE_PUNG_SEEN, 'bd0344b2ff8300d1fd7b01a9', [0xf94006c0, 0xd2800014, 0xd61f0000], 'copy'),
  # TypingMembersStatusPublishUseCase works out what "... is typing" says: tell the dylib which object it is (x20), on the thread it belongs to.
  ('report: who is typing', OFF.SITE_TYPERS, '8002138ba1c301d1f19bc897', ('report', 20), 'copy'),
]
BEFORE = {OFF.SITE_SYNC_MESSAGES: 4}                # the original bytes above start this much before the site
EXPECT = {OFF.SITE_REFRESH: 'd305003476', OFF.SITE_SYNC_BADGE: 'ff4303d1', OFF.SITE_DELETED: 'f80300aa', OFF.SITE_ROW: 'fa0300aa', OFF.SITE_PACKET: 'f30300aa'}
# Functions the dylib calls itself: ensureChatOnRoomIfPossible(), ChatMessage's edit history decoder,
# LocoPingHelper (its one object, and forcePing()), ChatRoomController's "left the room" (reports it, then clears onlineChatRoomID),
# LocoClient (its one object, and its login status), LocoSessionStarter.start(), the one LocoLoginStrategy, the one object with the state of the account.
CALLED = {OFF.EXIT_ENTER_ALL: 'f32f40f9d31000b4', OFF.PING: '481b04d0081144f9', OFF.PING_FORCE: 'ff8302d1f65707a9', OFF.ENTER_ROOM: 'e0031eaa', OFF.LEAVE_ROOM: 'f44fbea9fd7b01a9', OFF.EDIT_HISTORY: 'e0031eaa3186d196',
  OFF.CLIENT: 'e0031eaab01e0094', OFF.CLIENT_STATE: 'ff4301d1f44f03a9', OFF.LOGIN: 'ff0303d1fc6f06a9', OFF.STRATEGY: 'e81904d0086546f9', OFF.ACCOUNT: 'e0031eaa930f0094'}
MOV = lambda d, r: 0xaa0003e0 | r << 16 | d

def b(pc, to):
    d = (to - pc) >> 2; assert -(1 << 25) <= d < 1 << 25; return 0x14000000 | d & 0x3ffffff
def adrp(pc, to, r):
    d = (to >> 12) - (pc >> 12); return 0x90000000 | (d & 3) << 29 | (d >> 2 & 0x7ffff) << 5 | r
def stub(i, pc, site, word, action, orig):
    """Machine code for one site. x16 and x17 are free there; everything else the site needs is kept."""
    lo = SLOT & 0xfff; w = []; marks = {}; jumps = []
    at = lambda: pc + 4 * len(w)
    def slot(): w.append(adrp(at(), SLOT, 16))                        # x16 = page of the slot
    def count(t): n = (lo + t + 4*i) // 4 << 10 | 16 << 5 | 17; w.extend([0xb9400000 | n, 0x11000400 | 17 << 5 | 17, 0xb9000000 | n])   # through w17
    def callback(): w.append(0xf9400000 | (lo + CALL + 8*i) // 8 << 10 | 16 << 5 | 16)                                                 # ldr x16, [x16, #callback]
    def jump(op, label): jumps.append((len(w), op, label)); w.append(0)
    NO_CALLBACK, W17_ZERO, W17_SET = 0xb4000010, 0x34000011, 0x35000011   # cbz x16 / cbz w17 / cbnz w17
    BLR, PUSH, POP, PUSH2, POP2 = 0xd63f0200, 0xf81f0fe0, 0xf84107e0, 0xa9bf07e0, 0xa8c107e0   # push and pop x0, or x0 and x1
    kind = action[0] if isinstance(action, tuple) else action; slot()
    if kind is None: count(HITS)
    elif kind == 'report':                                            # callback(x0), or callback(x0, x1, register)
        two = isinstance(action, tuple); callback(); jump(NO_CALLBACK, 'original')
        w.extend([PUSH2, MOV(2, action[1]), BLR, POP2] if two else [PUSH, BLR, POP])
    else:
        w.append(0x39400000 | (lo + i) << 10 | 16 << 5 | 17); jump(W17_SET, 'original')   # switch byte
        if kind in ('ask', 'maybe'):                                  # callback(register): 0 = original; no callback = act, for 'maybe' original
            callback(); jump(NO_CALLBACK, 'act' if kind == 'ask' else 'original'); w.extend([PUSH2, MOV(0, action[1])] + [MOV(k, r) for k, r in enumerate(action[4:], 1)] + [BLR, 0x2a0003f1, POP2]); jump(W17_ZERO, 'original')
            marks['act'] = len(w); slot(); count(HITS); w.extend(action[3] if len(action) > 3 else []); w.append(b(at(), action[2]))
        elif kind == 'replace':                                       # x0 = callback(register, register) stands for the original instruction
            callback(); jump(NO_CALLBACK, 'original'); w.extend([MOV(k, r) for k, r in enumerate(action[1:3] + action[5:])] + [BLR]); slot(); count(HITS)
            more, to = action[3:5] or ([], site + 4); w.extend(more); w.append(b(at(), to))
        elif kind == 'b': count(HITS); w.extend(action[2] if len(action) > 2 else []); w.append(b(at(), action[1]))
        else:
            count(HITS)
            for a in action: w.append(a if isinstance(a, int) else b(at(), site + 4 if a == 'next' else a[1]))
        marks['original'] = len(w)
        if kind in ('ask', 'maybe', 'replace'): slot()                 # x16 went to the callback; otherwise it still is the page
        count(PASS)
    marks.setdefault('original', len(w))
    for k, op, label in jumps: w[k] = op | (marks[label] - k) << 5
    if orig == 'copy': w.append(word)
    else: w.append(orig[0]); w.append(b(at(), orig[1]))
    w.append(b(at(), site + 4)); return w

check = '--check' in sys.argv; path = sys.argv[-1]
with open(path, 'rb') as f: data = bytearray(f.read())
n, sz = struct.unpack_from('<II', data, 16)
if 32 + sz > TABLE - 256 or any(data[TABLE:TEXT]): sys.exit('STOP: header padding is not free. Nothing written.')
pos = 32; ok = False
for _ in range(n):
    c, s = struct.unpack_from('<II', data, pos)
    if c == 0x19 and data[pos+8:pos+24].rstrip(b'\0') == b'__DATA':
        va, vs, fo, fs, _, _, ns = struct.unpack_from('<QQQQIII', data, pos + 24); base = 1 << 32
        ends = [sum(struct.unpack_from('<QQ', data, pos + 72 + 80*k + 32)) for k in range(ns)]
        ok = max(ends) <= base + SLOT and base + SLOT + CALL + 8*MOST <= va + vs and va + fs <= base + SLOT
    pos += s
if not ok: sys.exit('STOP: no free space at the end of __DATA. Nothing written.')
pc = CODE; out = []
for i, (name, off, orig, action, how) in enumerate(SITES):
    o = bytes.fromhex(orig) if orig else bytes.fromhex(EXPECT[off])[:4]; s0 = off - BEFORE.get(off, 0); cur = bytes(data[s0:s0+len(o)])
    if cur != o: sys.exit(f'STOP {name}: unexpected bytes at {off:#x} ({bytes(data[off:off+16]).hex()}); wrong app version or already patched. Nothing written.')
    w = stub(i, pc, off, struct.unpack_from('<I', data, off)[0], action, how)
    out.append((off, struct.pack('<I', b(off, pc)))); out.append((pc, struct.pack(f'<{len(w)}I', *w)))
    print(f'ok {i} {name} @ {off:#x} -> {pc:#x}'); pc += 4 * len(w)
assert pc <= TEXT and len(SITES) <= MOST
for off, o in CALLED.items():
    if bytes(data[off:off+len(o)//2]) != bytes.fromhex(o): sys.exit(f'STOP: unexpected function at {off:#x}. Nothing written.')
out.append((TABLE, struct.pack('<4sIQ', b'KTS6', len(SITES), SLOT)))
if not check:
    for off, bs in out: data[off:off+len(bs)] = bs
    with open(path, 'r+b') as f: f.write(data)
