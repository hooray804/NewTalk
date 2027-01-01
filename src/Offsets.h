// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Every position in KakaoTalk 26.11.2 (2026.12.22.1) that is used here: addresses from the start of the executable, and places inside its objects.
// The tweak includes this file and tools/patch.py reads it, so each number stands on a line of its own: #define OFF_NAME number

// What patch.py adds to the executable, and Switches.m finds there
#define OFF_TABLE               0x7000      // how many sites, and where the slot is; in the zero padding behind the load commands
#define OFF_CODE                0x7100      // the stubs, up to OFF_TEXT
#define OFF_TEXT                0x8000      // the app's own code begins
#define OFF_SLOT                0x8ff3800   // zero-filled tail of __DATA, after the last section, which ends at 0x8ff37f8 (26.11.2)
#define OFF_SLOT_HITS           64          // in the slot, for up to 64 sites: switch bytes, then hit counters, pass counters, callback pointers
#define OFF_SLOT_PASS           320
#define OFF_SLOT_CALL           576

// Functions and data of the app that the tweak uses
#define OFF_ENTER_ROOM          0xc455c0    // BaseChattingViewController.ensureChatOnRoomIfPossible()
#define OFF_LEAVE_ROOM          0x357c80    // ChatRoomController: reports leaving the room
#define OFF_EDIT_HISTORY        0x4bc1e0c   // ChatMessage: decodes the history of edits
#define OFF_CANCEL_REQUEST      0x2fc092c   // CarriageController.cancelRequest(withID:)
#define OFF_JAIL_CHECK          0x637d40    // the jailbreak check
#define OFF_CLIENT              0x2fa6894   // LocoClient: its one object
#define OFF_CLIENT_STATE        0x2fa6b18   // LocoClient: its login status
#define OFF_PING                0x7516c8    // LocoPingHelper: its one object
#define OFF_PING_FORCE          0x751ba8    // LocoPingHelper.forcePing()
#define OFF_LOGIN               0x60e328    // LocoSessionStarter.start()
#define OFF_STRATEGY            0x77d204    // LocoLoginStrategy: its one object
#define OFF_ACCOUNT             0x7184c4    // the one object with the state of the account
#define OFF_NAVIGATOR           0x49c7c8    // AppNavigator: its one object
#define OFF_MOVE_TO_ROOM        0x49d784    // AppNavigator.moveToChatRoom(...)
#define OFF_SHOW_PROFILE        0xdc9938    // ChattingTableViewController: opens the profile of a user
#define OFF_UNSENT_CLICKS       0x42c4604   // IntickerMultiClickItemViewModel: its private `tempCount`, the taps that are not sent yet
#define OFF_SET_CLICKS          0x42c3d18   // the same: sets `count`, which has no setter with a name
#define OFF_SET_MY_CLICKS       0x42c3db8   // the same for `myCount`
#define OFF_DATA_CLASS          0x4ce7668   // TalkDataManager: its class
#define OFF_DATA                0x4ce35f0   // TalkDataManager.shared
#define OFF_DATA_CONTEXT        0x4ce37d4   // TalkDataManager.viewContext
#define OFF_MESSAGE_CLASS       0x4bc829c   // ChatMessage: its class
#define OFF_MESSAGE_FETCH       0x800378    // ChatMessage.fetch(_:)
#define OFF_RECORD              0x4ad8554   // the kind of record of an ordinary message
#define OFF_RECORD_OPEN         0x4aef21c   // the same for open chats
#define OFF_RECORD_TABLE        0x81aaf90   // data: what makes a record a record
#define OFF_FILTER_MAKE         0x4ae4868   // a filter for the fetch
#define OFF_FILTER_DROP         0x5c1c48

// Places in the app's code that a call comes from
#define OFF_EDIT_ARRIVED        0x82f620    // sets an edited text: one that just arrived
#define OFF_EDIT_ANSWERED       0x80440c    // the same: from a sync or for an own edit
#define OFF_READ_NOW_FROM       0x73435c    // handle(decunreadResponses:), from here
#define OFF_READ_NOW_TO         0x7346ac    // to here
// To SyncMessageManager: a room's menu, editing the list (two), open chats, archive, a chat's actions, AI summary
#define OFF_ASKED               {0x6a4328, 0xa5fa90, 0x137d908, 0x13d2dec, 0xabc634, 0x5fa4e4, 0xae24b8}
// Straight to the sync: "모두 읽음" for the channels, in the list and on their own page
#define OFF_ASKED_ALL           {0xa5cbb4, 0xa0f4a8}
// Where a room is marked as seen, from and to: because it was looked at (the last one is Siri reading messages out), and because an own message went out
#define OFF_SEEN                {0xc57e54, 0xc57f54}, {0xc59474, 0xc5952c}, {0xc90490, 0xc90558}, {0x11e7588, 0x11e7650}, {0x11e8b38, 0x11e8c0c}, {0x72c640, 0x72c650}, {0x94741c, 0x947a6c}
#define OFF_SEEN_SENDING        {0x7038f0, 0x7043f4}, {0x7053e8, 0x705e20}

// Places inside the app's objects
#define OFF_PACKET_ID           0x14        // LocoPacket.header: the number of the request
#define OFF_NO_EMOTICON         0xe66b64    // ChatInputController: no emoticon is chosen to go out with the text
#define OFF_INPUT_HAS_CONTENTS  0x340       // ChatInputTextView, from its class: BaseTextView.hasContents in the table of methods
#define OFF_PACKET_METHOD       0x20        // LocoPacket.header.method, a String
#define OFF_PACKET_BODY         0x30        // LocoPacket.body, a Data
#define OFF_WRITE_ROOM          0x0         // the requests that send a message: the room, "noSeen", the scope
#define OFF_WRITE_NOSEEN        0x24
#define OFF_WRITE_SCOPE         0x28
#define OFF_FORWARD_ROOM        0x0
#define OFF_FORWARD_NOSEEN      0x14
#define OFF_MEDIA_ROOM          0x0
#define OFF_MEDIA_NOSEEN        0x14
#define OFF_MEDIA_SCOPE         0x3c
#define OFF_SECRET_ROOM         0x0
#define OFF_SECRET_NOSEEN       0x60
#define OFF_POST_ROOM           0x28        // the older upload
#define OFF_POST_NOSEEN         0x40
#define OFF_POST_SCOPE          0x7c
#define OFF_QUICK_ROOM          0x130       // a reply typed into a notification: the room
#define OFF_PROFILE_POST_KIND   0x59        // a post of a profile: 2 picture, 3 video
#define OFF_STRATEGY_STATE      0x10        // LocoLoginStrategy: the object that knows about changes of network
#define OFF_ACCOUNT_REFUSED     0x10        // the state of the account: the server refused it

// Sites patched by patch.py, named like KTSite... in KT.h. EXIT: where the stub goes on instead. ELSE: where the replaced branch leads.
#define OFF_SITE_DELETED            0x82eca8
#define OFF_EXIT_DELETED            0x82ef74
#define OFF_SITE_TYPING             0xdf36e4
#define OFF_SITE_REPLY              0x307379c
#define OFF_SITE_ENTER              0xc455e4
#define OFF_EXIT_ENTER              0xc45784
#define OFF_SITE_ENTER_ALL          0xc58a60
#define OFF_EXIT_ENTER_ALL          0xc589e8
#define OFF_ELSE_ENTER_ALL          0xc58c04
#define OFF_SITE_REFRESH            0x3574c8
#define OFF_EXIT_REFRESH            0x357580
#define OFF_SITE_LAUNCH_BADGE       0x779d88
#define OFF_EXIT_LAUNCH_BADGE       0x779e28
#define OFF_SITE_SYNC_MESSAGES      0x305730
#define OFF_ELSE_SYNC_MESSAGES      0x30584c
#define OFF_SITE_SYNC_BADGE         0x2fdf6c
#define OFF_SITE_ROW                0xda472c
#define OFF_SITE_PACKET             0x2fd33a4
#define OFF_EXIT_PACKET             0x2fd3950
#define OFF_SITE_MENTION            0x15ef140
#define OFF_ELSE_MENTION            0x15ef154
#define OFF_SITE_ANSWER             0x72c94c
#define OFF_SITE_UPLOAD             0x42d830
#define OFF_SITE_UPLOAD_OLD         0x70ccc8
#define OFF_SITE_UPLOAD_SECRET      0x70e448
#define OFF_SITE_UPLOAD_SHARE       0x70f9b4
#define OFF_SITE_PROFILE_SAVE       0x40d0a14
#define OFF_SITE_POST_IMAGE         0x3f7ac10
#define OFF_SITE_POST_VIDEO         0x3f827bc
#define OFF_SITE_SAVE_IMAGE         0x3f7b084
#define OFF_ELSE_SAVE_IMAGE         0x3f7b154
#define OFF_SITE_SAVE_VIDEO         0x3f82f40
#define OFF_ELSE_SAVE_VIDEO         0x3f83050
#define OFF_SITE_SHORTS             0x17797f0
#define OFF_ELSE_SHORTS             0x1779904
#define OFF_SITE_COMMUNITY          0x13b5658
#define OFF_EXIT_COMMUNITY          0x13b56c4
#define OFF_SITE_RECOMMEND          0x13b592c
#define OFF_EXIT_RECOMMEND          0x13b5bb8
#define OFF_SITE_POSTS              0x13b1f78
#define OFF_EXIT_POSTS              0x13b1f88
#define OFF_SITE_REACT              0x7ce484
#define OFF_SITE_REACT_OLD          0x7df140
#define OFF_SITE_REACTION           0x7df88c
#define OFF_EXIT_REACTION           0x7df8f0
#define OFF_SITE_REPLY_START        0xc6e604
#define OFF_EXIT_REPLY_START        0xc6e77c
#define OFF_SITE_COMMENT            0xc70544
#define OFF_EXIT_COMMENT            0xc706c0
#define OFF_SITE_OPEN_ROOM          0x7620a4
#define OFF_SITE_ONE_TO_ONE         0x346e48
#define OFF_EXIT_ONE_TO_ONE         0x346e68
#define OFF_SITE_MY_COUNT           0x346eb8
#define OFF_EXIT_MY_COUNT           0x346ec0
#define OFF_SITE_WRITE              0x309f4fc
#define OFF_SITE_FORWARD            0x3009fe4
#define OFF_SITE_MEDIA              0x30262b4
#define OFF_SITE_SECRET             0x3067a0c
#define OFF_SITE_POST               0x309cc70
#define OFF_SITE_JAIL               0x637d58
#define OFF_EXIT_JAIL               0x637e8c
#define OFF_SITE_SHORT_AD           0x47b38ec
#define OFF_EXIT_SHORT_AD           0x47b3a70
#define OFF_SITE_TAB_NOTICE         0x15cbe3c
#define OFF_EXIT_TAB_NOTICE         0x15cc010
#define OFF_ELSE_TAB_NOTICE         0x15cbf88
#define OFF_SITE_MORE_AD            0x32f3ae0
#define OFF_SITE_FRIENDS_AI         0x29d4ca0
#define OFF_SITE_RECOMMEND_FRIENDS  0x29efd44
#define OFF_EXIT_RECOMMEND_FRIENDS  0x29efd9c
#define OFF_SITE_GAMES              0x87ad00
#define OFF_SITE_GAMES_NEXT         0x865be8
#define OFF_EXIT_GAMES_NEXT         0x865c04
#define OFF_SITE_SERVICES           0x32f43b4
#define OFF_SITE_SNOW               0x66b094
#define OFF_SITE_SYNC_ASKED         0x36e844
#define OFF_SITE_QUICK_REPLY        0x62dd70
#define OFF_SITE_FEED               0x27f4db4
#define OFF_SITE_HIDDEN             0x82f0c8
#define OFF_EXIT_HIDDEN             0x82f33c
#define OFF_SITE_HIDDEN_MANY        0x8305dc
#define OFF_ELSE_HIDDEN_MANY        0x8305f4
#define OFF_EXIT_HIDDEN_MANY        0x830694
#define OFF_SITE_KICK_TEXT          0x4b24084
#define OFF_SITE_VISIT              0x10809c
#define OFF_EXIT_VISIT              0x10810c
#define OFF_SITE_VISIT_LATER        0x108ee4
#define OFF_EXIT_VISIT_LATER        0x108fa0
#define OFF_SITE_PUNG_SEEN          0x4392d70
#define OFF_SITE_TYPERS             0xe01300
