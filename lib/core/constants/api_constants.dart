import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConstants {
  // Local Mode active: Chrome uses 127.0.0.1:8000, Android phone uses PC LAN IP 192.168.0.102:8000
  static const bool isLocalMode = true;

  static const String liveDomain = kIsWeb
      ? 'http://127.0.0.1:8000'
      : 'http://192.168.0.102:8000';
  static const String baseUrl = '$liveDomain/api';

  // WebSocket / Reverb Config
  static const String reverbHost = kIsWeb ? '127.0.0.1' : '192.168.0.102';
  static const int reverbPort = 8080;
  static const String reverbScheme = 'http';
  static const String reverbKey = 'chinchins-key';

  // Auth endpoints
  static String get register => '$baseUrl/auth/register';
  static String get legacyRegister => '$baseUrl/register';
  static String get login => '$baseUrl/auth/login';
  static String get legacyLogin => '$baseUrl/login';
  static String get authCheck => '$baseUrl/auth/check';
  static String get authMe => '$baseUrl/auth/me';
  static String get userProfile => '$baseUrl/user';
  static String get logout => '$baseUrl/auth/logout';
  static String get legacyLogout => '$baseUrl/logout';
  static String get forgotPassword => '$baseUrl/auth/forgot-password';
  static String get legacyForgotPassword => '$baseUrl/forgot-password';
  static String get verifyResetCode => '$baseUrl/auth/verify-reset-code';
  static String get legacyVerifyResetCode => '$baseUrl/verify-reset-code';
  static String get resetPassword => '$baseUrl/auth/reset-password';
  static String get legacyResetPassword => '$baseUrl/reset-password';

  // App Legal & Settings (Admin Configurable)
  static String get appTerms => '$baseUrl/app/terms';
  static String get appPrivacy => '$baseUrl/app/privacy-policy';
  static String get appAbout => '$baseUrl/app/about';
  static String get safetyReports => '$baseUrl/reports';

  // Feed / Home / Search endpoints
  static String get countries => '$baseUrl/countries';
  static String get homeFeed => '$baseUrl/home';
  static String get users => '$baseUrl/users';
  static String get usersFeed => '$baseUrl/users/feed';
  static String get feedUsers => '$baseUrl/feed/users';
  static String get allUsersFeed => '$baseUrl/all-users-feed';
  static String get feedGlobal => '$baseUrl/feed/global';
  static String get search => '$baseUrl/search';
  static String get usersSearch => '$baseUrl/users/search';
  static String searchUsers(String query) => '$baseUrl/search?q=${Uri.encodeComponent(query)}';

  // Profile endpoints
  static String get profileMe => '$baseUrl/profile/me';
  static String profileById(String id) => '$baseUrl/profile/$id';
  static String get profileUpdate => '$baseUrl/profile/update';
  static String get uploadPhotos => '$baseUrl/profile/upload-photos';
  static String get uploadAvatar => '$baseUrl/profile/upload-avatar';
  static String get deleteAvatar => '$baseUrl/profile/delete-avatar';
  static String get uploadCover => '$baseUrl/profile/upload-cover';
  static String get deleteCover => '$baseUrl/profile/delete-cover';
  static String get deletePhoto => '$baseUrl/profile/delete-photo';
  static String get updateGallery => '$baseUrl/profile/update-gallery';
  static String get clearGallery => '$baseUrl/profile/clear-gallery';
  static String get profileStatus => '$baseUrl/profile/status';
  static String get profileBases => '$baseUrl/profile-bases';
  static String get levels => '$baseUrl/profile-bases';
  static String get levelStatus => '$baseUrl/user/level-status';
  static String get customerProfileIcons => '$baseUrl/customer-profile-icons';
  static String get customerProfileIconsAlias => '$baseUrl/customer-profile/icons';
  // Wallet, Payment, Deposit & Withdrawal endpoints
  static String get walletBalance => '$baseUrl/wallet/balance';
  static String get paymentMethods => '$baseUrl/payment-methods';
  static String get coinPackages => '$baseUrl/coin-packages';
  static String get depositSubmit => '$baseUrl/deposit/submit';
  static String get depositRequest => '$baseUrl/deposit/submit';
  static String get depositHistory => '$baseUrl/deposit/history';
  static String get walletTransactions => '$baseUrl/wallet/transactions';
  
  // Spend Less, Get More Gems & VIP Privilege Cards (Monthly & Weekly Cards)
  static String get vipCards => '$baseUrl/vip-cards';
  static String get vipCardsPurchase => '$baseUrl/vip-cards/purchase';
  static String get spendLessGetMore => '$baseUrl/vip-cards';
  static String get spendLessGetMoreAlt => '$baseUrl/spend-less-get-more';
  static String get spendLessGetMoreBanner => '$baseUrl/spend-less-get-more/banner';
  static String get spendLessGetMoreMy => '$baseUrl/spend-less-get-more/my';
  static String get spendLessGetMorePurchase => '$baseUrl/vip-cards/purchase';
  static String get spendLessGetMorePurchaseAlt => '$baseUrl/spend-less-get-more/purchase';
  static String get spendLessGetMoreClaim => '$baseUrl/spend-less-get-more/claim';
  
  // Endpoint aliases
  static String get monthlyCards => '$baseUrl/vip-cards';
  static String get vipBanner => spendLessGetMoreBanner;
  static String get vipCardsMySubscriptions => spendLessGetMoreMy;
  static String get vipCardsClaimDaily => spendLessGetMoreClaim;
  
  // Withdrawal / Cash Out endpoints (RESTful User & Seller Payout Engine)
  static String get walletWithdraw => '$baseUrl/wallet/withdraw';
  static String get walletWithdrawMethods => '$baseUrl/wallet/withdraw-methods';
  static String get walletWithdrawHistory => '$baseUrl/wallet/withdraw-history';
  static String get withdrawInfo => '$baseUrl/wallet/withdraw-methods';
  static String get withdrawCalculate => '$baseUrl/withdraw/calculate';
  static String get withdrawSubmit => '$baseUrl/wallet/withdraw';
  static String get withdrawHistory => '$baseUrl/wallet/withdraw-history';
  static String withdrawDetails(String id) => '$baseUrl/withdraw/$id';
  static String get sellerWithdraw => '$baseUrl/seller/withdraw';
  static String get sellerWithdrawMethods => '$baseUrl/seller/withdraw-methods';
  static String get sellerWithdrawHistory => '$baseUrl/seller/withdraw-history';

  // Ranks & Leaderboard endpoints
  static String get ranksLeaderboard => '$baseUrl/ranks/leaderboard';
  static String get ranksLeaderboardAlt => '$baseUrl/leaderboard';
  static String get rankBadgesConfig => '$baseUrl/app/rank-badges-config';
  
  // Video & Audio Calling endpoints (Legacy & Standard RESTful /api/calls)
  static String get calls => '$baseUrl/calls';
  static String callById(dynamic id) => '$baseUrl/calls/$id';
  static String callAcceptById(dynamic id) => '$baseUrl/calls/$id/accept';
  static String callRejectById(dynamic id) => '$baseUrl/calls/$id/reject';
  static String callCancelById(dynamic id) => '$baseUrl/calls/$id/cancel';
  static String callEndById(dynamic id) => '$baseUrl/calls/$id/end';
  static String callOfferById(dynamic id) => '$baseUrl/calls/$id/offer';
  static String callAnswerById(dynamic id) => '$baseUrl/calls/$id/answer';
  static String callIceCandidateById(dynamic id) => '$baseUrl/calls/$id/ice-candidate';
  static String callSignalById(dynamic id) => '$baseUrl/calls/$id/signal';

  static String get callConfig => '$baseUrl/call/config';
  static String get callRandomMatch => '$baseUrl/call/random-match';
  static String get callInitiate => '$baseUrl/call/initiate';
  static String get checkCallPermission => '$baseUrl/call/check-permission';
  static String get canCall => '$baseUrl/call/can-call';
  static String get callIncoming => '$baseUrl/call/incoming';
  static String callStatus(dynamic id) => '$baseUrl/call/status/$id';
  static String get callRinging => '$baseUrl/call/ringing';
  static String get callAccept => '$baseUrl/call/accept';
  static String get callReject => '$baseUrl/call/reject';
  static String get callCancel => '$baseUrl/call/cancel';
  static String get callStart => '$baseUrl/call/start';
  static String get callConnected => '$baseUrl/call/connected';
  static String get callIceServers => '$baseUrl/call/ice-servers';
  static String get callSignalSend => '$baseUrl/call/signal/send';
  static String get callSignalReceive => '$baseUrl/call/signal/receive';
  static String get callSignalClear => '$baseUrl/call/signal/clear';
  static String get callEnd => '$baseUrl/call/end';
  static String get callDeductInterval => '$baseUrl/call/deduct-interval';
  static String get callHistory => '$baseUrl/call/history';
  static String get callRechargeSheet => '$baseUrl/call/recharge-sheet';
  static String get callQuickMessages => '$baseUrl/v1/call/quick-messages';
  static String get callQuickMessagesAlt => '$baseUrl/call/quick-messages';
  static String get callSendQuickMessage => '$baseUrl/call/send-quick-message';
  static String get callFilters => '$baseUrl/call/filters';
  static String get filters => '$baseUrl/filters';
  static String get callMinimize => '$baseUrl/call/minimize';
  static String get callRestore => '$baseUrl/call/restore';
  static String get callUploadImage => '$baseUrl/call/upload-image';
  static String get callMessageSend => '$baseUrl/v1/call/message/send';
  static String get callMessageSendAlt => '$baseUrl/call/message/send';
  static String get callChatSend => '$baseUrl/call/chat/send';
  static String get callSendMessage => '$baseUrl/call/send-message';
  static String get callGiftSend => '$baseUrl/v1/call/gift/send';
  static String get callGiftSendAlt => '$baseUrl/call/gift/send';
  static String callMessages(dynamic id) => '$baseUrl/call/$id/messages';
  static String get callChatMessages => '$baseUrl/call/chat/messages';

  // User Follow / Unfollow System
  static String get userFollow => '$baseUrl/user/follow';
  static String get follow => '$baseUrl/follow';
  static String get userUnfollow => '$baseUrl/user/unfollow';
  static String get unfollow => '$baseUrl/unfollow';
  static String userFollowStatus(dynamic id) => '$baseUrl/user/$id/follow-status';

  // Live Streaming & Multi-Host Broadcasting Endpoints (v10.0.0 Production Edition)
  static String get liveActive => '$baseUrl/lives/active';
  static String get liveActiveAlt => '$baseUrl/live/active';
  static String get liveList => '$baseUrl/live/list';
  static String get liveStreams => '$baseUrl/live/streams';
  static String get liveStreamActive => '$baseUrl/v1/stream/active';
  static String get liveStart => '$baseUrl/live/start';
  static String get liveStartV1 => '$baseUrl/v1/stream/start';
  static String get liveStartV1Alt => '$baseUrl/v1/live/start';
  static String get liveCreate => '$baseUrl/live/create';
  static String get liveEnd => '$baseUrl/live/end';
  static String get liveJoin => '$baseUrl/live/join';
  static String get liveLeave => '$baseUrl/live/leave';
  static String get liveGetToken => '$baseUrl/live/get-token';
  static String get liveRequestJoin => '$baseUrl/live/request-join';
  static String get liveRespondRequest => '$baseUrl/live/respond-request';
  static String liveStreamRequestJoin(dynamic streamId) => '$baseUrl/live/stream/$streamId/request-join';
  static String liveStreamRespondJoin(dynamic streamId) => '$baseUrl/live/stream/$streamId/respond-join';
  static String liveStreamJoinRequests(dynamic streamId) => '$baseUrl/live/stream/$streamId/join-requests';
  static String liveStreamLeaveCohost(dynamic streamId) => '$baseUrl/live/stream/$streamId/leave-cohost';
  static String get liveSendMessage => '$baseUrl/live/send-message';
  static String get liveMessage => '$baseUrl/live/message';
  static String get liveComment => '$baseUrl/live/comment';
  static String get liveStreamComment => '$baseUrl/v1/stream/comment';
  static String liveSendMessageUri(dynamic liveId) => '$baseUrl/live/$liveId/message';
  static String get liveSendGift => '$baseUrl/live/send-gift';
  static String get liveStreamSendGift => '$baseUrl/v1/stream/send-gift';
  static String get liveGift => '$baseUrl/live/gift';
  static String liveSendGiftUri(dynamic liveId) => '$baseUrl/live/$liveId/gift';
  static String get liveCohostAction => '$baseUrl/live/cohost-action';
  static String get liveHandleCohost => '$baseUrl/live/handle-cohost';
  static String get liveJoinRequest => '$baseUrl/live/join-request';
  static String get liveAcceptRequest => '$baseUrl/live/accept-request';
  static String get liveKickGuest => '$baseUrl/live/kick-guest';
  static String get liveSignal => '$baseUrl/live/signal';
  static String get liveSendSignal => '$baseUrl/live/send-signal';
  static String get liveStreamSignal => '$baseUrl/v1/stream/signal';
  static String get liveMuteToggle => '$baseUrl/live/mute-toggle';
  static String get liveToggleMute => '$baseUrl/live/toggle-mute';
  static String get liveLike => '$baseUrl/live/like';
  static String get liveViewers => '$baseUrl/live/viewers';
  static String get liveStreamers => '$baseUrl/live/streamers';

  // Agora Token Refresh Endpoints
  static String get agoraTokenRefresh => '$baseUrl/agora/token/refresh';
  static String get streamTokenRefresh => '$baseUrl/stream/token/refresh';

  // Legacy Live Endpoints
  static String liveRoom(dynamic id) => '$baseUrl/live/$id';
  static String liveJoinLegacy(dynamic id) => '$baseUrl/live/$id/join';
  static String liveLeaveLegacy(dynamic id) => '$baseUrl/live/$id/leave';
  static String liveEndLegacy(dynamic id) => '$baseUrl/live/$id/end';
  static String liveMessages(dynamic id) => '$baseUrl/live/$id/messages';
  static String liveConnectGuest(dynamic id) => '$baseUrl/live/$id/connect-guest';
  static String liveDisconnectGuest(dynamic id) => '$baseUrl/live/$id/disconnect-guest';

  // User Presence & Heartbeat endpoints
  static String get userHeartbeat => '$baseUrl/user/heartbeat';
  static String get userStatus => '$baseUrl/user/status';
  static String get userFcmToken => '$baseUrl/user/fcm-token';
  static String userPresence(String id) => '$baseUrl/user/presence/$id';
  static String get usersOnline => '$baseUrl/users/online';
  static String get callWaitIncoming => '$baseUrl/call/wait-incoming';

  // KYC Verification endpoints
  static String get kycInstructions => '$baseUrl/kyc/instructions';
  static String get kycSubmit => '$baseUrl/kyc/submit';
  static String get kycStatus => '$baseUrl/kyc/status';
  static String get kycAiDetect => '$baseUrl/kyc/ai-detect';
  static String get kycFaceVerifyStep => '$baseUrl/kyc/face/verify-step';
  static String get kycFaceUnlock => '$baseUrl/kyc/face/unlock';
  // KYC Video Verification
  static String get kycVideoVerify => '$baseUrl/kyc/video-verify';

  // Match Tab & Random Match endpoints
  static String get match => '$baseUrl/match';
  static String get matchStatus => '$baseUrl/match/status';
  static String get matchHosts => '$baseUrl/match/hosts';
  static String get matchStart => '$baseUrl/match/start';

  // Random User Discovery & Manual Video Call System endpoints
  static String get randomUsers => '$baseUrl/random-users';
  static String get randomUsersRefresh => '$baseUrl/random-users/refresh';
  static String randomUserProfile(dynamic id) => '$baseUrl/random-users/profile/$id';
  static String userProfileById(dynamic id) => '$baseUrl/user/profile/$id';
  static String get userAvailability => '$baseUrl/user/availability';
  static String get callRequest => '$baseUrl/call/request';
  static String callRequestStatus(dynamic id) => '$baseUrl/call/request-status/$id';
  static String callRequestAccept(dynamic id) => '$baseUrl/call/accept/$id';
  static String callRequestReject(dynamic id) => '$baseUrl/call/reject/$id';
  static String callRequestCancel(dynamic id) => '$baseUrl/call/cancel/$id';
  static String callRequestEnd(dynamic id) => '$baseUrl/call/end/$id';
  static String get callRequestHistory => '$baseUrl/call/requests/history';

  // Profile View Notification & Auto-Callback Trigger
  static String profileView(dynamic id) => '$baseUrl/profile/$id/view';

  // In-App Messaging & Direct 1-on-1 Chat endpoints (v9.0.0 Production Edition)
  static String get chatConversations => '$baseUrl/chat/conversations';
  static String get messages => '$baseUrl/messages';
  static String get messagesConversations => '$baseUrl/messages/conversations';
  static String chatMessages(dynamic userId) => '$baseUrl/chat/messages/$userId';
  static String messagesByUser(dynamic userId) => '$baseUrl/messages/$userId';
  static String get chatSendMessage => '$baseUrl/chat/send-message';
  static String get chatSend => '$baseUrl/chat/send';
  static String get messageSend => '$baseUrl/messages/send';
  static String get messagesRead => '$baseUrl/messages/read';
  static String get checkChatPermission => '$baseUrl/chat/check-permission';
  static String get checkMessagesPermission => '$baseUrl/messages/check-permission';

  // Gifts & Rewards Endpoints
  static String get gifts => '$baseUrl/gifts';
  static String get giftsActive => '$baseUrl/gifts/active';
  static String get activeGifts => '$baseUrl/gifts/active';
  static String get giftsCatalog => '$baseUrl/gifts';
  static String get giftsStore => '$baseUrl/gifts/catalog';
  static String giftsReceived(dynamic userId) => '$baseUrl/gifts/received/$userId';
  static String profileGifts(dynamic userId) => '$baseUrl/profile/$userId/gifts';
  static String get giftsReceivedMe => '$baseUrl/gifts/received/me';
  static String get userReceivedGifts => '$baseUrl/v1/user/received-gifts';
  static String get userReceivedGiftsAlt => '$baseUrl/user/received-gifts';
  static String get sendGift => '$baseUrl/gifts/send';
  static String profileTopFans(dynamic userId) => '$baseUrl/profile/$userId/top-fans';
  static String profileLike(dynamic userId) => '$baseUrl/profile/$userId/like';
  static String profileHi(dynamic userId) => '$baseUrl/profile/$userId/hi';
  static String get chatSendHi => '$baseUrl/chat/send-hi';
  static String get userLikes => '$baseUrl/profile/likes';
  static String get profileLikes => '$baseUrl/profile/likes';
  static String likesByType(String type) => '$baseUrl/profile/likes?type=$type';

  // App OTA In-App Updates, Remote Config & Device Registration
  static String get appCheckUpdate => '$baseUrl/app/check-update';
  static String get appRemoteConfig => '$baseUrl/app/remote-config';
  static String get appConfig => '$baseUrl/app/config';
  static String get appDeviceRegister => '$baseUrl/app/device/register';
  static String get deviceRegister => '$baseUrl/device/register';

  // Real-Time Notifications & Push Engine (FCM & In-App)
  static String get updateFcmToken => '$baseUrl/update-fcm-token';
  static String get fcmStatus => '$baseUrl/fcm/status';
  static String get fcmTestPush => '$baseUrl/fcm/test-push';
  static String get notifications => '$baseUrl/notifications';
  static String get userNotifications => '$baseUrl/user/notifications';
  static String get testPushNotification => '$baseUrl/notifications/test-push';

  // My Bag & User Inventory Endpoints
  static String get bag => '$baseUrl/bag';
  static String get myBag => '$baseUrl/bag';
  static String get bagStore => '$baseUrl/bag/store';
  static String get bagPurchase => '$baseUrl/bag/purchase';
  static String get bagUse => '$baseUrl/bag/use';
  static String get bagEquip => '$baseUrl/bag/use';
  static String get bagUnequip => '$baseUrl/bag/unequip';
  static String get bagGift => '$baseUrl/bag/gift';
  static String get bagSearchUser => '$baseUrl/bag/search-user';

  // In-Chat & In-Call Recharge Modal Endpoints
  static String get rechargeModalData => '$baseUrl/recharge/modal-data';
  static String get coinPackagesRechargeModal => '$baseUrl/coin-packages/recharge-modal';

  // Payment Options & Reseller System Endpoints
  static String get paymentOptions => '$baseUrl/payment-options';
  static String get resellers => '$baseUrl/resellers';
  static String resellerMessages(dynamic resellerId) => '$baseUrl/resellers/$resellerId/messages';
  static String get resellerChatSend => '$baseUrl/reseller/chat/send';
  static String get resellerChatUpload => '$baseUrl/reseller/chat/upload';
  static String get resellerValidateUser => '$baseUrl/reseller/validate-user';
  static String get resellerTransferCoins => '$baseUrl/reseller/transfer-coins';

  // Account Deletion & Lifecycle Management endpoints
  static String get deleteAccount => '$baseUrl/user/delete-account';
  static String get deleteUserAccount => '$baseUrl/user/account';
  static String get deleteUserAccountAlias => '$baseUrl/user/account/delete';

  // Google Play In-App Purchase Endpoints
  static String get googlePlayVerify => '$baseUrl/payment/google-play/verify';
  static String get googlePlayVerifyAlias => '$baseUrl/google-play/verify-purchase';

  // User Block & Moderation Report endpoints
  static String get chatBlock => '$baseUrl/chat/block';
  static String get userBlock => '$baseUrl/user/block';
  static String get chatUnblock => '$baseUrl/chat/unblock';
  static String get userUnblock => '$baseUrl/user/unblock';
  static String get chatReport => '$baseUrl/chat/report';
  static String get userReport => '$baseUrl/user/report';
  static String get reportReasons => '$baseUrl/chat/report-reasons';

  // 24/7 Customer Service & Admin Live Support Endpoints
  static String get supportMessages => '$baseUrl/support/messages';
  static String get supportSend => '$baseUrl/support/send';
  static String get supportUpload => '$baseUrl/support/upload';
  static String get supportUnreadCount => '$baseUrl/support/unread-count';

  // Party Room (Voice & Video Multi-Guest) Endpoints
  static String get partyTags => '$baseUrl/party/tags';
  static String get partyRoomsTags => '$baseUrl/party-rooms/tags';
  static String get partyRoomsConfig => '$baseUrl/party-rooms/config';
  static String get partyRooms => '$baseUrl/party-rooms';
  static String get partyRoomsCreate => '$baseUrl/party-rooms/create';
  static String partyRoomById(dynamic id) => '$baseUrl/party-rooms/$id';
  static String partyRoomJoin(dynamic id) => '$baseUrl/party-rooms/$id/join';
  static String partyRoomLeave(dynamic id) => '$baseUrl/party-rooms/$id/leave';
  static String partyRoomEnd(dynamic id) => '$baseUrl/party-rooms/$id/end';
  static String partyRoomSearchInvitees(dynamic id, [String? query]) =>
      '$baseUrl/party-rooms/$id/search-invitees${query != null && query.trim().isNotEmpty ? '?query=${Uri.encodeComponent(query.trim())}' : ''}';
  static String partyRoomInviteGuest(dynamic id) => '$baseUrl/party-rooms/$id/invite-guest';
  static String partyRoomRespondInvite(dynamic id) => '$baseUrl/party-rooms/$id/respond-invite';
  static String partyRoomTakeSeat(dynamic id) => '$baseUrl/party-rooms/$id/take-seat';
  static String partyRoomLeaveSeat(dynamic id) => '$baseUrl/party-rooms/$id/leave-seat';
  static String partyRoomKickSeat(dynamic id) => '$baseUrl/party-rooms/$id/kick-seat';
  static String partyRoomToggleMic(dynamic id) => '$baseUrl/party-rooms/$id/toggle-mic';
  static String partyRoomToggleVideo(dynamic id) => '$baseUrl/party-rooms/$id/toggle-video';
  static String partyRoomMessages(dynamic id) => '$baseUrl/party-rooms/$id/messages';
  static String partyRoomSendMessage(dynamic id) => '$baseUrl/party-rooms/$id/messages/send';
  static String partyRoomSendGift(dynamic id) => '$baseUrl/party-rooms/$id/send-gift';
  static String partyRoomDeductInterval(dynamic id) => '$baseUrl/party-rooms/$id/deduct-interval';
  static String partyRoomSpeaking(dynamic id) => '$baseUrl/party-rooms/$id/speaking';
  static String partyRoomSeatRequests(dynamic id) => '$baseUrl/party-rooms/$id/seat-requests';
  static String partyRoomRespondSeatRequest(dynamic id, dynamic requestId) => '$baseUrl/party-rooms/$id/seat-requests/$requestId/respond';
  static String partyRoomRequestSeat(dynamic id) => '$baseUrl/party-rooms/$id/request-seat';
  static String partyRoomMuteSeat(dynamic id) => '$baseUrl/party-rooms/$id/mute-seat';

  // Premium VIP Cards & Home Screen Floating Action Banner Endpoints
  static String get floatingBanner => '$baseUrl/floating-banner';
  static String get floatingBannerAlt => '$baseUrl/floating-action-icon';
  static String get floatingWidget => '$baseUrl/floating-widget';
  static String get vipCardsBanner => '$baseUrl/vip-cards/banner';

  // 7-Day Daily Rewards & Claim Engine Endpoints
  static String get dailyRewardsStatus => '$baseUrl/daily-rewards/status';
  static String get dailyClaimStatus => '$baseUrl/daily-claim/status';
  static String get dailyCheckinStatus => '$baseUrl/daily-checkin/status';
  static String get dailyRewards => '$baseUrl/daily-rewards';
  static String get dailyRewardsClaim => '$baseUrl/daily-rewards/claim';
  static String get dailyClaimClaim => '$baseUrl/daily-claim/claim';
  static String get dailyCheckinClaim => '$baseUrl/daily-checkin/claim';

  // Dynamic Call Ringtone & Audio Tone Endpoints
  static String get callSettings => '$baseUrl/call-settings';
  static String get callSettingsAlt => '$baseUrl/call/settings';
  static String get ringtones => '$baseUrl/ringtones';
  static String get ringtoneSettings => '$baseUrl/ringtone-settings';

  // Global Zero-Latency Bootstrap Config
  static String get bootstrapConfig => '$baseUrl/bootstrap-config';
  static String get appBootstrap => '$baseUrl/v1/bootstrap';

  // Admin-Controlled User Feature Permissions & Camera Filters
  static String get userFeatures => '$baseUrl/user/features';
  static String get cameraFiltersCatalog => '$baseUrl/camera-filters';

  // Store (Rides, Themes, Avatar Frames), Reactions, Suggested Messages, Social Media & Fake Live
  static String get storeItems => '$baseUrl/store/items';
  static String get storeRides => '$baseUrl/store/rides';
  static String get storeThemes => '$baseUrl/store/themes';
  static String get storeFrames => '$baseUrl/store/frames';
  static String get storePurchase => '$baseUrl/store/purchase';
  static String get storeMyItems => '$baseUrl/store/my-items';
  static String get reactions => '$baseUrl/reactions';
  static String get suggestedMessages => '$baseUrl/suggested-messages';
  static String get socialPosts => '$baseUrl/social/posts';
  static String get socialShorts => '$baseUrl/social/shorts';
  static String socialPostById(dynamic id) => '$baseUrl/social/posts/$id';
  static String socialPostLike(dynamic id) => '$baseUrl/social/posts/$id/like';
  static String socialPostComments(dynamic id) => '$baseUrl/social/posts/$id/comments';
  static String get fakeLiveStreams => '$baseUrl/live/fake-streams';
  static String get flaggedContentReport => '$baseUrl/flagged-content/report';
  static String get hostDocuments => '$baseUrl/host/documents';
  static String get hostLevels => '$baseUrl/host/levels';
  static String get liveHistory => '$baseUrl/live/history';
  static String get coinHistory => '$baseUrl/wallet/coin-history';
  static String get coinPlans => '$baseUrl/coin-plans';
  static String get appLanguages => '$baseUrl/app-languages';
  static String get submitReport => '$baseUrl/reports/submit';
  static String get helpSubmit => '$baseUrl/help/submit';
  static String get helpMyTickets => '$baseUrl/help/my-tickets';
  static String get activeAgencies => '$baseUrl/agencies/active';
  static String get hostApply => '$baseUrl/host/apply';
  static String get currencies => '$baseUrl/currencies';

  // Co-Host / VS Live Streaming System Endpoints
  static String get cohostEligibleHosts => '$baseUrl/cohost/eligible-hosts';
  static String get cohostInvite => '$baseUrl/cohost/invite';
  static String get cohostAccept => '$baseUrl/cohost/accept';
  static String get cohostReject => '$baseUrl/cohost/reject';
  static String get cohostCancel => '$baseUrl/cohost/cancel';
  static String get cohostInvitations => '$baseUrl/cohost/invitations';
  static String get cohostStatus => '$baseUrl/cohost/status';
  static String cohostSessionById(dynamic id) => '$baseUrl/cohost/session/$id';
  static String get cohostConfirmJoined => '$baseUrl/cohost/confirm-joined';
  static String get cohostConnectionStatus => '$baseUrl/cohost/connection-status';
  static String get cohostLeave => '$baseUrl/cohost/leave';
  static String get cohostRemoveParticipant => '$baseUrl/cohost/remove-participant';
  static String get cohostEnd => '$baseUrl/cohost/end';
  static String get cohostRtcToken => '$baseUrl/cohost/rtc-token';

  // Creator R-Coin Earnings Dashboard & Withdrawals
  static String get earningsDashboard => '$baseUrl/earnings/dashboard';
  static String get earningsWithdraw => '$baseUrl/earnings/withdraw';

  // Admin-Controlled Games Center & Live Room Social Gaming Endpoints
  static String get games => '$baseUrl/games';
  static String get gamesFeatured => '$baseUrl/games/featured';
  static String get gamesCategories => '$baseUrl/games/categories';
  static String get gamesRecent => '$baseUrl/games/recent';
  static String get gamesLeaderboard => '$baseUrl/games/leaderboard';
  static String get gamesMyXp => '$baseUrl/games/my-xp';
  static String gameDetail(String id) => '$baseUrl/games/$id';
  static String gameLaunch(String id) => '$baseUrl/games/$id/launch';
  static String gamePlay(String gameKey) => '$baseUrl/games/$gameKey/play';
  static String get gamesHistory => '$baseUrl/games/history';

  // Live Room Game Sessions
  static String liveRoomGames(String roomId) => '$baseUrl/live-rooms/$roomId/games';
  static String liveRoomGameStart(String roomId) => '$baseUrl/live-rooms/$roomId/games/start';
  static String gameSession(String sessionId) => '$baseUrl/game-sessions/$sessionId';
  static String gameSessionJoin(String sessionId) => '$baseUrl/game-sessions/$sessionId/join';
  static String gameSessionLeave(String sessionId) => '$baseUrl/game-sessions/$sessionId/leave';
  static String gameSessionStart(String sessionId) => '$baseUrl/game-sessions/$sessionId/start';
  static String gameSessionState(String sessionId) => '$baseUrl/game-sessions/$sessionId/state';
  static String gameSessionComplete(String sessionId) => '$baseUrl/game-sessions/$sessionId/complete';
  static String gameSessionCancel(String sessionId) => '$baseUrl/game-sessions/$sessionId/cancel';
  static String gameSessionResult(String sessionId) => '$baseUrl/game-sessions/$sessionId/result';
}
