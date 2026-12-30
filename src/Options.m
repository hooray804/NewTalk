// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// The developer options inside the app. A released build always takes their default: all are read through one function of the shared library, which is
// pointed here once an option is changed. They stay changed after a restart; when the app then dies three times within a day, all go back to their default,
// and after four short runs one after another it is asked whether they should: a screen can become unusable without the app dying.
// They are kept in a file of their own, not in the settings: they belong to this version of the app and do not go into a backup.
#import "Page.h"
#import "Probe.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <mach-o/loader.h>
#import <sys/sysctl.h>
static const struct { const char *key; __unsafe_unretained NSString *title, *about; int group; BOOL was; } kOptions[] = {   // was: the default
    // Chats
    {"longTextViewerFind", @"전체 보기에서 텍스트 찾기", @"긴 메시지의 전체 보기 화면에 찾기 기능을 표시합니다", 0, NO},
    {"playVideoWithoutFullDownload", @"동영상 바로 재생", @"전체 다운로드를 기다리지 않고 재생합니다", 0, NO},
    {"LeverageMessageForwardableForCBT", @"공유 메시지 전달", @"공유 메시지의 메뉴에서 전달을 허용합니다", 0, NO},
    {"kLeverageMessageGrowableInNormalChatForCBT", @"일반 채팅방에서 공유 메시지 크게 표시", nil, 0, NO},
    {"ApplySpoilerWithMarkdown", @"마크다운에 스포일러 적용", @"마크다운 메시지에도 스포일러를 적용합니다", 0, NO},
    {"removePhotoMessageBackgroundColor", @"사진 배경색 제거", @"사진 메시지 뒤의 배경색을 표시하지 않습니다", 0, NO},
    {"kUseRegexInKeywordAndSearch", @"키워드와 검색에 정규식 사용", @"입력한 단어를 정규식으로 처리합니다", 0, NO},
    {"UseAppleMap", @"위치 메시지에 Apple 지도 사용", @"지도 이미지를 Apple 지도로 표시합니다", 0, NO},
    {"bubbleTranslationSameTextColorEnabled", @"번역문을 원문과 같은 색으로 표시", nil, 0, NO},
    {"kApplyMaxCountBubbleChipView", @"말풍선 태그 최대 개수 적용", nil, 0, NO},
    {"useSwipeTagMessageModify", @"태그 메시지 스와이프 변경", nil, 0, NO},
    {"reactionAnchorLiquidGlass", @"공감 선택 창 Liquid Glass", nil, 0, NO},
    {"displayExtraState", @"공감 상태 자세히 표시", nil, 0, NO},
    {"longerSummaryPreview", @"요약 미리보기 길게 표시", nil, 0, NO},
    {"ScrapRefreshTest", @"링크 미리보기 새로고침", nil, 0, NO},
    {"useSharpCard", @"샵(#)검색 카드 사용", nil, 0, NO},
    {"useGoMyChatRoomSearchOnQuickActionForCBT", @"앱 아이콘 메뉴의 나와의 채팅 검색", nil, 0, NO},
    {"UseCustomPushAlertSound", @"사용자 지정 알림음", nil, 0, NO},
    {"inputBarforceExpertMessagePurpose", @"입력창에 비즈니스 메시지 안내 표시", nil, 0, NO},
    {"kChatRoomBotAllowsMemoChat", @"나와의 채팅에서 챗봇 허용", nil, 0, YES},
    {"kChatRoomBotRemoveRecommendBot", @"추천 챗봇 제거", nil, 0, NO},
    {"kChatRoomBotHelpGuideViewWithoutUser", @"챗봇 도움말 안내 화면", nil, 0, NO},
    {"chatGPTDevMenuOn", @"ChatGPT 개발 메뉴", nil, 0, NO},
    {"loadUtilityInputBarDelay", @"입력창 도구 늦게 불러오기", nil, 0, NO},
    {"sideMenuLoadMediaDelay", @"채팅방 메뉴 미디어 늦게 불러오기", nil, 0, NO},
    {"bottomAttachViewActivationDelay", @"하단 첨부 영역 늦게 불러오기", nil, 0, NO},
    {"asyncLoggingForFirstLoad", @"첫 메시지 조회 기록 비동기 처리", nil, 0, NO},
    // Emoticons
    {"liveSticker", @"움직이는 스티커", nil, 1, YES},
    {"kIsAlwaysSendTextNEmoticon_dev", @"텍스트와 이모티콘 항상 함께 전송", nil, 1, NO},
    {"DevKeyboardDragAndDropSendEnabled", @"이모티콘 끌어서 전송", nil, 1, NO},
    {"DevBubbleEmoticonRecommendSearchEnabled", @"말풍선에서 추천 이모티콘 검색", nil, 1, NO},
    {"DevMiniEmoticonSimilarItemBubbleEnabled", @"미니 이모티콘 비슷한 항목 표시", nil, 1, NO},
    {"DevMiniEmoticonSimilarSaveComboEnabled", @"미니 이모티콘 비슷한 조합 저장", nil, 1, NO},
    {"DevMiniEmoticonSimilarComboHidden", @"미니 이모티콘 비슷한 조합 숨기기", nil, 1, NO},
    {"DevMiniEmoticonSimilarComboRestricted", @"미니 이모티콘 비슷한 조합 제한", nil, 1, NO},
    {"DevDemoKeyboardSearchTabEmptyIPRanking", @"검색 탭 순위를 빈 상태로 표시", nil, 1, NO},
    {"DevExpiredTabForceEnabled", @"만료된 이모티콘 탭 강제 표시", nil, 1, NO},
    {"DevFreeMondayDebugStatusLabel", @"무료 이모티콘 상태 표시", nil, 1, YES},
    // Web pages
    {"showCommonWebViewNavigationBar", @"웹 화면에 내비게이션 바 표시", nil, 2, NO},
    {"useInAppBrowserMultiDownload", @"인앱 브라우저 여러 파일 다운로드", nil, 2, NO},
    {"UseInAppWebSwipeImprovement", @"인앱 브라우저 스와이프 개선", nil, 2, NO},
    {"UseSwipeFloating", @"인앱 브라우저 스와이프로 작게 띄우기", nil, 2, NO},
    // Short form
    {"shortFormSearchDesignTest", @"검색 디자인 변경", nil, 3, NO},
    {"shortFormContentPressEffectTest", @"콘텐츠 누름 효과", nil, 3, NO},
    {"shortFormPlayerVideoInfoTouchAreaTest", @"동영상 정보 터치 영역 표시", nil, 3, NO},
    {"shortFormTextShadowDesignTest", @"텍스트 그림자", nil, 3, NO},
    {"shortFormAITagDesignTest", @"AI 태그 디자인 변경", nil, 3, NO},
    {"shortFormTagListDesignTest", @"태그 목록 디자인 변경", nil, 3, NO},
    {"shortFormCreatorBadgeDesignTest", @"크리에이터 배지 디자인 변경", nil, 3, NO},
    {"shortFormPungBorderLineDesignTest", @"펑 테두리 디자인 변경", nil, 3, NO},
    {"shortFormViewCountTest", @"조회수 테스트 값 표시", nil, 3, NO},
    {"shortFormDeleteSlotAnyPageFeedback", @"모든 페이지에서 피드백한 항목 제거", nil, 3, NO},
    {"shortFormParticipationStickerAreaTest", @"참여 스티커 영역 표시", nil, 3, NO},
    // Friends and layout
    {"UseKakaoFriendsProfile", @"기본 프로필에 카카오프렌즈 사용", nil, 4, YES},
    {"kForceFriendsFeedHideFeedSuggestion", @"친구 탭 게시물 추천 숨기기", nil, 4, NO},
    {"kUseFriendsFeedInstantMessageForCBT", @"친구 탭 게시물에서 바로 메시지 보내기", nil, 4, NO},
    {"kUseFriendsFeedQuickPostComposerForCBT", @"친구 탭 간편 게시물 작성", nil, 4, NO},
    {"mediaNotification", @"미디어 알림", nil, 4, NO},
    {"ForceUseModalSheet", @"모달 시트 강제 사용", nil, 4, NO},
    {"ForceUseSplitUI", @"분할 화면 강제 사용", nil, 4, NO},
    // Hearts
    {"HeartsAccessibilityEntryEnabled", @"손쉬운 사용으로 시작", nil, 5, NO},
    {"HeartsForcesSpaceUser", @"스페이스 사용자로 처리", nil, 5, NO},
    {"HeartsHapticUsesDeveloperSettings", @"개발자용 진동 값 사용", nil, 5, NO},
    {"HeartsIgnoresSubDeviceRestriction", @"보조 기기 제한 무시", nil, 5, NO},
    {"HeartsNoSpeechAutoClose", @"말이 없으면 자동으로 닫기", nil, 5, YES},
    {"IsThinkingAutoFABEnabledV2", @"생각 중일 때 버튼으로 자동 전환", nil, 5, YES},
    {"PrioritizesHeartsGestureOverScroll", @"스크롤보다 제스처 우선", nil, 5, YES},
    {"HeartsPersonaIgnoresServerAssets", @"서버 캐릭터 이미지 무시", nil, 5, NO},
    {"HeartsPersonaMockCatalogEnabled", @"테스트용 캐릭터 목록 사용", nil, 5, NO},
    {"HeartsRyanUsesServerWebP", @"라이언 이미지를 서버에서 받기", nil, 5, NO},
    // Shown on screen
    {"LogConsole", @"로그 콘솔", @"앱에 내장된 로그 콘솔을 사용합니다", 6, NO},
    {"UIDebug", @"화면 요소 디버그 표시", @"여러 화면에 개발용 색상과 글자를 표시합니다", 6, NO},
    {"showThreadFeedVideoDebugLabel", @"댓글 동영상 정보 표시", @"재생 상태를 동영상 위에 표시합니다", 6, NO},
    {"alwaysShowThreadOnboarding", @"댓글 안내 항상 표시", nil, 6, NO},
    {"UIDesignSystemTintOverlay", @"디자인 시스템 영역 표시", @"공통 디자인 요소에 색을 입혀 표시합니다", 6, NO},
    {"MultiAccountShowGlobalScopeBadge", @"설정 적용 범위 표시", @"설정 항목에 적용 범위 배지를 표시합니다", 6, NO},
    {"AppRating.alwaysShowReviewPrompt", @"앱 평점 요청 항상 표시", nil, 6, NO},
    {"BriefingBoard.debugReservationVoiceMemoryTest", @"예약 음성 메모리 테스트", nil, 6, NO},
    {"chatBubbleMark", @"말풍선 도구: 표시", nil, 6, NO},
    {"chatBubbleHighlight", @"말풍선 도구: 강조", nil, 6, NO},
    {"chatBubbleOptionSave", @"말풍선 도구: 설정 저장", nil, 6, NO},
};
enum { kCount = sizeof kOptions / sizeof *kOptions, kDeaths = 3, kWithin = 86400, kRuns = 4, kShort = 5, kNear = 30 };   // 3 deaths within a day; 4 runs of less than 5 seconds, opened within 30 seconds
static NSString *const kGroups[] = {@"채팅", @"이모티콘", @"웹 화면", @"숏폼", @"친구 및 화면 구성", @"Hearts", @"표시 및 기록"}; enum { kKinds = sizeof kGroups / sizeof *kGroups };
// Shown, but not to be changed: the first ones for what they could do, the last because they are not switches or are read another way.
static NSString *const kLocked[][2] = {
    {@"결제", @"Dev_IAPForcePayIDLookupAlert Dev_InAppPurchasePending Dev_SelectedBetaDevPathForMySubsAPI Dev_SelectedDevHostForMySubsApi Dev_SendAppleSandbox "
        "forceLargeSendUnsubscribed IAPAlertDebugLog IAPErrorTest walletNativeHome"},
    {@"계정 및 서버 연결", @"EnableVersionTest EnforceISO KakaoPropertiesSharpSearchDebugType MultiAccountEnabled MultiAccountUseMockData useOpenChatsTabQAData"},
    {@"메시지 및 통화", @"adSpamTest deleteMembersOnLeaveChat hangTestSkipMessageLoadLogic voicetalkLocalPushFlag"},
    {@"숫자, 문자 및 형식이 다른 옵션", @"aiToolsCustomHostForDev brandChipSubTabVisibilityPolicy bubbleAutoTranslateNewUserBlockedOverride CbtToken chatBubbleInitOption "
        "chatGPTBottomSheetURLForDev chatGPTCustomHostForDev CommunityChatLoadingChatLogsMaxCount CustomPushAlertSounds Dev_IAPMissingPayIDLogsJSON "
        "Dev_IAPOfferDebugSnapshotsJSON Dev_IAPPurchaseTransactionLogsJSON Dev_SubscirptionBrewAPIPrefix DevDemoInstantSearchMaxEmotAmountOverride "
        "DevDemoInstantSearchMinEmotAmountOverride DevDemoInstantSearchSendCountOverride DevDemoInstantSearchStartAtOverride "
        "DevDiscoveryEventButtonTextOverride DevDiscoveryEventTitleOverride DevExpiredTabForcedState DevMiniComboFilterPropertiesOverrideEnabled "
        "DevMiniComboFilterStartAtOverride DevSentEmoticonKIDWindowMinutes DevStoreWebBookmarks DevStoreWebHostOverride DevTagSuggestInstantStartAtOverride "
        "favoriteFriendsTwoColumnLayout ForceCommunityThreadRestoreFailureRequestOrder ForceCommunityThreadRestoreFeedState GameDevApiGateway "
        "govAICustomHostForDev HeartsEventHapticDelay HeartsEventHapticIntensity HeartsEventHapticRepeatCount HeartsEventHapticType "
        "HeartsGestureActivationRadius HeartsGestureHapticIntensity HeartsGestureHapticInterval HeartsGestureHapticRepeatCount HeartsGestureHapticType "
        "HeartsSilentSwitchOverride HeartsThinkingAutoFABDelaySeconds ipVersion ISOString KakaoProperties KakaoPropertiesSharpSearchCustomHostString "
        "kBizboardType kChatRoomBotListHeaderBannerTestMode kMaxTrailerAutoDownloadSize kTimerTaskTestCount messageFTSSettings messageSearchPaletteTint "
        "moduAICustomURLForDev MoreModalPresentationStyle moviePlayButtonTouchSize MultiAccountMockConfigJSON openChatsTabDataRefreshInterval optionalTabWebUrl "
        "reactionIconSize reactionQuickbarIntervalMinutes reactionQuickbarTagTTLMinutes reactionQuickbarWindowMinutes Shopper.refresh.duration "
        "ShopperModalPresentationStyle shortFormFriendSuggestCardType shortFormPreloadTestMode shortFormStudioTemplateJumpThresholds "
        "shortFormTestNewFeaturedSlot shortFormVisitBoostTestMode shortFormVisitDurationExtensionTest snoozeTime storeCustomHostForDev "
        "TestMediaQualityFeatureFlag threadListFilterPolicy UsePullToRefresh useQuickSettings VersionTestAPP VersionTestIOS webTabInfos "
        "WebViewRealServerServiceIDs WebViewSafeAreaOverride WebViewTestURL"}};
static NSString *const kUnread = @"actionableNotiTestIndex ActivityFolderUseMockData aiTypingStatusDuration aiUseOnOpenChat AnimationDuration AppLanguage ApplewatchCountIndex "
    "assetPickerFavoriteIconVisible assetPickerIncrementalAlbumUpdate assetPickerLastSortOption AutoSendMessage AutoSendType bookingHost bookingSecureMode "
    "brandChipForcedLandingURLString BypassRandomTriggerForTesting carriageSecureMode chatArchive99999test chatBubbleEmptyMessage chatGroup "
    "chatGroupSettingButtonHidden ChatLeaveHalfView222 ChatRoomReport.forceEntryVisible ChatRoomReport.useDebugPage "
    "chattingMessageContentCollectionSurfaceEnabled chattingMessageContentRenderPerfLogEnabled collageDescriptionAsComment ContextMenuCBTOn "
    "CustomChatRoomColors debugSilentDevelopment Dev_EmoticonSubscription Dev_MatchingTextRecentylUsed dev_profile_image_count "
    "Dev_ShowSubscriptionDevButtons DevContextRecommendEnabled DevContextRecommendObjective DevContextRecommendRefreshPolicy DevContextRecommendTarget "
    "DevDemoInstantSearchPropertiesOverrideEnabled DevDemoUnownedInstantSearchAllowThreshold DevDuplicateCheckExcludedLogIDs DevDuplicateLogAlert "
    "DevEmoticonSuggestLiquidGlassType DevEnableDebugPreviewLog DevEnableSuggestionV2 DevForceDiscoveryEventTabEnabled DevForceKeyboardPopupEnabled "
    "DevKeyboardDevButtonOffsetX DevKeyboardDevButtonOffsetY DevKeyboardDummyNudgeBannerEnabled DevKeyboardHeaderInstantDownloadEnabled "
    "DevMiniComboForceEmptyResponse DevOnDeviceEmoticonRecommendMode DevRecommendMiniComboDummyEnabled DevRecommendMiniComboExperimentEnabled "
    "DevRecommendPrecedenceItem DevStoreWebIAPForceFailure DevStoreWebIAPForceSuccess DevStoreWebIAPOverrideEnabled DevStoreWebResolveOnLaunch "
    "DevSuggestionAutoClean DevSuggestionAutoCleanDelay DevTagSuggestInstantPropertiesOverrideEnabled DevXconHighlight DisableChatListAIChatSync "
    "displayChatBubbleTool displayReactionDebug displayTypingActionDebugTool dropChgLogMetaPush dynamicPet emojiTestMode EnableDebugSettingOnKeyboard "
    "ExperiencePlusItem ExperiencePlusItemType faceTalkForceLocalPip FontDebugSize forceLogExtrasFailure forceReactionRestore forceSyncMetaFailure "
    "FriendsBizboard friendsDevCollapsedSectionIDs GameDevAccountId GameDevWebViewCardId GameDevWebViewPaneId GameDevWebViewURL groupEmoticon "
    "HeartsAPIPathPrefix HeartsDebugTaskCount HeartsEventHapticDuration HeartsEventHapticRepeatInterval HeartsEventHapticSharpness "
    "HeartsGestureHapticDuration HeartsGestureHapticRepeatInterval HeartsGestureHapticSharpness HeartsHapticTestDuration HeartsHapticTestIntensity "
    "HeartsHapticTestRepeatCount HeartsHapticTestRepeatInterval HeartsHapticTestSharpness HeartsHapticTestType HeartsLandingURL HeartsOnboardingURL "
    "HeartsOnboardingVariant HeartsPendingDecisions HeartsWebServerPresetsData hidesViewDebugPanelToEdge highQuailityThumbnail HTTPInspectorListenerEnabled "
    "HTTPInspectorMaskSensitiveHeaders HTTPInspectorRecordingEnabled IncludeOpenChat KananaOnDeviceFloatingButton KaTalkHostPrefix kAutoPlayGIFMessage "
    "kBotPluginImageCheckPoint1 kBotPluginImageCheckPoint2 kCrossBackupMaxChatLogLimit KDIKeyboardSyncDebugLogger.entries KeychainErrorReportKey "
    "kFileMessageExpireAt kFilePickerRecentFileDuration kFriendsGlobalBizboardTest kGameDevCustomApiUrlInHeader kIsMyProfileMultiProfileActionFixed "
    "kIsMyProfileMultiProfileRedDot kMelonCBTPhase kMessageAccountProtectionTime kminiGameWebviewAllowListDomains kPilsnerShortTimeout kRequestSendMSGError "
    "kSpoilerMaximumNumberOfAttachment kTalkFinderDiskFullTest kTeamChatIsBackupOnTeamChat kTeamChatLoadAllDuplicateRequest "
    "kTeamChatLoadChatlogsAutomatically kTeamChatLoadingChatLogsMaxCount kTestTeamData kTestToastTeamDataBackUpState kTestWatchRealServer "
    "kUpdateSuggestionIgnoreSnoozeDays kWebDAVDirectoryType largeSendBypassVideoEstimatedSizeValidation largeSendVideoNormalLimitOverrideMB leaveMemoChat "
    "LessSettingsIntervalIgnore linkifyToolOn LocoConfigCustomMccMncString LogConsoleCustomSchemeURLString logExtrasCase2BatchSize logExtrasRequestLimit "
    "logExtrasResponseDelay manipulateChatRoomSearchResult mediaViewerLongDescriptionTest MultiAccountMessageLossWarningDelaySeconds "
    "NotificationDownloadAlert NotReadMark openChatsTabForceScrollToTopInterval openChatsTabMemoryLeakDetectable OptionTestIndex performanceMonitorEnabled "
    "pf_biz_game_webview_host pf_channel_manager_entered_businessinforegister pf_channel_manager_entered_offlineshop pf_custom_webview_host "
    "pf_game_webview_host PilsnerHostPrefix PlusDefaultTabID preferNoProxies QRReaderCameraFacingType reactionRestorePageLimit recentCallInfoFlag "
    "recordingAutoBackupFlag recordSwiftUIViewDebugTree ReduceChatSelectionLimit RestrictShowOpenChatHome RestrictShowSharpTab reSummarizeFlag "
    "selectedOptionalTabItem SharpSearchLongPressMode shortFormForcedParticipationSticker shortFormForcedRefreshIntervalSeconds "
    "shortFormHTTPInspectorEnabled shortFormLogInspectorEnabled shortFormScrollHintAlwaysAnimation shortFormSubscriptionBoostDesignTest "
    "shortFormTabIconScaleType shortFormThumbnailIndicatorEnabled shortFormVisitBannerSingleProfileTest shortTimeSummaryBanner showThreadCountOnBubble "
    "showThreadDebugMenu showThreadDetailDebugMenu showVCInfoOverlay slowEmoji socialSheetVerticalBarDisable socialTemplatFetchDelay summaryDBUpdateFlag "
    "summaryPrefetchMarking summaryPreviewMode summaryUnreadFolderLanding summaryVersion supportsAllTypingMemberTypes syncMetaResponseDelay "
    "syncmsgForceMaxValue syncmsgMaxPlus1Hour TalkMoimHostPrefix TalkTVDebugModel TalkVariantHeader TestAlertConfig testBookingHost testBookingPort "
    "testIgnoreLeftChatCommand TestIgnoreTargetConfig testSnowBG testTeamChatRewriteMessageTime testTicketHost testTicketPort threadListLimit "
    "ticketSecureMode togetherHost trailerSecureMode USBBridgeChannelPort USBBridgeEnabled USBBridgeFallbackToDirect USBBridgeProxyPort "
    "USBBridgeRouteThroughMac useAccountBetaServer UseAtMarkDetectingForSecret useDevNativeFinder UseDrawingChatItem useExclusiveChatGroup UseHandOff "
    "UseKananaDownloadLiveActivity useMarkdownForceApply useMoimMediaExpireTest useMultipath useMultiTab UseNewLocoLoginExecutor useOptionalTabItem "
    "useReorderMore UseRetraceInSplitLayout UseSwiftStyledLabel useVideoQuickSeeking VersionTestDefaultUserAgent VersionTestUserAgent "
    "videoBannerSlotAlwaysAnimation voiceTalkRecordingManualBackupFlag voicetalkRecordingPreview voicetalkRecordingRetryCount voicetalkRecordingRetryFlag "
    "watchStandAlone WebviewCorsOff";
static _Atomic BOOL gOther[kCount]; static _Atomic int gReads[kCount], gUsed;   // gOther: not the default
static const void *gBool; typedef void (*ReadFn)(__attribute__((swift_indirect_result)) void *out, const void *meta, __attribute__((swift_context)) const uint64_t *self) __attribute__((swiftcall)); static ReadFn o_read;
__attribute__((swiftcall)) static void n_read(__attribute__((swift_indirect_result)) void *out, const void *meta, __attribute__((swift_context)) const uint64_t *self) {   // DevelopUserDefaults.wrappedValue; the key is its first field
    if (gUsed && ((const void *const *)meta)[2] == gBool) {
        uint64_t a = self[0], b = self[1]; int top = b >> 60; const char *p; size_t z; BOOL small = (top & 0xA) == 0xA; if (small) { p = (const char *)self; z = b >> 56 & 15; } else { z = a & 0xFFFFFFFFFFFF; p = (const char *)(uintptr_t)((b & 0x0FFFFFFFFFFFFFFF) + 32); }
        if (small || !(top & 4)) for (int i = 0; i < kCount; i++) if (gOther[i] && strlen(kOptions[i].key) == z && !memcmp(kOptions[i].key, p, z)) { *(bool *)out = !kOptions[i].was; gReads[i]++; return; }
    }
    o_read(out, meta, self);
}
static BOOL redirect(void) {   // main thread, once: the app's one import slot for it
    static int done; if (done) return done > 0; done = -1; void *from = dlsym(RTLD_DEFAULT, "$s14TalkSharedBase19DevelopUserDefaultsV12wrappedValuexvg"); gBool = dlsym(RTLD_DEFAULT, "$sSbN"); const struct mach_header_64 *h = KTAppHeader(); if (!from || !gBool || !h) return NO; o_read = (ReadFn)from;
    intptr_t slide = 0; const struct load_command *c = (const void *)(h + 1); for (uint32_t i = 0; i < h->ncmds; i++, c = (const void *)((const char *)c + c->cmdsize)) if (c->cmd == LC_SEGMENT_64 && !strcmp(((const struct segment_command_64 *)c)->segname, "__TEXT")) slide = (intptr_t)h - (intptr_t)((const struct segment_command_64 *)c)->vmaddr;
    c = (const void *)(h + 1); for (uint32_t i = 0; i < h->ncmds; i++, c = (const void *)((const char *)c + c->cmdsize)) {
        if (c->cmd != LC_SEGMENT_64) continue; const struct segment_command_64 *g = (const void *)c; const struct section_64 *s = (const void *)(g + 1);
        for (uint32_t k = 0; k < g->nsects; k++) { uint32_t type = s[k].flags & SECTION_TYPE; if (type != S_NON_LAZY_SYMBOL_POINTERS && type != S_LAZY_SYMBOL_POINTERS) continue; void **p = (void **)(s[k].addr + slide);
            for (uint64_t j = 0; j < s[k].size / 8; j++) if (p[j] == from && vm_protect(mach_task_self(), (vm_address_t)&p[j], 8, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) == KERN_SUCCESS) { p[j] = (void *)n_read; if (g->flags & 0x10) vm_protect(mach_task_self(), (vm_address_t)&p[j], 8, false, VM_PROT_READ); done = 1; } }
    }
    KTLog(@"OPTIONS redirected=%d", done); return done > 0;
}

// Kept: which ones are changed, when the app died with them, when it was opened (until it has run for a while), which went back without the user being told yet, and which went back all at once, to have them again.
static NSArray *gDied, *gOpened, *gBack, *gLast; static NSString *file(NSString *n) { return [KTFolder() stringByAppendingPathComponent:n]; }
static NSArray *only(id a, Class k) { NSMutableArray *o = [NSMutableArray array]; if ([a isKindOfClass:NSArray.class]) for (id x in a) if ([x isKindOfClass:k]) [o addObject:x]; return o; }
static NSArray<NSString *> *changed(void) { NSMutableArray *a = [NSMutableArray array]; for (int i = 0; i < kCount; i++) if (gOther[i]) [a addObject:@(kOptions[i].key)]; return a; }
static void save(void) {
    if (!gUsed && !gBack.count && !gLast.count) { unlink(file(@"options.plist").fileSystemRepresentation); return; }
    NSData *d = [NSPropertyListSerialization dataWithPropertyList:@{@"on": changed(), @"died": gDied ?: @[], @"opened": gOpened ?: @[], @"back": gBack ?: @[], @"last": gLast ?: @[]} format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]; if (![d writeToFile:file(@"options.plist") options:NSDataWritingAtomic | NSDataWritingFileProtectionNone error:nil]) { KTLog(@"OPTIONS not saved"); if (!gUsed) unlink(file(@"options.plist").fileSystemRepresentation); }   // the phone is full: what went back must not be on again at the next start
}
// While the app is in front with changed options a small file lies there, taken away whenever it is left in order. Found at the next start, the app died.
// Not counted: the phone was restarted meanwhile. The time it was started tells, give or take what the clock was set by.
static int64_t booted(void) { struct timeval t = {0}; size_t z = sizeof t; int mib[2] = {CTL_KERN, KERN_BOOTTIME}; return sysctl(mib, 2, &t, &z, NULL, 0) ? 0 : t.tv_sec; }
static void mark(BOOL on) {
    static BOOL there; const char *p = file(@"options-run").fileSystemRepresentation; if (on == there) return; there = on; if (!on) { unlink(p); return; }
    [[NSString stringWithFormat:@"%lld", booted()] writeToFile:file(@"options-run") atomically:NO encoding:NSASCIIStringEncoding error:nil]; [NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey: NSFileProtectionNone} ofItemAtPath:file(@"options-run") error:nil];
}
static BOOL died(void) {
    NSString *s = [NSString stringWithContentsOfFile:file(@"options-run") encoding:NSASCIIStringEncoding error:nil]; if (!s) return NO; unlink(file(@"options-run").fileSystemRepresentation); int64_t was = s.longLongValue, now = booted(); return llabs(was - now) < 120;
}
static BOOL set(int i, BOOL other) { if (other && !redirect()) return NO; if (gOther[i] != other) { gOther[i] = other; gUsed += other ? 1 : -1; gReads[i] = 0; } return YES; }
static void done(void) { gDied = gOpened = nil; save(); mark(gUsed > 0 && UIApplication.sharedApplication.applicationState == UIApplicationStateActive); KTLog(@"OPTIONS changed=%d", (int)gUsed); }   // another choice: counted anew
static void putBack(void) { if (gUsed) gLast = changed(); for (int i = 0; i < kCount; i++) set(i, NO); done(); }
static NSString *title(NSString *key) { for (int i = 0; i < kCount; i++) if (!strcmp(kOptions[i].key, key.UTF8String)) return kOptions[i].title; return key; }

static KTItem *item(int i) {
    NSMutableArray *n = [NSMutableArray array]; if (kOptions[i].about) [n addObject:kOptions[i].about]; [n addObject:@(kOptions[i].key)]; if (kOptions[i].was) [n addObject:@"기본값: 켜짐"];
    if (gOther[i]) [n addObject:gReads[i] ? [NSString stringWithFormat:@"변경됨 · 앱이 %d회 읽음", (int)gReads[i]] : @"변경됨 · 아직 앱이 읽지 않음"];
    KTItem *x = KTRow(kOptions[i].title, [n componentsJoinedByString:@"\n"]); x.isOn = ^{ return (BOOL)(gOther[i] != kOptions[i].was); };
    x.flip = ^(BOOL on) { if (!set(i, on != kOptions[i].was)) { KTSay(@"현재 카카오톡 버전에서는 사용할 수 없습니다"); return; } gLast = nil; done(); };
    x.warnsOff = kOptions[i].was; if (!gUsed) x.warning = @"정식 기능이 아닌 내부 개발용 옵션입니다. 화면이 깨지거나 앱이 비정상 종료될 수 있으며, 앱을 재시작해도 유지됩니다. 24시간 안에 3회 비정상 종료되면 모든 옵션이 원래 값으로 돌아갑니다."; return x;
}
static KTItem *opener(NSString *t, NSString *n, NSArray<KTSection *> *(^groups)(void)) { KTItem *i = KTRow(t, n); i.open = ^{ return (UIViewController *)[KTPage title:t build:groups]; }; return i; }
static NSArray<KTItem *> *names(NSString *keys) { NSMutableArray *a = [NSMutableArray array]; for (NSString *k in [keys componentsSeparatedByString:@" "]) if (k.length) [a addObject:KTRow(k, nil)]; return a; }
static NSArray<KTSection *> *locked(void) { NSMutableArray *a = [NSMutableArray array]; for (size_t i = 0; i < sizeof kLocked / sizeof *kLocked; i++) [a addObject:KTGroup(kLocked[i][0], names(kLocked[i][1]), nil)]; return a; }
static NSMutableIndexSet *gOnly;   // only the changed ones are shown: those that were when it was switched on, so that one that is put back stays in its place
static BOOL shown(int i) { return !gOnly || gOther[i] || [gOnly containsIndex:i]; }
static NSArray<KTItem *> *of(int g) { NSMutableArray *r = [NSMutableArray array]; for (int i = 0; i < kCount; i++) if (kOptions[i].group == g && shown(i)) [r addObject:item(i)]; return r; }
static NSString *list(void) {   // to paste into a report
    NSMutableArray *a = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"NewTalk %@, KakaoTalk %@", KT_VERSION, [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]]];
    for (int i = 0; i < kCount; i++) if (gOther[i]) [a addObject:[NSString stringWithFormat:@"%s = %@", kOptions[i].key, kOptions[i].was ? @"꺼짐" : @"켜짐"]]; return [a componentsJoinedByString:@"\n"];
}
static NSArray<NSNumber *> *lastOnes(void) { NSMutableArray *a = [NSMutableArray array]; for (int i = 0; i < kCount; i++) if ([gLast containsObject:@(kOptions[i].key)]) [a addObject:@(i)]; return a; }
static KTSection *choices(void) {   // what can be done with all changed ones
    NSMutableArray *a = [NSMutableArray array]; NSArray<NSNumber *> *last = gUsed ? nil : lastOnes();
    if (gUsed || gOnly) { KTItem *o = KTRow(@"변경한 옵션만 보기", gUsed ? [NSString stringWithFormat:@"%d개 변경됨", (int)gUsed] : @"변경한 옵션이 없습니다"); o.isOn = ^{ return (BOOL)(gOnly != nil); }; o.flip = ^(BOOL on) { gOnly = on ? [NSMutableIndexSet indexSet] : nil; if (on) for (int i = 0; i < kCount; i++) if (gOther[i]) [gOnly addIndex:i]; }; [a addObject:o]; }
    if (gUsed) {
        KTItem *copy = KTRow(@"변경한 옵션 목록 복사", @"버그 제보에 첨부할 수 있습니다"); copy.tap = ^(KTPage *p) { UIPasteboard.generalPasteboard.string = list(); KTSay(@"복사했습니다"); }; [a addObject:copy];
        KTItem *off = KTRow([NSString stringWithFormat:@"변경한 옵션 %d개 모두 되돌리기", (int)gUsed], nil); off.danger = YES; off.tap = ^(KTPage *p) { [p ask:@"변경한 옵션을 모두 되돌리시겠습니까?" note:@"모든 옵션이 원래 값으로 돌아갑니다. 다른 옵션을 변경하기 전까지는 다시 적용할 수 있습니다." button:@"되돌리기" then:^{ putBack(); gOnly = nil; [p again]; }]; }; [a addObject:off];
    }
    if (last.count) {
        KTItem *re = KTRow([NSString stringWithFormat:@"되돌린 옵션 %lu개 다시 적용", (unsigned long)last.count], nil); NSMutableArray *n = [NSMutableArray array]; for (NSNumber *i in last) { if (n.count == 8) { [n addObject:[NSString stringWithFormat:@"외 %lu개", (unsigned long)last.count - 8]]; break; } [n addObject:kOptions[i.intValue].title]; }
        re.tap = ^(KTPage *p) { [p ask:@"되돌린 옵션을 다시 적용하시겠습니까?" note:[NSString stringWithFormat:@"%@\n\n비정상 종료로 되돌린 옵션이라면 같은 문제가 다시 발생할 수 있습니다.", [n componentsJoinedByString:@"\n"]] button:@"다시 적용" then:^{ for (NSNumber *i in last) if (!set(i.intValue, YES)) { KTSay(@"현재 카카오톡 버전에서는 사용할 수 없습니다"); return; } gLast = nil; done(); [p again]; }]; }; [a addObject:re];
    }
    return a.count ? KTGroup(nil, a, nil) : nil;
}
static NSArray<KTSection *> *groups(BOOL flat) {   // flat: for the search, which does not look into folded rows
    KTItem *care = KTRow(@"앱이 불안정해질 수 있습니다", @"정식 기능이 아닌 내부 개발용 옵션이며, 앱을 재시작해도 유지됩니다. 24시간 안에 3회 비정상 종료되면 모두 원래 값으로 돌아갑니다"); care.state = KTWarn; NSMutableArray *top = [NSMutableArray arrayWithObject:care], *a = [NSMutableArray array];
    KTItem *way = KTRow(@"화면이 멈추거나 보이지 않을 때", @"30초 안에 앱을 열고 5초 안에 완전히 종료하기를 4회 반복하면, 다음에 열 때 옵션을 되돌릴지 묻습니다"); [top addObject:way];
    if (gDied.count) { KTItem *x = KTRow(@"옵션 변경 후 비정상 종료", [NSString stringWithFormat:@"%lu회", (unsigned long)gDied.count]); x.state = KTWarn; [top addObject:x]; }
    [a addObject:KTGroup(nil, top, nil)]; KTSection *all = choices(); if (all) [a addObject:all];
    if (gOnly && !flat) { for (int g = 0; g < kKinds; g++) { NSArray *r = of(g); if (r.count) [a addObject:KTGroup(kGroups[g], r, nil)]; } return a; }
    NSMutableArray *kinds = [NSMutableArray array]; for (int g = 0; g < kKinds; g++) {
        int n = 0, on = 0; NSMutableArray *r = [NSMutableArray array]; for (int i = 0; i < kCount; i++) if (kOptions[i].group == g) { n++; on += gOther[i]; if (flat) [r addObject:item(i)]; } if (flat) { [a addObject:KTGroup(kGroups[g], r, nil)]; continue; }
        KTItem *k = KTRow(kGroups[g], on ? [NSString stringWithFormat:@"%d개 중 %d개 변경됨", n, on] : [NSString stringWithFormat:@"%d개", n]); k.inside = ^{ return of(g); }; [kinds addObject:k]; }
    if (kinds.count) [a addObject:KTGroup(@"옵션", kinds, nil)];
    NSUInteger no = 0; for (size_t i = 0; i < sizeof kLocked / sizeof *kLocked; i++) no += names(kLocked[i][1]).count; NSArray *un = names(kUnread);
    [a addObject:KTGroup(@"표시만 하는 옵션", @[opener(@"변경할 수 없는 옵션", [NSString stringWithFormat:@"%lu개. 결제, 계정, 서버, 메시지 데이터에 영향을 주거나 켜고 끄는 형식이 아닙니다", (unsigned long)no], ^{ return locked(); }), opener(@"사용하지 않는 옵션", [NSString stringWithFormat:@"%lu개. 현재 버전에서 이 옵션을 읽는 코드를 찾지 못했습니다", (unsigned long)un.count], ^{ return @[KTGroup(nil, names(kUnread), nil)]; })],
        @"설명이 없는 옵션은 이름과 사용 위치로 용도를 추정했으므로 실제 동작과 다를 수 있습니다. 화면을 다시 열거나 앱을 재시작해야 적용되는 옵션이 있으며, 내부 조건에 따라 변화가 없을 수도 있습니다.")]; return a;
}
UIViewController *KTMakeOptions(void) { gOnly = nil; KTPage *p = [KTPage title:@"개발자 옵션" build:^{ return groups(NO); }]; p.within = ^{ return @[[KTPage title:@"개발자 옵션" build:^{ return groups(YES); }], [KTPage title:@"변경할 수 없는 옵션" build:^{ return locked(); }], [KTPage title:@"사용하지 않는 옵션" build:^{ return @[KTGroup(nil, names(kUnread), nil)]; }]]; }; p.seek = @"옵션 검색"; return p; }
int KTOptionsChanged(void) { return gUsed; }
void KTOptionsLeft(void) { mark(NO); }

static void tell(void) {   // what went back, once
    static BOOL asking; if (asking || !gBack.count) return; asking = YES; KTWhenQuiet(60, ^UIViewController *{
        NSMutableArray *n = [NSMutableArray array]; for (NSString *k in gBack) { if (n.count == 8) { [n addObject:[NSString stringWithFormat:@"외 %lu개", (unsigned long)gBack.count - 8]]; break; } [n addObject:title(k)]; } gBack = nil; save(); asking = NO;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"개발자 옵션을 원래 값으로 되돌렸습니다" message:[NSString stringWithFormat:@"옵션을 변경한 상태에서 앱이 24시간 안에 3회 비정상 종료되었습니다.\n\n%@", [n componentsJoinedByString:@"\n"]] preferredStyle:UIAlertControllerStyleAlert]; [a addAction:[UIAlertAction actionWithTitle:@"확인" style:UIAlertActionStyleDefault handler:nil]]; return a;
    }, ^{ asking = NO; });
}
static UIWindow *gOver;   // a window of its own: the app's own screen may be the broken one
static void offer(int tries) {
    if (!gUsed || gOver) return; UIWindowScene *on = nil; for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) on = (UIWindowScene *)s;
    if (!on) { if (tries > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ offer(tries - 1); }); return; }   // else at the next start
    gOver = [[UIWindow alloc] initWithWindowScene:on]; gOver.windowLevel = UIWindowLevelAlert + 1; gOver.rootViewController = [UIViewController new]; gOver.hidden = NO; void (^gone)(void) = ^{ gOver.hidden = YES; gOver = nil; }; KTLog(@"OPTIONS offered to put back");
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"개발자 옵션을 되돌리시겠습니까?" message:[NSString stringWithFormat:@"앱을 연 직후 종료하는 일이 반복되었습니다. 화면에 문제가 있다면 변경한 옵션 %d개를 원래 값으로 되돌릴 수 있습니다.\n\n되돌리면 앱이 종료되므로 직접 다시 열어 주세요.", (int)gUsed] preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"유지" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { gOpened = nil; save(); gone(); }]]; [a addAction:[UIAlertAction actionWithTitle:@"되돌리고 종료" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { putBack(); gone(); KTCloseApp(); }]]; [gOver.rootViewController presentViewController:a animated:NO completion:nil];
}
static void opened(void) {   // the first time in front in this run
    static BOOL once; if (once || !gUsed) return; once = YES; NSUInteger n = gOpened.count; if (n >= kRuns && fabs([gOpened[n - 1] doubleValue] - [gOpened[n - kRuns] doubleValue]) <= kNear) { offer(10); return; }   // stays so until it is answered
    NSArray *last = n >= kRuns ? [gOpened subarrayWithRange:NSMakeRange(n - kRuns + 1, kRuns - 1)] : gOpened ?: @[]; gOpened = [last arrayByAddingObject:@(NSDate.date.timeIntervalSince1970)]; save(); dispatch_after(dispatch_time(DISPATCH_TIME_NOW, kShort * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (gOpened.count) { gOpened = nil; save(); } });
}
void KTInstallOptions(void) {
    NSData *d = [NSData dataWithContentsOfFile:file(@"options.plist")]; id p = d ? [NSPropertyListSerialization propertyListWithData:d options:NSPropertyListImmutable format:NULL error:NULL] : nil; NSDictionary *k = [p isKindOfClass:NSDictionary.class] ? p : nil; NSArray *on = only(k[@"on"], NSString.class); gBack = only(k[@"back"], NSString.class); gLast = only(k[@"last"], NSString.class);
    double now = NSDate.date.timeIntervalSince1970; gOpened = only(k[@"opened"], NSNumber.class); NSMutableArray *t = [NSMutableArray array]; for (NSNumber *x in only(k[@"died"], NSNumber.class)) if (fabs(now - x.doubleValue) < kWithin) [t addObject:x]; BOOL dead = died() && on.count; if (dead) [t addObject:@(now)]; gDied = t;
    if (t.count >= kDeaths) { gBack = gLast = on; on = @[]; gDied = gOpened = nil; KTLog(@"OPTIONS put back %lu", (unsigned long)gBack.count); } for (NSString *x in on) for (int i = 0; i < kCount; i++) if (!strcmp(kOptions[i].key, x.UTF8String)) set(i, YES);
    if (dead) save(); if (gUsed && !getenv("ActivePrewarm")) mark(YES);   // iOS may load the app ahead of time and drop it again
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter; NSOperationQueue *q = NSOperationQueue.mainQueue;
    [c addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:q usingBlock:^(NSNotification *x) {   // started in the background iOS ends it when it likes, so nothing may lie there then. Asked for time, so that it is not put to sleep before that is known
        if (!gUsed) return; mark(YES); UIApplication *a = UIApplication.sharedApplication; __block UIBackgroundTaskIdentifier t = UIBackgroundTaskInvalid; void (^look)(void) = ^{ if (t == UIBackgroundTaskInvalid) return; if (a.applicationState == UIApplicationStateBackground) mark(NO); [a endBackgroundTask:t]; t = UIBackgroundTaskInvalid; };
        t = [a beginBackgroundTaskWithExpirationHandler:look]; if (t == UIBackgroundTaskInvalid) { if (a.applicationState == UIApplicationStateBackground) mark(NO); return; } dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), look); }];
    [c addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:q usingBlock:^(NSNotification *x) { if (gUsed) mark(YES); }];
    [c addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:q usingBlock:^(NSNotification *x) { if (gUsed) mark(YES); opened(); tell(); }];
    for (NSNotificationName n in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification, UIApplicationWillTerminateNotification]) [c addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *x) { mark(NO); }];
    atexit(KTOptionsLeft); KTLog(@"OPTIONS changed=%d died=%lu", (int)gUsed, (unsigned long)gDied.count);
}
