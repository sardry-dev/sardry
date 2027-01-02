// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appSyncing => 'Syncing…';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonClose => 'Close';

  @override
  String get commonDone => 'Done';

  @override
  String get sendKeyEnterLabel => 'Send with Enter';

  @override
  String get sendKeyEnterDescription => 'New line with Shift+Enter (default)';

  @override
  String get sendKeyCtrlEnterLabel => 'Send with Ctrl+Enter';

  @override
  String get sendKeyCtrlEnterDescription =>
      'New line with Enter (Cmd+Enter on macOS)';

  @override
  String get sendKeyShiftEnterLabel => 'Send with Shift+Enter';

  @override
  String get sendKeyShiftEnterDescription => 'New line with Enter';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSectionGeneral => 'General';

  @override
  String get settingsSectionTheme => 'Appearance';

  @override
  String get settingsSectionAccount => 'Account';

  @override
  String get settingsSectionSecurity => 'Encryption & devices';

  @override
  String get settingsSectionChat => 'Chat';

  @override
  String get settingsSectionLanguage => 'Language';

  @override
  String get settingsSectionVoice => 'Voice';

  @override
  String get settingsSectionCamera => 'Camera';

  @override
  String get settingsSectionScreenShare => 'Screen sharing';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get settingsSectionAbout => 'About this app';

  @override
  String get settingsLogoutConfirmTitle => 'Log out?';

  @override
  String get settingsLogoutConfirmBody =>
      'If you haven\'t saved your Recovery key, you may no longer be able to read encrypted messages.';

  @override
  String get settingsLogoutAction => 'Log out';

  @override
  String settingsLogoutFailed(String error) {
    return 'Could not log out: $error';
  }

  @override
  String settingsAccountDevice(String deviceName, String deviceId) {
    return 'Device: $deviceName ($deviceId)';
  }

  @override
  String get settingsAccountDisplayName => 'Display name';

  @override
  String get settingsAccountDisplayNameChanged => 'Changed';

  @override
  String get settingsAccountDisplayNameChangeFailed =>
      'Could not change display name';

  @override
  String get settingsSecurityReadyWithBackup =>
      'This device is verified and key backup is enabled';

  @override
  String get settingsSecurityReadyNoBackup =>
      'This device is verified (key backup is not set up)';

  @override
  String get settingsSecurityUnverified => 'This device is not verified';

  @override
  String get settingsSecurityNotInitialized =>
      'Encryption keys are not set up yet';

  @override
  String get settingsSecurityUnavailable =>
      'Could not load the encryption library';

  @override
  String get settingsSecurityChecking => 'Checking…';

  @override
  String get settingsSecuritySetup => 'Set up';

  @override
  String get settingsSecurityVerifyOtherDevice => 'Verify another device';

  @override
  String get settingsSecurityOwnDevices => 'Your devices';

  @override
  String get settingsSecurityThisDevice => '(this device)';

  @override
  String get settingsSecurityVerify => 'Verify';

  @override
  String get settingsSecurityVerifyStartFailed =>
      'Could not start verification';

  @override
  String get settingsGeneralImageLoadTitle => 'Image loading';

  @override
  String get imageAutoLoadAlwaysLabel => 'Always load automatically';

  @override
  String get imageAutoLoadWifiOnlyLabel => 'Load automatically only on Wi-Fi';

  @override
  String get imageAutoLoadWifiOnlyDescription => 'Load manually on mobile data';

  @override
  String get imageAutoLoadWifiOnlyMobileOnly =>
      'Available only on mobile devices (Android / iOS)';

  @override
  String get imageAutoLoadNeverLabel => 'Never load automatically';

  @override
  String get imageAutoLoadNeverDescription => 'Always load manually';

  @override
  String get settingsGeneralVoiceTitle => 'Voice chat';

  @override
  String get settingsGeneralAutoWatchVideoStreams =>
      'Automatically play when a video stream starts';

  @override
  String get settingsGeneralAutoWatchVideoStreamsSub =>
      'Automatically watch screen shares and camera streams';

  @override
  String get settingsGeneralWindowTitle => 'Window';

  @override
  String get settingsGeneralCloseToTray => 'Minimize to tray on close';

  @override
  String get settingsGeneralCloseToTraySub =>
      'Closing the window keeps the app and calls running (quit from the tray menu)';

  @override
  String get settingsChatSendKeyTitle => 'Message send key';

  @override
  String get settingsChatImeNote =>
      'While using an IME such as for Japanese input, Enter used to confirm composition will not send the message.';

  @override
  String get settingsChatImageUploadTitle => 'Image upload';

  @override
  String get settingsChatAutoResizeUploadImages =>
      'Automatically resize large images';

  @override
  String get settingsChatAutoResizeUploadImagesSub =>
      'Shrink images whose long edge exceeds 2048px';

  @override
  String get settingsChatConvertUploadImagesToWebp =>
      'Convert JPEG and PNG to WebP before uploading';

  @override
  String get settingsChatConvertUploadImagesToWebpSub =>
      'Animated images are sent as-is';

  @override
  String get settingsChatRandomFileNameTitle => 'Randomize file names';

  @override
  String get randomFileNameModeNoneLabel => 'Send with original file name';

  @override
  String get randomFileNameModeNoneDescription =>
      'Do not change file names (default)';

  @override
  String get randomFileNameModeMediaOnlyLabel =>
      'Randomize images and videos only';

  @override
  String get randomFileNameModeMediaOnlyDescription =>
      'Randomize only the file names of images and videos';

  @override
  String get randomFileNameModeAllLabel => 'Randomize all files';

  @override
  String get randomFileNameModeAllDescription =>
      'Randomize the file names of all attachments';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsLanguageSystem => 'Follow system';

  @override
  String get settingsNotificationsShow => 'Show notifications';

  @override
  String get settingsNotificationsMentionsOnly =>
      'Notify only for mentions and DMs';

  @override
  String get settingsNotificationsMentionsOnlySub =>
      'Group rooms notify only on @mentions';

  @override
  String get settingsNotificationsSound => 'Enable notification sound';

  @override
  String get settingsNotificationsFocusedNote =>
      'No notifications while the visible room has focus.';

  @override
  String get settingsAboutDescription =>
      'A Discord-style Matrix client for chat and voice calls.';

  @override
  String get settingsAboutVersionTitle => 'Version';

  @override
  String get settingsAboutLicense => 'License: AGPL-3.0-or-later';

  @override
  String get settingsAboutCredits =>
      'Uses the matrix Dart SDK (AGPL-3.0), livekit_client (Apache-2.0), and others.';

  @override
  String get settingsAboutOpenSourceLicenses => 'Open-source licenses';

  @override
  String get settingsAboutCacheTitle => 'Cache';

  @override
  String get settingsAboutCacheUsageUncalculated => 'Not calculated yet';

  @override
  String get settingsAboutCacheUsageCalculating => 'Calculating…';

  @override
  String get settingsAboutCacheCalculate => 'Calculate usage';

  @override
  String get settingsAboutCacheClear => 'Clear cache';

  @override
  String get settingsAboutCacheClearing => 'Clearing…';

  @override
  String get settingsAboutCacheCleared => 'Cache cleared';

  @override
  String settingsAboutCacheFailed(String error) {
    return 'Could not clear cache: $error';
  }

  @override
  String settingsAboutCacheCalculateFailed(String error) {
    return 'Could not calculate cache usage: $error';
  }

  @override
  String get shellWelcomeTitle => 'Select a room';

  @override
  String get shellWelcomeBody =>
      'Open a room or DM from the sidebar on the left';

  @override
  String get authTagline => 'Matrix chat and voice calls';

  @override
  String get authHomeserverLabel => 'Homeserver';

  @override
  String get authHomeserverHelp =>
      'Address of a public server such as matrix.org, or your own server';

  @override
  String get authContinue => 'Continue';

  @override
  String get authChange => 'Change';

  @override
  String get authCheckingServer => 'Checking server…';

  @override
  String get authCompleteBrowserLogin => 'Complete sign-in in your browser…';

  @override
  String get authLoggingIn => 'Logging in…';

  @override
  String get authNoLoginMethod =>
      'No login methods are available on this server';

  @override
  String get authBrowserLogin => 'Log in with browser';

  @override
  String get authOauthDescription =>
      'OAuth 2.0. Your password is never shared with this app (recommended)';

  @override
  String get authSsoLogin => 'Log in with SSO';

  @override
  String authSsoProviderLogin(String provider) {
    return 'Log in with $provider';
  }

  @override
  String get authPasswordLogin => 'Log in with password';

  @override
  String get authUsernameHint => 'Username (@user:server also accepted)';

  @override
  String get authPasswordHint => 'Password';

  @override
  String get authLoginAction => 'Log in';

  @override
  String get authErrorForbidden => 'Incorrect username or password';

  @override
  String get authErrorUserDeactivated => 'This account is deactivated';

  @override
  String get authErrorLimitExceeded =>
      'Too many attempts. Wait a while and try again';

  @override
  String get authHomeserverRequired => 'Enter a homeserver';

  @override
  String authHomeserverInvalidUrl(String input) {
    return 'Not a valid URL: $input';
  }

  @override
  String get authPageSuccessTitle => 'Logged in';

  @override
  String authPageSuccessBody(String appName) {
    return 'Return to $appName. You can close this tab.';
  }

  @override
  String get authPageFailureTitle => 'Could not log in';

  @override
  String get authBrowserNoResponse => 'No response from the browser';

  @override
  String authBrowserOpenFailed(String uri) {
    return 'Could not open browser: $uri';
  }

  @override
  String get authMissingAuthCode => 'Did not receive an authorization code';

  @override
  String get authMissingLoginToken => 'Did not receive a login token';

  @override
  String spacesCreateRoomTitle(String space) {
    return 'Create room in “$space”';
  }

  @override
  String get spacesRoomKindText => 'Text';

  @override
  String get spacesRoomKindVoice => 'Voice';

  @override
  String get spacesRoomNameHint => 'Room name';

  @override
  String get spacesRoomEncrypted => 'End-to-end encryption';

  @override
  String get spacesRoomEncryptionIrreversible => 'Cannot be disabled later';

  @override
  String get spacesCreate => 'Create';

  @override
  String spacesCreateRoomFailed(String error) {
    return 'Could not create room: $error';
  }

  @override
  String get spacesTitle => 'Spaces';

  @override
  String get spacesTabCreate => 'Create';

  @override
  String get spacesTabJoin => 'Join';

  @override
  String get spacesNameHint => 'Space name (e.g. Development team)';

  @override
  String get spacesJoinHint => '#space:matrix.org or https://matrix.to/#/…';

  @override
  String get spacesJoin => 'Join';

  @override
  String spacesActionFailed(String error) {
    return 'Failed: $error';
  }

  @override
  String get spacesJoinErrorRateLimited =>
      'Too many requests. Wait a while and try again';

  @override
  String spacesJoinErrorRateLimitedSeconds(int seconds) {
    return 'Too many requests. Wait about $seconds seconds and try again';
  }

  @override
  String get spacesJoinErrorForbidden =>
      'You don\'t have permission to join this room (an invite may be required)';

  @override
  String get spacesJoinErrorNotFound => 'Room not found';

  @override
  String get spacesJoinErrorUnsupportedRoomVersion =>
      'The homeserver does not support this room version';

  @override
  String spacesJoinErrorServerCompat(String detail) {
    return 'An error occurred communicating with the target homeserver ($detail)';
  }

  @override
  String spacesJoinErrorWithReason(String detail) {
    return 'Could not join room ($detail)';
  }

  @override
  String get spacesJoinErrorNetwork =>
      'Could not join the room due to a network error. Check your connection';

  @override
  String get spacesDmTitle => 'Direct messages';

  @override
  String get spacesDmStart => 'Start';

  @override
  String get spacesDmInvalidUserId =>
      'Enter a user ID in the format @user:server';

  @override
  String spacesDmStartFailed(String error) {
    return 'Could not start DM: $error';
  }

  @override
  String get inviteUserMenu => 'Invite user';

  @override
  String inviteUserDialogTitle(String room) {
    return 'Invite users to “$room”';
  }

  @override
  String get inviteUserSearchHint => 'Search by @user:server or display name';

  @override
  String get inviteUserSearchUnavailable =>
      'User search is unavailable. Enter a user ID directly to invite';

  @override
  String get inviteUserSearchFailed => 'Could not search users';

  @override
  String get inviteUserSearchEmpty => 'No matching users found';

  @override
  String get inviteUserSearchLimited =>
      'Showing only some of the search results';

  @override
  String get inviteUserAction => 'Invite';

  @override
  String get inviteUserInvited => 'Invited';

  @override
  String get inviteUserJoined => 'Joined';

  @override
  String get inviteUserBanned => 'Banned';

  @override
  String get inviteFailureInvalidUserId =>
      'Enter a user ID in the format @user:server';

  @override
  String get inviteFailureSelf => 'You cannot invite yourself';

  @override
  String get inviteFailureAlreadyJoined => 'This user has already joined';

  @override
  String get inviteFailureAlreadyInvited =>
      'This user has already been invited';

  @override
  String get inviteFailureBanned => 'This user is banned from this room';

  @override
  String get inviteFailureNoPermission =>
      'You don\'t have permission to invite users to this room';

  @override
  String get inviteFailureForbidden => 'Could not invite (permission denied)';

  @override
  String get inviteFailureBlocked => 'The invite was blocked';

  @override
  String get inviteFailureRateLimited =>
      'Too many requests. Wait a while and try again';

  @override
  String get inviteFailureUnsupportedRoomVersion =>
      'Cannot invite in this room version';

  @override
  String get inviteFailureUnknown => 'Could not invite user';

  @override
  String inviteFailureUnknownDetail(String detail) {
    return 'Could not invite user: $detail';
  }

  @override
  String get spacesDefaultTextCategory => 'Text rooms';

  @override
  String get spacesDefaultVoiceCategory => 'Voice rooms';

  @override
  String get shellSpaceNotFound => 'Space not found';

  @override
  String get shellSpaceMenu => 'Space menu';

  @override
  String get shellMoveSpaceUp => 'Move up';

  @override
  String get shellMoveSpaceDown => 'Move down';

  @override
  String get shellReorderSpaceFailed => 'Could not save space order';

  @override
  String get shellInviteLink => 'Invite link';

  @override
  String get shellClose => 'Close';

  @override
  String get shellLeaveSpaceFailed => 'Could not leave space';

  @override
  String get shellCreateTextRoom => 'Create text room';

  @override
  String get shellCreateVoiceRoom => 'Create voice room';

  @override
  String get shellLeaveSpace => 'Leave space';

  @override
  String get shellJoinRoomFailed => 'Could not join room';

  @override
  String get shellJoin => 'Join';

  @override
  String shellParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '$count person',
    );
    return '$_temp0';
  }

  @override
  String get shellHome => 'Home';

  @override
  String shellInviteSection(int count) {
    return 'Invites — $count';
  }

  @override
  String get shellDirectMessages => '▼ Direct messages';

  @override
  String get shellNoDms => 'No DMs yet';

  @override
  String get shellOtherRooms => '▼ Other rooms';

  @override
  String get shellMembersTab => 'Members';

  @override
  String shellSelf(String name) {
    return '$name (you)';
  }

  @override
  String shellInCall(String call) {
    return 'In $call';
  }

  @override
  String shellAdminsSection(int count) {
    return 'Admins — $count';
  }

  @override
  String shellModeratorsSection(int count) {
    return 'Moderators — $count';
  }

  @override
  String shellMembersSection(int count) {
    return 'Members — $count';
  }

  @override
  String get shellUserInfoTitle => 'User info';

  @override
  String get shellUserInfoRole => 'Role';

  @override
  String get shellUserInfoRoleAdmin => 'Admin';

  @override
  String get shellUserInfoRoleModerator => 'Moderator';

  @override
  String get shellUserInfoRoleMember => 'Member';

  @override
  String get shellUserInfoCopyUserId => 'Copy user ID';

  @override
  String get shellUserInfoUserIdCopied => 'User ID copied';

  @override
  String get shellRoomInfo => 'Room info';

  @override
  String get shellEncryption => 'Encryption';

  @override
  String get shellEncryptionMegolm => 'Megolm';

  @override
  String get shellEncryptionNone => 'None';

  @override
  String get shellServer => 'Server';

  @override
  String get shellServerUnknown => 'Unknown';

  @override
  String get shellHomeTooltip => 'Home (direct messages)';

  @override
  String get shellAddSpace => 'Create or join a space';

  @override
  String get shellSettings => 'Settings';

  @override
  String get shellLogout => 'Log out';

  @override
  String get shellVoiceConnected => 'Voice connected';

  @override
  String get shellVoiceConnecting => 'Connecting…';

  @override
  String get shellVoiceReconnecting => 'Reconnecting…';

  @override
  String get shellVoiceFailed => 'Connection failed';

  @override
  String get shellVoiceDisconnected => 'Disconnected';

  @override
  String get shellVoiceDisconnect => 'Disconnect';

  @override
  String get shellVoiceMute => 'Mute';

  @override
  String get shellVoiceUnmute => 'Unmute';

  @override
  String get shellVoiceDeafen => 'Deafen';

  @override
  String get shellVoiceUndeafen => 'Undeafen';

  @override
  String get shellVoiceSettings => 'Voice settings';

  @override
  String get chatTimeJustNow => 'Just now';

  @override
  String chatTimeMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String chatTimeYesterday(String time) {
    return 'Yesterday $time';
  }

  @override
  String chatTimeThisYear(int month, int day, String time) {
    return '$month/$day $time';
  }

  @override
  String chatTimeOtherYear(int year, int month, int day, String time) {
    return '$month/$day/$year $time';
  }

  @override
  String chatDateSeparator(int year, int month, int day) {
    return '$month/$day/$year';
  }

  @override
  String get chatEditedSuffix => '· edited';

  @override
  String get chatEditedMarker => '(edited)';

  @override
  String chatThreadReplyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replies',
      one: '$count reply',
    );
    return '$_temp0';
  }

  @override
  String chatThreadLastUpdated(String time) {
    return 'Last updated $time';
  }

  @override
  String get chatThreadsEmptyAll => 'No threads in this room yet';

  @override
  String get chatThreadsLoadFailed => 'Could not load threads';

  @override
  String get chatThreadsLoadMoreFailed => 'Could not load more';

  @override
  String get chatThreadsRetry => 'Retry';

  @override
  String get chatThreadAttachment => 'Attachment';

  @override
  String get chatMessageRedacted => 'This message was deleted';

  @override
  String get chatMessageUndecryptable =>
      'Could not decrypt this message (waiting for keys)';

  @override
  String get chatSendFailed => 'Could not send';

  @override
  String get chatResendFailed => 'Could not resend';

  @override
  String get chatResend => 'Resend';

  @override
  String get chatDiscardFailed => 'Could not discard';

  @override
  String get chatDiscard => 'Discard';

  @override
  String chatSystemRoomCreated(String who) {
    return '$who created the room';
  }

  @override
  String chatSystemRoomNameChanged(String who, String name) {
    return '$who changed the room name to “$name”';
  }

  @override
  String chatSystemRoomTopicChanged(String who) {
    return '$who changed the topic';
  }

  @override
  String chatSystemEncryptionEnabled(String who) {
    return '$who enabled end-to-end encryption';
  }

  @override
  String chatSystemJoined(String target) {
    return '$target joined';
  }

  @override
  String chatSystemDeclinedInvite(String target) {
    return '$target declined the invite';
  }

  @override
  String chatSystemKicked(String who, String target) {
    return '$who kicked $target';
  }

  @override
  String chatSystemLeft(String target) {
    return '$target left';
  }

  @override
  String chatSystemInvited(String who, String target) {
    return '$who invited $target';
  }

  @override
  String chatSystemBanned(String who, String target) {
    return '$who banned $target';
  }

  @override
  String chatSystemMembershipChanged(String target) {
    return '$target\'s membership changed';
  }

  @override
  String get chatRoomNotFound => 'Room not found';

  @override
  String get chatCallChat => 'Call chat';

  @override
  String get chatOpenFullscreen => 'Open chat in full screen';

  @override
  String get chatOpenLinkFailed => 'Could not open link';

  @override
  String get chatCloseSidePane => 'Close chat side pane';

  @override
  String get chatCallView => 'Call view';

  @override
  String get chatThreads => 'Threads';

  @override
  String get chatThreadRepliesShowInTimeline =>
      'Show thread replies in timeline';

  @override
  String get chatThreadReplyContext => 'Thread reply';

  @override
  String get roomSettings => 'Other';

  @override
  String get roomLeave => 'Leave room';

  @override
  String get roomLeaveFailed => 'Could not leave room';

  @override
  String get roomLeaveConfirmTitle => 'Leave room?';

  @override
  String roomLeaveConfirmBody(String roomName) {
    return 'You will leave “$roomName”. If the room is invite-only, you cannot return unless invited again.';
  }

  @override
  String get roomLeaveAction => 'Leave';

  @override
  String get chatMembers => 'Members';

  @override
  String chatTimelineLoadFailed(String error) {
    return 'Could not load: $error';
  }

  @override
  String get chatLoadOlderMessages => 'Load older messages';

  @override
  String chatRoomWelcome(String room) {
    return 'Welcome to #$room';
  }

  @override
  String get chatRoomStartBody => 'This is the beginning of this room.';

  @override
  String get chatInviteBody => 'You have been invited to this room.';

  @override
  String get chatDeclineInviteFailed => 'Could not decline invite';

  @override
  String get chatDeclineInvite => 'Decline';

  @override
  String get chatJoinRoomFailed => 'Could not join room';

  @override
  String get chatJoin => 'Join';

  @override
  String get chatRoomLinkJoinTitle => 'Join room?';

  @override
  String chatRoomLinkJoinBody(String room) {
    return 'Join “$room”?';
  }

  @override
  String get chatDownload => 'Download';

  @override
  String get chatChooseSaveLocation => 'Choose save location';

  @override
  String get chatSavingFile => 'Saving…';

  @override
  String chatSavedFile(String name) {
    return 'Saved: $name';
  }

  @override
  String chatSaveFileFailed(String error) {
    return 'Could not save: $error';
  }

  @override
  String get chatAttachmentLoadFailed => 'Could not load image';

  @override
  String get chatAttachmentRetry => 'Retry';

  @override
  String get chatImagePreviewMenu => 'Menu';

  @override
  String get chatPendingPreviewRemove => 'Remove this attachment';

  @override
  String get chatPendingPreviewPrevious => 'Previous image';

  @override
  String get chatPendingPreviewNext => 'Next image';

  @override
  String get chatImageLoadButton => 'Show';

  @override
  String chatImageLoadButtonWithSize(String size) {
    return 'Show ($size)';
  }

  @override
  String get chatEncrypted => 'Encrypted';

  @override
  String get chatChooseAttachFile => 'Choose a file to attach';

  @override
  String get chatChooseAttachPhoto => 'Choose a photo to attach';

  @override
  String get chatChooseAttachVideo => 'Choose a video to attach';

  @override
  String get chatAttachSourcePhoto => 'Choose photo';

  @override
  String get chatAttachSourceVideo => 'Choose video';

  @override
  String get chatAttachSourceFile => 'Choose file';

  @override
  String chatFileReadFailed(String name, String error) {
    return 'Could not read file ($name): $error';
  }

  @override
  String chatFilePickFailed(String error) {
    return 'Could not select file: $error';
  }

  @override
  String chatAttachPrepareFailed(String error) {
    return 'Could not process attachment: $error';
  }

  @override
  String get chatHeicAttachConfirmTitle => 'Attach HEIC image as-is?';

  @override
  String chatHeicAttachConfirmMessageSingle(String name) {
    return 'This device cannot convert “$name” to JPEG, so EXIF metadata such as location (GPS) cannot be removed. Attaching it as-is may send it with location and other metadata intact.';
  }

  @override
  String chatHeicAttachConfirmMessageMultiple(int count, String names) {
    return 'This device cannot remove EXIF metadata such as location (GPS) from $count HEIC images ($names). Attaching them as-is may send them with location and other metadata intact.';
  }

  @override
  String get chatHeicAttachExcludeAction => 'Exclude HEIC';

  @override
  String get chatMetadataStripConfirmTitle => 'Attach image as-is?';

  @override
  String chatMetadataStripConfirmMessageSingle(String name) {
    return 'Could not remove EXIF metadata such as location (GPS) from “$name”. Attaching it as-is may send it with location and other metadata intact.';
  }

  @override
  String chatMetadataStripConfirmMessageMultiple(int count, String names) {
    return 'Could not remove EXIF metadata such as location (GPS) from $count images ($names). Attaching them as-is may send them with location and other metadata intact.';
  }

  @override
  String get chatMetadataStripExcludeAction => 'Exclude images';

  @override
  String chatAttachConfirmNamesOverflow(String names, int remaining) {
    return '$names and $remaining more';
  }

  @override
  String get chatAttachConfirmNamesSeparator => ', ';

  @override
  String get chatAttachConfirmAction => 'Attach as-is';

  @override
  String chatSendFailedWithError(String error) {
    return 'Could not send: $error';
  }

  @override
  String chatComposerHint(String room) {
    return 'Message #$room…';
  }

  @override
  String get chatCannotPostNoEncryption =>
      'You can\'t post in this room because encryption is unavailable';

  @override
  String get chatCannotPost => 'You can\'t post in this room';

  @override
  String get chatAttachFile => 'Attach file';

  @override
  String get chatEmoji => 'Emoji';

  @override
  String get chatEmojiNoRecents => 'No recently used emoji';

  @override
  String get chatMentionRoomDescription => 'Notify everyone in the room';

  @override
  String get chatSend => 'Send';

  @override
  String chatSendWithShortcut(String shortcut) {
    return 'Send ($shortcut)';
  }

  @override
  String chatSaveWithShortcut(String shortcut) {
    return 'Save ($shortcut)';
  }

  @override
  String get chatDetailedComposerOpen => 'Open detailed composer';

  @override
  String get chatDetailedComposerClose => 'Close detailed composer';

  @override
  String get chatDetailedComposerDiscardConfirmTitle =>
      'Discard what you\'ve entered?';

  @override
  String get chatDetailedComposerDiscardConfirmBody =>
      'The message text, attachments, and reply/edit target will be discarded and cannot be recovered.';

  @override
  String get chatDetailedComposerDiscardConfirmAction => 'Discard and close';

  @override
  String chatDetailedComposerDestinationRoom(String room) {
    return '#$room';
  }

  @override
  String chatDetailedComposerDestinationDirect(String name) {
    return '@$name';
  }

  @override
  String get chatDetailedComposerDestinationThread => 'Reply in thread';

  @override
  String get chatDetailedComposerPreviewEmpty =>
      'Your message preview will appear here';

  @override
  String get chatDetailedComposerPreviewToggle => 'Show preview';

  @override
  String get chatDetailedComposerMoreActions => 'More actions';

  @override
  String get chatInsertMention => 'Insert mention';

  @override
  String get chatPendingAttachmentMoreActions => 'More actions';

  @override
  String get chatPendingAttachmentRandomFileName =>
      'Send with a random file name';

  @override
  String get chatPendingAttachmentRandomNameIndicator => 'Random name';

  @override
  String get chatPendingAttachmentRemove => 'Remove';

  @override
  String get chatCropAction => 'Crop';

  @override
  String get chatCropEdit => 'Edit crop';

  @override
  String get chatCropTitle => 'Crop image';

  @override
  String get chatCropLoading => 'Loading image…';

  @override
  String chatCropSubtitle(String name, int width, int height) {
    return '$name · $width × $height px';
  }

  @override
  String get chatCropFree => 'Free';

  @override
  String get chatCropRatioSquare => '1:1';

  @override
  String get chatCropRatio43 => '4:3';

  @override
  String get chatCropRatio169 => '16:9';

  @override
  String get chatCropRatio34 => '3:4';

  @override
  String get chatCropRatio916 => '9:16';

  @override
  String get chatCropReset => 'Reset';

  @override
  String chatCropOutput(int width, int height, String format) {
    return 'Output $width × $height px · $format';
  }

  @override
  String get chatCropApply => 'Apply crop';

  @override
  String get chatCropRevertOriginal => 'Revert to original image';

  @override
  String chatCropFailed(String error) {
    return 'Crop failed: $error';
  }

  @override
  String get chatEditingMessage => 'Editing message (Esc to cancel)';

  @override
  String chatReplyingTo(String who) {
    return 'Replying to $who';
  }

  @override
  String get chatReactionFailed => 'Could not send reaction';

  @override
  String get chatDeleteMessageFailed => 'Could not delete message';

  @override
  String get chatDeleteConfirmTitle => 'Delete message?';

  @override
  String get chatDeleteConfirmBody => 'Deleted messages cannot be recovered.';

  @override
  String get chatDelete => 'Delete';

  @override
  String get chatReaction => 'React';

  @override
  String get chatReply => 'Reply';

  @override
  String get chatCreateThread => 'Create thread';

  @override
  String get chatEdit => 'Edit';

  @override
  String get chatChooseReaction => 'Choose reaction';

  @override
  String get chatCopyText => 'Copy text';

  @override
  String get chatThreadReplyHint => 'Reply in thread…';

  @override
  String get e2eeTitle => 'End-to-end encryption';

  @override
  String get e2eeRecoveryKeySaveTitle => 'Save your Recovery key';

  @override
  String get e2eeRecoveryKeySaveBody =>
      'You need this to read past encrypted messages on a new device. Store it somewhere safe, such as a password manager.';

  @override
  String get e2eeRecoveryKeyCopied => 'Copied';

  @override
  String get e2eeRecoveryKeyCopy => 'Copy';

  @override
  String get e2eeSavedConfirm => 'I\'ve saved it somewhere safe';

  @override
  String get e2eeUnavailableBody =>
      'Encrypted rooms are unavailable because the encryption library could not be loaded.';

  @override
  String get e2eeContinue => 'Continue';

  @override
  String get e2eeReadyBody => 'This device is set up.';

  @override
  String get e2eeNotInitializedOtherDevices =>
      'This account doesn\'t have Cross-signing keys yet (they aren\'t set up on other devices either). If you create keys here, you can later verify other devices from this device.';

  @override
  String get e2eeNotInitializedBody =>
      'This account doesn\'t have encryption keys yet. Create keys and issue a Recovery key for backup.';

  @override
  String get e2eeCreating => 'Creating…';

  @override
  String get e2eeSetupAction => 'Set up encryption';

  @override
  String get e2eeLater => 'Later';

  @override
  String get e2eeNeedsRestoreWithSsss =>
      'To read encrypted messages on this device, verify it from another device or enter your Recovery key.';

  @override
  String get e2eeNeedsRestoreOtherDevice =>
      'To read encrypted messages on this device, verify it from another signed-in device.';

  @override
  String get e2eeVerifyWithOtherDevice => 'Verify with another device';

  @override
  String get e2eeRecoveryKeyHint =>
      'Recovery key (48 characters starting with EsT…) or passphrase';

  @override
  String get e2eeRestoring => 'Restoring…';

  @override
  String get e2eeRestoreAction => 'Restore with Recovery key';

  @override
  String get e2eeNoRecoveryKey => 'No Recovery key is set up for this account.';

  @override
  String get e2eeResetKey => 'Lost my key (reset)';

  @override
  String get e2eeResetConfirmTitle => 'Reset encryption?';

  @override
  String get e2eeResetConfirmBody =>
      'New keys will be created. Past encrypted messages will no longer be readable, and other users will need to verify you again.';

  @override
  String get e2eeResetConfirmAction => 'Reset';

  @override
  String get e2eeRecoveryKeyRequired => 'Enter your Recovery key or passphrase';

  @override
  String get e2eeEncryptionUnavailable => 'Encryption is unavailable';

  @override
  String get e2eeVerifyNoLoginInfo => 'Could not retrieve login information';

  @override
  String get e2eeVerifyDeviceKeysFailed =>
      'Failed to fetch device keys. Wait a moment and try again';

  @override
  String get e2eeVerifyNoOtherDevice => 'No other devices available to verify';

  @override
  String get e2eeVerifyCanceledTitle => 'Verification canceled';

  @override
  String e2eeVerifyCanceledReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String get e2eeVerifyUnknownReason => 'Unknown';

  @override
  String get e2eeVerifyRequestTitle => 'Verification request';

  @override
  String e2eeVerifyRequestBody(String userId, String deviceId) {
    return '$userId ($deviceId) wants to verify.';
  }

  @override
  String get e2eeVerifyNewDevice => 'New device';

  @override
  String get e2eeVerifyReject => 'Reject';

  @override
  String get e2eeVerifyAccept => 'Accept';

  @override
  String get e2eeVerifyChooseMethodTitle => 'Choose verification method';

  @override
  String get e2eeVerifyEmojiChoiceBody => 'Verify by comparing emoji.';

  @override
  String get e2eeVerifyEmojiAction => 'Verify with emoji';

  @override
  String get e2eeVerifyRecoveryKeyTitle => 'Confirm Recovery key';

  @override
  String get e2eeVerifyRecoveryKeyBody =>
      'Enter your Recovery key or passphrase to unlock the Cross-signing keys. You can also skip this and continue without entering it.';

  @override
  String get e2eeVerifyRecoveryKeyHint => 'Recovery key or passphrase';

  @override
  String get e2eeVerifySkip => 'Skip';

  @override
  String get e2eeVerifyUnlock => 'Unlock';

  @override
  String get e2eeVerifyEmojiTitle => 'Compare emoji';

  @override
  String get e2eeVerifyEmojiBody =>
      'Check that the same emoji appear in the same order on the other device.';

  @override
  String get e2eeVerifyMismatch => 'No match';

  @override
  String get e2eeVerifyMatch => 'Match';

  @override
  String get e2eeVerifyDoneTitle => 'Verified';

  @override
  String get e2eeVerifyDoneBody => 'This device is now trusted.';

  @override
  String get e2eeVerifyFailedTitle => 'Verification failed';

  @override
  String get e2eeVerifyFailedBody => 'Please try again.';

  @override
  String get e2eeVerifyWaitingTitle => 'Waiting for the other device';

  @override
  String get e2eeVerifyWaitingBody =>
      'Accept the verification on your other device.';

  @override
  String get e2eeVerifyWaitingStartBody =>
      'Waiting for the other device to start verification.';

  @override
  String get e2eeUiaCanceled => 'Canceled';

  @override
  String e2eeUiaUnsupportedStage(String stage) {
    return 'This authentication method is not supported: $stage';
  }

  @override
  String get e2eeUiaBrowserTitle => 'Approve in your browser';

  @override
  String get e2eeUiaBrowserBody =>
      'This action requires account confirmation. Approve it on the page opened in your browser, then press Continue.';

  @override
  String get e2eeUiaContinue => 'Continue';

  @override
  String get e2eeUiaPasswordTitle => 'Confirm password';

  @override
  String get e2eeUiaPasswordBody => 'Enter your account password to continue.';

  @override
  String get e2eeUiaPasswordHint => 'Password';

  @override
  String get voiceErrorOpenIdFailed => 'Could not get call credentials';

  @override
  String get voiceErrorJwtUnavailable =>
      'Could not get an authentication token for the call server';

  @override
  String get voiceErrorHomeserverUrlMissing =>
      'Homeserver URL is not configured';

  @override
  String get voiceErrorInvalidResponse =>
      'Could not parse the call server response';

  @override
  String get voiceErrorRequestFailed => 'Could not connect to the call server';

  @override
  String get voiceErrorEndpointUnsupported =>
      'This homeserver does not support calls';

  @override
  String voiceErrorHttp(int status) {
    return 'The call server returned an error (HTTP $status)';
  }

  @override
  String get voiceErrorNoTransport =>
      'Could not find the call server (LiveKit)';

  @override
  String get voiceErrorNoAudioBackend =>
      'No audio device found (PulseAudio / PipeWire or a sound card is required)';

  @override
  String get voiceErrorNotLoggedIn => 'Not logged in';

  @override
  String voiceErrorMembershipLost(String error) {
    return 'Could not maintain membership: $error';
  }

  @override
  String voiceErrorSfuDisconnected(String reason) {
    return 'Disconnected from SFU ($reason)';
  }

  @override
  String get voiceSourceScreenShare => 'Screen share';

  @override
  String get voiceSourceCamera => 'Camera';

  @override
  String get voiceCameraStart => 'Turn on camera';

  @override
  String get voiceCameraStop => 'Turn off camera';

  @override
  String get voiceCameraSwitch => 'Switch camera';

  @override
  String get voiceCameraSwitchConfirmTitle => 'Switch camera?';

  @override
  String get voiceCameraSwitchConfirmToFront =>
      'The stream will switch to the front camera.';

  @override
  String get voiceCameraSwitchConfirmToBack =>
      'The stream will switch to the back camera.';

  @override
  String get voiceCameraSwitchConfirmAction => 'Switch';

  @override
  String get voiceCameraStartConfirmTitle => 'Share camera?';

  @override
  String get voiceCameraStartConfirmBody =>
      'Your camera video will be shared with call participants.';

  @override
  String get voiceCameraStartConfirmAction => 'Share';

  @override
  String get voiceCameraNotConnected =>
      'Cannot share camera because you are not connected to a call';

  @override
  String get voiceCameraDisabledTooltip => 'Camera is disabled in settings';

  @override
  String get voiceStatusConnected => 'Connected';

  @override
  String get voiceStatusReconnecting => 'Reconnecting';

  @override
  String get voiceStatusConnecting => 'Connecting';

  @override
  String voiceParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '$count person',
    );
    return '$_temp0';
  }

  @override
  String voiceStreamCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count streams',
      one: '$count stream',
    );
    return '$_temp0';
  }

  @override
  String get voiceNoParticipants => 'No one is here';

  @override
  String voiceParticipantsActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people in call',
      one: '$count person in call',
    );
    return '$_temp0';
  }

  @override
  String voiceStreamsTitle(int count) {
    return 'Streams ($count)';
  }

  @override
  String voiceParticipantsTitle(int count) {
    return 'Participants ($count)';
  }

  @override
  String voiceOthersAndParticipants(int streams, int participants) {
    return 'Other streams ($streams) · Participants ($participants)';
  }

  @override
  String get voiceZoomReset => 'Reset zoom to 100%';

  @override
  String get voiceZoomHint => 'Drag to pan · Double-tap to reset';

  @override
  String get voiceChatTooltip => 'Chat for this call room';

  @override
  String get voiceChatSidePaneClose => 'Close chat side pane';

  @override
  String get voiceChatSidePaneOpen => 'Open chat side pane';

  @override
  String get voiceEmptyTitle => 'No one is in the call yet';

  @override
  String get voiceJoinCall => 'Join call';

  @override
  String get voiceMoveToCall => 'Move to this call';

  @override
  String get voiceMute => 'Mute';

  @override
  String get voiceUnmute => 'Unmute';

  @override
  String get voiceDeafen => 'Deafen';

  @override
  String get voiceUndeafen => 'Undeafen';

  @override
  String get voiceSettings => 'Voice settings';

  @override
  String get voiceDisconnect => 'Disconnect';

  @override
  String get voicePttSending => 'Transmitting…';

  @override
  String get voicePttHoldToTalk => 'Hold to talk (Push-to-Talk)';

  @override
  String get voiceBackToChat => 'Back to chat';

  @override
  String voiceSelfName(String name) {
    return '$name (you)';
  }

  @override
  String get voicePoorConnection => 'Connection quality is poor';

  @override
  String voiceUserVolume(String name) {
    return '$name — User volume';
  }

  @override
  String get voiceReset100 => 'Reset to 100%';

  @override
  String get voiceLocalMute => 'Local mute (mute only for yourself)';

  @override
  String get voiceNoiseRemoval => 'Noise removal (RNNoise)';

  @override
  String get voiceStreamWatch => 'Watch';

  @override
  String get voiceStreamMinimize => 'Minimize';

  @override
  String get voiceStreamRestore => 'Restore view';

  @override
  String get voiceStreamStopWatching => 'Stop watching';

  @override
  String get voiceStreamAudioUnmute => 'Unmute stream audio';

  @override
  String get voiceStreamAudioMute => 'Mute only this stream\'s audio';

  @override
  String get voiceExitFullscreen => 'Exit full screen';

  @override
  String get voiceEnterFullscreen => 'View in full screen';

  @override
  String voiceStreamVolume(String name) {
    return '$name — Stream volume';
  }

  @override
  String get voiceNoStreamAudio =>
      'This stream has no separate audio track (adjust microphone audio from participant tiles).';

  @override
  String get voiceFullscreen => 'Full screen';

  @override
  String get voiceDefaultDevice => 'Default device';

  @override
  String get voiceInputDevice => 'Input device (microphone)';

  @override
  String get voiceOutputDevice => 'Output device (speakers)';

  @override
  String get voiceInputMode => 'Input mode';

  @override
  String get voiceInputSensitivity => 'Input sensitivity (VAD threshold)';

  @override
  String get voiceVadBelowThreshold => 'Not transmitted below the threshold';

  @override
  String get voiceNoiseSuppression => 'Noise suppression';

  @override
  String get voiceRnnoiseNote =>
      'Headset recommended (echo cancellation disabled)';

  @override
  String get voiceEchoCancellation => 'Echo cancellation';

  @override
  String get voiceRnnoiseGainDisablesAec =>
      'Disabled when using RNNoise / input gain';

  @override
  String get voiceAutoGain => 'Auto gain';

  @override
  String get voiceOtherUsersNoiseDefault =>
      'Noise removal for other users (default)';

  @override
  String get voiceOtherUsersNoiseDefaultSub =>
      'Can be changed per user during a call';

  @override
  String get voiceJoinInitialState => 'Initial state when joining a call';

  @override
  String get voiceJoinSpeakerMuted => 'Deafened (microphone muted too)';

  @override
  String get voiceJoinMicMuted => 'Microphone muted';

  @override
  String get voiceJoinNone => 'No mute';

  @override
  String get voiceInputModeVad => 'Voice detection (VAD)';

  @override
  String get voiceInputModePtt => 'Push-to-Talk (PTT)';

  @override
  String get voiceRnnoiseNotSupported =>
      'RNNoise is not supported on this platform';

  @override
  String get voiceOff => 'Off';

  @override
  String get voiceNoiseSuppressionWebrtc => 'Noise suppression (WebRTC)';

  @override
  String get voiceMicGain => 'Microphone input gain';

  @override
  String get voiceSoundEffectVolume => 'Sound effect volume';

  @override
  String get voiceResetGain => 'Reset to 0.0 dB';

  @override
  String get voiceMicGainUnsupported =>
      'Note: microphone input gain is currently supported only on Linux / Windows';

  @override
  String get voiceCameraSettingsTitle => 'Camera settings';

  @override
  String get voiceCameraBackTitle => 'Back camera';

  @override
  String get voiceCameraFrontTitle => 'Front camera';

  @override
  String get voiceCameraDefaultFacingTitle => 'Default camera direction';

  @override
  String get voiceCameraFacingBack => 'Back';

  @override
  String get voiceCameraFacingFront => 'Front';

  @override
  String get voiceCameraAllDisabledHint =>
      'Cannot share because all cameras are disabled';

  @override
  String get voiceCameraQualitySectionTitle => 'Stream quality';

  @override
  String get voiceCameraNetworkWifi => 'Wi-Fi (including wired)';

  @override
  String get voiceCameraNetworkMobile => 'Mobile data';

  @override
  String get voiceCameraResolutionTitle => 'Resolution';

  @override
  String get voiceCameraResolution480 => '480p';

  @override
  String get voiceCameraResolution720 => '720p';

  @override
  String get voiceCameraResolution1080 => '1080p';

  @override
  String get voiceCameraBitrateTitle => 'Bitrate';

  @override
  String voiceCameraBitrateValue(int value) {
    return '$value kbps';
  }

  @override
  String get voiceCameraQualityApplyNote =>
      'Switches automatically based on your connection. Resolution changes take effect the next time the camera starts.';

  @override
  String get voiceCameraQualityApplyNoteWifiOnly =>
      'Resolution changes take effect the next time the camera starts.';

  @override
  String get voiceCameraBackgroundNote =>
      'Camera stops automatically in the background.';

  @override
  String get voiceErrorCameraDisabled => 'Camera is disabled in settings';

  @override
  String get voiceErrorCameraPermissionDenied =>
      'Camera permission is not granted';

  @override
  String get voiceErrorCameraUnavailable => 'No available camera found';

  @override
  String get voiceErrorCameraPublishFailed => 'Failed to start camera stream';

  @override
  String get voiceErrorCameraSwitchFailed => 'Failed to switch camera';

  @override
  String get voiceErrorScreenShareCancelled => 'Screen sharing was canceled';

  @override
  String get voiceErrorScreenSharePermissionDenied =>
      'Screen sharing permission is not granted';

  @override
  String get voiceErrorScreenShareSourceNotFound => 'No screen found to share';

  @override
  String get voiceErrorScreenShareUnavailable =>
      'Could not start screen sharing';

  @override
  String get voiceErrorScreenSharePublishFailed =>
      'Failed to publish screen share';

  @override
  String get voiceErrorScreenShareCodecUnsupported =>
      'The streaming server does not allow that video codec, so it could not be relayed as-is';

  @override
  String get voiceErrorScreenSharePeerDisconnected => 'OBS stopped streaming';

  @override
  String get voiceScreenSharePickerTitle => 'Share screen';

  @override
  String get voiceScreenShareStart => 'Start screen sharing';

  @override
  String get voiceScreenShareStop => 'Stop screen sharing';

  @override
  String voiceScreenShareStopWithSource(String source) {
    return 'Stop screen sharing ($source)';
  }

  @override
  String get voiceScreenShareNotConnected =>
      'Cannot start screen sharing because you are not connected to a call';

  @override
  String get voiceScreenShareSettingsTitle => 'Screen sharing settings';

  @override
  String get voiceScreenShareTabScreens => 'Screens';

  @override
  String get voiceScreenShareTabWindows => 'Windows';

  @override
  String get voiceScreenShareReload => 'Reload capture sources';

  @override
  String get voiceScreenShareEmptyScreens => 'No screens available to share';

  @override
  String get voiceScreenShareEmptyWindows => 'No windows available to share';

  @override
  String get voiceScreenShareNativePickerHint =>
      'Click “Choose what to share” and select a screen or window from the system dialog';

  @override
  String get voiceScreenShareSelectNativeAction => 'Choose what to share';

  @override
  String get voiceScreenShareReselectNativeAction =>
      'Choose a different screen';

  @override
  String get voiceScreenShareNativeSelected => 'Screen selected for sharing';

  @override
  String get voiceScreenShareSourcesError => 'Could not get screens to share';

  @override
  String get voiceScreenShareStartAction => 'Start sharing';

  @override
  String get voiceScreenShareRetry => 'Retry';

  @override
  String get voiceScreenShareQuickSettingsTitle => 'Settings before starting';

  @override
  String get voiceScreenShareResolutionTitle => 'Resolution';

  @override
  String get voiceScreenShareResolutionSource => 'Original resolution';

  @override
  String get voiceScreenShareResolution720 => '720p';

  @override
  String get voiceScreenShareResolution1080 => '1080p';

  @override
  String get voiceScreenShareResolution1440 => '1440p';

  @override
  String get voiceScreenShareResolution480 => '480p';

  @override
  String get voiceScreenShareResolution2160 => '2160p (4K)';

  @override
  String get voiceScreenShareFpsTitle => 'Frame rate';

  @override
  String voiceScreenShareFpsValue(int value) {
    return '$value fps';
  }

  @override
  String get voiceScreenShareBitrateTitle => 'Bitrate';

  @override
  String voiceScreenShareBitrateValue(int value) {
    return '$value kbps';
  }

  @override
  String get voiceScreenShareBitrateAutoAction => 'Auto';

  @override
  String voiceScreenShareBitrateAutoTooltip(int value) {
    return 'Sets a recommended value ($value kbps) based on resolution, frame rate, and codec';
  }

  @override
  String get voiceScreenShareAudioTitle => 'Share system audio';

  @override
  String get voiceScreenShareAudioSub => 'Also stream audio playing on your PC';

  @override
  String get voiceScreenShareCursorTitle => 'Show cursor';

  @override
  String get voiceScreenShareCursorSub =>
      'Include the mouse cursor in the shared video';

  @override
  String get voiceScreenShareApplyNote =>
      'Some settings take effect the next time sharing starts';

  @override
  String get voiceScreenShareCodecTitle => 'Codec';

  @override
  String get voiceScreenShareCodecNote =>
      'VP9 for better image quality, or H.264 for compatibility';

  @override
  String get voiceWhipTab => 'OBS (WHIP)';

  @override
  String get voiceWhipIdle => 'Waiting for OBS to start streaming';

  @override
  String get voiceWhipConnecting => 'Connecting to OBS';

  @override
  String get voiceWhipConnected => 'Connected. Waiting for the first keyframe';

  @override
  String get voiceWhipStreaming => 'Receiving video from OBS';

  @override
  String get voiceWhipStatResolution => 'Resolution';

  @override
  String get voiceWhipStatFrames => 'Received frames';

  @override
  String get voiceWhipStatKeyFrames => 'Keyframes';

  @override
  String get voiceWhipStatCodec => 'Codec';

  @override
  String get voiceWhipStatAudio => 'Audio';

  @override
  String get voiceWhipStatSendCodec => 'Publish codec';

  @override
  String get voiceWhipStatSendEncoder => 'Publish encoder';

  @override
  String get voiceWhipStatSendFrames => 'Sent frames';

  @override
  String get voiceWhipStatSendFps => 'Publish FPS';

  @override
  String get voiceWhipStatSendGap => 'Unsent frames';

  @override
  String get voiceWhipStatSendPli => 'PLI received';

  @override
  String get voiceWhipStatSendFir => 'FIR received';

  @override
  String get voiceWhipStatSendNack => 'NACK received';

  @override
  String get voiceWhipStatSendRetx => 'Retransmitted packets';

  @override
  String get voiceWhipStatSendHugeFrames => 'Huge frames';

  @override
  String get voiceWhipStatSendTargetBitrate => 'Target bitrate';

  @override
  String get voiceWhipSendStatsMissing =>
      'Publish-side statistics are unavailable (sharing has not started or is stopping)';

  @override
  String get voiceWhipAudioYes => 'Yes';

  @override
  String get voiceWhipAudioNo => 'No';

  @override
  String get voiceWhipNoAudioNote =>
      'Sharing without audio (OBS is not sending audio or the audio relay could not be created)';

  @override
  String get voiceWhipRequestKeyFrame => 'Request keyframe';

  @override
  String voiceWhipDroppedWarning(int dropped) {
    return 'The relay dropped $dropped frames';
  }

  @override
  String get voiceWhipEndedStopped => 'OBS input stopped';

  @override
  String get voiceWhipEndedConnectionFailed => 'Connection to OBS was lost';

  @override
  String get voiceWhipEndedSetupFailed =>
      'Failed to establish a session with OBS';

  @override
  String get voiceWhipEndedInactive => 'OBS input stopped sending for a while';

  @override
  String voiceWhipErrorPortInUse(int port) {
    return 'Port $port is already in use';
  }

  @override
  String get voiceWhipSettingsTitle => 'OBS input (WHIP)';

  @override
  String get voiceWhipSettingsDescription =>
      'Receive OBS WHIP streams and relay them as screen sharing without re-encoding';

  @override
  String get voiceWhipUrlTitle => 'WHIP URL';

  @override
  String get voiceWhipUrlCopyTooltip => 'Copy WHIP URL';

  @override
  String get voiceWhipUrlCopied => 'WHIP URL copied';

  @override
  String get voiceWhipTokenTitle => 'Bearer token';

  @override
  String get voiceWhipTokenCopyTooltip => 'Copy token';

  @override
  String get voiceWhipTokenRegenerate => 'Regenerate token';

  @override
  String get voiceWhipTokenRegenerateNote =>
      'After regenerating, paste the new token into OBS as well';

  @override
  String get voiceWhipTokenCopied => 'Token copied';

  @override
  String get voiceWhipTokenShow => 'Show token';

  @override
  String get voiceWhipTokenHide => 'Hide token';

  @override
  String get voiceWhipPortTitle => 'Port';

  @override
  String get voiceWhipPortSave => 'Save port';

  @override
  String voiceWhipListening(int port) {
    return 'Listening on 127.0.0.1:$port';
  }

  @override
  String get voiceWhipNotListening =>
      'WHIP server is not listening. It listens only while the OBS (WHIP) tab is open during a call';

  @override
  String get voiceWhipRecommendedTitle => 'Recommended OBS settings';

  @override
  String get voiceWhipRecommendedBody =>
      'Service: WHIP / Video: H.264 (CBR, keyframe interval 1–2 s, bitrate and frame rate per OBS) / Audio: Opus';

  @override
  String get voiceWhipPreviewTitle => 'OBS input preview';

  @override
  String get voiceWhipPreviewSub =>
      'Show the received video while waiting for OBS and on your own tile while sharing. Decoding uses CPU while displayed';

  @override
  String get voiceWhipPreviewOff => 'Preview is turned off in settings';

  @override
  String get voiceWhipPreviewWaiting => 'Waiting for OBS to stream';

  @override
  String get voiceWhipPreviewStarting => 'Waiting for the first frame';

  @override
  String get voiceWhipPreviewFailed => 'Could not start the preview';

  @override
  String get voiceWhipStatsTitle => 'Statistics';

  @override
  String get voiceWhipStatsDescription =>
      'Reloads receive and publish counters periodically during a WHIP session';

  @override
  String get voiceWhipNoStats => 'No statistics yet';

  @override
  String get voicePttShortcut => 'PTT shortcut';

  @override
  String get voicePttPressKey => 'Press a key…';

  @override
  String get voicePttAndroidNote =>
      'Note: on Android, use the PTT button on the call screen';

  @override
  String get voicePttWaylandNote =>
      'Note: on Wayland, works only while the app has focus';

  @override
  String get voicePttGlobalNote =>
      'Note: works even when using other apps (global hotkey)';

  @override
  String trayTooltipInCall(String appName, String roomName) {
    return '$appName — In call: $roomName';
  }

  @override
  String trayShowApp(String appName) {
    return 'Show $appName';
  }

  @override
  String trayInCall(String roomName) {
    return 'In call: $roomName';
  }

  @override
  String get trayMuteMic => 'Mute microphone';

  @override
  String get trayDisconnect => 'Disconnect call';

  @override
  String get trayQuit => 'Quit';

  @override
  String get notificationLinuxOpenAction => 'Open';

  @override
  String get notificationEncryptedBody => 'Encrypted message';

  @override
  String get notificationChannelDirect => 'Direct messages';

  @override
  String get notificationChannelMessages => 'Messages';

  @override
  String notificationGroupTitle(String sender, String roomName) {
    return '$sender (#$roomName)';
  }

  @override
  String get callNotificationTitle => 'In call';

  @override
  String get callNotificationChannelName => 'Calls';

  @override
  String get callNotificationChannelDescription => 'Shown during a call';

  @override
  String get callNotificationUnmute => 'Unmute';

  @override
  String get callNotificationMute => 'Mute';

  @override
  String get callNotificationDisconnect => 'Disconnect';

  @override
  String callNotificationRoom(String roomName) {
    return '#$roomName';
  }

  @override
  String callNotificationRoomMuted(String roomName) {
    return '#$roomName (muted)';
  }

  @override
  String chatVoiceChatJoined(String who) {
    return '$who joined the voice chat';
  }

  @override
  String chatVoiceChatLeft(String who) {
    return '$who left the voice chat';
  }

  @override
  String chatCallJoined(String who) {
    return '$who joined the call';
  }

  @override
  String chatCallLeft(String who) {
    return '$who left the call';
  }

  @override
  String get voiceSettingsBackgroundCallTitle => 'Calls in background / sleep';

  @override
  String get voiceSettingsBatteryExempt =>
      'Battery optimization is excluded (calls stay stable during sleep)';

  @override
  String get voiceSettingsBatteryNotExempt =>
      'Battery optimization is enabled. If calls drop during long sleep periods, set it to “Unrestricted”';

  @override
  String get voiceSettingsBatteryChecking => 'Checking…';

  @override
  String get voiceSettingsOpenBatterySettings => 'Open battery settings';

  @override
  String get updateBuildDev => 'Dev build';

  @override
  String updateBuildNumber(int number) {
    return 'Build $number';
  }

  @override
  String updateBuildNumberWithSha(int number, String sha) {
    return 'Build $number ($sha)';
  }

  @override
  String updateBannerAvailable(int buildNumber) {
    return 'A new Nightly build is available: $buildNumber';
  }

  @override
  String get updateBannerOpenCompact => 'Open';

  @override
  String get updateOpenDownloadPage => 'Open download page';

  @override
  String get updateBannerDismissTooltip => 'Dismiss notice for this build';

  @override
  String get settingsUpdateAutoCheck => 'Automatically check for updates';

  @override
  String get settingsUpdateStatusChecking => 'Checking for the latest version…';

  @override
  String settingsUpdateStatusFailed(String error) {
    return 'Could not check for the latest version: $error';
  }

  @override
  String settingsUpdateStatusAvailable(int buildNumber, String sha) {
    return 'A new Nightly build is available: $buildNumber ($sha)';
  }

  @override
  String get settingsUpdateStatusUpToDate => 'You\'re on the latest build.';

  @override
  String get settingsUpdateCheckNow => 'Check now';

  @override
  String get updateErrorRateLimited =>
      'GitHub rate limit reached. Try again later';

  @override
  String updateErrorHttp(int statusCode) {
    return 'Unexpected response from GitHub (HTTP $statusCode)';
  }

  @override
  String get updateErrorInvalidManifest => 'Could not read Nightly information';

  @override
  String get updateErrorConnectionFailed => 'Could not connect to GitHub';

  @override
  String get settingsThemeModeTitle => 'Appearance mode';

  @override
  String get settingsThemeModeSystem => 'Follow system';

  @override
  String get settingsThemeModeLight => 'Light';

  @override
  String get settingsThemeModeDark => 'Dark';

  @override
  String get settingsThemeColorTitle => 'Color theme';

  @override
  String get settingsThemeBuiltinGreen => 'Green';

  @override
  String get settingsThemeBuiltinPink => 'Pink';

  @override
  String get settingsThemeBuiltinBlue => 'Blue';

  @override
  String get settingsThemeBuiltinOrange => 'Orange';

  @override
  String get settingsThemeBuiltinPurple => 'Purple';

  @override
  String get settingsThemeBuiltinGray => 'Gray';

  @override
  String get settingsThemeCustomTitle => 'Custom themes';

  @override
  String get settingsThemeCustomEmpty => 'No custom themes yet.';

  @override
  String get settingsThemeCustomNote =>
      'Custom themes can be exported to and imported from JSON files.';

  @override
  String get settingsThemeCreate => 'New theme';

  @override
  String get settingsThemeImport => 'Import from file';

  @override
  String get settingsThemeEdit => 'Edit';

  @override
  String get settingsThemeExport => 'Export';

  @override
  String get settingsThemeDuplicate => 'Duplicate';

  @override
  String get settingsThemeDelete => 'Delete';

  @override
  String get settingsThemeDeleteConfirmTitle => 'Delete theme?';

  @override
  String settingsThemeDeleteConfirmBody(String name) {
    return '“$name” will be deleted. This action cannot be undone.';
  }

  @override
  String settingsThemeCopyName(String name) {
    return '$name (copy)';
  }

  @override
  String get settingsThemeEditorTitleNew => 'Create theme';

  @override
  String get settingsThemeEditorTitleEdit => 'Edit theme';

  @override
  String get settingsThemeEditorUntitled => 'New theme';

  @override
  String get settingsThemeEditorNameLabel => 'Theme name';

  @override
  String settingsThemeEditorId(String id) {
    return 'ID: $id';
  }

  @override
  String get settingsThemeEditorMainColorsTitle => 'Main colors';

  @override
  String get settingsThemeEditorMainColorsHint => 'Tap a color to edit';

  @override
  String get settingsThemeEditorDetailsOpen => 'Open advanced settings';

  @override
  String get settingsThemeEditorDetailsClose => 'Close advanced settings';

  @override
  String get settingsThemeEditorDetailsTitle => 'Detailed colors (28 tokens)';

  @override
  String get settingsThemeEditorSaveNote =>
      'Saving stores both the dark and light palettes.';

  @override
  String get settingsThemeEditorNameInvalid =>
      'Theme name must be 1–40 characters';

  @override
  String settingsThemeEditorPreviewTitle(String name, String mode) {
    return 'Live preview ($name · $mode)';
  }

  @override
  String get settingsThemeEditorPreviewRoomGeneral => 'General';

  @override
  String get settingsThemeEditorPreviewRoomRandom => 'Random';

  @override
  String get settingsThemeEditorPreviewRoomNotice => 'Announcements';

  @override
  String get settingsThemeEditorPreviewRoomVoice => 'Voice';

  @override
  String get settingsThemeEditorPreviewUser => 'User';

  @override
  String get settingsThemeEditorPreviewMessage =>
      'Hello, this is a sample message';

  @override
  String get settingsThemeEditorPreviewInput => 'Send a message';

  @override
  String get settingsThemeEditorPreviewButton => 'Send';

  @override
  String get settingsThemeTokenBackground => 'Background';

  @override
  String get settingsThemeTokenBase => 'Base';

  @override
  String get settingsThemeTokenCard => 'Card';

  @override
  String get settingsThemeTokenCardRaised => 'Card panel';

  @override
  String get settingsThemeTokenInput => 'Input';

  @override
  String get settingsThemeTokenHover => 'Hover';

  @override
  String get settingsThemeTokenBorder => 'Border';

  @override
  String get settingsThemeTokenBorderStrong => 'Strong border';

  @override
  String get settingsThemeTokenTextStrong => 'Strong text';

  @override
  String get settingsThemeTokenText => 'Text';

  @override
  String get settingsThemeTokenTextSoft => 'Soft text';

  @override
  String get settingsThemeTokenTextMuted => 'Muted text';

  @override
  String get settingsThemeTokenTextDim => 'Dim text';

  @override
  String get settingsThemeTokenAccent => 'Accent';

  @override
  String get settingsThemeTokenAccentBright => 'Bright accent';

  @override
  String get settingsThemeTokenAccentGradientEnd => 'Gradient end';

  @override
  String get settingsThemeTokenAccentText => 'Accent text';

  @override
  String get settingsThemeTokenAccentCode => 'Code text';

  @override
  String get settingsThemeTokenAccentSurface => 'Accent surface';

  @override
  String get settingsThemeTokenAccentSurfaceDeep => 'Accent surface (deep)';

  @override
  String get settingsThemeTokenOnAccent => 'Text on accent';

  @override
  String get settingsThemeTokenDanger => 'Danger';

  @override
  String get settingsThemeTokenDangerSurface => 'Danger surface';

  @override
  String get settingsThemeTokenWarning => 'Warning';

  @override
  String get settingsThemeTokenInfo => 'Info';

  @override
  String get settingsThemeTokenOnline => 'Online';

  @override
  String get settingsThemeTokenIdle => 'Idle';

  @override
  String get settingsThemeTokenShadow => 'Shadow';

  @override
  String get settingsThemeTokenGroupSurfaces => 'Surfaces';

  @override
  String get settingsThemeTokenGroupText => 'Text';

  @override
  String get settingsThemeTokenGroupAccent => 'Accent';

  @override
  String get settingsThemeTokenGroupStatus => 'Status';

  @override
  String get settingsThemeTokenGroupEffect => 'Effects';

  @override
  String settingsThemePickerTitle(String label) {
    return 'Choose $label';
  }

  @override
  String get settingsThemePickerPresets => 'Presets';

  @override
  String settingsThemePickerContrast(String ratio) {
    return 'Contrast: $ratio:1';
  }

  @override
  String get settingsThemeContrastTitle => 'Contrast';

  @override
  String get settingsThemeContrastBodyCard => 'Body / card';

  @override
  String get settingsThemeContrastAccentTextCard => 'Accent text / card';

  @override
  String get settingsThemeContrastAccentTextSurface =>
      'Accent text / accent surface';

  @override
  String get settingsThemeContrastOnAccent => 'Text on accent / bright accent';

  @override
  String get settingsThemeContrastGood => 'Good';

  @override
  String get settingsThemeContrastLow => 'Low';

  @override
  String settingsThemeContrastLowDetail(String ratio) {
    return 'Low contrast ($ratio:1)';
  }

  @override
  String get settingsThemeEditorExport => 'Export to file';

  @override
  String get settingsThemeEditorPreviewRoomLounge => 'Lounge';

  @override
  String get settingsThemeExportDialogTitle => 'Export theme';

  @override
  String settingsThemeExportSuccess(String fileName) {
    return 'Exported $fileName';
  }

  @override
  String settingsThemeExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get settingsThemeImportDialogTitle => 'Import theme file';

  @override
  String settingsThemeImportSuccess(String name) {
    return 'Imported “$name”';
  }

  @override
  String settingsThemeImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get settingsThemeErrorReadFailed => 'Could not read file';

  @override
  String get settingsThemeErrorInvalidJson => 'Could not parse as a JSON file';

  @override
  String get settingsThemeErrorSchema => 'Theme file schema does not match';

  @override
  String get settingsThemeErrorVersion => 'Unsupported theme file version';

  @override
  String get settingsThemeErrorMissingToken =>
      'Theme color settings are incomplete';

  @override
  String get settingsThemeErrorInvalidColor =>
      'Invalid color format (#RRGGBB or #AARRGGBB)';

  @override
  String get settingsThemeErrorInvalidName =>
      'Invalid theme name (1–40 characters)';

  @override
  String get settingsThemeErrorInvalidId => 'Invalid theme ID';

  @override
  String get settingsThemeErrorInvalidStructure =>
      'Invalid theme file structure';

  @override
  String get settingsThemeErrorWriteFailed => 'Could not write file';

  @override
  String get settingsThemeErrorSaveFailed => 'Could not save theme settings';

  @override
  String get settingsThemeEditorPreviewMessage2 =>
      'Your message will appear here';

  @override
  String get settingsCrashLogsTitle => 'Crash logs';

  @override
  String get settingsCrashLogsDescription =>
      'Saves diagnostic logs on the device when the app crashes. Sensitive information such as tokens is automatically masked.';

  @override
  String get settingsCrashLogsStatusDisabled => 'Disabled';

  @override
  String settingsCrashLogsStatusDisabledWithLogs(int count) {
    return 'Disabled (saved logs: $count)';
  }

  @override
  String get settingsCrashLogsStatusEnabledNoLogs => 'Enabled (no saved logs)';

  @override
  String settingsCrashLogsStatusEnabledWithLogs(int count) {
    return 'Enabled (saved logs: $count)';
  }

  @override
  String get settingsCrashLogsView => 'View logs';

  @override
  String get settingsCrashLogsOpenFolder => 'Open folder';

  @override
  String get settingsCrashLogsDeleteAll => 'Delete all';

  @override
  String get settingsCrashLogsDeleteAllConfirmTitle => 'Delete all crash logs?';

  @override
  String get settingsCrashLogsDeleteAllConfirmBody =>
      'All saved crash logs will be deleted. This action cannot be undone.';

  @override
  String get settingsCrashLogsDeleteAllConfirmAction => 'Delete';

  @override
  String get settingsCrashLogsDeletedAll => 'All crash logs deleted';

  @override
  String settingsCrashLogsDeleteAllFailed(String error) {
    return 'Could not delete crash logs: $error';
  }

  @override
  String settingsCrashLogsOpenFolderFailed(String error) {
    return 'Could not open folder: $error';
  }

  @override
  String get settingsCrashLogsOpenFolderUnavailable => 'Could not open folder';

  @override
  String get settingsCrashLogsSaveSettingsFailed =>
      'Could not save crash log settings';

  @override
  String get settingsCrashLogsPageTitle => 'Crash logs';

  @override
  String get settingsCrashLogsEmpty => 'No saved crash logs';

  @override
  String settingsCrashLogsLoadFailed(String error) {
    return 'Could not load crash logs: $error';
  }

  @override
  String get settingsCrashLogsRetry => 'Reload';

  @override
  String settingsCrashLogsReadFailed(String error) {
    return 'Could not open crash log: $error';
  }

  @override
  String get settingsCrashLogsCopy => 'Copy';

  @override
  String get settingsCrashLogsCopied => 'Crash log copied';

  @override
  String get settingsCrashLogsSave => 'Save to file';

  @override
  String get settingsCrashLogsExportDialogTitle => 'Save crash log';

  @override
  String settingsCrashLogsExported(String fileName) {
    return 'Saved $fileName';
  }

  @override
  String settingsCrashLogsExportFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get settingsCrashLogsDelete => 'Delete';

  @override
  String settingsCrashLogsDeleted(String fileName) {
    return 'Deleted $fileName';
  }

  @override
  String settingsCrashLogsDeleteFailed(String error) {
    return 'Could not delete: $error';
  }

  @override
  String get settingsCrashLogsPreviewPlaceholder =>
      'Select a log from the list';

  @override
  String get settingsCrashLogsLoading => 'Loading…';

  @override
  String get settingsCrashLogsDetailTitle => 'Log details';
}
