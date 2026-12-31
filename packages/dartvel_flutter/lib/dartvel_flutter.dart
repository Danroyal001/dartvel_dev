library dartvel_flutter;

import 'dart:async';
import 'dart:convert' show base64Decode, jsonDecode, jsonEncode, utf8;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dartvel_core/dartvel.dart';
// The offline queue, which signing out empties. The framework's own, and
// not re-exported to applications.
import 'package:dartvel_core/framework.dart' show DVOfflineSync, dvPurgeRenderedPages;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart'
    show
        OrdinalSortKey,
        Selectable,
        SelectedContent,
        SelectParagraphSelectionEvent,
        SelectionRegistrar,
        SelectWordSelectionEvent,
        SliverLayoutDimensions;
import 'package:flutter/services.dart'
    show Clipboard,
        ServicesBinding,
        StringCodec,
        SystemNavigator,
        ClipboardData,
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        TextInput;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import 'src/accessibility/browser_clicks.dart';
import 'src/i18n/interface_text_client.dart' show dvLoadInterfaceText;
export 'src/i18n/interface_text_client.dart' show dvLoadInterfaceText;
import 'src/seo/capture_hold.dart' show DVCaptureHold;
import 'src/seo/seo_card_view.dart' show DVSeoCardPage;
import 'src/accessibility/keyboard_scroll.dart';
import 'src/accessibility/reduced_motion.dart';
import 'src/accessibility/lazy_traversal.dart';
import 'src/accessibility/page_escape.dart';
import 'src/accessibility/accessibility_controls.dart';
import 'src/primitives/modifier_chain.dart';
import 'src/primitives/layout_diagnostics.dart';
import 'src/accessibility/selection_mirror.dart';
import 'src/accessibility/switch_control.dart';
import 'src/accessibility/tooltips.dart';
import 'src/ads/ads.dart' show DVAds;
import 'src/analytics/consent_ui.dart' show DVConsentBanner;
import 'src/auth/ask_for_code.dart';
import 'src/auth/sms_code_reader.dart' show DVSmsCodeAutofill;
import 'src/auth/auth_frame.dart';
import 'src/auth/qr_code.dart' show DVQrImage;
import 'src/auth/session_client.dart';
// conditional SEO implementation
import 'src/crashes/crashes.dart';
import 'src/default_theme.dart' show dvWithPageScrollbars;
import 'src/display/display_scale.dart'
    show DVDisplayScaling, DVScreenClass, dvCurrentScreenClass, dvCurrentUiScale, dvDisplayScaling;
import 'src/display_platform.dart'
    if (dart.library.js_interop) 'src/display_platform_web.dart'
    as display_platform;
import 'src/find/find_in_page.dart';
import 'src/find/find_platform_stub.dart'
    if (dart.library.js_interop) 'src/find/find_platform_web.dart'
    as find_platform;
import 'src/gestures/gestures.dart';
import 'src/kiosk/device_kiosk.dart';
import 'src/kiosk/kiosk.dart' show DVKioskEnforced;
import 'src/kiosk/kiosk_keys.dart';
import 'src/kiosk/session_clear.dart';
import 'src/lists/lazy_list_view.dart';
import 'src/primitives/choice.dart' show DVChoice;
import 'src/primitives/switch.dart' show DVSwitch;
import 'src/lists/lazy_lists.dart';
import 'src/lists/near_screen.dart';
import 'src/media/camera_view.dart';
import 'src/media/image_view.dart';
import 'src/media/media_box.dart';
import 'src/media/hosted_video_view.dart' show DVHostedVideoView;
import 'src/charts/chart.dart' show DVChart, DVChartView;
import 'src/media/picked_files.dart';
import 'src/media/web_media_mapping.dart' show DVWebCaptureStore;
import 'src/media/widget_recorder.dart';
import 'src/modules/module_shell.dart';
import 'src/motion/motion.dart';
import 'src/platform/accelerator.dart';
import 'src/platform/dialogs.dart';
import 'src/platform/display_availability.dart';
import 'src/platform/display_availability_web.dart'
    if (dart.library.io) 'src/platform/display_availability_io.dart' as display_availability;
import 'src/platform/drag_drop.dart';
import 'src/platform/drag_drop_widgets.dart';
import 'src/platform/file_associations.dart';
import 'src/platform/fonts.dart';
import 'src/platform/launch_at_login.dart';
import 'src/platform/network.dart';
import 'src/platform/device_apis.dart';
import 'src/platform/platform_host.dart';
import 'src/platform/printing.dart';
import 'src/platform/storage/device_storage.dart';
import 'src/platform/storage/device_storage_stub.dart'
    if (dart.library.io) 'src/platform/storage/device_storage_io.dart'
    if (dart.library.js_interop) 'src/platform/storage/device_storage_web.dart' as capture_platform;
// DV.Updates.applyPages installs page bundles, which are these types.
import 'src/progress/top_progress.dart';
import 'src/purchases/purchases_runtime.dart' show dvInstallPurchaseRuntime;
import 'src/calls/calls.dart' show DVCalls;
import 'src/pwa/install_prompt.dart';
import 'src/routing/capture_hook_stub.dart'
    if (dart.library.js_interop) 'src/routing/capture_hook_web.dart';
import 'src/routing/first_frame_gate.dart'
    show dvHoldWebFirstFrame, dvWatchWebFirstFrame;
import 'src/routing/link_menu.dart' show DVLinkMenuScope, dvLinkMenuItems;
import 'src/media/image_menu.dart' show DVPressedImageTarget, dvImageMenuItems;
import 'src/routing/mount.dart' show dvMountedLocation;
import 'src/routing/nav_link.dart'
    show DVLinkOpener, DVPressedLinkTarget, dvLeaveForOwningHost;
import 'src/routing/nav_link.dart' show DVNavLink;
import 'src/routing/page_mfa.dart' show DVPageMfa;
import 'src/routing/url_strategy.dart' show dvOpenUrl;
import 'src/scene3d/scene_viewport.dart';
import 'src/seo_platform_memory.dart'
    if (dart.library.js_interop) 'src/seo_platform_web.dart' as seo_platform;
import 'src/studio/page_document.dart';
import 'src/studio/studio_app_shortcuts.dart' show DVStudioAppShortcuts;
import 'src/studio/studio_host.dart' show DVPagePreviewScope;
import 'src/theme/theme_mode_frame.dart' show dvSetThemeMode, dvThemeMode, dvThemeModeListenable;
import 'src/widgets/browser_menu.dart';
import 'src/widgets/page_safe_box.dart' show DVPageSafeBox, dvMeasurePageOuterBox;
import 'src/widgets/page_scroll.dart' show DVPageScrollFrame;
import 'src/widgets/page_viewport.dart' show DVPageViewport, DVLayoutSlots;
import 'src/timers/timers.dart' show DVTimers;
import 'src/widgets/password_reveal.dart';
import 'src/widgets/form_spam_guard.dart';
import 'src/windowing/window.dart';

export 'package:dartvel_core/dartvel.dart'
    show
        // A typed route target, shared with the server.
        DVRouteTarget,
        // Why a fingerprint or face prompt ended without a pass, thrown by
        // DV.Platform.biometrics.authenticate().
        DVBiometricException,
        DVBiometricFailure,
        // Model queries and relationships: what a query returns and what an
        // application may name -- a reusable predicate is a function of
        // DVRow<Order>, a page is a DVPaginator<Order>.
        DVBelongsTo,
        DVBoolField,
        DVCursorError,
        DVCursorPage,
        DVDateField,
        DVEnumField,
        DVHasMany,
        DVInclude,
        DVNotFoundError,
        DVNullableBoolField,
        DVNullableDateField,
        DVNullableEnumField,
        DVNullableNumberField,
        DVNullableTextField,
        DVNumberField,
        DVOrder,
        DVPaginator,
        DVQuery,
        DVRelation,
        DVRelationList,
        DVRelationNotLoadedError,
        DVRow,
        DVSimplePage,
        DVTextField,
        DVWhere,
        // Validation: the rules a field or a function parameter carries, the
        // per-field errors, and what a refused call is heard as.
        DVErrorBag,
        DVModelRuleError,
        DVRule,
        DVRuleContext,
        DVRuleFailure,
        DVValidation,
        DVValidationException,
        DVValidationFailed,
        DVValidationMessages,
        DVValidationResult,
        // DV.FileStorage.signedRoute and the result of verifying one.
        DVSignedRouteFailure,
        DVSignedRouteResult,
        DVSignedRoutes,
        DVSigningKey,
        DVSigningKeys,
        // DV.log: one structured log stream, the same on every target.
        DVLog,
        DVLogConfig,
        DVLogLevel,
        DVLogRecord,
        // Platform Memory: DV.Memory and the arenas it creates.
        DVBool,
        DVDouble,
        DVInt,
        DVMemory,
        DVMemoryBacking,
        // 3D Scenes: the platform-independent runtime DVBox.scene drives --
        // documents, the graph, cameras, picking, assets, the renderer
        // adapter and its headless reference implementation.
        DV3DDegradation,
        DV3DSceneDocument,
        DV3DSceneFormatException,
        DVAabb,
        DVGltf,
        DVGltfFormatException,
        DVGltfSummary,
        DVMat4,
        DVModel3DFieldPolicy,
        DVModel3DProblem,
        DVModel3DProblemKind,
        DVModel3DRejected,
        DVModel3DValidation,
        DVQuat,
        // Routing: thrown by the generated router when no route order works.
        DVRouteOrderException,
        DVRay,
        DVScene3D,
        DVSceneAsset,
        DVSceneAssetChange,
        DVSceneAssetDecode,
        DVSceneAssetFailure,
        DVSceneAssetFetch,
        DVSceneAssetKind,
        DVSceneAssetLoader,
        DVSceneAssetPolicy,
        DVSceneAssetRefusal,
        DVSceneAssetSource,
        DVSceneAssetState,
        DVSceneAssetStatus,
        DVSceneCameraData,
        DVSceneDraw,
        DVSceneFake,
        DVSceneFrame,
        DVSceneGraph,
        DVSceneHandedness,
        DVSceneLight,
        DVSceneLightDraw,
        DVSceneLightType,
        DVSceneNodeData,
        DVSceneNodeKind,
        DVScenePick,
        DVScenePrimitive,
        DVScenePrimitiveShape,
        DVSceneRecordingRenderer,
        DVSceneRenderer,
        DVSceneResource,
        DVSceneRuntime,
        DVSceneUnits,
        DVSceneUpAxis,
        DVSceneView,
        DVTransform,
        DVVec3,
        // Anchors a scene can be placed on (the XR runtime itself is a paid package).
        DVAnchor,
        DVAnchorType,
        DVHand,
        DVPlane,
        DVSceneAnchorPlacement,
        DVMemoryConfig,
        DVMemoryDiagnostic,
        DVMemoryException,
        DVMemoryHeapBacking,
        DVMemoryHeapSegment,
        DVMemoryProfile,
        DVMemorySegmentStore,
        DVMemorySettings,
        DVMemoryTarget,
        DVMemoryUsage,
        DVPlatformMemory,
        DVSize,
        MemorySlice,
        Analytics,
        AnalyticsEvent,
        AnalyticsProvider,
        AnthropicDVAIAdapter,
        AuthException,
        AuthFailure,
        // What signing in through the generated backend throws and returns,
        // so an application importing only this library can catch it.
        DVBotRefusal,
        // A form refused by the spam check (dartvel.forms), and the ticket a
        // form is drawn with.
        DVFormRefused,
        DVFormTicket,
        DVBreachedPasswordRefusal,
        DVMfa,
        DVMfaRequired,
        DVSession,
        DVVelocityRefusal,
        AuthProvider,
        AuthState,
        AuthUser,
        BillingPlan,
        DVAIAdapter,
        DVAIAgentRequest,
        DVAIAgentResult,
        DVAIHttpRequest,
        DVAIHttpResponse,
        DVAIHttpSend,
        DVAIProviderException,
        DVAIReasoning,
        DVAIReasoningAtEffort,
        DVAIReasoningBudget,
        DVAIReasoningEffort,
        DVAIReasoningOff,
        DVAIToolDefinition,
        DVAIToolEntry,
        DVAIToolHandler,
        DVAIToolRegistry,
        DVAITranscript,
        DVAuthAuthorization,
        DVBilling,
        DVBillingCheckoutSession,
        DVBillingProvider,
        DVBillingConfig,
        DVBillingConfigException,
        DVBillingProviderSettings,
        DVBillingProviderName,
        DVBillingOrder,
        DVBillingOrderLine,
        DVBillingOrderCheckout,
        DVBillingOrderStatus,
        DVOneTimeCheckout,
        DVCronEntry,
        DVCronTarget,
        DVDatabase,
        DVDatabaseAdapter,
        // Storage-Neutral Records: what framework code persists through.
        DVAllFilter,
        DVAnyFilter,
        DVCompare,
        DVFieldFilter,
        DVFieldType,
        DVFilter,
        DVMemoryRecordEngine,
        DVNullFilter,
        DVRecordAdapter,
        DVRecordShape,
        DVSort,
        DVSqlRecordAdapter,
        dvStudioPagesShape,
        DVFileStorageAdapter,
        DVFileStorageException,
        DVFormControls,
        DVFormControlsFactory,
        DVHttpAIAdapter,
        DVJsonCodec,
        // Kiosk containment: what a policy denies, and the decision
        // behind hiding the pointer. An application observes these; the
        // host applies them.
        DVKioskCursor,
        dvKioskHidesCursor,
        dvKioskBlocksClipboard,
        dvKioskBlocksTextSelection,
        dvKioskLocksWindows,
        dvApplyKioskContainment,
        dvResetKioskContainment,
        dvRefuseIfClipboardBlocked,
        dvKioskAllowsExternalUrl,
        dvKioskRouteRedirect,
        DVKioskExternal,
        DVKioskClearable,
        DVKioskEnforcement,
        DVKioskExitRequest,
        DVKioskExitResult,
        DVKioskPolicy,
        DVKioskReset,
        DVKioskResetReason,
        DVKioskRuntime,
        DVKioskScope,
        DVKioskSignal,
        DVKioskState,
        DVKioskTarget,
        DVMemoryAppKeyStore,
        DVMemoryFileStorageAdapter,
        // DV.Platform.fileStorage: what it may reach, as dartvel.fileStorage declares it.
        DVDeviceFileAccess,
        DVFileStorageConfig,
        DVOAuth2Authorization,
        DVOAuth2Client,
        DVOAuth2Config,
        DVOAuth2Exception,
        DVOAuth2Tokens,
        // A "Sign in with ..." button links to DVExternalSignIn.startPath(id).
        DVExternalSignIn,
        DVPasswordHasher,
        dvSendAIHttpRequest,
        GeminiDVAIAdapter,
        LocalAuthProvider,
        LocalDVAIAdapter,
        MemoryDVDatabaseAdapter,
        OllamaDVAIAdapter,
        OpenAIDVAIAdapter,
        OpenRouterDVAIAdapter,
        S3FileStorageAdapter,
        SqliteDVDatabaseAdapter,
        // Lifecycle
        DVAppLifecycle,
        DVEntry,
        DVEntryKind,
        DVBoot,
        DVAppRoot,
        DVPageLifecycle,
        DVModuleLifecycle,
        DVRequestLifecycle,
        DVTransactionLifecycle,
        DVBuildLifecycle,
        DVLifecycleSignal,
        DVMutableLifecycleSignal,
        DVLifecycleRegistry,
        // Sitemap tuning, named in a generated router's per-route entries
        DVPageSitemap,
        // Link-preview cards, in a page's SeoProps and @DVPage(card:)
        DVSeoCard,
        DVSeoCardLayout,
        DVSeoCardScheme,
        DVSitemapChangeFrequency,
        // dartvel.hosts, the table a generated router installs with dvUseHosts
        DVHostEntry,
        DVHostMatch,
        DVHosts,
        // Modules
        DVModule,
        DVModuleRegistry,
        DVModuleSlot,
        DVModuleContribution,
        DVModuleHooks,
        DVModuleUpgrade,
        DVModuleSettings,
        DVModuleSetting,
        DVModuleSettingType,
        DVModuleDependencyException,
        DVModuleRequiredException,
        DVStartupFinding,
        DVStartupPhase,
        DVStartupProfile,
        DVUpdateChannel,
        DVUpdateHold,
        DVUpdateInfo,
        DVUpdateRollout,
        DVUnknownModuleException,
        // Transactions
        DVContext,
        DVContentAction,
        DVContentApproval,
        DVContentChangedAfterApproval,
        DVContentError,
        DVContentFrozen,
        DVContentInvalidTransition,
        DVContentOpenDraft,
        DVContentRefused,
        DVContentReport,
        DVContentReportKind,
        DVContentScheduleOutcome,
        DVContentScheduledAction,
        DVContentScheduledJob,
        DVContentServed,
        DVContentState,
        DVContentTransition,
        DVContentVersion,
        DVContentWorkflow,
        DVContextLifecycle,
        DVCompensationException,
        DVTransactionRunner,
        // DV.Events and the model observers behind Model.observe.
        DVAfterCommitEvent,
        DVEventFake,
        DVEventListener,
        DVEventSubscriber,
        DVEventSubscription,
        DVEvents,
        DVModelAfterHook,
        DVModelBeforeHook,
        DVModelGuardHook,
        DVModelObservation,
        DVModelVetoed,
        DVStopPropagation,
        // Model pages and static generation
        DVModelPageDataMode,
        DVPublicPathsResolver,
        DVModelPageRole,
        DVPresence,
        DVPresenceEvent,
        DVPresenceEventKind,
        DVPresenceMember,
        DVModelChange,
        DVModelChangeKind,
        DVModelWatch,
        DVAssetKind,
        DVOneTimeCode,
        DVAssetRef,
        DVAssetImage,
        DVAssetMedia,
        dvImageOf,
        dvMediaOf,
        DVImage,
        DVImageSource,
        DVImageVariants,
        // Media playback and capture: the player behind DVBox.video and
        // DVBox.audio, DV.Platform.media capture, and the backend contracts a
        // native binding implements, with the fakes a test drives them with.
        DVAudioFocus,
        DVAudioFocusBackend,
        DVCameraBackend,
        DVCameraCapabilities,
        DVCameraClosed,
        DVCameraController,
        DVCameraDevice,
        DVCameraDisconnected,
        DVCameraEnvironment,
        DVCameraEvent,
        DVCameraFailed,
        DVCameraLens,
        DVCameraOpened,
        DVCameraPhotoTaken,
        DVCameraRecordingStarted,
        DVCameraRecordingStopped,
        DVCameraState,
        DVCameraUnavailable,
        DVCaptionCue,
        DVCaptionTrack,
        DVCaptions,
        DVDiskMediaCache,
        DVFakeCameraBackend,
        DVFlashMode,
        DVMediaCache,
        DVMediaCommand,
        DVMediaPictureInPictureBackend,
        DVMediaPictureInPictureChanged,
        DVMediaPictureInPictureUnavailable,
        DVMediaSession,
        DVMediaVideoSize,
        DVNoNowPlayingBackend,
        DVNowPlaying,
        DVNowPlayingBackend,
        DVNowPlayingState,
        DVTransportAction,
        DVAudioFocusRefused,
        DVAudioFormat,
        DVBackgroundPlayback,
        DVCaptureBackend,
        DVCaptureBackendEvent,
        DVCaptureBusy,
        DVCaptureCapabilities,
        DVCaptureDeviceLost,
        DVCaptureFailed,
        DVCaptureFailure,
        DVCaptureFiles,
        DVCaptureInterrupted,
        DVCaptureInterruption,
        DVCaptureKind,
        DVVideoQuality,
        DVCapturePermissionRefused,
        DVCapturePermissionRevoked,
        DVCapturePermissions,
        DVCaptureRequest,
        DVCaptureSession,
        DVCaptureStarted,
        DVCaptureState,
        DVCaptureStopped,
        DVCaptureUnsupported,
        DVDrmAdapter,
        DVDrmProtection,
        DVDrmScheme,
        DVFakeAudioFocusBackend,
        DVFakeCaptureBackend,
        DVFakeCapturePermissions,
        DVFakeDrmAdapter,
        DVFakeMediaPlayerBackend,
        DVFakeMediaTimers,
        DVFile,
        DVForwardingMediaSignal,
        DVMediaBackendCapabilities,
        DVMediaBackendEvent,
        DVMediaBuffered,
        DVMediaBuffering,
        DVMediaCapture,
        DVMediaCompleted,
        DVMediaController,
        DVMediaDiagnosticSink,
        DVMediaDrmUnavailable,
        DVMediaEnvironment,
        DVMediaFailed,
        DVMediaPaused,
        DVMediaPlayerBackend,
        DVMediaPlaying,
        DVMediaPosition,
        DVMediaReady,
        DVMediaSeekCompleted,
        DVMediaSignal,
        DVMediaSource,
        DVMediaSourceKind,
        DVMediaStreaming,
        DVMediaStreamingUnsupported,
        DVMediaTimer,
        DVMediaTimers,
        DVMutableMediaSignal,
        DVPlaybackState,
        DVPrivateCaptureFiles,
        DVProcessAudioFocusBackend,
        DVRange,
        DVSystemMediaTimers,
        dvAudioFocus,
        dvLogMediaDiagnostic,
        DVJob,
        DVExportResult,
        DVExportDownloadException,
        dvContentDisposition,
        dvContentDispositionFileName,
        DVExportOptions,
        DVMiddleware,
        DVMiddlewareKey,
        DVMiddlewares,
        DVPluralCategory,
        dvPluralCategoriesFor,
        dvPluralCategory,
        dvLanguageOf,
        DVPolicy,
        DVPolicies,
        DVPolicyAction,
        // Studio's site: every route, compiled and stored, and what kind
        // of page each is.
        DVStudioPageKind,
        DVStudioSitePage,
        dvStudioSitePages,
        // Kept for source compatibility with older annotated inputs.
        // ignore: deprecated_member_use
        DVUseMiddleware,
        DVCache,
        DVCacheAdapter,
        DVCacheTag,
        DVCacheTarget,
        DVCacheView,
        DVDatabaseCacheAdapter,
        DVDistributedCacheAdapter,
        DVMemcachedCacheAdapter,
        DVMemoryCacheAdapter,
        DVRedisCacheAdapter,
        DVInMemorySearchProvider,
        DVImportResult,
        DVImportChunk,
        DVImportRowError,
        DVJsonBool,
        DVJsonList,
        DVJsonMap,
        DVJsonNull,
        DVJsonNumber,
        DVJsonObject,
        DVJsonString,
        DVJsonValue,
        DVInMemoryQueueAdapter,
        DVDatabaseQueueAdapter,
        DVJobPayloadCodec,
        DVJobPayloadCodecs,
        DVJobEnvelope,
        DVJobHandler,
        DVJobPayload,
        DVJobState,
        DVMailAddress,
        DVMailAttachment,
        DVMailMessage,
        DVMailPriority,
        DVMailProvider,
        DVMailProviderException,
        DVHttpMailProvider,
        // DV.Http: the types a page names to declare a host, answer it in a test
        // and catch what it throws. Not Response and Headers: package:http has
        // classes with the same names, and a page importing both would get an
        // ambiguous name. A response is read through inference.
        DVHttpRequest,
        DVHttpResponse,
        DVHttp,
        DVHttpHost,
        DVHttpHostConfig,
        DVHttpRetryPolicy,
        DVHttpBreakerPolicy,
        DVHttpCall,
        DVHttpFixture,
        DVHttpStub,
        DVHttpFake,
        DVHttpStreamSend,
        DVHttpStreamedResponse,
        DVHttpUndeclaredHostException,
        DVHttpCircuitOpenException,
        DVHttpTimeoutException,
        DVHttpNetworkBlockedException,
        DVHttpSend,
        DVAwsCredentials,
        DVAppKey,
        DVAppKeyCipher,
        DVAppKeyStore,
        // What a key store throws when the platform keyring cannot answer --
        // on a phone, instead of falling back to a file. Exported so an
        // application can catch that one case.
        DVAppKeyStoreUnavailable,
        DVFieldCipher,
        DVFieldDecryptionFailure,
        DVFieldEncryption,
        DVFieldEncryptionUnavailable,
        DVFieldKey,
        DVFieldKeyring,
        DVAwsSigV4,
        MailgunMailProvider,
        SesMailProvider,
        SmtpMailProvider,
        DVSmtpClient,
        DVSmtpConnection,
        DVSmtpConnect,
        DVSmtpException,
        PostmarkMailProvider,
        ResendMailProvider,
        SendGridMailProvider,
        dvSendHttpRequest,
        DVNotificationMail,
        DVMemoryMailProvider,
        DVMemoryNotificationProvider,
        DVNotificationChannel,
        DVNotificationMessage,
        DVNotificationProvider,
        DVNotificationProviderKind,
        DVPushProviderException,
        DVAccessTokenSupplier,
        FirebasePushProvider,
        TwilioSmsProvider,
        DVNotificationsService,
        // The routing side of DV.Notifications.send. Without these an
        // application can name channels but cannot say where the recipient is
        // reachable on any of them, which is the whole of the feature.
        DVNotificationRoutes,
        DVNotificationRouteResolver,
        DVNotificationPreferences,
        DVNotificationPreferenceResolver,
        DVQuietHours,
        DVNotificationOutcome,
        DVNotificationAttempt,
        DVNotificationDelivery,
        // Absent from this list until now, so an application importing
        // dartvel_flutter could not reach Apple push or the Web Push fallback
        // at all -- both documented, both built, both unreachable from the
        // package Flutter code actually imports.
        ApnsPushProvider,
        ApnsEnvironment,
        ApnsPushType,
        WebPushProvider,
        DVWebPushKeyPair,
        DVWebPushSubscription,
        dvMailPriorityHeaders,
        dvMailWireHeaders,
        // Device registration. A Flutter application is the one that has a
        // device to register, so leaving these out of the list left the
        // feature reachable only from a pure Dart server.
        PushNotifications,
        PushNotification,
        PushNotificationProvider,
        LocalPushNotificationProvider,
        DVPolicyCheck,
        DVQueueAdapter,
        DVQueues,
        // DV.Workers and what it hands a caller.
        DVCancellation,
        DVProgress,
        DVWorkerBuffer,
        DVWorkerCapability,
        DVWorkerFailure,
        DVWorkerFailureKind,
        DVWorkerLease,
        DVWorkerLendable,
        DVWorkerMechanism,
        DVWorkerOutcome,
        DVWorkerProfile,
        DVWorkerReporter,
        DVWorkerResult,
        DVWorkerTask,
        DVWorkerTasks,
        DVWorkers,
        DVReportResult,
        DVScheduledReport,
        DVSearchProvider,
        DVSearchProviderException,
        DVHttpSearchProvider,
        DVSearchFacetFilter,
        DVSqliteSearchProvider,
        MeilisearchProvider,
        OpenSearchProvider,
        AlgoliaSearchProvider,
        DVSearchDocument,
        DVSearchFacetMatcher,
        DVSearchResultPage,
        DVUnconfiguredSearchProvider,
        DVSecretNotFoundException,
        DVSecrets,
        DVSentNotification,
        DVShell,
        DVTenants,
        DVTenantIsolation,
        DVTenantSource,
        DVShellCommand,
        DVShellResult,
        DVShellResultFuture,
        DVTestHarness,
        DVLocalBillingProvider,
        DVUsageMeter,
        DVBillingCustomer,
        // The providers an application configures, and the types their
        // webhook path deals in. Without these the only reachable provider
        // was the local one, so anything real meant importing dartvel_core
        // alongside this package.
        DVStripeBillingProvider,
        DVPaddleBillingProvider,
        DVBillingWebhookReceiver,
        DVBillingWebhookResult,
        DVBillingError,
        DVBillingFetch,
        // A billing history, and the money on it. DVMoney is here because an
        // amount rendered without its currency is the mistake the type
        // exists to stop.
        DVInvoice,
        DVInvoiceStatus,
        DVMoney,
        Entitlement,
        // One-to-one audio calls, reached through DV.Calls. The backend seam
        // and its fake stay with the framework.
        DVCall,
        DVCallState,
        DVCallUnavailable,
        DVIceServer,
        // Store purchases and the ledger entitlements are read from, reached
        // through DV.Purchases. Every type its methods take or return is here,
        // or a route calling it names a type this library does not export.
        DVBillable,
        DVConservativeStorePolicy,
        DVAppleStorePolicy,
        DVDatabasePurchaseLedger,
        DVDigitalBillable,
        DVEntitlementSnapshot,
        DVEntitlementSnapshots,
        DVFakeStoreAdapter,
        DVMemoryPurchaseLedger,
        DVPhysicalBillable,
        DVPlayStorePolicy,
        DVPurchaseChange,
        DVPurchaseChannel,
        DVPurchaseGrant,
        DVPurchaseKind,
        DVPurchaseLedger,
        DVPurchaseProduct,
        DVPurchaseRefused,
        DVPurchaseResult,
        DVPurchaseRoute,
        DVPurchases,
        DVSignedStoreNotification,
        DVStore,
        DVStoreAdapter,
        DVStoreMoney,
        DVStoreNotification,
        DVStorePolicy,
        DVStorePriceSource,
        DVStorePrices,
        DVStoreRefusal,
        DVStoreTransaction,
        DVStoreUnavailable,
        // The device half: what DV.Purchases.buy, listings and restore take
        // and return, and the fake store a test buys through.
        DVStoreCatalogAware,
        DVStoreNothingToApply,
        DVStoreInvoice,
        DVStoreInvoiceIssuer,
        DVStoreOfferSignature,
        DVStoreOfferSigner,
        DVStoreOffer,
        DVStoreOfferKind,
        DVStoreListing,
        DVStorePurchaseRequest,
        DVStoreTransactionState,
        DVStoreDeviceTransaction,
        DVStorePurchaseOutcome,
        DVStorePurchased,
        DVStorePending,
        DVStoreCancelled,
        DVStoreFailed,
        DVStoreClient,
        DVPurchaseVerdict,
        DVPurchaseBackend,
        DVInProcessPurchaseBackend,
        DVHttpPurchaseBackend,
        DVPurchaseOutcome,
        DVPurchaseCompleted,
        DVPurchasePending,
        DVPurchaseCancelled,
        DVPurchaseRedirected,
        DVPurchaseFailed,
        DVPurchaseDevice,
        DVFakeStoreClient,
        DVFakeStoreResponse,
        LocalAnalyticsProvider,
        formControlsFactories,
        registerFormControlsFactory,
        // The model registries a DVForm reads: an application registers
        // through the generated client, and a test registers directly.
        // Where a home widget's data is left for the surface that draws it.
        // Application code publishes through DVHomeWidgets; this is here so
        // a test can hold the key the application writes against the key the
        // generated Swift and Java read.
        dvHomeWidgetDataKey,
        // What the application declares, which the generated runtime hands
        // to DVHomeWidgets so a publish can be checked against it. The type
        // has to be reachable from here or the call in the generated runtime
        // names a type this library does not export.
        DVHomeWidgetSpec,
        dvModelDeserializers,
        dvModelFactories,
        dvModelReadCarriers,
        dvModelSerializers,
        dvModelFormFields,
        dvModelWriteOnlyFields,
        // Documentation: the document `dartvel docs` writes and the app
        // draws. Reached from here because an application that hosts the
        // documentation under a mount of its own builds pages from it.
        DVDocsBlock,
        DVDocsCode,
        DVDocsColumn,
        DVDocsDocument,
        DVDocsFinding,
        DVDocsHeading,
        DVDocsList,
        DVDocsListItem,
        DVDocsPage,
        DVDocsParagraph,
        DVDocsRow,
        DVDocsSpan,
        DVDocsTable,
        DVDocsTarget,
        carryDVModelRead,
        registerDVModelDeserializer,
        registerDVModelReadCarrier,
        registerDVModelFactory,
        registerDVModelSerializer,
        registerDVModelFormFields,
        registerDVModelWriteOnlyFields,
        dvDocsNavigation,
        dvDocsPayloadFile;
export 'package:go_router/go_router.dart';

export 'src/accessibility/keyboard_scroll.dart';
export 'src/modules/module_slots.dart' hide dvCaptureModulesOff, dvModuleMarked, dvModuleOfTarget, dvModuleSemanticsIdentifier;
export 'src/media/picked_files.dart' show DVPickUnsupported;
export 'src/accessibility/selection_column.dart';
export 'src/accessibility/accessibility_controls.dart'
    hide dvAccessibleTheme, dvFloatingAccessibilityButton;
export 'src/accessibility/switch_control.dart';
export 'src/accessibility/tooltips.dart'
    show DVTooltipTarget, dvDeriveLabel;
export 'src/admin/cache_admin.dart';
export 'src/admin/data_table.dart';
export 'src/admin/model_admin.dart';
export 'src/admin/paged_models.dart';
export 'src/admin/outbox_admin.dart';
export 'src/admin/policy_admin.dart';
export 'src/admin/queue_admin.dart';
export 'src/admin/route_admin.dart';
export 'src/admin/route_info.dart';
export 'src/admin/telemetry_admin.dart';
export 'src/ai/web_mcp.dart' show DVWebMcp, DVWebMcpTool;
export 'src/ads/ad_slot.dart';
export 'src/ads/ads.dart';
export 'src/analytics/app_tracking_transparency.dart';
export 'src/analytics/consent_ui.dart';
export 'src/seo/capture_hold.dart' show DVCaptureHold;
export 'src/seo/seo_card_view.dart' show DVSeoCardBuilder, DVSeoCardContent, DVSeoCardView, DVHeadlineFit, dvFitHeadline;
export 'src/auth/ask_for_code.dart' hide dvOneTimeCodeHints;
export 'src/auth/auth_frame.dart';
export 'src/auth/qr_code.dart';
export 'src/auth/session_client.dart';
export 'src/auth/session_token_file_io.dart'
    if (dart.library.js_interop) 'src/auth/session_token_file_web.dart';
export 'src/crashes/crashes.dart';
export 'src/default_theme.dart';
export 'src/display/display_scale.dart'
    hide dvCurrentScreenClass, dvCurrentUiScale, dvDisplayScaling;
// The documentation site: the widgets that draw the document `dartvel docs`
// writes, so a project hosting its documentation under a mount of its own can
// reach them. The document itself is re-exported from dartvel_core below.
export 'src/docs/docs_app.dart';
export 'src/docs/docs_blocks.dart';
export 'src/docs/docs_source.dart';
export 'src/docs/docs_style.dart';
export 'src/driver/agent_driver.dart';
export 'src/flags/flag_signal.dart';
export 'src/gestures/gestures.dart' show DVGesture, dvSwipeVelocity;
export 'src/kiosk/device_kiosk.dart';
export 'src/kiosk/kiosk.dart';
export 'src/motion/motion.dart' show DVMotion, DVMotionSpec, dvDepthShadows;
export 'src/kiosk/kiosk_host.dart';
export 'src/kiosk/kiosk_keys.dart';
export 'src/kiosk/session_clear.dart';
export 'src/lifecycle/app_lifecycle_bridge.dart';
export 'src/logging/logging.dart';
export 'src/media/camera_view.dart' hide DVCameraView;
// The renderer behind DVBox.image is not a second image widget, so it is
// not exported; what the site build needs from it is.
export 'src/media/image_view.dart'
    show
        DVImageRender,
        DVImageView,
        dvImageServedPath,
        dvImageVariantProvider;
export 'src/media/media_box.dart' hide DVMediaView;
export 'src/media/stored_image.dart';
export 'src/media/video_frame.dart';
export 'src/charts/chart.dart' show DVChart, DVChartPoint;
export 'src/media/widget_recorder.dart' hide DVRecordedView;
export 'src/modules/module_shell.dart';
export 'src/modules/module_theme.dart';
export 'src/platform/accelerator.dart';
export 'src/platform/android/android_bindings.dart';
export 'src/platform/desktop_permissions.dart';
export 'src/platform/device_runtime.dart';
export 'src/platform/dialogs.dart';
export 'src/platform/display_availability.dart';
export 'src/platform/drag_drop.dart';
export 'src/platform/drag_drop_widgets.dart';
export 'src/platform/file_associations.dart';
export 'src/platform/file_bindings.dart';
export 'src/platform/fonts.dart';
export 'src/platform/incoming_file.dart';
export 'src/platform/ios/ios_bindings.dart';
export 'src/platform/launch_at_login.dart';
export 'src/platform/linux/linux_bindings.dart';
export 'src/platform/linux/gstreamer.dart';
export 'src/platform/macos/macos_bindings.dart';
// The application-facing half only. Reporting connectivity is the platform
// binding's job and lives in src/platform/network_source.dart, which is not
// exported: an application reads the signal rather than feeding it.
export 'src/platform/network.dart';
// Keep awake, orientation, brightness, the battery, review, calendar,
// compose and secure storage. DVScreenState and DVBatterySource are the
// platform's to feed, not the application's.
export 'src/platform/device_apis.dart'
    hide DVScreenState, DVBatterySource, dvKeepAwake, dvBrightness, dvSetBrightness, dvCalendarIcs, dvMailtoUri, dvSmsUri;
export 'src/platform/opened_files.dart' show DVOpenedFile;
export 'src/platform/platform_host.dart';
export 'src/platform/printing.dart';
export 'src/platform/raster.dart';
export 'src/platform/storage/device_storage.dart';
export 'src/platform/storage/preference_store.dart';
export 'src/primitives/modifier_chain.dart';
export 'src/primitives/choice.dart';
export 'src/primitives/switch.dart';
export 'src/platform/web/web_bindings.dart';
export 'src/platform/webcrypto_key_store_io.dart'
    if (dart.library.js_interop) 'src/platform/webcrypto_key_store_web.dart';
export 'src/platform/windows/windows_bindings.dart';
export 'src/progress/top_progress.dart' show DVTopProgress, DVTopProgressBar;
export 'src/calls/calls.dart' show DVCalls, DVCallWatch;
export 'src/purchases/purchases_runtime.dart'
    show DVPurchasesWatch, dvPurchaseChannel, dvInstallPurchaseRuntime;
export 'src/push/device_push.dart';
export 'src/pwa/install_prompt.dart';
export 'src/timers/clock.dart';
export 'src/timers/timer.dart' hide DVTimerTransitions;
export 'src/timers/timer_countdown.dart';
export 'src/timers/timer_delivery.dart';
export 'src/timers/timers.dart';
export 'src/routing/account_pages.dart';
export 'src/routing/client_hosts.dart';
export 'src/routing/config_routes.dart';
export 'src/routing/host_routers.dart';
export 'src/routing/mount.dart';
export 'src/routing/nav_link.dart';
export 'src/media/image_menu.dart' show DVImageSaver, DVPressedImageTarget;
export 'src/routing/page_errors.dart';
export 'src/routing/page_lifecycle.dart';
export 'src/routing/page_mfa.dart';
export 'src/routing/page_middleware.dart';
export 'src/routing/page_policy.dart';
export 'src/routing/route_prefetch.dart';
export 'src/routing/link_summary_preview.dart' show DVLinkSummaries, DVLinkSummaryPreview;
export 'src/routing/router.dart';
export 'src/routing/sitemap_page.dart' show DVSitemapPage, dvSitemapDate;
export 'src/routing/url_strategy.dart';
export 'src/run/application.dart' show DVAppParts, dvRunApplication, dvResetApplicationEntryForTest, dvLaunchArguments, dvSetLaunchArguments;
export 'src/scene3d/model_viewer.dart';
export 'src/scene3d/scene_nodes.dart';
export 'src/scene3d/scene_viewport.dart';
export 'src/studio/functions/function_editor.dart';
export 'src/studio/functions/function_section.dart'
    show dvFunctionStudioSections, dvWorkflowStudioSection;
export 'src/studio/functions/functions.dart';
export 'src/studio/functions/record_sequence.dart' show dvNextSequence;
export 'src/studio/page_document.dart';
export 'src/studio/studio_app_shortcuts.dart';
export 'src/studio/studio_components.dart';
export 'src/studio/studio_components_section.dart';
export 'src/studio/studio_content.dart';
export 'src/studio/studio_edit.dart';
export 'src/studio/studio_editor.dart';
export 'src/studio/studio_first_run.dart' show DVStudioFirstRunScreen;
export 'src/studio/studio_host.dart';
export 'src/studio/studio_mark.dart';
export 'src/studio/studio_activity.dart';
export 'src/studio/studio_modules.dart';
export 'src/studio/studio_platforms_section.dart';
export 'src/studio/studio_redirects.dart';
export 'src/studio/studio_translations_section.dart';
export 'src/studio/studio_repository_section.dart';
export 'src/studio/studio_routes.dart';
export 'src/studio/studio_screen.dart';
export 'src/studio/studio_server.dart';
export 'src/studio/studio_sign_in.dart'
    show DVStudioFrame, DVStudioSignInScreen, dvStudioSignInTarget;
export 'src/studio/studio_site_pages.dart';
export 'src/studio/studio_style.dart';
export 'src/table/table.dart';
export 'src/updates/shorebird_updates.dart'
    show DVShorebirdNative, DVShorebirdUpdates;
export 'src/widgets/browser_menu.dart' show DVBrowserMenu;
export 'src/widgets/context_menu.dart';
export 'src/widgets/form_spam_guard.dart' show DVFormSpamGuard, DVFormSpamProtection, dvFormChallengeName;
export 'src/widgets/described_paint.dart'
    show DVDescribedPainter, DVDescribedShape, DVGradientPainter, DVShape, DVGradientSpan, DVGradientText, DVRadialGradient;
export 'src/widgets/home_widgets.dart';
export 'src/widgets/page_scroll.dart' show DVPageScrollFrame;
export 'src/widgets/page_viewport.dart' show DVPageBody;
export 'src/widgets/shortcuts.dart';
export 'src/widgets/widget_span.dart' show DVWidgetSpan;
export 'src/windowing/app_launch.dart';
export 'src/windowing/browser_window.dart';
export 'src/windowing/display_pin.dart';
export 'src/windowing/displays.dart';
export 'src/windowing/performance.dart';
export 'src/windowing/shared_store.dart';
export 'src/windowing/tab_workspace.dart';
export 'src/windowing/window.dart';
export 'src/windowing/window_space_backend.dart';
export 'src/windowing/window_state.dart';

// ==========================================
// UI & Styling Primitives (NEW_SPEC.md)
// ==========================================

/// Draws the control that shows and hides an obscured value.
///
/// Given the state it is drawing for and a way to change it, so the same call
/// works for the button an application wants and for the one it replaces:
///
/// ```dart
/// visibilityToggle: .custom(
///   (BuildContext context, bool obscured, VoidCallback toggle) => TextButton(
///     onPressed: toggle,
///     child: Text(obscured ? 'Show it' : 'Hide it'),
///   ),
/// ),
/// ```
typedef DVVisibilityToggleBuilder = Widget Function(
  BuildContext context,
  bool obscured,
  VoidCallback toggle,
);

/// Whether an obscured value can be revealed, and by what.
///
/// On a field that hides what is typed into it -- a password, or a
/// `@DVModel.sensitiveField()` a form lets a person set -- the default is an
/// eye in the field. Typing a password twice is the ordinary way to get a
/// capital wrong, and a field that cannot be read back cannot be corrected
/// without losing everything already typed into it.
///
/// Nothing here draws on a field that is not obscured: `.eye` is a promise
/// about a password field, and a field showing its text has nothing to
/// reveal.
sealed class DVVisibilityToggle {
  const DVVisibilityToggle();

  /// An eye in the field, labelled with what pressing it will do.
  ///
  /// The default on `.input(obscureText: true)`.
  static const DVVisibilityToggle eye = DVEyeVisibilityToggle();

  /// No toggle: the value stays hidden for as long as the field is.
  static const DVVisibilityToggle none = DVNoneVisibilityToggle();

  /// Any control of the application's own, given the current state and a
  /// callback that flips it.
  static DVCustomVisibilityToggle custom(DVVisibilityToggleBuilder builder) =>
      DVCustomVisibilityToggle(builder);
}

/// What a text field holds, so the right keyboard opens and the right thing is
/// offered to fill it. See `DVModifier.input(kind: ...)`.
enum DVInputKind {
  /// Plain text.
  text(TextInputType.text, null),

  /// An email address: the keyboard with `@`, and the saved addresses.
  email(TextInputType.emailAddress, AutofillHints.email),

  /// A phone number: the dial pad, and the saved number.
  phone(TextInputType.phone, AutofillHints.telephoneNumber),

  /// Whole numbers: digits only.
  number(TextInputType.number, null),

  /// A price or a measure: digits and a decimal point.
  decimal(TextInputType.numberWithOptions(decimal: true), null),

  /// A web address.
  url(TextInputType.url, AutofillHints.url),

  /// The password an account already has. Hides what is typed.
  password(TextInputType.text, AutofillHints.password),

  /// A password being chosen: the phone offers to make and save one. Hides
  /// what is typed.
  newPassword(TextInputType.text, AutofillHints.newPassword),

  /// A person's name, each word capitalised.
  name(TextInputType.name, AutofillHints.name),

  /// A street address.
  streetAddress(TextInputType.streetAddress, AutofillHints.fullStreetAddress),

  /// The code a text message or an authenticator gave: digits, filled from the
  /// message when the phone can.
  oneTimeCode(TextInputType.number, AutofillHints.oneTimeCode),

  /// The code a text message brought: [oneTimeCode], and read from the
  /// message itself where the platform can -- WebOTP in Chrome and Edge on
  /// Android (in the server-rendered page too), the SMS User Consent API in
  /// the Android app -- then filled and gone on from as Enter would. iOS
  /// and Safari offer it from Messages above the keyboard. The server ends
  /// the text with `@<host> #<code>` when the message carries the code
  /// (`DVNotificationMessage.oneTimeCode`).
  smsCode(TextInputType.number, AutofillHints.oneTimeCode);

  const DVInputKind(this.keyboardType, this._autofillHint);

  /// The keyboard this kind opens.
  final TextInputType keyboardType;
  final String? _autofillHint;

  /// What the phone may offer to fill it with, null for a kind that has none.
  Iterable<String>? get autofillHints =>
      _autofillHint == null ? null : <String>[_autofillHint];

  /// Whether what is typed is hidden.
  bool get hidesText => this == password || this == newPassword;

  /// Names are capitalised by word; nothing else is.
  TextCapitalization get textCapitalization =>
      this == name ? TextCapitalization.words : TextCapitalization.none;
}

/// The default: an eye button inside the field, saying "Show password" until
/// the value is showing and "Hide password" after it.
final class DVEyeVisibilityToggle extends DVVisibilityToggle {
  const DVEyeVisibilityToggle();
}

/// Off: an obscured field with no way to reveal what was typed into it.
final class DVNoneVisibilityToggle extends DVVisibilityToggle {
  const DVNoneVisibilityToggle();
}

/// A control of the application's own, drawn in the field instead of the eye.
final class DVCustomVisibilityToggle extends DVVisibilityToggle {
  const DVCustomVisibilityToggle(this.builder);

  /// What is drawn, given whether the value is hidden and a way to show it.
  final DVVisibilityToggleBuilder builder;
}

/// The "not given" marker for a modifier option whose value may be null and
/// whose absence means something -- `input(error: null)` clears an error, and
/// `.copyWith()` without it leaves one alone.
const Object _unset = Object();

class DVModifier {
  /// What `.dropTarget(...)` was given.
  final DVDropTargetSpec? dropTargetValue;

  /// What `.draggable(...)` carries.
  final DVDragPayload? draggableValue;

  /// The application file and line that wrote `.dropTarget` or
  /// `.draggable`, kept in debug builds so a drop zone or a draggable with
  /// no name can be reported where it was drawn.
  final String? dragDropSite;

  /// Takes files, links or text dropped on this widget: from another
  /// application where the platform has drag and drop, and from a
  /// `.draggable(...)` inside this one everywhere.
  ///
  /// A drop zone is hoverable, so it says what it is like every control: the
  /// words inside it, or `.tooltip(...)`, which is also its screen reader
  /// label. One with neither is refused in a debug build.
  DVModifier dropTarget({
    required void Function(DVDropEvent event) onDrop,
    Set<DVDropType> types = const <DVDropType>{.files, .text, .urls},
    void Function(bool hovering)? onHover,
  }) => _copyWith(
    dropTargetValue: DVDropTargetSpec(onDrop: onDrop, types: types, onHover: onHover),
    dragDropSite: dvCallSite(),
  );

  /// Carries [payload] to a drop target in this application, or out to
  /// another one where the platform has a drag out. Named like
  /// [dropTarget]: words inside, or `.tooltip(...)`.
  DVModifier draggable(DVDragPayload payload) =>
      _copyWith(draggableValue: payload, dragDropSite: dvCallSite());

  final EdgeInsetsGeometry? paddingValue;
  final EdgeInsetsGeometry? marginValue;
  final BorderRadiusGeometry? borderRadius;

  /// A border drawn round the box.
  ///
  /// Without this there is no way to draw a rule under a header or a
  /// hairline round a card, so every one of those reaches for a raw
  /// Container and a BoxDecoration -- which is how an application ends up
  /// half Dartvel and half Flutter.
  final BoxBorder? borderValue;
  final Color? textColor;
  final double? fontSizeValue;
  final FontWeight? fontWeightValue;
  final double? letterSpacingValue;

  /// The typeface, by the family name a design names it by.
  final String? fontFamilyValue;

  /// How many lines the text may take, and what happens to the rest.
  ///
  /// A design says both: a card title is one line with an ellipsis, a
  /// description is three. Without a limit a long title pushes everything
  /// below it down the screen, which the design it came from never does.
  final int? maxLinesValue;
  final TextOverflow? overflowValue;

  /// An underline or a strike-through, or null for whatever the text
  /// already had.
  ///
  /// Null rather than TextDecoration.none, because naming none overrides an
  /// underline an enclosing theme asked for -- a decision this modifier was
  /// never given.
  final TextDecoration? decorationValue;

  /// Line height as a multiple of the font size, which is how Flutter reads
  /// it. A design says it in points; the multiple is what survives a change
  /// of size.
  final double? lineHeightValue;
  final Color? boxColor;

  /// A gradient behind the box, painted instead of [boxColor] where both are
  /// set. The one thing a hero band needs that a flat colour cannot give it.
  final Gradient? gradientValue;

  /// A maximum or minimum the box is laid out within.
  ///
  /// Distinct from [widthValue]: a max width lets the box be narrower on a
  /// phone, where a fixed width overflows. A reading column is a constraint,
  /// not a size, and writing it as a size is the single most common way a
  /// desktop layout breaks on mobile.
  final BoxConstraints? constraintsValue;

  /// How long a change to this box's decoration takes to arrive. Null means
  /// no animation at all, which is what almost every box wants.
  final Duration? animateDuration;
  final Curve animateCurve;

  final double? opacityValue;

  /// How far the box is turned, in degrees, clockwise.
  ///
  /// Degrees rather than radians, which is a deliberate difference from
  /// Transform.rotate: the number here is the number a designer reads in an
  /// inspector, the number Figma reports for a layer, the number stored in a
  /// page document and the number in the exported source. One unit
  /// everywhere somebody looks, converted once where the widget is built.
  /// The parameter is named for its unit so that somebody reaching for
  /// radians sees the difference before they run it.
  final double? rotateDegrees;

  /// How far the box is moved from where layout put it, in logical pixels:
  /// right and down are positive. Moved after layout, so the box keeps its
  /// size, the boxes around it keep their places, and taps land where it is
  /// drawn. A panel that waits off-screen sits there whole this way; pushed
  /// by a margin it is squeezed to nothing instead.
  final Offset? offsetValue;

  /// How far the box and its contents are blurred.
  ///
  /// A standard deviation, which is what ImageFilter.blur takes and
  /// what CSS's blur() takes -- and Figma's own CSS export writes the
  /// number from its Layer blur straight into blur(Npx), so the value
  /// a designer typed is the value here.
  final double? blurSigma;

  /// How far whatever is behind the box is blurred.
  ///
  /// Not the same picture as [blurSigma], which is why they are two
  /// methods: this leaves the box sharp and softens what shows
  /// through it, which is the whole of a frosted card. One blur()
  /// would have to guess which was meant, and the wrong guess reads
  /// as a bug in the renderer rather than a mistake in the chain.
  final double? backdropBlurSigma;

  /// Whether the box is centred within its parent.
  final bool centeredValue;

  /// Whether the box takes the room its [DVBox.list] or [DVBox.row] leaves:
  /// the height left in a list, the width left in a row. See [fill].
  final bool fillValue;

  /// Whether the box crops whatever is in it to its own bounds.
  ///
  /// Its own decision, and nothing to do with corners: a photograph
  /// cropped by a square frame is the commonest version of it, and
  /// Figma keeps the two apart too. A rounded box crops regardless,
  /// because a child squaring off the corners its parent rounded is
  /// never what anybody meant.
  final bool clipValue;

  /// Told whether the pointer is over the box.
  ///
  /// [hoverValue] restyles this box; revealing a sibling -- a label beside a
  /// rail indicator, a caption under a card -- needs the fact itself, so
  /// application code can put it in a signal and build from it.
  final ValueChanged<bool>? onHoverChangedCallback;

  /// Applied on top of this modifier while the pointer is over the box.
  ///
  /// A card that lifts under the pointer is the most common interaction on a
  /// page, and expressing it needed a StatefulWidget over MouseRegion in
  /// application code -- which is also where the reduced-motion check had to
  /// be remembered by hand.
  final DVModifier? hoverValue;

  /// Fade and rise into view the first time the box is scrolled to.
  final bool revealValue;

  /// A stagger, so a row of cards does not all arrive at once.
  final Duration revealDelay;

  /// What the motion modifiers asked for: [liftOnHover], [pressScale],
  /// [tilt], [parallax], [depth], [motion], [focusRing] and a reveal's order.
  final DVMotionSpec? motionValue;
  final double? widthValue;
  final double? heightValue;
  final AlignmentGeometry? alignmentValue;
  final List<BoxShadow>? shadows;
  final VoidCallback? onTapCallback;

  /// The second thing a control does, on a long press (see [onLongPress]).
  final VoidCallback? onLongPressCallback;

  /// What a held control does while it is held (see [onHold]): [onHoldStartCallback]
  /// when the press starts, [onHoldEndCallback] when it ends however it ends.
  final VoidCallback? onHoldStartCallback;
  final VoidCallback? onHoldEndCallback;

  /// Double tap, swipes and a custom gesture (see [onDoubleTap], [onSwipeUp], [onGesture]).
  final DVGestureSet? gestureSet;
  final DecorationImage? bgImage;

  /// A video behind the box's content, muted and looping.
  final DVMediaSource? bgVideo;
  final String? semanticLabelValue;

  /// What the control is, shown on hover, keyboard focus and long press, and
  /// the same words as its screen-reader name. See [DVTooltipTarget].
  final String? tooltipValue;

  /// The application file and line that wrote `.onTap`, kept in debug builds
  /// so a control with no name can be reported where it was drawn.
  final String? tapSite;

  /// The event a press of this control is counted as (`.track('book_whatsapp')`),
  /// instead of a click. See `dartvel.analytics.interactions`.
  final String? trackEventValue;

  /// Whether this control opted out of interaction analytics (`.untracked()`).
  final bool? untrackedValue;
  final String? semanticHintValue;
  final bool? semanticButtonValue;

  /// 1 to 6, matching HTML's six heading levels and every platform's
  /// accessibility notion of one.
  final int? semanticHeadingValue;

  /// A Dartvel role, namespaced, travelling as the node's identifier.
  final String? semanticRoleValue;

  /// The list this is a row of ([pageRow]), as the identifier of a node of
  /// its own around it.
  final String? pageRowValue;

  /// The list each child of this box is a row of ([pageRows]).
  final String? pageRowsValue;
  final Size? minimumTapTargetValue;
  final bool inputValue;
  final String? inputLabelValue;
  final String? inputHintValue;
  final String? inputHelperValue;
  final bool inputObscureText;

  /// What reveals an obscured value in this field. [DVVisibilityToggle.none]
  /// until `.input()` says otherwise, which is `.eye` on a password field.
  final DVVisibilityToggle inputVisibilityToggle;

  /// A field that takes more than one line: Enter is a newline in it, and
  /// never a submit.
  final bool inputMultiline;

  /// What the field holds, which picks its keyboard and autofill hints. Null
  /// is a field that names none, and is what it always was.
  final DVInputKind? inputKind;

  /// Called when Enter arrives in this field and the form has been asked to
  /// do something about it.
  final VoidCallback? inputSubmitted;

  /// What is wrong with what was typed here, shown under the field and read
  /// out with it.
  final String? inputErrorText;

  final ValueChanged<String>? inputChanged;

  const DVModifier({
    this.dropTargetValue,
    this.draggableValue,
    this.dragDropSite,
    this.paddingValue,
    this.marginValue,
    this.borderRadius,
    this.borderValue,
    this.textColor,
    this.fontSizeValue,
    this.fontWeightValue,
    this.letterSpacingValue,
    this.fontFamilyValue,
    this.lineHeightValue,
    this.maxLinesValue,
    this.overflowValue,
    this.decorationValue,
    this.boxColor,
    this.gradientValue,
    this.constraintsValue,
    this.animateDuration,
    this.animateCurve = Curves.easeOut,
    this.opacityValue,
    this.rotateDegrees,
    this.offsetValue,
    this.blurSigma,
    this.backdropBlurSigma,
    this.centeredValue = false,
    this.fillValue = false,
    this.clipValue = false,
    this.onHoverChangedCallback,
    this.hoverValue,
    this.revealValue = false,
    this.revealDelay = Duration.zero,
    this.motionValue,
    this.widthValue,
    this.heightValue,
    this.alignmentValue,
    this.shadows,
    this.onTapCallback,
    this.onLongPressCallback,
    this.onHoldStartCallback,
    this.onHoldEndCallback,
    this.gestureSet,
    this.bgImage,
    this.bgVideo,
    this.semanticLabelValue,
    this.tooltipValue,
    this.tapSite,
    this.trackEventValue,
    this.untrackedValue,
    this.semanticHintValue,
    this.semanticButtonValue,
    this.semanticHeadingValue,
    this.semanticRoleValue,
    this.pageRowValue,
    this.pageRowsValue,
    this.minimumTapTargetValue,
    this.inputValue = false,
    this.inputLabelValue,
    this.inputHintValue,
    this.inputHelperValue,
    this.inputObscureText = false,
    this.inputVisibilityToggle = DVVisibilityToggle.none,
    this.inputMultiline = false,
    this.inputKind,
    this.inputSubmitted,
    this.inputErrorText,
    this.inputChanged,
  });

  const DVModifier.fromStyle()
      : dropTargetValue = null,
        draggableValue = null,
        dragDropSite = null,
        paddingValue = null,
        marginValue = null,
        borderRadius = null,
        borderValue = null,
        textColor = null,
        fontSizeValue = null,
        fontWeightValue = null,
        letterSpacingValue = null,
        fontFamilyValue = null,
        lineHeightValue = null,
        maxLinesValue = null,
        overflowValue = null,
        decorationValue = null,
        boxColor = null,
        gradientValue = null,
        constraintsValue = null,
        animateDuration = null,
        animateCurve = Curves.easeOut,
        opacityValue = null,
        rotateDegrees = null,
        offsetValue = null,
        blurSigma = null,
        backdropBlurSigma = null,
        centeredValue = false,
        fillValue = false,
        clipValue = false,
        onHoverChangedCallback = null,
        hoverValue = null,
        revealValue = false,
        revealDelay = Duration.zero,
        motionValue = null,
        widthValue = null,
        heightValue = null,
        alignmentValue = null,
        shadows = null,
        onTapCallback = null,
        onLongPressCallback = null,
        onHoldStartCallback = null,
        onHoldEndCallback = null,
        gestureSet = null,
        bgImage = null,
        bgVideo = null,
        semanticLabelValue = null,
        tooltipValue = null,
        tapSite = null,
        trackEventValue = null,
        untrackedValue = null,
        semanticHintValue = null,
        semanticButtonValue = null,
        semanticHeadingValue = null,
        semanticRoleValue = null,
        pageRowValue = null,
        pageRowsValue = null,
        minimumTapTargetValue = null,
        inputValue = false,
        inputLabelValue = null,
        inputHintValue = null,
        inputHelperValue = null,
        inputObscureText = false,
        inputVisibilityToggle = DVVisibilityToggle.none,
        inputMultiline = false,
        inputKind = null,
        inputSubmitted = null,
        inputErrorText = null,
        inputChanged = null;

  DVModifier _copyWith({
    DVDropTargetSpec? dropTargetValue,
    DVDragPayload? draggableValue,
    String? dragDropSite,
    EdgeInsetsGeometry? paddingValue,
    EdgeInsetsGeometry? marginValue,
    BorderRadiusGeometry? borderRadius,
    BoxBorder? borderValue,
    Color? textColor,
    double? fontSizeValue,
    FontWeight? fontWeightValue,
    double? letterSpacingValue,
    String? fontFamilyValue,
    double? lineHeightValue,
    int? maxLinesValue,
    TextOverflow? overflowValue,
    TextDecoration? decorationValue,
    Color? boxColor,
    Gradient? gradientValue,
    BoxConstraints? constraintsValue,
    Duration? animateDuration,
    Curve? animateCurve,
    double? opacityValue,
    double? rotateDegrees,
    Offset? offsetValue,
    double? blurSigma,
    double? backdropBlurSigma,
    bool clearInteraction = false,
    bool? centeredValue,
    bool? fillValue,
    bool? clipValue,
    ValueChanged<bool>? onHoverChangedCallback,
    DVModifier? hoverValue,
    bool? revealValue,
    Duration? revealDelay,
    DVMotionSpec? motionValue,
    double? widthValue,
    double? heightValue,
    AlignmentGeometry? alignmentValue,
    List<BoxShadow>? shadows,
    VoidCallback? onTapCallback,
    VoidCallback? onLongPressCallback,
    VoidCallback? onHoldStartCallback,
    VoidCallback? onHoldEndCallback,
    DVGestureSet? gestureSet,
    DecorationImage? bgImage,
    DVMediaSource? bgVideo,
    String? semanticLabelValue,
    String? tooltipValue,
    String? tapSite,
    String? trackEventValue,
    bool? untrackedValue,
    String? semanticHintValue,
    bool? semanticButtonValue,
    int? semanticHeadingValue,
    String? semanticRoleValue,
    String? pageRowValue,
    String? pageRowsValue,
    Size? minimumTapTargetValue,
    bool? inputValue,
    String? inputLabelValue,
    String? inputHintValue,
    String? inputHelperValue,
    bool? inputObscureText,
    DVVisibilityToggle? inputVisibilityToggle,
    bool? inputMultiline,
    DVInputKind? inputKind,
    VoidCallback? inputSubmitted,
    Object? inputErrorText = _unset,
    ValueChanged<String>? inputChanged,
  }) {
    assert(
      _heightIsABox(
        heightValue ?? this.heightValue,
        fontSizeValue ?? this.fontSizeValue,
        fontWeightValue ?? this.fontWeightValue,
        letterSpacingValue ?? this.letterSpacingValue,
        fontFamilyValue ?? this.fontFamilyValue,
      ),
      'height(${heightValue ?? this.heightValue}) on a modifier that also '
      'styles text. height() is the box, in points, and no text fits in a box '
      'that is under three of them -- so this is a line height, and the '
      'method for that is lineHeight(). Written as a height it does not '
      'overflow and it does not warn: the box is exactly the size it was '
      'told to be, and the words are clipped away inside it.',
    );
    return DVModifier(
      dropTargetValue: dropTargetValue ?? this.dropTargetValue,
      draggableValue: draggableValue ?? this.draggableValue,
      dragDropSite: dragDropSite ?? this.dragDropSite,
      paddingValue: paddingValue ?? this.paddingValue,
      marginValue: marginValue ?? this.marginValue,
      borderRadius: borderRadius ?? this.borderRadius,
      borderValue: borderValue ?? this.borderValue,
      textColor: textColor ?? this.textColor,
      fontSizeValue: fontSizeValue ?? this.fontSizeValue,
      fontWeightValue: fontWeightValue ?? this.fontWeightValue,
      letterSpacingValue: letterSpacingValue ?? this.letterSpacingValue,
      fontFamilyValue: fontFamilyValue ?? this.fontFamilyValue,
      lineHeightValue: lineHeightValue ?? this.lineHeightValue,
      maxLinesValue: maxLinesValue ?? this.maxLinesValue,
      overflowValue: overflowValue ?? this.overflowValue,
      decorationValue: decorationValue ?? this.decorationValue,
      boxColor: boxColor ?? this.boxColor,
      gradientValue: gradientValue ?? this.gradientValue,
      constraintsValue: constraintsValue ?? this.constraintsValue,
      animateDuration: animateDuration ?? this.animateDuration,
      animateCurve: animateCurve ?? this.animateCurve,
      opacityValue: opacityValue ?? this.opacityValue,
      rotateDegrees: rotateDegrees ?? this.rotateDegrees,
      offsetValue: offsetValue ?? this.offsetValue,
      blurSigma: blurSigma ?? this.blurSigma,
      backdropBlurSigma: backdropBlurSigma ?? this.backdropBlurSigma,
      centeredValue: centeredValue ?? this.centeredValue,
      fillValue: fillValue ?? this.fillValue,
      clipValue: clipValue ?? this.clipValue,
      onHoverChangedCallback:
          onHoverChangedCallback ?? this.onHoverChangedCallback,
      hoverValue: hoverValue ?? this.hoverValue,
      revealValue: revealValue ?? this.revealValue,
      revealDelay: revealDelay ?? this.revealDelay,
      motionValue: motionValue ?? this.motionValue,
      widthValue: widthValue ?? this.widthValue,
      heightValue: heightValue ?? this.heightValue,
      alignmentValue: alignmentValue ?? this.alignmentValue,
      shadows: shadows ?? this.shadows,
      onTapCallback:
          clearInteraction ? null : (onTapCallback ?? this.onTapCallback),
      onLongPressCallback: clearInteraction ? null : (onLongPressCallback ?? this.onLongPressCallback),
      onHoldStartCallback: clearInteraction ? null : (onHoldStartCallback ?? this.onHoldStartCallback),
      onHoldEndCallback: clearInteraction ? null : (onHoldEndCallback ?? this.onHoldEndCallback),
      gestureSet: clearInteraction ? null : (gestureSet ?? this.gestureSet),
      bgImage: bgImage ?? this.bgImage,
      bgVideo: bgVideo ?? this.bgVideo,
      semanticLabelValue: clearInteraction
          ? null
          : (semanticLabelValue ?? this.semanticLabelValue),
      tooltipValue: clearInteraction
          ? null
          : (tooltipValue ?? this.tooltipValue),
      tapSite: clearInteraction ? null : (tapSite ?? this.tapSite),
      trackEventValue: clearInteraction ? null : (trackEventValue ?? this.trackEventValue),
      untrackedValue: clearInteraction ? null : (untrackedValue ?? this.untrackedValue),
      semanticHintValue: clearInteraction
          ? null
          : (semanticHintValue ?? this.semanticHintValue),
      semanticButtonValue: clearInteraction
          ? null
          : (semanticButtonValue ?? this.semanticButtonValue),
      semanticHeadingValue: clearInteraction
          ? null
          : (semanticHeadingValue ?? this.semanticHeadingValue),
      semanticRoleValue: clearInteraction
          ? null
          : (semanticRoleValue ?? this.semanticRoleValue),
      pageRowValue: clearInteraction ? null : (pageRowValue ?? this.pageRowValue),
      pageRowsValue: pageRowsValue ?? this.pageRowsValue,
      minimumTapTargetValue:
          minimumTapTargetValue ?? this.minimumTapTargetValue,
      inputValue: inputValue ?? this.inputValue,
      inputLabelValue: inputLabelValue ?? this.inputLabelValue,
      inputHintValue: inputHintValue ?? this.inputHintValue,
      inputHelperValue: inputHelperValue ?? this.inputHelperValue,
      inputObscureText: inputObscureText ?? this.inputObscureText,
      inputVisibilityToggle: inputVisibilityToggle ?? this.inputVisibilityToggle,
      inputMultiline: inputMultiline ?? this.inputMultiline,
      inputKind: inputKind ?? this.inputKind,
      inputSubmitted: inputSubmitted ?? this.inputSubmitted,
      inputErrorText: identical(inputErrorText, _unset)
          ? this.inputErrorText
          : inputErrorText as String?,
      inputChanged: inputChanged ?? this.inputChanged,
    );
  }

  DVModifier padding(double value) =>
      _copyWith(paddingValue: .all(value));

  /// Padding per axis.
  ///
  /// A page gutter is never uniform -- 56 across against 64 down is the whole
  /// shape of a section band -- and [padding] can only say one number, which
  /// is why every band on the site reached for a Container to say two.
  DVModifier paddingSymmetric({double horizontal = 0, double vertical = 0}) =>
      _copyWith(
        paddingValue: .symmetric(
          horizontal: horizontal,
          vertical: vertical,
        ),
      );

  /// Padding on named edges.
  DVModifier paddingOnly({
    double left = 0,
    double top = 0,
    double right = 0,
    double bottom = 0,
  }) =>
      _copyWith(
        paddingValue: .only(
          left: left,
          top: top,
          right: right,
          bottom: bottom,
        ),
      );

  DVModifier margin(double value) =>
      _copyWith(marginValue: .all(value));

  /// Outer spacing on named edges, replacing the complete margin.
  DVModifier marginOnly({
    double left = 0,
    double top = 0,
    double right = 0,
    double bottom = 0,
  }) => _copyWith(
    marginValue: .only(left: left, top: top, right: right, bottom: bottom),
  );

  DVModifier rounded(double value) =>
      _copyWith(borderRadius: .circular(value));

  /// Corners that are not all the same.
  ///
  /// A sheet rounded at the top and square at the bottom, a card rounded
  /// only where it shows: [rounded] can say one number and every design
  /// system has boxes that need four.
  DVModifier radius(BorderRadiusGeometry value) =>
      _copyWith(borderRadius: value);

  /// Draws [value] round the box.
  ///
  /// `Border.all`, `Border(bottom: ...)` and the rest of Flutter's borders all
  /// work; this is the one property a rule or a hairline needs and the only
  /// reason the site still reached for Container.
  DVModifier border(BoxBorder value) => _copyWith(borderValue: value);

  DVModifier color(Color value) => _copyWith(textColor: value);

  DVModifier fontSize(double value) => _copyWith(fontSizeValue: value);

  DVModifier fontWeight(FontWeight value) => _copyWith(fontWeightValue: value);

  DVModifier letterSpacing(double value) =>
      _copyWith(letterSpacingValue: value);

  /// The typeface, by family name.
  DVModifier fontFamily(String value) => _copyWith(fontFamilyValue: value);

  /// Line height as a multiple of the font size.
  ///
  /// Flutter's own unit, and the one that survives a change of size: a
  /// design says 24 on a 16 and means one and a half.
  DVModifier lineHeight(double value) => _copyWith(lineHeightValue: value);

  /// Whether a height on this modifier is plausibly a box rather than a line
  /// height that went to the wrong method.
  ///
  /// The test is not "is it small". A rule, a divider and a progress track
  /// are all a box one or two points tall and are all perfectly ordinary --
  /// and none of them chooses a font. It is the pair that is impossible: a
  /// modifier that sets a typeface, a size, a weight or a letter spacing, and
  /// then asks for a box too short to put a single line of it in.
  static bool _heightIsABox(
    double? height,
    double? fontSize,
    FontWeight? fontWeight,
    double? letterSpacing,
    String? fontFamily,
  ) {
    if (height == null || height >= 3) return true;
    return fontSize == null &&
        fontWeight == null &&
        letterSpacing == null &&
        fontFamily == null;
  }

  /// The most lines the text may take.
  ///
  /// The ellipsis comes with it unless [overflow] says otherwise: a limit
  /// that clips mid-word looks like a rendering fault, and a design that
  /// sets one means the ellipsis.
  DVModifier maxLines(int value) => _copyWith(maxLinesValue: value);

  /// What happens to text past the limit.
  DVModifier overflow(TextOverflow value) => _copyWith(overflowValue: value);

  /// Underlines the text, strikes it through, or both.
  ///
  /// Flutter's own type rather than underline() and strikethrough(),
  /// matching overflow(TextOverflow) beside it: a price that is struck
  /// through and a link that is underlined are one design away from a label
  /// that is both, and TextDecoration.combine says so where two flags
  /// cannot.
  DVModifier decoration(TextDecoration value) =>
      _copyWith(decorationValue: value);

  DVModifier backgroundColor(Color value) => _copyWith(boxColor: value);

  DVModifier width(double value) => _copyWith(widthValue: value);

  /// The widest this box may be laid out, not the width it takes.
  ///
  /// The distinction is the difference between a reading column and an
  /// overflow: `width(1040)` on a 390pt phone paints 650pt off the side of
  /// the screen, `maxWidth(1040)` lays out at 390. Prefer this for anything
  /// whose size follows the window.
  DVModifier maxWidth(double value) => _constrain(maxWidth: value);
  DVModifier minWidth(double value) => _constrain(minWidth: value);
  DVModifier maxHeight(double value) => _constrain(maxHeight: value);
  DVModifier minHeight(double value) => _constrain(minHeight: value);

  /// Merges one bound into whatever bounds are already set, so the four
  /// methods above chain instead of overwriting each other.
  DVModifier _constrain({
    double? minWidth,
    double? maxWidth,
    double? minHeight,
    double? maxHeight,
  }) {
    final BoxConstraints current =
        constraintsValue ?? const BoxConstraints();
    return _copyWith(
      constraintsValue: BoxConstraints(
        minWidth: minWidth ?? current.minWidth,
        maxWidth: maxWidth ?? current.maxWidth,
        minHeight: minHeight ?? current.minHeight,
        maxHeight: maxHeight ?? current.maxHeight,
      ),
    );
  }

  /// Paints [value] behind the box.
  DVModifier gradient(Gradient value) => _copyWith(gradientValue: value);

  /// Fades the whole box, children included.
  /// Whether this modifier says anything about the box round a widget.
  ///
  /// DVText draws text and drew only text: a modifier carrying padding, a
  /// background, a corner radius or a border reached it and did nothing, on a
  /// build that succeeded. This framework did it to itself in two places --
  /// the studio's Close button and a tab label, both asking for padding round
  /// a tap target and getting the glyphs -- which is the same shape as the
  /// bug the semantic fields had on that widget before they were read.
  ///
  /// Enumerated rather than inferred, and the list is every field DVBox's own
  /// decoration reads that DVText does not apply itself. A box property added
  /// there and not added here goes back to being silently dropped on text.
  ///
  /// A hover state is deliberately not in the list. The box would apply the
  /// hovered modifier's padding and colour and not its type, because the text
  /// was drawn before the pointer arrived -- a link that changes colour on
  /// hover would change everything about itself except the colour. Making it
  /// work means rebuilding the text under the pointer, which is a change to
  /// the most-used widget here for something nothing in this repository asks
  /// for yet. Left whole rather than half-done.
  bool get hasBoxStyling =>
      dropTargetValue != null ||
      draggableValue != null ||
      paddingValue != null ||
      marginValue != null ||
      boxColor != null ||
      gradientValue != null ||
      borderRadius != null ||
      borderValue != null ||
      shadows != null ||
      bgImage != null ||
      bgVideo != null ||
      widthValue != null ||
      heightValue != null ||
      alignmentValue != null ||
      constraintsValue != null ||
      animateDuration != null ||
      opacityValue != null ||
      rotateDegrees != null ||
      offsetValue != null ||
      blurSigma != null ||
      backdropBlurSigma != null ||
      minimumTapTargetValue != null ||
      revealValue ||
      clipValue ||
      centeredValue ||
      fillValue;

  /// Crops whatever is in the box to the box.
  ///
  /// See [clipValue]. A rounded box already crops; this is for the
  /// square frame that also does.
  DVModifier clipContent() => _copyWith(clipValue: true);

  DVModifier opacity(double value) => _copyWith(opacityValue: value);

  /// Blurs the box and everything in it by [sigma].
  ///
  /// See [blurSigma] for why the unit is a standard deviation.
  DVModifier blur(double sigma) => _copyWith(blurSigma: sigma);

  /// Blurs whatever shows through the box, leaving the box sharp.
  ///
  /// Bounded by the box, because an unclipped backdrop filter blurs
  /// the whole screen behind it -- the page goes soft and nothing
  /// points at the card that asked for it.
  DVModifier backdropBlur(double sigma) =>
      _copyWith(backdropBlurSigma: sigma);

  /// Turns the box by [degrees], clockwise.
  ///
  /// Degrees, not radians -- see [rotateDegrees]. `rotate(45)` is a
  /// forty-five degree tilt, and `rotate(math.pi / 4)` is very nearly
  /// nothing.
  DVModifier rotate(double degrees) => _copyWith(rotateDegrees: degrees);

  /// Moves the box [dx] right and [dy] down, in logical pixels, without
  /// changing its size or anything around it -- see [offsetValue]. With
  /// [animate], a change of offset slides there.
  DVModifier offset(double dx, double dy) =>
      _copyWith(offsetValue: Offset(dx, dy));

  /// Centres the box within its parent.
  ///
  /// Different from [align], which places the child inside the box. A
  /// 400-wide reading column in a full-width tinted band needs this one; with
  /// [align] it stays pinned to the left of the band.
  DVModifier centered() => _copyWith(centeredValue: true);

  /// Takes the room the other children of its [DVBox.list] or [DVBox.row]
  /// leave: a header over a list that scrolls is the header at the height
  /// its contents need and the list with `fill()`, with nothing fixed that a
  /// larger font would overflow. Only for a direct child of a list or row
  /// whose own size is bounded; two filling children share the room.
  DVModifier fill() => _copyWith(fillValue: true);

  /// Animates changes to this box's decoration and geometry over [duration].
  ///
  /// A card whose border takes the accent on hover snaps without this, which
  /// reads as a glitch rather than a response. Honours the reader's
  /// reduced-motion setting: when that is on the box simply takes its new
  /// appearance, because an animation the reader asked not to see is not a
  /// nicety to keep.
  DVModifier animate(
    Duration duration, {
    Curve curve = Curves.easeOut,
  }) =>
      _copyWith(animateDuration: duration, animateCurve: curve);

  /// What this box looks like while the pointer is over it.
  ///
  /// [whenHovered] is layered on top rather than replacing: a hover state that
  /// says only "blue border" keeps the padding and radius the base modifier
  /// set. Pair it with [animate] so the change arrives rather than snaps.
  DVModifier hover(DVModifier whenHovered) =>
      _copyWith(hoverValue: whenHovered);

  /// Calls [onChanged] when the pointer enters or leaves the box.
  ///
  /// For anything hover has to change that is not this box's own appearance.
  /// Put the value in a `context.signal` and the sibling rebuilds from it.
  DVModifier onHoverChanged(ValueChanged<bool> onChanged) =>
      _copyWith(onHoverChangedCallback: onChanged);

  /// Fades and rises into view the first time the box is scrolled to.
  ///
  /// Honours reduced motion, where the box is simply present from the first
  /// frame -- and it fails open: if the box never gets a position this can
  /// read, it appears anyway. Content that a decoration can hide permanently
  /// is a worse bug than no decoration.
  ///
  /// A box already on the first screen is never hidden: on the web the
  /// server-rendered document is what the reader is looking at when Flutter
  /// takes over, and fading it out and back in would flash it. [order]
  /// staggers a row of siblings: the n-th waits n steps of `DVMotion`'s
  /// `revealStep` (70 ms by default) on top of [delay].
  DVModifier revealOnScroll({Duration delay = Duration.zero, int order = 0}) =>
      _copyWith(
        revealValue: true,
        revealDelay: delay,
        motionValue: (motionValue ?? const DVMotionSpec())
            .merge(DVMotionSpec(revealOrder: order)),
      );

  /// The place in a staggered row given to [revealOnScroll].
  int get revealOrder => motionValue?.revealOrder ?? 0;

  DVModifier _motion(DVMotionSpec spec) => _copyWith(
        motionValue: (motionValue ?? const DVMotionSpec()).merge(spec),
      );

  /// Rises [distance] logical pixels (the app's `hoverLift`, 3 by default)
  /// and casts a deeper shadow while the mouse is over the box.
  ///
  /// Transform only: the box keeps its place in the layout, so nothing
  /// around it moves. A finger never lifts it -- touch has no hover -- and
  /// reduced motion keeps it still (the deeper shadow stays, as feedback).
  DVModifier liftOnHover([double? distance]) =>
      _motion(DVMotionSpec(lift: true, liftDistance: distance));

  /// Gives a little under a press: scales to [scale] (the app's
  /// `pressScale`, 0.98 by default) while a pointer is down, and springs
  /// back. The tap itself is untouched, and so is keyboard activation.
  DVModifier pressScale([double? scale]) =>
      _motion(DVMotionSpec(press: true, pressScaleValue: scale));

  /// The card and link preset: [liftOnHover] and [pressScale] together.
  DVModifier interactive() =>
      _motion(const DVMotionSpec(lift: true, press: true));

  /// Turns toward the mouse in 3D, up to [maxDegrees] at the corners (the
  /// app's `tiltDegrees`, 4 by default), for hero media and feature cards.
  ///
  /// Mouse only, so a phone never tilts, and still under reduced motion.
  /// Layers inside marked with [parallax] drift with the pointer as well,
  /// which is what gives the tilt its depth.
  DVModifier tilt({double? maxDegrees}) =>
      _motion(DVMotionSpec(tilt: true, tiltDegrees: maxDegrees));

  /// Drifts up to [depth] logical pixels with the pointer while the nearest
  /// [tilt]ed box around it is under the mouse. A larger depth reads as
  /// nearer; a negative one drifts against the pointer, further back.
  DVModifier parallax(double depth) =>
      _motion(DVMotionSpec(parallaxDepth: depth));

  /// A soft, layered shadow for depth [level], 0 (flat) to 5 (floating), so
  /// surfaces share one depth scale instead of hand-picked shadows. With
  /// [liftOnHover], the hover deepens it by one level.
  DVModifier depth(int level) => _copyWith(
        shadows: dvDepthShadows(level),
        motionValue: (motionValue ?? const DVMotionSpec())
            .merge(DVMotionSpec(depthLevel: level)),
      );

  /// [settings] for this box and everything inside it: a page that wants
  /// stiller motion, or none (`DVMotion(enabled: false)`), says so on its
  /// root box. The app's own settings come from `dartvel.motion`.
  DVModifier motion(DVMotion settings) =>
      _motion(DVMotionSpec(scope: settings));

  /// The ring keyboard focus draws round this control, in [color]. The
  /// app-wide colour is `DVMotion.focusRingColor` (`dartvel.motion.focusRingColor`).
  DVModifier focusRing(Color color) =>
      _motion(DVMotionSpec(focusRingColor: color));

  /// This modifier with [other]'s set fields layered over it.
  ///
  /// Every field is nullable and every setter is a copyWith, so "set" means
  /// non-null. A field [other] never mentions keeps this one's value.
  DVModifier merge(DVModifier other) => DVModifier(
        dropTargetValue: other.dropTargetValue ?? dropTargetValue,
        draggableValue: other.draggableValue ?? draggableValue,
        dragDropSite: other.dragDropSite ?? dragDropSite,
        paddingValue: other.paddingValue ?? paddingValue,
        marginValue: other.marginValue ?? marginValue,
        borderRadius: other.borderRadius ?? borderRadius,
        borderValue: other.borderValue ?? borderValue,
        textColor: other.textColor ?? textColor,
        fontSizeValue: other.fontSizeValue ?? fontSizeValue,
        fontWeightValue: other.fontWeightValue ?? fontWeightValue,
        letterSpacingValue: other.letterSpacingValue ?? letterSpacingValue,
        fontFamilyValue: other.fontFamilyValue ?? fontFamilyValue,
        lineHeightValue: other.lineHeightValue ?? lineHeightValue,
        maxLinesValue: other.maxLinesValue ?? maxLinesValue,
        overflowValue: other.overflowValue ?? overflowValue,
        decorationValue: other.decorationValue ?? decorationValue,
        boxColor: other.boxColor ?? boxColor,
        gradientValue: other.gradientValue ?? gradientValue,
        constraintsValue: other.constraintsValue ?? constraintsValue,
        animateDuration: other.animateDuration ?? animateDuration,
        animateCurve: other.animateDuration != null
            ? other.animateCurve
            : animateCurve,
        opacityValue: other.opacityValue ?? opacityValue,
        rotateDegrees: other.rotateDegrees ?? rotateDegrees,
        offsetValue: other.offsetValue ?? offsetValue,
        blurSigma: other.blurSigma ?? blurSigma,
        backdropBlurSigma:
            other.backdropBlurSigma ?? backdropBlurSigma,
        centeredValue: other.centeredValue || centeredValue,
        fillValue: other.fillValue || fillValue,
        clipValue: other.clipValue || clipValue,
        onHoverChangedCallback:
            other.onHoverChangedCallback ?? onHoverChangedCallback,
        // Not carried over: a hover state describing its own hover state, or
        // re-revealing on every pointer move, is never what was meant.
        widthValue: other.widthValue ?? widthValue,
        heightValue: other.heightValue ?? heightValue,
        alignmentValue: other.alignmentValue ?? alignmentValue,
        shadows: other.shadows ?? shadows,
        onTapCallback: other.onTapCallback ?? onTapCallback,
        onLongPressCallback: other.onLongPressCallback ?? onLongPressCallback,
        onHoldStartCallback: other.onHoldStartCallback ?? onHoldStartCallback,
        onHoldEndCallback: other.onHoldEndCallback ?? onHoldEndCallback,
        gestureSet: gestureSet == null ? other.gestureSet : gestureSet!.merge(other.gestureSet),
        bgImage: other.bgImage ?? bgImage,
        semanticLabelValue: other.semanticLabelValue ?? semanticLabelValue,
        tooltipValue: other.tooltipValue ?? tooltipValue,
        tapSite: other.tapSite ?? tapSite,
        trackEventValue: other.trackEventValue ?? trackEventValue,
        untrackedValue: other.untrackedValue ?? untrackedValue,
        semanticHintValue: other.semanticHintValue ?? semanticHintValue,
        semanticButtonValue: other.semanticButtonValue ?? semanticButtonValue,
        semanticHeadingValue:
            other.semanticHeadingValue ?? semanticHeadingValue,
        semanticRoleValue: other.semanticRoleValue ?? semanticRoleValue,
        pageRowValue: other.pageRowValue ?? pageRowValue,
        pageRowsValue: other.pageRowsValue ?? pageRowsValue,
        minimumTapTargetValue:
            other.minimumTapTargetValue ?? minimumTapTargetValue,
        inputValue: other.inputValue || inputValue,
        inputLabelValue: other.inputLabelValue ?? inputLabelValue,
        inputHintValue: other.inputHintValue ?? inputHintValue,
        inputHelperValue: other.inputHelperValue ?? inputHelperValue,
        inputObscureText: other.inputObscureText || inputObscureText,
        inputKind: other.inputKind ?? inputKind,
        inputChanged: other.inputChanged ?? inputChanged,
        motionValue: motionValue == null
            ? other.motionValue
            : motionValue!.merge(other.motionValue),
      );

  /// The box's height in points.
  ///
  /// Not the line height. `lineHeight()` is the multiple of the font size
  /// that spaces lines apart, and the two are a keystroke apart: the site
  /// wrote `height(1.06)` on its own h1 and laid a 54 point headline into a
  /// box one point tall, which clips in silence.
  DVModifier height(double value) => _copyWith(heightValue: value);

  DVModifier align(AlignmentGeometry value) => _copyWith(alignmentValue: value);

  DVModifier shadow(List<BoxShadow> shadows) => _copyWith(shadows: shadows);

  DVModifier card() => _copyWith(
        boxColor: boxColor ?? Colors.white,
        paddingValue: paddingValue ?? const EdgeInsets.all(16),
        borderRadius: borderRadius ?? BorderRadius.circular(8),
      );

  /// Makes the box or text a control. The control must be named: by the words
  /// inside it, or by [tooltip] / [semanticLabel]. An icon with neither is an
  /// error naming the line that wrote this call.
  DVModifier onTap(VoidCallback callback) =>
      _copyWith(onTapCallback: callback, tapSite: dvCallSite());

  /// Same as [onTap].
  DVModifier onPressed(VoidCallback callback) =>
      _copyWith(onTapCallback: callback, tapSite: dvCallSite());

  /// Counts a press of this control as the event [name] -- `book_whatsapp`,
  /// `subscribe` -- in `dartvel.analytics.interactions` and in Google
  /// Analytics, instead of as a plain click. Lower-case letters, digits and
  /// underscores, starting with a letter. Counted only with the visitor's
  /// consent, like every interaction.
  DVModifier track(String name) {
    if (DVInteractionPrivacy.eventName(name) == null) {
      throw ArgumentError.value(name, 'name',
          'is not an event name: lower-case letters, digits and underscores, '
          'starting with a letter, at most 40 long');
    }
    return _copyWith(trackEventValue: name);
  }

  /// Leaves this control out of interaction analytics: its presses are never
  /// counted, whatever the application and the page say.
  DVModifier untracked() => _copyWith(untrackedValue: true);

  /// The second thing a control does, on a long press: an app icon that opens
  /// on tap and offers pin, info and uninstall on a long press. A screen
  /// reader is offered it as a second action. The long press is the
  /// action's, so the tooltip shows on hover and keyboard focus only. Goes
  /// with [onTap], which names the control and makes it reachable.
  DVModifier onLongPress(VoidCallback callback) => _copyWith(onLongPressCallback: callback);

  /// Makes the box a control that works for as long as it is held: [onStart]
  /// when the press begins, [onEnd] when it ends -- lifted, dragged off,
  /// cancelled, the key released, the focus moving on, or the control leaving
  /// the screen with the press still down, so what it started never runs on.
  /// A camera pad that pans while it is pressed, a push-to-talk button.
  ///
  /// Named and reached like [onTap] (the same refusal for a nameless icon): Tab
  /// reaches it, Space and Enter hold it (key repeat is not a second press),
  /// and a screen reader, which cannot hold, is given a short pulse -- [onStart],
  /// then [onEnd] about a third of a second later. Replaces [onTap] on the same box.
  DVModifier onHold({required VoidCallback onStart, required VoidCallback onEnd}) =>
      _copyWith(onHoldStartCallback: onStart, onHoldEndCallback: onEnd, tapSite: dvCallSite());

  DVModifier _gesture(DVGestureSet Function(DVGestureSet current) change) =>
      _copyWith(gestureSet: change(gestureSet ?? const DVGestureSet()));

  /// A double tap.
  DVModifier onDoubleTap(VoidCallback callback) => _gesture((DVGestureSet g) => g.copyWith(doubleTap: callback));

  /// A fling to the left, faster than [dvSwipeVelocity]. Offered to a screen
  /// reader as scrolling left.
  DVModifier onSwipeLeft(VoidCallback callback) => _gesture((DVGestureSet g) => g.copyWith(swipeLeft: callback));

  /// A fling to the right. Offered to a screen reader as scrolling right.
  DVModifier onSwipeRight(VoidCallback callback) => _gesture((DVGestureSet g) => g.copyWith(swipeRight: callback));

  /// A fling upward: an app drawer, a sheet. Offered to a screen reader as
  /// scrolling up.
  DVModifier onSwipeUp(VoidCallback callback) => _gesture((DVGestureSet g) => g.copyWith(swipeUp: callback));

  /// A fling downward. Offered to a screen reader as scrolling down.
  DVModifier onSwipeDown(VoidCallback callback) => _gesture((DVGestureSet g) => g.copyWith(swipeDown: callback));

  /// Anything the helpers above do not name: a drag, a pinch, a rotation,
  /// with its start, every update and its end.
  DVModifier onGesture(DVGesture gesture) => _gesture((DVGestureSet g) => g.copyWith(custom: gesture));

  /// What this is, in words: the tooltip on mouse hover, keyboard focus and
  /// long press, and the screen-reader name, and (on the server-rendered page)
  /// the element's `title` and `aria-label`. Required of every control that is
  /// only a picture; a control with text takes it from the text.
  DVModifier tooltip(String value) => _copyWith(tooltipValue: value);

  /// An editable text field. [helper] is shown under it at all times, where
  /// [hint] shows only while it is empty and focused.
  ///
  /// Inside a [DVFormScope] -- which every [DVForm] is, and [DVForm.builder]
  /// is too -- the field is part of the keyboard: Enter moves to the next
  /// field and submits from the last one, and [DVForm] marks the field at
  /// fault when a save is refused. That is all arrangement, so nothing here
  /// asks for it.
  ///
  /// An obscured field gets a [DVVisibilityToggle.eye] by default, so a
  /// password can be read back before it is sent. `.none` turns that off and
  /// `.custom(builder)` replaces the eye with a control of your own.
  ///
  /// [multiline] is for a field that takes more than one line, where Enter is
  /// a newline and must not submit anything. [error] is what is wrong with
  /// what has been typed here, shown under the field and announced with it.
  ///
  /// [kind] says what the field holds: the keyboard a phone opens, the
  /// autofill a password manager or the phone offers and, on the web, the
  /// input's `type`, `inputmode` and `autocomplete`, in the server-rendered
  /// page as well. A password kind also hides what is typed. Leave it out and
  /// the field is the plain text field it was.
  DVModifier input({
    String? label,
    String? hint,
    String? helper,
    bool obscureText = false,
    DVVisibilityToggle? visibilityToggle,
    bool multiline = false,
    DVInputKind? kind,
    String? error,
    VoidCallback? onSubmitted,
    ValueChanged<String>? onChanged,
  }) {
    final bool hidden = obscureText || (kind?.hidesText ?? false);
    return _copyWith(
        inputValue: true,
        inputLabelValue: label,
        inputHintValue: hint,
        inputHelperValue: helper,
        inputObscureText: hidden,
        inputVisibilityToggle: visibilityToggle ??
            // The eye is the default on a field that hides what is typed into
            // it, and means nothing on one that does not.
            (hidden ? DVVisibilityToggle.eye : DVVisibilityToggle.none),
        inputMultiline: multiline,
        inputKind: kind,
        inputSubmitted: onSubmitted,
        inputErrorText: error,
        inputChanged: onChanged,
      );
  }

  /// The image behind a box: a bundled one, or one a model holds.
  ///
  /// [repeat] tiles it, which is how a texture is made: grain, a hairline
  /// grid, paper fibre. A tile is small and a band is wide, so a texture
  /// needs `fit: BoxFit.none` beside it, and without both the only thing a
  /// background image can do is stretch one picture over the box.
  DVModifier backgroundImage(
    Object source, {
    BoxFit fit = BoxFit.cover,
    double opacity = 1,
    ImageRepeat repeat = ImageRepeat.noRepeat,
  }) {
    final ImageProvider<Object>? provider =
        DVImageRender.providerFor(dvImageOf(source));
    if (provider == null) return this;
    return _copyWith(
      bgImage: DecorationImage(
        image: provider,
        fit: fit,
        opacity: opacity,
        repeat: repeat,
      ),
    );
  }

  /// The video behind a box: a bundled file, or media a model holds.
  ///
  /// It plays without controls and without sound, which is what a background
  /// is; a video somebody watches is `DVBox.video`.
  DVModifier backgroundVideo(Object source) =>
      _copyWith(bgVideo: dvMediaOf(source));

  DVModifier semanticLabel(String value) =>
      _copyWith(semanticLabelValue: value);

  DVModifier semanticHint(String value) => _copyWith(semanticHintValue: value);

  DVModifier semanticButton([bool value = true]) =>
      _copyWith(semanticButtonValue: value);

  /// Declare what this is, beyond a label and a heading level.
  ///
  /// Flutter's `Semantics` has roles for the things every platform agrees on
  /// and nothing for `code`, so the role travels as the node's identifier.
  /// Flutter web puts that in the DOM, which is where `dartvel build web`
  /// reads it to decide between a paragraph and a `<pre><code>`.
  ///
  /// Namespaced, because `identifier` is also used for test hooks and
  /// platform integrations: an unprefixed `code` would be indistinguishable
  /// from an application's own.
  ///
  /// The reason this exists: Flutter renders `SelectableText` as a textarea
  /// whose value it manages, so a code block was absent from the tree
  /// entirely -- from the crawler-visible HTML and from what a screen reader
  /// reads.
  DVModifier semanticRole(String role) =>
      _copyWith(semanticRoleValue: 'dartvel:$role');

  /// Mark this text as changing by request: a date, today's menu, an
  /// opening-hours line.
  ///
  /// The web-server binary serves each page as the build captured it, so
  /// without a mark such text is the build's for as long as that build is
  /// live. The build keeps [name] in the page, and the route's page data
  /// (`DVPageData.slots({name: ...})` in `lib/backend/page_data/index.dart`)
  /// writes each request's own text there. [name] is letters, digits, `.`,
  /// `_` and `-`.
  DVModifier pageSlot(String name) {
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'a page slot is named with letters, digits, ".", "_" and "-"');
    }
    return semanticRole('slot:$name');
  }

  /// Mark this as one row of the list [name], whose rows change by request:
  /// a hotel's house rules, its rooms, the courses of a school.
  ///
  /// The web-server binary serves each page as the build captured it, with
  /// the rows the build saw. With every row marked, the build records where
  /// each is, and the route's page data (`DVPageData(rows: {name: [...]})`)
  /// gives the request's rows: the server lays out as many as the request
  /// has, each saying its own text in its `pageSlot`s, and moves what follows
  /// the list by the rows added or removed. [name] is letters, digits, `.`,
  /// `_` and `-`.
  DVModifier pageRow(String name) {
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'a page row is named with letters, digits, ".", "_" and "-"');
    }
    return _copyWith(pageRowValue: 'dartvel:row|$name');
  }

  /// Mark every child of this list, grid or row as a row of the list [name]
  /// ([pageRow] on each, written once): the rows a `DVBox.builder` builds
  /// from its items and the children a `DVBox.list` is handed alike.
  DVModifier pageRows(String name) {
    pageRow(name);
    return _copyWith(pageRowsValue: 'dartvel:row|$name');
  }

  /// Give this box an id of its own on the page, so a link to
  /// `<page>#<id>` opens the page scrolled to it and can be shared: a
  /// comment's `comment-42`, a review, an answer.
  ///
  /// The page shell follows the address after `#` to a heading's id or to an
  /// anchor, as a browser follows a link to an element, and keeps looking for
  /// a while when the box is not drawn yet -- a comment loaded from the server
  /// after the page took over. The server-rendered document carries the same
  /// id on the block it writes for the box (`DVDocumentBlock.paragraph(...,
  /// anchor:)`), so the link works before Flutter has started too. [id] is a
  /// letter, then letters, digits, `-`, `_`, `:` and `.`.
  DVModifier anchor(String id) {
    if (!dvIsPageAnchor(id)) {
      throw ArgumentError.value(id, 'id', 'an anchor is a letter, then letters, digits, "-", "_", ":" and "."');
    }
    return semanticRole('$dvPageAnchorRole$id');
  }

  /// Mark this as a heading at [level].
  ///
  /// A page's structure is carried by its headings: a screen reader user moves
  /// between them, and a crawler reads the document outline from them. Without
  /// this there was no way to say a piece of text was one, so the semantics
  /// tree contained no headings at all and the generated static HTML had
  /// nothing to build an outline from.
  ///
  /// One to six, because that is what HTML has and what every platform's
  /// accessibility layer can express. A seventh would produce a semantics node
  /// nothing can represent and an `<h7>` that does not exist.
  DVModifier semanticHeading(int level) {
    if (level < 1 || level > 6) {
      throw ArgumentError.value(
        level,
        'level',
        'A heading level is 1 to 6.',
      );
    }
    return _copyWith(semanticHeadingValue: level);
  }

  /// Shorthand alias for [semanticHeading].
  DVModifier heading(int level) => semanticHeading(level);

  DVModifier minimumTapTarget({
    double width = 48,
    double height = 48,
  }) =>
      _copyWith(minimumTapTargetValue: Size(width, height));
}

typedef DVStyleModifier = DVModifier;

/// Across one fold, which of [DVBox.threePane]'s panes share a side.
enum DVThreePaneFold {
  /// The first pane has a side; the second and third share the other.
  firstAlone,

  /// The first and second share a side; the third has the other.
  lastAlone,
}

enum _DVBoxLayout {
  vertical,
  row,
  grid,
  wrap,
  stack,
  horizontalScrollable,
  masonry,
  twoPane,
  threePane,
}

/// How a row or list distributes its children along its own axis.
///
/// A header bar -- wordmark and site links at the left, outbound links at the
/// right -- is the most common layout on any page, and DVBox could not say it:
/// a row packed to its content with no alignment leaves a Spacer and a raw
/// Row as the only way.
enum DVAlign {
  /// Packed to the content, the default, and the only one that does not take
  /// the full width available.
  start,
  center,
  end,
  spaceBetween,
  spaceAround,
  spaceEvenly,
}

/// How a row or list places its children across its other axis.
///
/// [stretch] is the default and is why a DVBox.list always took the width it
/// was given: useful for a column of cards filling a page, wrong anywhere the
/// list is measured by its parent -- inside a wrap, a row, or any unbounded
/// box, where a stretched column takes the whole line and a row of figures
/// stacks into a column.
enum DVCrossAlign { stretch, start, center, end }

/// [DVAlign] as a Wrap reads it.
///
/// One for one: a Wrap offers every alignment a row does, so a wrapping row
/// aligns exactly like the row it becomes when the line has space.
WrapAlignment dvWrapAlignmentOf(DVAlign align) => switch (align) {
      DVAlign.start => WrapAlignment.start,
      DVAlign.center => WrapAlignment.center,
      DVAlign.end => WrapAlignment.end,
      DVAlign.spaceBetween => WrapAlignment.spaceBetween,
      DVAlign.spaceAround => WrapAlignment.spaceAround,
      DVAlign.spaceEvenly => WrapAlignment.spaceEvenly,
    };

/// [DVCrossAlign] as a Wrap reads it.
///
/// Stretch becomes start, because a Wrap has no equivalent: its children are
/// as wide as they are, and there is no width to stretch them to. Start is
/// what one already does, and mapping it to something else would make the
/// default cross alignment mean a different thing in a wrapping row than in
/// every other layout.
WrapCrossAlignment dvWrapCrossAlignmentOf(DVCrossAlign align) =>
    switch (align) {
      DVCrossAlign.stretch => WrapCrossAlignment.start,
      DVCrossAlign.start => WrapCrossAlignment.start,
      DVCrossAlign.center => WrapCrossAlignment.center,
      DVCrossAlign.end => WrapCrossAlignment.end,
    };

typedef DVWidgetBuilder<T> = Widget Function(T item);

/// A camera box, as an application names one it keeps: in a signal, a
/// field, a list. `DVBox`'s own type argument is the item type of a list
/// box, which a camera has none of, so this is the type to write --
/// `DVSignal<DVCameraBox?>`, `DVCameraBox.camera(...)` -- rather than a
/// made-up argument. It is `DVBox<DVCameraController>`, so `box.camera` is
/// there and every modifier still returns the same box.
typedef DVCameraBox = DVBox<DVCameraController>;

class DVBox<T> extends StatelessWidget with DVModifierChain<DVBox<T>> {
  /// A 3D viewport: `DVBox.scene(DVScene(nodes: [...]))`. The box owns size,
  /// modifiers, gestures and semantics; the scene owns the 3D content.
  static const DVSceneBoxFactory scene = DVSceneBoxFactory();

  final Widget? _child;
  final List<Widget>? _children;
  final DVModifier? _modifier;
  final _DVBoxLayout _layout;
  final DVAlign _align;
  final DVCrossAlign _crossAlign;
  final int _columns;

  /// For [DVBox.threePane]: which panes share a side across one fold.
  final DVThreePaneFold _oneFold;
  /// Whether [_columns] is a ceiling that steps down on narrow screens, or an
  /// exact count. True everywhere except where a developer opted out.
  final bool _responsive;
  final double _spacing;
  final bool _scrollable;
  final List<T>? _items;
  final Widget Function(BuildContext, T)? _itemBuilder;

  /// For [DVBox.scrollableList]: each row's extent, by row index.
  final double Function(int index, SliverLayoutDimensions dimensions)? _itemExtentBuilder;

  /// The widgets this box was handed, for reading the words on a control
  /// without building it. Not for application code.
  List<Widget> get labelChildren => <Widget>[
        if (_child != null) _child,
        ...?_children,
      ];

  const DVBox([Widget? child, DVModifier? modifier])
      : _child = child,
        _children = null,
        _modifier = modifier,
        _layout = _DVBoxLayout.vertical,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = 1,
        _responsive = true,
        _spacing = 8,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  const DVBox.list(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 8,
    DVAlign align = DVAlign.start,
    DVCrossAlign crossAlign = DVCrossAlign.stretch,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.vertical,
        _align = align,
        _crossAlign = crossAlign,
        _columns = 1,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  const DVBox.row(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 8,
    DVAlign align = DVAlign.start,
    DVCrossAlign? crossAlign,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.row,
        _align = align,
        // Unset centres the row's children, as it always rendered; an
        // explicit stretch fills the row's height (a side rail beside a page).
        _crossAlign = crossAlign ?? DVCrossAlign.center,
        _columns = 1,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  /// A vertical list that scrolls when its children do not fit.
  ///
  /// [DVBox.list] is a plain column: a collection whose length is not known
  /// in advance — every record, every route, every failed job — overflows it
  /// and the overflowing entries simply cannot be seen.
  ///
  /// [itemExtentBuilder] gives each row's height (along the scroll) by its
  /// index among [children], so the list can place a row it has not built
  /// -- a long jump, a scrollbar drag -- without building every row before
  /// it (Flutter 3.50's `itemExtentBuilder` on separated lists). It is asked
  /// only about rows, never about the gaps between them, which are
  /// [spacing] tall, and never about an index past the end. A row is laid
  /// out at the height it is given whatever it would have measured.
  const DVBox.scrollableList(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 8,
    double Function(int index, SliverLayoutDimensions dimensions)? itemExtentBuilder,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.vertical,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = 1,
        _responsive = true,
        _spacing = spacing,
        _scrollable = true,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = itemExtentBuilder;

  /// Canonical wrap layout for a static collection of [children].
  const DVBox.wrapLine(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 8,
    DVAlign align = DVAlign.start,
    DVCrossAlign crossAlign = DVCrossAlign.stretch,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.wrap,
        _align = align,
        _crossAlign = crossAlign,
        _columns = 1,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  /// Compatibility alias for [DVBox.wrapLine]; prefer `wrapLine` in new code.
  const DVBox.wrap(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 8,
    DVAlign align = DVAlign.start,
    DVCrossAlign crossAlign = DVCrossAlign.stretch,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.wrap,
        _align = align,
        _crossAlign = crossAlign,
        _columns = 1,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  const DVBox.stack(List<Widget> children, {DVModifier? modifier})
      : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.stack,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = 1,
        _responsive = true,
        _spacing = 8,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  /// Cells in rows of [columns]. Each row is as tall as its tallest cell; a
  /// cell keeps its own height at the top of the row unless [crossAlign] says
  /// otherwise. [DVCrossAlign.stretch] gives every cell of a row the row's
  /// height (cards in a row end level, as in a CSS grid); `center` and `end`
  /// place shorter cells in the middle or at the bottom of the row.
  const DVBox.grid(
    List<Widget> children, {
    DVModifier? modifier,
    int columns = 2,
    double spacing = 8,
    bool responsive = true,
    DVCrossAlign crossAlign = DVCrossAlign.start,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.grid,
        _align = DVAlign.start,
        _crossAlign = crossAlign,
        _columns = columns,
        _responsive = responsive,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  const DVBox.horizontalScrollable(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 8,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.horizontalScrollable,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = 1,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  /// Two panes, one each side of the fold on a foldable.
  ///
  /// Across a book-style hinge the first pane takes the left side and the
  /// second the right; across a fold the phone lies open on a table, the
  /// first pane is on top. Nothing is laid out in a hinge that covers
  /// pixels. With no fold the panes sit side by side from a tablet up, and
  /// stack on a phone so neither is lost. Each pane sees a screen with no
  /// fold in it, so a two-pane box inside a pane does not split again.
  ///
  /// The fold is where MediaQuery reports it, which is window space: put the
  /// box at the top of a page, as Flutter's own DisplayFeatureSubScreen
  /// expects too.
  const DVBox.twoPane(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 16,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.twoPane,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = 2,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  /// Three panes, one per panel of a tri-fold.
  ///
  /// A tri-fold reports two folds or hinges, and each pane fills one panel:
  /// left to right in a left-to-right language, right to left otherwise,
  /// and top to bottom when the device is turned and the folds run across.
  /// Nothing is laid out in a crease.
  ///
  /// Across one fold -- a two-panel foldable, or a tri-fold half closed --
  /// [oneFold] decides: by default the first pane has one side and the
  /// second and third share the other, one above the other;
  /// [DVThreePaneFold.lastAlone] gives the first two one side and the third
  /// the other. With no fold, three columns from a desktop width, two on a
  /// tablet (sharing as [oneFold] says), and stacked on a phone.
  ///
  /// A screen reader reads the panes first to last whatever the direction,
  /// and each pane sees a screen with no fold in it, as with [DVBox.twoPane].
  const DVBox.threePane(
    List<Widget> children, {
    DVModifier? modifier,
    double spacing = 16,
    DVThreePaneFold oneFold = DVThreePaneFold.firstAlone,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.threePane,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = 3,
        _responsive = true,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = oneFold,
        _itemExtentBuilder = null;

  const DVBox.masonry(
    List<Widget> children, {
    DVModifier? modifier,
    int columns = 2,
    double spacing = 8,
    bool responsive = true,
  })  : _child = null,
        _children = children,
        _modifier = modifier,
        _layout = _DVBoxLayout.masonry,
        _align = DVAlign.start,
        _crossAlign = DVCrossAlign.stretch,
        _columns = columns,
        _responsive = responsive,
        _spacing = spacing,
        _scrollable = false,
        _items = null,
        _itemBuilder = null,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  /// An image, as a box.
  ///
  /// [source] is a bundled file -- `DVBox.image(DVAsset.logoSmall)` -- or a
  /// [DVImage] a model holds. There is no second image widget and no string
  /// path: a path in a string is checked by nothing, and a renamed file
  /// shows a blank box on a device rather than failing the build.
  DVBox.image(
    Object source, {
    String? alt,
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
    Widget? placeholder,
    DVModifier? modifier,
  }) : this._(
          child: DVImageRender(
            dvImageOf(source, alt: alt),
            width: width,
            height: height,
            fit: fit,
            placeholder: placeholder,
          ),
          modifier: modifier,
        );

  /// A video player, as a box.
  ///
  /// Playback is a box mode rather than a third primitive: the box owns size,
  /// modifiers, gestures and semantics, [source] owns what is played. The
  /// box's element owns the player, so leaving the page releases the decoder
  /// and audio focus. Pass [controller] to keep a player alive beyond the box
  /// -- a "now playing" bar in another window; otherwise read
  /// [DVBox.controller].
  DVBox.video(
    DVMediaSource source, {
    DVImage? poster,
    DVMediaControls controls = DVMediaControls.standard,
    DVBackgroundPlayback background = DVBackgroundPlayback.none,
    bool autoplay = false,
    DVMediaSession? session,
    DVCaptions? captions,
    bool loop = false,
    DVMediaController? controller,
    DVModifier? modifier,
  }) : this._(
          child: source.hostedVideo != null && controller == null
              // A YouTube or Vimeo page link plays in that site's own player
              // (DVHostedVideoView): they serve no file a player could open.
              ? DVHostedVideoView(video: source.hostedVideo!, title: session?.title, autoplay: autoplay)
              : DVMediaView(
                  source: source,
                  kind: DVMediaKind.video,
                  poster: poster,
                  controls: controls,
                  background: background,
                  autoplay: autoplay,
                  session: session,
                  captions: captions,
                  loop: loop,
                  controller: controller,
                ),
          modifier: modifier,
        );

  /// A chart drawn from data, as a box: `DVBox.chart(DVChart.bars(title: ...,
  /// points: [DVChartPoint('Nov', 12)]))`. Each bar is a labelled value for a
  /// screen reader, and the chart is named by its title.
  DVBox.chart(DVChart chart, {DVModifier? modifier}) : this._(child: DVChartView(chart), modifier: modifier);

  /// An audio player, as a box. See [DVBox.video].
  DVBox.audio(
    DVMediaSource source, {
    DVImage? artwork,
    DVMediaControls controls = DVMediaControls.standard,
    DVBackgroundPlayback background = DVBackgroundPlayback.none,
    bool autoplay = false,
    DVMediaSession? session,
    DVCaptions? captions,
    bool loop = false,
    DVMediaController? controller,
    DVModifier? modifier,
  }) : this._(
          child: DVMediaView(
            source: source,
            kind: DVMediaKind.audio,
            poster: artwork,
            controls: controls,
            background: background,
            autoplay: autoplay,
            session: session,
            captions: captions,
            loop: loop,
            controller: controller,
          ),
          modifier: modifier,
        );

  /// A live camera, as a box: the preview, and a shutter, record, lens,
  /// flash and torch where the device has them.
  ///
  /// `controls: DVCameraControls.photo` keeps the shutter, lens and flash and
  /// drops record and torch, for a box that only takes pictures. The Android
  /// build then leaves the microphone out of the manifest; with the standard
  /// controls it cannot, because their record button records sound.
  ///
  /// The box's element owns the camera: mounting asks for permission and
  /// opens it, leaving the page closes it, and it closes while the
  /// application is in the background. Read [DVBox.camera] for the handle,
  /// to take photos and record from the application's own controls.
  ///
  /// [device] is a [DVCameraDevice] id from `DV.Platform.media.cameras()`,
  /// for a target with more than one camera of a kind -- two webcams, a
  /// capture card -- and `lens: DVCameraLens.screen` shares the display.
  DVBox.camera({
    DVCameraLens lens = DVCameraLens.back,
    String? device,
    DVCameraControls controls = DVCameraControls.standard,
    void Function(DVFile photo)? onPhoto,
    void Function(DVFile clip)? onVideo,
    DVCameraController? controller,
    DVModifier? modifier,
  }) : this._(
          child: DVCameraView(
            lens: lens,
            device: device,
            controls: controls,
            onPhoto: onPhoto,
            onVideo: onVideo,
            controller: controller,
          ),
          modifier: modifier,
        );

  /// Whatever [child] draws, recordable: `recorder.start()` records it to an
  /// MP4 and `recorder.start(streamTo: ...)` streams it live. Nothing changes
  /// on screen; the box only marks what is recorded.
  DVBox.recorded({
    required DVWidgetRecorder recorder,
    required Widget child,
    DVModifier? modifier,
  }) : this._(
          child: DVRecordedView(recorder: recorder, child: child),
          modifier: modifier,
        );

  const DVBox._({
    Widget? child,
    List<Widget>? children,
    DVModifier? modifier,
    _DVBoxLayout layout = _DVBoxLayout.vertical,
    int columns = 1,
    bool responsive = true,
    double spacing = 8,
    DVAlign align = DVAlign.start,
    DVCrossAlign crossAlign = DVCrossAlign.stretch,
    bool scrollable = false,
    List<T>? items,
    Widget Function(BuildContext, T)? itemBuilder,
  })  : _child = child,
        _children = children,
        _modifier = modifier,
        _layout = layout,
        _align = align,
        _crossAlign = crossAlign,
        _columns = columns,
        _responsive = responsive,
        _spacing = spacing,
        _scrollable = scrollable,
        _items = items,
        _itemBuilder = itemBuilder,
        _oneFold = DVThreePaneFold.firstAlone,
        _itemExtentBuilder = null;

  static DVBox<T> builder<T>(
    Iterable<T> items,
    DVWidgetBuilder<T> builder, [
    DVModifier? modifier,
  ]) {
    return DVBox<T>._(
      modifier: modifier,
      items: List<T>.from(items),
      itemBuilder: (context, item) => builder(item),
    );
  }

  /// Layers [mod] over the modifier this box already has: a field [mod] sets
  /// wins, one it leaves alone keeps its value. Replacing it dropped the
  /// constructor's `modifier:` (a column's maxWidth) whenever a style was
  /// chained after it.
  DVBox<T> modifier(DVModifier mod) =>
      _copyWith(modifier: _modifier?.merge(mod) ?? mod);
  DVBox<T> styleModifier(DVModifier mod) => modifier(mod);

  @override
  DVModifier? get chainModifier => _modifier;

  /// This box with [modifier] in place of its own; every chain step goes
  /// through here.
  @override
  DVBox<T> withModifier(DVModifier modifier) => _copyWith(modifier: modifier);

  DVBox<T> row({double spacing = 8, DVAlign align = DVAlign.start}) =>
      _copyWith(layout: _DVBoxLayout.row, spacing: spacing, align: align);

  DVBox<T> grid({
    int columns = 2,
    double spacing = 8,
    bool responsive = true,
    DVCrossAlign crossAlign = DVCrossAlign.start,
  }) =>
      _copyWith(
        layout: _DVBoxLayout.grid,
        columns: columns,
        spacing: spacing,
        responsive: responsive,
        crossAlign: crossAlign,
      );

  DVBox<T> wrapLine({double spacing = 8}) =>
      _copyWith(layout: _DVBoxLayout.wrap, spacing: spacing);

  DVBox<T> wrap({double spacing = 8}) =>
      _copyWith(layout: _DVBoxLayout.wrap, spacing: spacing);

  DVBox<T> stack() => _copyWith(layout: _DVBoxLayout.stack);

  DVBox<T> horizontalScrollable({double spacing = 8}) =>
      _copyWith(layout: _DVBoxLayout.horizontalScrollable, spacing: spacing);

  DVBox<T> masonry({
    int columns = 2,
    double spacing = 8,
    bool responsive = true,
  }) =>
      _copyWith(
        layout: _DVBoxLayout.masonry,
        columns: columns,
        spacing: spacing,
        responsive: responsive,
      );

  DVBox<T> scrollable() => _copyWith(scrollable: true);

  /// The player of a `DVBox.video` or `DVBox.audio` box.
  ///
  /// The same controller through every modifier, so
  /// `DVBox.video(source).aspectRatio(16 / 9).controller` is the player the
  /// box mounts. Throws for a box that is not a player.
  DVMediaController get controller {
    final Widget? child = _child;
    if (child is DVMediaView) return child.controller;
    throw StateError('Only DVBox.video and DVBox.audio have a controller.');
  }

  /// The camera of a `DVBox.camera` box. Throws for any other box.
  DVCameraController get camera {
    final Widget? child = _child;
    if (child is DVCameraView) return child.controller;
    throw StateError('Only DVBox.camera has a camera.');
  }

  /// Holds the box's content to [ratio] (width / height).
  DVBox<T> aspectRatio(double ratio) {
    final Widget? child = _child;
    if (child is DVMediaView) {
      return DVBox<T>._(
        modifier: _modifier,
        child: child.withAspectRatio(ratio),
      );
    }
    // The content, not the decoration: padding and a border sit outside the
    // ratio the way they sit outside every other size a box is given.
    final DVBox<T> inner = DVBox<T>._(
      child: _child,
      children: _children,
      layout: _layout,
      columns: _columns,
      responsive: _responsive,
      align: _align,
      crossAlign: _crossAlign,
      spacing: _spacing,
      scrollable: _scrollable,
      items: _items,
      itemBuilder: _itemBuilder,
    );
    return DVBox<T>._(
      modifier: _modifier,
      child: AspectRatio(aspectRatio: ratio, child: inner),
    );
  }

  DVBox<T> _copyWith({
    DVModifier? modifier,
    _DVBoxLayout? layout,
    int? columns,
    double? spacing,
    bool? scrollable,
    bool? responsive,
    DVAlign? align,
    DVCrossAlign? crossAlign,
  }) {
    return DVBox<T>._(
      child: _child,
      children: _children,
      modifier: modifier ?? _modifier,
      layout: layout ?? _layout,
      columns: columns ?? _columns,
      responsive: responsive ?? _responsive,
      align: align ?? _align,
      crossAlign: crossAlign ?? _crossAlign,
      spacing: spacing ?? _spacing,
      scrollable: scrollable ?? _scrollable,
      items: _items,
      itemBuilder: _itemBuilder,
    );
  }

    @override
  Widget build(BuildContext context) {
    final content = _buildContent(context);
    final DVModifier? mod = _modifier;

    Widget result;
    final DVModifier? hoverStyle = mod == null ? null : _hoverWithLift(mod);
    if (hoverStyle != null || mod?.onHoverChangedCallback != null) {
      // A MouseRegion only where one was asked for. Every box on a page
      // listening for the pointer is a cost nobody asked for, and it makes
      // hit-testing harder to reason about.
      result = _DVHoverRegion(
        onChanged: mod!.onHoverChangedCallback,
        builder: (BuildContext context, bool hovered) => _decorate(
          context,
          hovered && hoverStyle != null ? mod.merge(hoverStyle) : mod,
          content,
        ),
      );
    } else {
      result = _decorate(context, mod, content);
    }

    if (mod?.revealValue ?? false) {
      result = _DVReveal(
        delay: mod!.revealDelay,
        order: mod.revealOrder,
        child: result,
      );
    }

    // Settings for the subtree, outermost so the box's own motion reads them
    // too: `.motion(DVMotion(enabled: false))` on a card stills that card.
    final DVMotion? scope = mod?.motionValue?.scope;
    if (scope != null) result = DVMotionScope(motion: scope, child: result);
    return result;
  }

  /// [m] with its motion-driven hover state layered on: a lift deepens the
  /// resting depth by one level (two from flat), so the raised card's shadow
  /// grows with it. Its own `.hover(...)` still wins where it sets a shadow.
  static DVModifier? _hoverWithLift(DVModifier m) {
    final DVModifier? own = m.hoverValue;
    final DVMotionSpec? spec = m.motionValue;
    if (spec == null || !spec.lift) return own;
    final int level = (spec.depthLevel ?? 0) + (spec.depthLevel == null ? 2 : 1);
    final DVModifier lifted = DVModifier(shadows: dvDepthShadows(level));
    return own == null ? lifted : lifted.merge(own);
  }

  WrapAlignment get _wrapAlignment => dvWrapAlignmentOf(_align);

  WrapCrossAlignment get _wrapCrossAlignment =>
      dvWrapCrossAlignmentOf(_crossAlign);

  Widget _decorate(BuildContext context, DVModifier? m, Widget? content) {
    // A background video sits behind the content and takes the box's shape,
    // so padding, corners and the decoration above it still belong to the
    // box rather than to the player.
    final DVMediaSource? video = m?.bgVideo;
    if (video != null) {
      content = Stack(
        fit: .passthrough,
        children: <Widget>[
          Positioned.fill(child: DVBackgroundVideo(source: video)),
          if (content != null) content,
        ],
      );
    }
    // A box smaller than its tap target keeps the target's size (the press,
    // the fill, the focus ring and the server-rendered button all take it)
    // and puts what it holds in the middle of it. Without this the minimum
    // reached the content too: a text control's words were stretched to the
    // whole target and painted in its top-left corner (the comments module's
    // "Reply" and "Link" sat high and to the left of their own buttons).
    // The factors of 1 make this the size of its content wherever the
    // content is larger than the target, so nothing there moves.
    if (content != null && m?.minimumTapTargetValue != null && m?.alignmentValue == null) {
      content = Align(widthFactor: 1, heightFactor: 1, child: content);
    }
    final decoration = BoxDecoration(
      // Null when a gradient is set: Flutter asserts if a BoxDecoration
      // carries both, and the gradient is the more specific instruction.
      color: m?.gradientValue != null ? null : m?.boxColor,
      gradient: m?.gradientValue,
      borderRadius: m?.borderRadius,
      border: m?.borderValue,
      boxShadow: m?.shadows,
      image: m?.bgImage,
    );

    // Animated only when asked, and never when the reader has asked for less
    // movement. An AnimatedContainer on every box would put an implicit
    // animation controller behind the overwhelming majority of them, which
    // never change.
    // A lift brings its own easing for the shadow it deepens, unless the box
    // already chose one: a shadow that snaps under a rising card reads as a
    // flicker.
    final Duration? animate = m?.animateDuration ??
        ((m?.motionValue?.lift ?? false) ? DVMotion.of(context).duration : null);
    final bool animating = animate != null && !context.screen.reducedMotion;

    // Clipped to its own corners where it has any, and not otherwise. The
    // radius used to reach the decoration and nothing else, so a box drew
    // rounded corners and its child squared them off again. With a flat
    // colour nobody notices, because the decoration is the only thing painted
    // there; with a photograph everybody does, and every circular avatar in
    // every imported design came through as a square photograph inside a
    // rounded outline. A clip on every box in the application, for the
    // corners most of them do not round, is the cost this condition keeps
    // off.
    final Clip clip = m?.borderRadius != null
        // Antialiased on a curve and hard on a straight edge: a
        // rectangle needs no smoothing, and paying for it on every
        // cropping frame is a cost with nothing to show for it.
        ? Clip.antiAlias
        : (m?.clipValue ?? false)
            ? Clip.hardEdge
            : Clip.none;

    Widget result = animating
        ? AnimatedContainer(
            duration: animate,
            curve: m?.animateCurve ?? Curves.easeOut,
            width: m?.widthValue,
            height: m?.heightValue,
            alignment: m?.alignmentValue,
            margin: m?.marginValue,
            padding: m?.paddingValue,
            decoration: decoration,
            clipBehavior: clip,
            child: content,
          )
        : Container(
            width: m?.widthValue,
            height: m?.heightValue,
            alignment: m?.alignmentValue,
            margin: m?.marginValue,
            padding: m?.paddingValue,
            decoration: decoration,
            clipBehavior: clip,
            child: content,
          );

    // Outside the box, so padding and decoration are laid out within the
    // bound rather than added to it -- the same way a max-width column
    // behaves anywhere else.
    final BoxConstraints? constraints = m?.constraintsValue;
    if (constraints != null) {
      result = ConstrainedBox(constraints: constraints, child: result);
      // A column that stretches its children hands each one a tight width,
      // and a tight width beats any maximum: `.maxWidth(680)` on a lead
      // paragraph ran the full 1,270 pixels of the page. Aligning the bounded
      // box loosens that tight width so the maximum holds; the box sits at
      // the start edge and the slot keeps its size. Under loose constraints
      // the factors of 1 make this the size of its child, so nothing moves.
      if (!(m?.centeredValue ?? false) &&
          (constraints.maxWidth.isFinite || constraints.maxHeight.isFinite)) {
        result = Align(
          alignment: AlignmentDirectional.topStart,
          widthFactor: 1,
          heightFactor: 1,
          child: result,
        );
      }
    }

    if (m?.centeredValue ?? false) {
      result = Center(child: result);
    }

    // Outside the fade, so a rotated box fades as one thing rather than
    // fading and then being turned, which are the same picture -- but the
    // order matters for the layer the semantics tree sees.
    final double? degrees = m?.rotateDegrees;
    if (degrees != null && degrees != 0) {
      result = Transform.rotate(
        angle: degrees * math.pi / 180,
        child: result,
      );
    }

    // Inside the fade and outside the turn, so a blurred box fades as one
    // thing. Zero is not a blur: a filter layer that changes no pixel costs
    // what a real one costs, and a design exported with nought is saying it
    // does not blur rather than asking for that.
    final double? backdropBlur = m?.backdropBlurSigma;
    if (backdropBlur != null && backdropBlur > 0) {
      result = ClipRRect(
        // The box's own corners, so the blur stops where the card does.
        borderRadius: m?.borderRadius ?? BorderRadius.zero,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: backdropBlur,
            sigmaY: backdropBlur,
          ),
          child: result,
        ),
      );
    }

    final double? blur = m?.blurSigma;
    if (blur != null && blur > 0) {
      result = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: result,
      );
    }

    final double? opacity = m?.opacityValue;
    if (opacity != null) {
      result = Opacity(
        opacity: opacity,
        // Kept in the semantics tree. A fade is decoration, and content
        // should not become unreachable to a screen reader or to the
        // crawler-visible HTML because it happens to be faded.
        alwaysIncludeSemantics: true,
        child: result,
      );
    }

    final bool held = m?.onHoldStartCallback != null;
    if (m?.onTapCallback != null || held) {
      result = _DVPressable(
        onTap: m!.onTapCallback ?? () {},
        onHoldStart: m.onHoldStartCallback,
        onHoldEnd: m.onHoldEndCallback,
        onLongPress: m.onLongPressCallback,
        name: m.semanticLabelValue,
        tooltip: m.tooltipValue,
        site: m.tapSite,
        trackEvent: m.trackEventValue,
        untracked: m.untrackedValue ?? false,
        // A control the application said is a button, and a tappable thing
        // that never said: a tap callback is a control someone is meant to be
        // able to operate, and on a keyboard or a remote the only way to
        // operate it is to reach it. Both `semanticButton()` and a bare
        // `.onTap()` get the focus, the keys and the ring from here.
        button: m.semanticButtonValue ?? true,
        borderRadius: m.borderRadius,
        ringColor: m.motionValue?.focusRingColor,
        child: result,
      );
    }

    // A long press with no tap (a clock that opens settings, a tile that offers
    // more): the box answers it. Without a tap there is no pressable to carry
    // it, and it was dropped, so the tooltip took every long press instead.
    final VoidCallback? longPressOnly = m?.onTapCallback == null && !held ? m?.onLongPressCallback : null;
    if (longPressOnly != null) result = GestureDetector(onLongPress: longPressOnly, child: result);

    // Double tap, swipes and a custom gesture, under the control's own tap so
    // a tap and a swipe can share one box.
    final DVGestureSet? gestures = m?.gestureSet;
    if (gestures != null) result = gestures.wrap(result);

    final bool dragDrop =
        m?.dropTargetValue != null || m?.draggableValue != null;
    if (m?.onTapCallback == null && !held && (m?.tooltipValue != null || dragDrop)) {
      // Hoverable without being pressable (a status chip, a badge): it still
      // says what it is. A drop zone or a draggable must: a pointer hovers it
      // with something in hand, and a screen reader has to be told what it
      // takes or carries.
      final Widget hoverChild = result;
      result = DVTooltipTarget(
        label: m!.tooltipValue ?? m.semanticLabelValue,
        required: dragDrop,
        // A long press the box answers is the box's; hover and focus still show it.
        longPressShows: longPressOnly == null,
        site: m.dragDropSite,
        // A drag surface is named without pretending to be a button. The
        // capture uses this identifier to retain its title and aria-label
        // in the server document, including names derived from its text.
        builder: dragDrop
            ? (BuildContext context, String? name) => Semantics(
                container: true,
                explicitChildNodes: true,
                identifier: 'dartvel:hoverable',
                label: name,
                child: hoverChild,
              )
            : null,
        child: hoverChild,
      );
    }

    final minimumTapTarget = m?.minimumTapTargetValue;
    if (minimumTapTarget != null) {
      result = ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: minimumTapTarget.width,
          minHeight: minimumTapTarget.height,
        ),
        child: result,
      );
    }

    // A tappable control already carries its name and its button role on the
    // pressable's own node. Declaring them again here wrapped that node in a
    // second, nameless button -- a reader heard "button" twice and the
    // accessibility audit failed the build on it.
    final bool pressable = m?.onTapCallback != null || held;
    final String? outerLabel = pressable ? null : m?.semanticLabelValue;
    final bool? outerButton = pressable ? null : m?.semanticButtonValue;
    if (outerLabel != null ||
        m?.semanticHintValue != null ||
        outerButton != null ||
        m?.semanticHeadingValue != null ||
        m?.semanticRoleValue != null) {
      result = Semantics(
        label: outerLabel,
        hint: m?.semanticHintValue,
        button: outerButton,
        headingLevel: m?.semanticHeadingValue,
        identifier: m?.semanticRoleValue,
        excludeSemantics: outerLabel != null,
        child: result,
      );
      if (m?.semanticHeadingValue != null) {
        // Merged, so one node carries both the level and the text. Left
        // unmerged, the heading and its words are two nodes: the level lands
        // on an empty parent, a screen reader announces "heading" and then
        // the text separately, and anything reading the tree sees a heading
        // with no name.
        result = MergeSemantics(child: result);
      }
    }

    // A row of a list whose length changes by request (pageRow): a node of
    // its own around the row, for the build to find it.
    if (m?.pageRowValue != null) {
      result = Semantics(container: true, identifier: m!.pageRowValue, child: result);
    }

    if (gestures != null) result = gestures.announce(result);

    result = dvWrapDragDrop(result, m?.dropTargetValue, m?.draggableValue);

    // Moved after layout, and last, so everything the box is -- its taps,
    // tooltip, semantics and drag -- moves with it: a tap lands where the box
    // is drawn. Wrapped whenever an offset is set, zero included, so the
    // panel that slides between off-screen and nought keeps one widget tree
    // and its state. Animated when the box asks, and not for a reader who
    // has asked for less movement.
    final Offset? offset = m?.offsetValue;
    if (offset != null) {
      final Widget moved = result;
      result = animating
          ? TweenAnimationBuilder<Offset>(
              tween: Tween<Offset>(end: offset),
              duration: animate,
              curve: m?.animateCurve ?? Curves.easeOut,
              child: moved,
              builder: (BuildContext context, Offset at, Widget? child) =>
                  Transform.translate(offset: at, child: child),
            )
          : Transform.translate(offset: offset, child: moved);
    }

    // Motion last before the fill, so the whole box -- taps, tooltip,
    // semantics -- moves as one and hits land where it is drawn. Transform
    // only: nothing is laid out again.
    final DVMotionSpec? motion = m?.motionValue;
    final double? parallaxDepth = motion?.parallaxDepth;
    if (parallaxDepth != null) {
      result = DVParallaxLayer(depth: parallaxDepth, child: result);
    }
    if (motion != null && motion.moves) {
      result = DVMotionLayer(spec: motion, child: result);
    }

    // Outermost, because Expanded only works as the direct child of the
    // list or row it fills. Anywhere else a release build draws a grey box
    // and says nothing, so a debug build says which box and why.
    if (m?.fillValue ?? false) {
      assert(dvDebugCheckFillParent(context, _debugName(context)));
      result = Expanded(child: result);
    }
    return result;
  }

  Widget? _buildContent(BuildContext context) {
    // Each child a row of a request-sized list (DVModifier.pageRows).
    final String? rows = _modifier?.pageRowsValue;
    // A Dartvel widget takes the mark on its own modifier, so it lands inside
    // what the widget is outermost (the Expanded a .fill() is, which only
    // works as the list's direct child); anything else is wrapped.
    Widget row(Widget child) => switch (child) {
          _ when rows == null => child,
          final DVModifierChain<Widget> chained when chained.chainModifier?.pageRowValue == null =>
            chained.withModifier((chained.chainModifier ?? const DVModifier())._copyWith(pageRowValue: rows)),
          Flexible() => child,
          _ => Semantics(container: true, identifier: rows, child: child),
        };
    final Widget Function(BuildContext, T)? built = _itemBuilder;
    final builder = built == null || rows == null ? built : (BuildContext context, T item) => row(built(context, item));
    final items = _items;
    if (builder != null && items != null) {
      return _buildDynamicCollection(context, items, builder);
    }

    final child = _child;
    if (child != null) return _maybeScrollable(child);
    final List<Widget>? handed = _children;
    final children = handed == null || rows == null ? handed : <Widget>[for (final Widget child in handed) row(child)];
    if (children != null) return _buildStaticCollection(context, children);
    return null;
  }

  Widget _buildStaticCollection(BuildContext context, List<Widget> children) {
    // Every field is known by its label, not by its place: see _identified.
    children = _identified(children);
    // A scrollable vertical list builds only the rows on screen, with no
    // ListView.builder in the application. The build's page capture is the
    // exception (DVLazyLists): it reads the page whole.
    if (_layout == _DVBoxLayout.vertical && _scrollable && !DVLazyLists.buildWhole) {
      return _lazyList(children);
    }
    // A long collection that does not scroll by itself but sits in a page that
    // does: rows past the first screenful are built when they come near.
    if (_layout == _DVBoxLayout.vertical) children = _nearScreen(children, keep: 12);
    final spaced = _spaced(children);
    final Widget result;
    switch (_layout) {
      case _DVBoxLayout.vertical:
        result = Column(
          crossAxisAlignment: _crossAxisAlignment,
          // Only DVAlign.start stays packed to its content. Every other
          // alignment is a statement about space the box does not have unless
          // it takes all of it, and a max-size column that is still
          // mainAxisSize.min simply ignores the alignment.
          mainAxisSize: _mainAxisSize,
          mainAxisAlignment: _mainAxisAlignment,
          children: spaced,
        );
        break;
      case _DVBoxLayout.row:
        if (_stacksWhenNarrow(children)) {
          result = _adaptiveRow(children);
          break;
        }
        result = Row(
          mainAxisSize: _mainAxisSize,
          mainAxisAlignment: _mainAxisAlignment,
          // Centred unless the caller asked otherwise; an explicit stretch
          // was turned into centre, which left a page beside a side rail
          // shrink-wrapped and floating mid-screen.
          crossAxisAlignment: _crossAxisAlignment,
          // A text field has no width of its own and Flutter's throws without
          // a limit, so an input in a row takes the room the rest leaves.
          children: <Widget>[
            for (final Widget child in spaced)
              _isInput(child) ? Expanded(key: _carriedKey(child), child: child) : child,
          ],
        );
        break;
      case _DVBoxLayout.grid:
        // Rows that grow to fit their tallest cell. Square cells (a
        // GridView's default) clipped anything taller than it is wide, such
        // as an icon with its label under it.
        // A cell moves to another row when a sibling is put before it, so
        // its key alone cannot find it again: _DVMovingCells does.
        result = _DVMovingCells(children: children, builder: (List<Widget> children) {
        final int columns = _columnsFor(context, children.length);
        final List<Widget> rows = <Widget>[];
        for (int start = 0; start < children.length; start += columns) {
          final List<Widget> cells = <Widget>[];
          for (int column = 0; column < columns; column++) {
            if (column > 0) cells.add(SizedBox(width: _spacing));
            final int index = start + column;
            cells.add(Expanded(child: index < children.length ? children[index] : const SizedBox.shrink()));
          }
          if (rows.isNotEmpty) rows.add(SizedBox(height: _spacing));
          // A stretched row needs a height to stretch to: the tallest cell's,
          // measured first (the rows sit in a column with no height limit).
          final Widget row = _crossAlign == DVCrossAlign.stretch
              ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells))
              : Row(crossAxisAlignment: _crossAxisAlignment, children: cells);
          final bool long = children.length > 24 && !DVLazyLists.buildWhole;
          rows.add(long && start >= columns * 4 ? DVNearScreen(child: row) : (long ? RepaintBoundary(child: row) : row));
        }
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
        });
        break;
      case _DVBoxLayout.wrap:
        result = Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          alignment: _wrapAlignment,
          crossAxisAlignment: _wrapCrossAlignment,
          children: children,
        );
        break;
      case _DVBoxLayout.stack:
        result = Stack(children: children);
        break;
      case _DVBoxLayout.horizontalScrollable:
        result = SingleChildScrollView(
          scrollDirection: .horizontal,
          child: Row(children: spaced),
        );
        break;
      case _DVBoxLayout.masonry:
        // A cell changes column when a sibling is put before it.
        result = _DVMovingCells(children: children, builder: (List<Widget> cells) => _buildMasonry(context, cells));
        break;
      case _DVBoxLayout.twoPane:
        result = _buildTwoPane(context, children);
      case _DVBoxLayout.threePane:
        result = _buildThreePane(context, children);
        break;
    }
    return _maybeScrollable(_debugBounds(result, children));
  }

  /// True when a row should stack its children rather than overflow.
  ///
  /// A row wider than its screen was clipped in release, its last child out
  /// of reach, and a watch or a phone met that on the first page anybody
  /// wrote. A row with an Expanded or Flexible child already shares the
  /// width it has, so it stays a Row; so does one aligned to its top or
  /// bottom edge, which a stacked layout could not honour.
  bool _stacksWhenNarrow(List<Widget> children) =>
      _responsive &&
      (_crossAlign == DVCrossAlign.stretch ||
          _crossAlign == DVCrossAlign.center) &&
      !children.any((Widget child) => child is Flexible || _isInput(child) || _fills(child));

  /// A text field: it has no width of its own, so a row gives it the room the
  /// rest leaves, and never wraps it in a box that sizes it to its content.
  static bool _isInput(Widget child) => switch (_unwrapped(child)) {
        final DVText text => text._modifier?.inputValue == true,
        _ => false,
      };

  /// [child] without the KeyedSubtree _identified puts round a field.
  static Widget _unwrapped(Widget child) =>
      child is KeyedSubtree && child.key is _DVFieldKey ? child.child : child;

  /// A box that takes the room the rest leave (DVModifier.fill): a row that
  /// wrapped it would have no room left over to give it.
  ///
  /// Any primitive with a modifier chain, not only a DVBox: a DVText with
  /// fill() builds the same Expanded, and a row that took it for a plain
  /// child stacked it in an OverflowBar, where an Expanded cannot go -- a
  /// grey box in release (the hotel twin's month title, 22 Dec 2026).
  static bool _fills(Widget child) => switch (_unwrapped(child)) {
        final DVModifierChain chain => chain.chainModifier?.fillValue == true,
        _ => false,
      };

  /// How a debug message names [widget]: as the application wrote it.
  static String _debugNameOf(Widget widget) {
    String short(String text) =>
        text.length > 40 ? '${text.substring(0, 37)}...' : text;
    return switch (widget) {
      DVText(:final String text) => "DVText('${short(text)}')",
      DVBox() => widget._debugLabel,
      _ => widget.runtimeType.toString(),
    };
  }

  String get _debugLabel {
    final Widget? child = _child;
    if (child != null) return 'DVBox(${_debugNameOf(child)})';
    return switch (_layout) {
      _DVBoxLayout.vertical => 'DVBox.list',
      _DVBoxLayout.row => 'DVBox.row',
      _DVBoxLayout.grid => 'DVBox.grid',
      _DVBoxLayout.wrap => 'DVBox.wrap',
      _DVBoxLayout.stack => 'DVBox.stack',
      _DVBoxLayout.horizontalScrollable => 'DVBox.horizontalScrollable',
      _DVBoxLayout.masonry => 'DVBox.masonry',
      _DVBoxLayout.twoPane => 'DVBox.twoPane',
      _DVBoxLayout.threePane => 'DVBox.threePane',
    };
  }

  /// This box's name in a debug message. A DVText draws its box half with a
  /// DVBox, and the application wrote the DVText.
  String _debugName(BuildContext context) {
    Widget? parent;
    context.visitAncestorElements((Element element) {
      parent = element.widget;
      return false;
    });
    final Widget? owner = parent;
    return owner is DVText ? _debugNameOf(owner) : _debugLabel;
  }

  /// In a debug build, explains a list or row with a fill() child that was
  /// given no room along its own axis, and a grid given no width to share
  /// between its columns. Flutter's own error for both names a RenderFlex.
  Widget _debugBounds(Widget result, List<Widget> children) {
    Widget checked = result;
    assert(() {
      final bool row = _layout == _DVBoxLayout.row;
      if (row || _layout == _DVBoxLayout.vertical) {
        final Widget? filling = children.where(_fills).firstOrNull;
        if (filling == null) return true;
        final String name = _debugNameOf(_unwrapped(filling));
        checked = DVDebugLayoutBounds(
          needsWidth: row,
          needsHeight: !row,
          message: (bool _) => row
              ? 'DVModifier.fill() on $name has no room to fill: its DVBox.row '
                  'has no width limit (it is inside a horizontal scroll, or a '
                  'row that grows with its content). fill() takes the width '
                  'the other children of a row leave, and a row with no width '
                  'limit leaves none. Remove fill(), or give the row a width '
                  'with .width(...), or fill() on the row itself in the list '
                  'or row around it. A release build draws this as a grey box '
                  'with no message.'
              : 'DVModifier.fill() on $name has no room to fill: its DVBox.list '
                  'has no height limit (it is inside something that scrolls, '
                  'or a list that grows with its content). fill() takes the '
                  'height the other children of a list leave, and a list with '
                  'no height limit leaves none. Remove fill(), or give the '
                  'list a height with .height(...), or put it where the page '
                  'does not scroll. A release build draws this as a grey box '
                  'with no message.',
          child: result,
        );
      } else if (_layout == _DVBoxLayout.grid) {
        checked = DVDebugLayoutBounds(
          needsWidth: true,
          needsHeight: false,
          message: (bool _) => 'DVBox.grid has no width limit: it is inside a '
              'DVBox.row or a horizontal scroll, which lets each child be as '
              'wide as it likes, and a grid shares its width out between its '
              'columns. Give the grid .fill() so it takes the width the row '
              'leaves, or a fixed .width(...). A release build draws this as '
              'a grey box with no message.',
          child: result,
        );
      }
      return true;
    }());
    return checked;
  }

  /// A row where the children fit, and a column, in order, where they do not.
  Widget _adaptiveRow(List<Widget> children) {
    final Widget bar = OverflowBar(
      spacing: _spacing,
      overflowSpacing: _spacing,
      alignment: _mainAxisAlignment,
      overflowAlignment: OverflowBarAlignment.start,
      children: children,
    );
    // A packed row stays as wide as its children, as a Row with
    // MainAxisSize.min is: OverflowBar on its own takes the whole width.
    return _mainAxisSize == MainAxisSize.min ? IntrinsicWidth(child: bar) : bar;
  }

  Widget _buildThreePane(BuildContext context, List<Widget> children) {
    if (children.length != 3) {
      throw ArgumentError.value(children.length, 'children',
          'DVBox.threePane takes exactly three panes');
    }
    final MediaQueryData media = MediaQuery.of(context);
    final bool rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    // Each pane is a screen of its own, and is read in its place in the
    // list whatever the direction lays it out in.
    Widget pane(int i) => Semantics(
          sortKey: OrdinalSortKey(i.toDouble()),
          child: MediaQuery(
            data: media.copyWith(displayFeatures: const <ui.DisplayFeature>[]),
            child: children[i],
          ),
        );
    final List<Widget> p = <Widget>[pane(0), pane(1), pane(2)];
    // Two stacked in one place, for a side two panes share.
    Widget pair(Widget a, Widget b) => Column(
          crossAxisAlignment: .stretch,
          children: <Widget>[
            Expanded(child: a),
            SizedBox(height: _spacing),
            Expanded(child: b),
          ],
        );
    final List<Widget> sides = _oneFold == DVThreePaneFold.firstAlone
        ? <Widget>[p[0], pair(p[1], p[2])]
        : <Widget>[pair(p[0], p[1]), p[2]];

    // Laid out left to right or top to bottom in window space: the folds are
    // where they are, whatever the language reads.
    Widget across(bool vertical, List<Widget> parts, List<Rect> creases) {
      final List<Widget> ordered =
          vertical && rtl ? parts.reversed.toList() : parts;
      final double end = vertical ? media.size.width : media.size.height;
      final List<Widget> out = <Widget>[];
      double at = 0;
      for (int i = 0; i < ordered.length; i++) {
        final bool last = i == ordered.length - 1;
        final double start = last ? end : (vertical ? creases[i].left : creases[i].top);
        final double extent = (start - at).clamp(0, double.infinity);
        out.add(vertical
            ? SizedBox(width: extent, child: ordered[i])
            : SizedBox(height: extent, child: ordered[i]));
        if (!last) {
          final Rect c = creases[i];
          out.add(vertical ? SizedBox(width: c.width) : SizedBox(height: c.height));
          at = vertical ? c.right : c.bottom;
        }
      }
      return vertical
          ? Row(
              textDirection: .ltr,
              crossAxisAlignment: .stretch,
              children: out)
          : Column(crossAxisAlignment: .stretch, children: out);
    }

    final List<DVFold> folds = context.screen.folds;
    if (folds.length >= 2) {
      final bool vertical = folds.first.isVertical;
      final List<Rect> creases = <Rect>[
        for (final DVFold f in folds)
          if (f.isVertical == vertical) f.bounds,
      ]..sort((Rect a, Rect b) =>
          vertical ? a.left.compareTo(b.left) : a.top.compareTo(b.top));
      if (creases.length >= 2) return across(vertical, p, creases.take(2).toList());
    }
    if (folds.isNotEmpty) {
      final DVFold fold = folds.first;
      return across(fold.isVertical, sides, <Rect>[fold.bounds]);
    }
    if (context.screen.isDesktop) {
      return Row(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Expanded(child: p[0]),
          SizedBox(width: _spacing),
          Expanded(child: p[1]),
          SizedBox(width: _spacing),
          Expanded(child: p[2]),
        ],
      );
    }
    if (context.screen.isAtLeastTablet) {
      return Row(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Expanded(child: sides[0]),
          SizedBox(width: _spacing),
          Expanded(child: sides[1]),
        ],
      );
    }
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: <Widget>[
        p[0],
        SizedBox(height: _spacing),
        p[1],
        SizedBox(height: _spacing),
        p[2],
      ],
    );
  }

  Widget _buildTwoPane(BuildContext context, List<Widget> children) {
    if (children.length != 2) {
      throw ArgumentError.value(children.length, 'children',
          'DVBox.twoPane takes exactly two panes');
    }
    final MediaQueryData media = MediaQuery.of(context);
    // Each pane is a screen of its own: no fold runs through it.
    Widget pane(Widget child) => MediaQuery(
          data: media.copyWith(displayFeatures: const <ui.DisplayFeature>[]),
          child: child,
        );
    final Widget first = pane(children[0]);
    final Widget second = pane(children[1]);
    final List<DVFold> folds = context.screen.folds;
    if (folds.isNotEmpty) {
      final DVFold fold = folds.first;
      final Rect crease = fold.bounds;
      if (fold.isVertical) {
        return Row(
          crossAxisAlignment: .stretch,
          children: <Widget>[
            SizedBox(width: crease.left, child: first),
            SizedBox(width: crease.width),
            Expanded(child: second),
          ],
        );
      }
      return Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          SizedBox(height: crease.top, child: first),
          SizedBox(height: crease.height),
          Expanded(child: second),
        ],
      );
    }
    if (context.screen.isAtLeastTablet) {
      return Row(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Expanded(child: first),
          SizedBox(width: _spacing),
          Expanded(child: second),
        ],
      );
    }
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: <Widget>[first, SizedBox(height: _spacing), second],
    );
  }

  Widget _buildDynamicCollection(
    BuildContext context,
    List<T> items,
    Widget Function(BuildContext, T) builder,
  ) {
    switch (_layout) {
      case _DVBoxLayout.twoPane:
        return _buildTwoPane(
            context, [for (final item in items) builder(context, item)]);
      case _DVBoxLayout.threePane:
        return _buildThreePane(
            context, [for (final item in items) builder(context, item)]);
      case _DVBoxLayout.grid:
        return GridView.builder(
          itemCount: items.length,
          shrinkWrap: !_scrollable,
          physics: _scrollable ? null : const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _columnsFor(context, items.length),
            mainAxisSpacing: _spacing,
            crossAxisSpacing: _spacing,
          ),
          itemBuilder: (context, index) => builder(context, items[index]),
        );
      case _DVBoxLayout.horizontalScrollable:
        return SizedBox(
          height: _modifier?.heightValue ?? 180,
          child: ListView.separated(
            scrollDirection: .horizontal,
            itemCount: items.length,
            itemBuilder: (context, index) => builder(context, items[index]),
            separatorBuilder: (_, __) => SizedBox(width: _spacing),
          ),
        );
      case _DVBoxLayout.wrap:
        return Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          alignment: _wrapAlignment,
          crossAxisAlignment: _wrapCrossAlignment,
          children: [for (final item in items) builder(context, item)],
        );
      case _DVBoxLayout.stack:
        return Stack(
          children: [for (final item in items) builder(context, item)],
        );
      case _DVBoxLayout.row:
        final List<Widget> built = <Widget>[
          for (final item in items) builder(context, item),
        ];
        if (_stacksWhenNarrow(built)) return _adaptiveRow(built);
        return Row(
          mainAxisSize: _mainAxisSize,
          mainAxisAlignment: _mainAxisAlignment,
          children: _spaced(built),
        );
      case _DVBoxLayout.masonry:
        return _buildMasonry(
            context, [for (final item in items) builder(context, item)]);
      case _DVBoxLayout.vertical:
        return ListView.separated(
          itemCount: items.length,
          shrinkWrap: !_scrollable,
          physics: _scrollable ? null : const NeverScrollableScrollPhysics(),
          itemBuilder: (context, index) => builder(context, items[index]),
          separatorBuilder: (_, __) => SizedBox(height: _spacing),
        );
    }
  }

  Widget _buildMasonry(BuildContext context, List<Widget> children) {
    final int count = _columnsFor(context, children.length);
    final columns = List.generate(count, (_) => <Widget>[]);
    for (int i = 0; i < children.length; i++) {
      columns[i % count].add(children[i]);
    }
    return Row(
      crossAxisAlignment: .start,
      children: [
        for (int i = 0; i < columns.length; i++)
          Expanded(
            child: Column(
              mainAxisSize: .min,
              children: _spaced(columns[i]),
            ),
          ),
      ],
    );
  }

  /// [children] with every row after the first [keep] built only when it
  /// comes near the screen (DVNearScreen), for a collection longer than 24.
  List<Widget> _nearScreen(List<Widget> children, {required int keep}) {
    if (children.length <= 24 || DVLazyLists.buildWhole) return children;
    return <Widget>[
      for (int index = 0; index < children.length; index++)
        // The first rows are built at once, and get a layer of their own too.
        index < keep
            ? RepaintBoundary(key: _carriedKey(children[index]), child: children[index])
            : DVNearScreen(key: _carriedKey(children[index]), child: children[index]),
    ];
  }

  /// [children] with a key on every field that has none: its label, and how
  /// many fields before it in this collection carry the same label.
  ///
  /// Flutter matches a collection's children to what was built before by
  /// type and key, top first. Fields with no key are matched by position, so
  /// a line put above them -- "Check the fields marked below." -- is a DVText
  /// matched to the first field's element, the first field is matched to the
  /// second's, and so on down: each field takes the next one's state, focus
  /// and semantics node. A screen reader then read "Your name" twice and put
  /// "Subject" on the Message box, and Tab walked a loop (the contact
  /// module, 29 Dec 2026). With a key the line stops the match from the top,
  /// the fields are matched from the bottom, and only the line is new.
  ///
  /// A key the application gave is left alone, and carried through the
  /// wrappers a collection adds (_carriedKey).
  static List<Widget> _identified(List<Widget> children) {
    List<Widget>? keyed;
    Map<String, int>? seen;
    for (int index = 0; index < children.length; index++) {
      final Widget child = children[index];
      if (child.key != null) continue;
      final String? name = _fieldName(child, 0);
      if (name == null) continue;
      seen ??= <String, int>{};
      final int before = seen[name] = (seen[name] ?? -1) + 1;
      keyed ??= List<Widget>.of(children);
      keyed[index] = KeyedSubtree(key: _DVFieldKey(name, before), child: child);
    }
    return keyed ?? children;
  }

  /// The name of the field [widget] is, or holds: a text field's label (or
  /// its hint), a choice's or a switch's label, looked for through boxes
  /// that wrap one. Null for anything else, a collection of fields included.
  static String? _fieldName(Widget widget, int depth) {
    if (depth > 6) return null;
    switch (widget) {
      case DVText(:final DVModifier? _modifier) when _modifier?.inputValue == true:
        return 'input:${_modifier!.inputLabelValue ?? _modifier.inputHintValue ?? ''}';
      case DVSwitch(:final String label):
        return 'switch:$label';
      case DVChoice<Object?>(:final String? label) when label != null:
        return 'choice:$label';
      case KeyedSubtree(:final Widget child):
        return _fieldName(child, depth + 1);
      case DVBox():
        // A box round one field is that field. A collection of fields is
        // not one of them: named after its first field, it was renamed when
        // a field was put first in it, and every field of the group was
        // built again from nothing. Its fields are keyed inside it.
        final Widget? only = widget._child;
        return only == null ? null : _fieldName(only, depth + 1);
      default:
        return null;
    }
  }

  /// The key a wrapper takes from the child it wraps, so a key survives the
  /// Expanded, RepaintBoundary or DVNearScreen a collection puts round its
  /// child. A global key is not copied (it would be in the tree twice); it
  /// is wrapped in a local one instead.
  static Key? _carriedKey(Widget child) => switch (child.key) {
        null => null,
        final GlobalKey global => ValueKey<GlobalKey>(global),
        final Key local => local,
      };

  /// [children] as a list that builds, lays out and paints only the rows near
  /// the screen and lets go of the ones scrolled far away. Each row keeps its
  /// own layer (ListView adds a repaint boundary per row), so a scroll moves
  /// layers instead of re-recording them, as the whole-page RepaintBoundary
  /// did. Cross-axis alignment is kept: a list's rows take the full width
  /// only when it stretches them.
  Widget _lazyList(List<Widget> children) {
    final AlignmentDirectional? across = switch (_crossAlign) {
      DVCrossAlign.stretch => null,
      DVCrossAlign.start => AlignmentDirectional.centerStart,
      DVCrossAlign.center => AlignmentDirectional.center,
      DVCrossAlign.end => AlignmentDirectional.centerEnd,
    };
    Widget row(int index) {
      final Widget child = children[index];
      return across == null ? child : Align(key: _carriedKey(child), alignment: across, child: child);
    }

    // Rows are found again by their key, not their place: a line put
    // above a field must not hand the field's state to the row below
    // (_identified).
    final Map<Key, int> keyed = <Key, int>{
      for (int index = 0; index < children.length; index++)
        if (_carriedKey(children[index]) case final Key key) key: index,
    };

    // On the web the rows not built yet are built while the page is idle,
    // for screen readers and the browser's find: see lazy_list_view.dart.
    return DVLazyListView(
      itemCount: children.length,
      itemBuilder: (BuildContext context, int index) => row(index),
      findItemIndex: keyed.isEmpty ? null : (Key key) => keyed[key],
      itemExtentBuilder: _itemExtentBuilder,
      separatorExtent: _spacing,
      separatorBuilder: _spacing <= 0 ? null : (BuildContext context, int index) => SizedBox(height: _spacing),
    );
  }

  Widget _maybeScrollable(Widget child) {
    if (!_scrollable || _layout == _DVBoxLayout.horizontalScrollable) {
      return child;
    }
    // A layer of its own, so a scroll moves the content instead of
    // re-recording all of it: SingleChildScrollView paints its child inside
    // its own paint, and a page is usually one long scrollable column.
    return SingleChildScrollView(child: RepaintBoundary(child: child));
  }

  List<Widget> _spaced(List<Widget> children) {
    if (children.length < 2 || _spacing <= 0) return children;
    final result = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      result.add(children[i]);
      if (i != children.length - 1) {
        result.add(_layout == _DVBoxLayout.row ||
                _layout == _DVBoxLayout.horizontalScrollable
            ? SizedBox(width: _spacing)
            : SizedBox(height: _spacing));
      }
    }
    return result;
  }

  CrossAxisAlignment get _crossAxisAlignment => switch (_crossAlign) {
        DVCrossAlign.stretch => CrossAxisAlignment.stretch,
        DVCrossAlign.start => CrossAxisAlignment.start,
        DVCrossAlign.center => CrossAxisAlignment.center,
        DVCrossAlign.end => CrossAxisAlignment.end,
      };

  MainAxisSize get _mainAxisSize =>
      _align == DVAlign.start ? MainAxisSize.min : MainAxisSize.max;

  MainAxisAlignment get _mainAxisAlignment => switch (_align) {
        DVAlign.start => MainAxisAlignment.start,
        DVAlign.center => MainAxisAlignment.center,
        DVAlign.end => MainAxisAlignment.end,
        DVAlign.spaceBetween => MainAxisAlignment.spaceBetween,
        DVAlign.spaceAround => MainAxisAlignment.spaceAround,
        DVAlign.spaceEvenly => MainAxisAlignment.spaceEvenly,
      };

  /// How many columns to actually draw, on this screen, for this many items.
  ///
  /// [_columns] is a ceiling rather than a count. Three columns is a good
  /// desktop layout and a broken phone one, and a primitive that cannot tell
  /// the difference pushes the measurement out to every call site -- which is
  /// where responsive layout goes to die, because the call site ships before
  /// anyone opens it on a phone.
  ///
  /// Capped by the number of children as well: two cards in a three-column
  /// grid should occupy the row, not two thirds of it.
  int _columnsFor(BuildContext context, int itemCount) {
    final int ceiling = _columns < 1 ? 1 : _columns;
    if (!_responsive) return ceiling;

    final int forWidth = context.screen.value<int>(
      mobile: 1,
      tablet: 2,
      desktop: ceiling,
    );
    final int columns = forWidth < ceiling ? forWidth : ceiling;
    if (itemCount > 0 && itemCount < columns) return itemCount;
    return columns < 1 ? 1 : columns;
  }
}


/// Rebuilds its child with whether the pointer is over it.
///
/// Framework-internal, and stateful because pointer-over is per-element state
/// with no other home. Application code does not write one of these; it says
/// `DVModifier().hover(...)`.
class _DVHoverRegion extends StatefulWidget {
  const _DVHoverRegion({required this.builder, this.onChanged});

  final Widget Function(BuildContext context, bool hovered) builder;

  /// Told about the change as well as restyling, so one MouseRegion serves
  /// both and asking for one does not lose the other.
  final ValueChanged<bool>? onChanged;

  @override
  State<_DVHoverRegion> createState() => _DVHoverRegionState();
}

class _DVHoverRegionState extends State<_DVHoverRegion> {
  bool _over = false;

  void _set(bool over) {
    if (_over == over) return;
    setState(() => _over = over);
    widget.onChanged?.call(over);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => _set(true),
        onExit: (_) => _set(false),
        child: widget.builder(context, _over),
      );
}

/// Fades and rises its child into view, once.
///
/// Laid out at full size from the first frame: only opacity and offset
/// animate, so nothing reflows and the scrollbar does not jump while the page
/// settles.
class _DVReveal extends StatefulWidget {
  const _DVReveal({required this.child, required this.delay, this.order = 0});

  final Widget child;
  final Duration delay;

  /// The place in a staggered row: waits this many `DVMotion.revealStep`s.
  final int order;

  @override
  State<_DVReveal> createState() => _DVRevealState();
}

class _DVRevealState extends State<_DVReveal> {
  bool _shown = false;
  bool _scheduled = false;

  /// Whether the first position check has run. Until it has, the box is
  /// drawn fully visible: on the web the server-rendered document is on
  /// screen when Flutter takes over, and a first frame at opacity 0 would
  /// blank the very content the reader is looking at.
  bool _settled = false;

  /// On the first screen when it was first laid out: shown at once, with no
  /// animation, because it was already being read.
  bool _firstScreen = false;
  Timer? _failsafe;
  Timer? _stagger;

  Duration get _wait {
    final int order = widget.order < 0 ? 0 : (widget.order > 12 ? 12 : widget.order);
    return widget.delay + DVMotion.of(context).revealStep * order;
  }

  void _reveal() {
    if (_scheduled) return;
    _scheduled = true;
    // No timer at all for the common case. A zero delay scheduled through
    // Future.delayed still leaves a pending timer behind, which outlives a
    // disposed tree -- it fails a widget test, and in an application it is a
    // callback holding a State that is already gone.
    final Duration wait = _wait;
    if (wait == Duration.zero) {
      setState(() => _shown = true);
      return;
    }
    _stagger?.cancel();
    _stagger = Timer(wait, () {
      if (mounted) setState(() => _shown = true);
    });
  }

  void _check() {
    if (!mounted || _shown || _scheduled) return;
    final RenderObject? box = context.findRenderObject();
    // No size yet. On web the first frames arrive before layout, so this is
    // the normal case on load rather than an edge -- and retrying is what
    // makes it recoverable. Until then the box stays visible (fails open).
    if (box is! RenderBox || !box.hasSize) return;

    final double top = box.localToGlobal(Offset.zero).dy;
    final double height = MediaQuery.sizeOf(context).height;
    if (!_settled) {
      // The first look decides. Anything already on screen is shown as it
      // is, for good; only what is below the fold is put away -- invisibly,
      // since nobody can see it -- to rise in when it is scrolled to.
      setState(() {
        _settled = true;
        if (top < height) {
          // Settled for good: nothing left for the fail-safe to rescue.
          _failsafe?.cancel();
          _firstScreen = true;
          _shown = true;
          _scheduled = true;
        }
      });
      return;
    }
    // A little above the bottom edge: any earlier and the animation finishes
    // before it is on screen, any later and the reader watches it happen
    // instead of arriving to it already done.
    if (top < height * 0.88) _reveal();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    // Fails open. If the check never gets a usable position -- no scrollable
    // ancestor, a layout it does not anticipate -- the content appears
    // anyway. A decoration that can permanently hide a section is a worse bug
    // than no decoration.
    // Not when motion is off: the box is simply there and nothing can hide it.
    if (DVMotion.allowed(context)) {
      _failsafe ??= Timer(const Duration(milliseconds: 1600), () {
        if (mounted) _reveal();
      });
    }
  }

  @override
  void dispose() {
    _failsafe?.cancel();
    _stagger?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing at all when the reader has asked for less movement, or the
    // app or this section turned motion off: no wrapper, no animation, no
    // delay before the content is there.
    if (!DVMotion.allowed(context)) return widget.child;

    if (!_shown) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }

    // Visible before the first look and for the first screen; animated only
    // for what arrives by scrolling.
    final bool visible = _shown || !_settled;
    final bool still = !_settled || _firstScreen || !_shown;
    final Widget animated = AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, 0.26),
        duration: still ? Duration.zero : const Duration(milliseconds: 620),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: still ? Duration.zero : const Duration(milliseconds: 520),
          curve: Curves.easeOut,
          // Load-bearing. Opacity 0 drops its children from the semantics
          // tree, and a reveal starts every section below the fold at 0 --
          // so the crawler-visible HTML, which is built from that tree, would
          // lose every section the reader has not reached.
          alwaysIncludeSemantics: true,
          child: widget.child,
        ));

    // Watched only while there is something to find out. A revealed section
    // that kept listening would ask the render tree for its position on
    // every scroll notification, for as long as the page is open, to answer
    // a question that was settled once; a long page is a dozen of them, and
    // the reader is scrolling at the time.
    if (_shown) return animated;

    return NotificationListener<ScrollNotification>(
      // False: this is watching, not consuming. True would stop the
      // notification reaching the scrollbar and any reveal above it.
      onNotification: (ScrollNotification notification) {
        _check();
        return false;
      },
      child: animated,
    );
  }
}

/// What a form's fields share: which one is last, what Enter does from here,
/// and where the focus goes when a submit is refused.
///
/// [DVForm] puts every one of its fields inside one of these, and so does
/// [DVForm.builder] -- which is why a builder form's fields chain with Enter
/// and submit from the last one without the builder knowing anything about
/// it. An application's own form wraps itself in one.
///
/// Nothing in an application has to be told about it: a field finds the scope
/// above it, and a field outside one behaves the way a lone text field always
/// did.
class DVFormScope extends StatefulWidget {
  const DVFormScope({super.key, required this.child, this.onSubmit});

  final Widget child;

  /// What Enter from the last field does, and what the form's own submit
  /// control does.
  final VoidCallback? onSubmit;

  @override
  State<DVFormScope> createState() => _DVFormScopeState();
}

/// The fields above a [DVFormScope], in the order they are drawn.
///
/// The list is what makes Enter move to the next field rather than the next
/// focusable widget on the page: a field's action button is drawn inside it,
/// so "the next field" and "the next focusable thing" are not the same thing.
///
/// Fields register as they are first built, which is not the order they are
/// drawn in once a field is put above the others: the new one registered
/// last, so it was "last" at the top of the form, Enter in it submitted, and
/// Enter in the field drawn last jumped back up to it. So the list is put in
/// the order of the tree -- the order a column, a row and Tab read -- after
/// every frame that adds or removes a field, and again before Enter uses it.
class _DVFormScopeState extends State<DVFormScope> {
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'DVFormScope');

  /// The focus node of each field, in the order they are drawn (_inTreeOrder).
  final List<FocusNode> _fields = <FocusNode>[];

  /// Which field is last, by position in [_fields].
  ///
  /// A field cannot answer this for itself while it builds: it has registered,
  /// so it is trivially the last of everything it can see, and every field
  /// would draw itself as the last. So the scope publishes the answer once the
  /// frame that collected the fields is over, and the fields that guessed wrong
  /// redraw with the action key that is true. A field outside a scope is the
  /// last field of a form of one, which is what it always was.
  final ValueNotifier<int> _lastField = ValueNotifier<int>(-1);

  bool _publishing = false;

  @override
  void dispose() {
    _lastField.dispose();
    _scope.dispose();
    super.dispose();
  }

  /// Called by a field as it builds.
  ///
  /// Not in a build method of its own, and not by asking a caller: a form
  /// that had to register its fields could get the order wrong, and the wrong
  /// order here is Enter jumping backwards.
  void register(FocusNode field) {
    if (_fields.contains(field)) return;
    _fields.add(field);
    _publishLastField();
  }

  void unregister(FocusNode field) {
    if (_fields.remove(field)) _publishLastField();
  }

  /// Tells the fields which one is last, once this frame has drawn them all.
  ///
  /// After the frame rather than during it: a field asking this in its own
  /// build would be building before its later siblings exist.
  void _publishLastField() {
    if (_publishing) return;
    _publishing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _publishing = false;
      if (!mounted) return;
      final FocusNode? lastBefore = _fields.isEmpty ? null : _fields.last;
      _inTreeOrder();
      final int last = _fields.isEmpty ? -1 : _fields.length - 1;
      if (_lastField.value != last) {
        _lastField.value = last;
      } else if (!identical(lastBefore, _fields.isEmpty ? null : _fields.last)) {
        // The same count, another field last: the fields still redraw.
        _lastField.value = -1;
        _lastField.value = last;
      }
    });
  }

  /// Puts [_fields] in the order their fields are in the tree below this
  /// scope. A field whose element cannot be found keeps its place at the end.
  void _inTreeOrder() {
    if (_fields.length < 2 || !mounted) return;
    final Map<Element, FocusNode> byElement = <Element, FocusNode>{
      for (final FocusNode field in _fields)
        if (field.context case final Element element) element: field,
    };
    final List<FocusNode> ordered = <FocusNode>[];
    void visit(Element element) {
      final FocusNode? field = byElement[element];
      if (field != null) ordered.add(field);
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    for (final FocusNode field in _fields) {
      if (!ordered.contains(field)) ordered.add(field);
    }
    _fields
      ..clear()
      ..addAll(ordered);
  }

  /// What a field listens to for the answer, which is a [ValueListenable]
  /// because the answer changes without the scope rebuilding.
  ValueListenable<int> get lastField => _lastField;

  /// Whether [field] is the last field of this form.
  bool isLast(FocusNode field) =>
      _lastField.value >= 0 &&
      _lastField.value == _fields.length - 1 &&
      identical(_fields.last, field);

  /// Moves the focus on to the next field. False when this was the last one,
  /// which is the form's cue to submit instead.
  bool focusNext(FocusNode field) {
    _inTreeOrder();
    final int at = _fields.indexOf(field);
    if (at < 0 || at + 1 >= _fields.length) return false;
    _fields[at + 1].requestFocus();
    return true;
  }

  /// The focus node of the field called [label], or null when this form has no
  /// such field.
  FocusNode? fieldNamed(String? label) {
    if (label == null) return null;
    for (final FocusNode field in _fields) {
      if (field.debugLabel == label) return field;
    }
    return null;
  }

  /// The first field of this form, for a refused submit that names none.
  FocusNode? get first {
    _inTreeOrder();
    return _fields.isEmpty ? null : _fields.first;
  }

  void submit() => widget.onSubmit?.call();

  @override
  Widget build(BuildContext context) =>
      FocusScope(node: _scope, child: widget.child);
}

/// Finds the form a field is part of, if it is part of one.
extension _DVFormScopeLookup on BuildContext {
  _DVFormScopeState? get formScope =>
      findAncestorStateOfType<_DVFormScopeState>();
}

/// A thing somebody can press, built as a control rather than as a picture of
/// one.
///
/// Every `onTap`/`onPressed`/`semanticButton` in Dartvel lands here, so the
/// keyboard, a remote and a switch user get the same answer as a pointer:
/// the control takes the focus, Enter and Space press it, it announces itself
/// as a button with the name the caller gave it, and it draws a ring on itself
/// while it holds the focus.
///
/// Without this, `DVText('Sign in').modifier(DVModifier().onTap(submit))` was
/// reachable by nothing but a finger -- no node in the tab order, no key, and
/// a screen reader told there was a label on a piece of text. That is not a gap
/// in an application's own code: it is what the modifier chain produced.
///
/// Enter and Space are both handled because Flutter binds them differently by
/// platform (see `ButtonActivateIntent` on the web and `ActivateIntent`
/// elsewhere). Answering one is a button that does nothing on the other, and
/// which one a reader gets is not something the framework gets to choose.
/// Switch control's `ActivateIntent` lands on the same pair, so a switch user
/// presses this too.
class _DVPressable extends StatefulWidget {
  const _DVPressable({
    required this.onTap,
    this.onLongPress,
    this.onHoldStart,
    this.onHoldEnd,
    required this.child,
    required this.name,
    this.tooltip,
    this.site,
    this.button = true,
    this.borderRadius,
    this.ringColor,
    this.trackEvent,
    this.untracked = false,
  });

  /// The focus ring's colour from `.focusRing(...)`, else the nearest
  /// DVMotion's, else the framework blue.
  final Color? ringColor;

  /// The event a press is counted as, instead of a click.
  final String? trackEvent;

  /// Whether presses are left out of interaction analytics.
  final bool untracked;

  /// The tooltip, when the application gave one other than the name.
  final String? tooltip;

  /// The file and line that wrote the tap, for the error a nameless icon gets.
  final String? site;

  final VoidCallback onTap;

  /// A second action on a long press, or null for none.
  final VoidCallback? onLongPress;

  /// A control that works while held (see `DVModifier.onHold`): started when
  /// the press starts, ended however it ends. Both or neither.
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;

  bool get held => onHoldStart != null && onHoldEnd != null;

  final Widget child;

  /// What a reader is told this control is called. Used as the key for the
  /// focus ring, so a test can find the ring without knowing the tree.
  final String? name;

  /// Announced as a button. A caller that did not say gets a button, because
  /// a tap callback on a piece of text is one.
  final bool button;

  final BorderRadiusGeometry? borderRadius;

  @override
  State<_DVPressable> createState() => _DVPressableState();
}

class _DVPressableState extends State<_DVPressable> {
  bool _focused = false;

  bool _holding = false;
  Timer? _pulse;

  /// How long a screen reader's activation of a held control lasts: a reader
  /// cannot hold, so it is given a short press.
  static const Duration _pulseLength = Duration(milliseconds: 350);

  void _holdStart() {
    if (_holding) return;
    _holding = true;
    dvInteractionTapped(
      name: widget.name ?? _resolved ?? widget.tooltip,
      track: widget.trackEvent,
      untracked: widget.untracked,
    );
    widget.onHoldStart!();
  }

  void _holdEnd() {
    _pulse?.cancel();
    _pulse = null;
    if (!_holding) return;
    _holding = false;
    widget.onHoldEnd!();
  }

  /// The name [DVTooltipTarget] resolved for this control -- the words inside
  /// it when the application gave none -- which a press is counted under.
  String? _resolved;

  /// A press, by pointer, key or screen reader: counted (with consent, see
  /// `dartvel.analytics.interactions`), then handed to the application.
  void _tap() {
    if (widget.held) {
      // Switch control, a screen reader or an `ActivateIntent`: a short press.
      _holdStart();
      _pulse?.cancel();
      _pulse = Timer(_pulseLength, _holdEnd);
      return;
    }
    dvInteractionTapped(
      name: widget.name ?? _resolved ?? widget.tooltip,
      track: widget.trackEvent,
      untracked: widget.untracked,
    );
    widget.onTap();
  }

  /// Named for the control, the way a field is named for its label. What the
  /// keyboard is on is otherwise unnameable from a test, and a test that
  /// cannot say what it focused asserts nothing about focus order.
  late final FocusNode _focus = FocusNode(
    debugLabel: 'control:${widget.name}',
    skipTraversal: false,
  );

  @override
  void dispose() {
    // A press still down when the control goes ends here, so what it started
    // (a camera panning) never runs on with nothing left to stop it.
    _holdEnd();
    _focus.dispose();
    super.dispose();
  }

  /// The keys that press a focused control, on every platform.
  ///
  /// Outside `Focus`: an intent is looked up by walking up from wherever the
  /// focus actually is, so an actions map inside the focused widget's subtree
  /// is one nothing finds.
  Map<Type, Action<Intent>> _activate() => <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (ActivateIntent _) {
            _tap();
            return null;
          },
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (ButtonActivateIntent _) {
            _tap();
            return null;
          },
        ),
      };

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (widget.held) {
      final bool pressKey = event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter ||
          event.logicalKey == LogicalKeyboardKey.space;
      if (!pressKey) return KeyEventResult.ignored;
      if (event is KeyDownEvent) _holdStart();
      if (event is KeyUpEvent) _holdEnd();
      // Key repeat is the same press, not another one.
      return KeyEventResult.handled;
    }
    // Key up must not press it again, and neither must a key this control has
    // no business answering -- an arrow key belongs to the page.
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    return switch (event.logicalKey) {
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter ||
      LogicalKeyboardKey.space =>
        _press(),
      _ => KeyEventResult.ignored,
    };
  }

  KeyEventResult _press() {
    _tap();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // The name is one string doing three jobs -- the tooltip, the screen
    // reader's label, and the HTML's title/aria-label -- so a control cannot
    // say one thing to a mouse and another to a reader. It is the name the
    // application gave, else the tooltip it gave, else the words inside.
    // The tooltip shows the tooltip; the node below carries the name. They
    // differ when a control with text has a longer tooltip: the reader hears
    // the words on screen and still gets the longer words on hover.
    return DVTooltipTarget(
      label: widget.tooltip ?? widget.name,
      site: widget.site,
      longPressShows: widget.onLongPress == null && !widget.held,
      builder: _control,
      child: widget.child,
    );
  }

  Widget _control(BuildContext context, String? resolved) {
    _resolved = resolved;
    final Widget control = Actions(
      actions: _activate(),
      child: Focus(
        focusNode: _focus,
        // Can request focus: this is the point of the widget. Traversal is
        // left on, so Tab reaches it in the order it is drawn.
        skipTraversal: false,
        // [Focus] contributes a semantics node of its own, which stacks a
        // second, nameless button on top of the one below -- a reader
        // announces the control twice and [find.bySemanticsLabel] finds
        // nothing. The single node is the [Semantics] below, which is told
        // about focus by [focused].
        includeSemantics: false,
        onFocusChange: (bool value) {
          if (!value) _holdEnd();
          if (value != _focused && mounted) setState(() => _focused = value);
        },
        onKeyEvent: _onKey,
        child: Builder(
          builder: (BuildContext context) => Semantics(
            button: widget.button,
            enabled: true,
            label: widget.name ?? resolved,
            // The one action a reader is offered. Without it the node is a
            // button that a screen reader can see but not press, which is
            // worse than not being a button.
            onTap: _tap,
            onLongPress: widget.onLongPress,
            // [Focus] is told not to bring a node of its own, so the control
            // says here what a reader needs to hear: that this is focusable,
            // that it is the thing the keyboard is on, and that asking for the
            // focus should move it here. Without the last one a reader can see
            // the focus ring and cannot get to it.
            onFocus: _focus.requestFocus,
            focusable: true,
            focused: _focused,
            excludeSemantics: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: .opaque,
                // The gesture is not announced separately: the [Semantics]
                // above carries the one action a reader is offered, and two
                // nodes both claiming the tap is one too many.
                excludeFromSemantics: true,
                onTap: widget.held ? null : _tap,
                onLongPress: widget.onLongPress,
                child: Container(
                  // Keyed by the control rather than only when it holds the
                  // focus, so the widget under it is the same widget either
                  // way. A subtree that appeared and vanished with the focus
                  // would throw away whatever state was in it -- the caret in a
                  // field inside a box somebody can tap, say.
                  key: ValueKey<String>('dv-control:${resolved ?? widget.name}'),
                  // The ring is drawn by the control rather than taken from a
                  // theme that may not exist: an application that never
                  // installed Material widgets still gets a visible focus,
                  // because an invisible one is a keyboard user guessing.
                  foregroundDecoration: _focused
                      ? BoxDecoration(
                          border: Border.all(
                            color: widget.ringColor ??
                                DVMotion.of(context).focusRingColor ??
                                const Color(0xFF1D4ED8),
                            width: 2,
                          ),
                          borderRadius: widget.borderRadius,
                        )
                      : null,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.held) return control;
    // The press is the pointer going down and coming up, wherever it comes up:
    // dragging off a pad must not leave the camera panning.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _holdStart(),
      onPointerUp: (_) => _holdEnd(),
      onPointerCancel: (_) => _holdEnd(),
      child: control,
    );
  }
}

/// The editable form of [DVText], which needs state a stateless widget cannot
/// hold: a controller rebuilt every frame would reset the cursor on each
/// keystroke.
class _DVInputField extends StatefulWidget {
  final String value;
  final DVModifier modifier;

  const _DVInputField({required this.value, required this.modifier});

  @override
  State<_DVInputField> createState() => _DVInputFieldState();
}

class _DVInputFieldState extends State<_DVInputField>
    with DVPasswordRevealState<_DVInputField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);

  @override
  void initState() {
    super.initState();
    // A password field the server rendered may already hold what the person
    // typed before Flutter painted: kept, and handed to the form as an edit,
    // since that is what it was.
    final String? label = widget.modifier.inputLabelValue;
    if (label == null) return;
    // A readable field holding a record's value keeps it: only a field that
    // starts empty, or a password field, which always does, is one a person
    // could have been typing into.
    if (!widget.modifier.inputObscureText) {
      if (_controller.text.isNotEmpty) return;
      dvTakeOverServerField(label, _controller);
      final String typed = _controller.text;
      if (typed.isEmpty) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.modifier.inputChanged?.call(typed);
      });
      return;
    }
    final String? typed = takeOverServerField(label);
    if (typed == null) return;
    _controller.text = typed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.modifier.inputChanged?.call(typed);
    });
  }

  /// Named for the label the field is drawn with, so a form can put the focus
  /// back on the field a refused save named.
  late final FocusNode _focus = FocusNode(
    debugLabel: widget.modifier.inputLabelValue,
    skipTraversal: false,
  );

  _DVFormScopeState? _scope;
  bool get _obscure => widget.modifier.inputObscureText && !revealed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The form above this field, if there is one. Re-read on every dependency
    // change because a form is rebuilt rather than moved.
    final _DVFormScopeState? scope = context.formScope;
    if (identical(scope, _scope)) return;
    _scope?.lastField.removeListener(_fieldsChanged);
    _scope?.unregister(_focus);
    _scope = scope;
    _scope?.lastField.addListener(_fieldsChanged);
    _scope?.register(_focus);
  }

  /// The form now knows every field, so this one can say whether it is last.
  void _fieldsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(_DVInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the value when it changes underneath — a different record was
    // opened, or the model was reset — but never while it already matches
    // what is on screen, which is every keystroke the user makes.
    if (widget.value != oldWidget.value && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
    // A field that stopped obscuring its value has nothing to reveal, so the
    // eye goes with it rather than sitting there over readable text.
    if (!widget.modifier.inputObscureText) revealed = false;
  }

  @override
  void dispose() {
    _scope?.lastField.removeListener(_fieldsChanged);
    _scope?.unregister(_focus);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }


  /// Enter in this field: on to the next one, or the form's own submit.
  ///
  /// Three answers, in order of how specific they are: the next field, then
  /// the callback this field was given, then the form's own submit. The last
  /// one is what a generated field gets, and it is why Enter in the last field
  /// of a [DVForm] saves without the form having told that field anything.
  void _onSubmitted(String _) {
    if (_scope?.focusNext(_focus) ?? false) return;
    final VoidCallback? own = widget.modifier.inputSubmitted;
    if (own != null) {
      own();
      return;
    }
    _scope?.submit();
  }

  /// The control that reveals the value, or null when this field has none.
  ///
  /// Null for a field that is not obscured: an eye over readable text is a
  /// control that does nothing.
  Widget? _toggle() {
    final DVModifier modifier = widget.modifier;
    if (!modifier.inputObscureText) return null;
    final DVVisibilityToggle toggle = modifier.inputVisibilityToggle;
    if (toggle is DVNoneVisibilityToggle) return null;
    if (toggle is DVCustomVisibilityToggle) {
      return toggle.builder(context, _obscure, toggleRevealed);
    }
    return DVPasswordReveal(revealed: revealed, onPressed: toggleRevealed);
  }

  @override
  Widget build(BuildContext context) {
    final DVModifier modifier = widget.modifier;
    final _DVFormScopeState? scope = _scope;
    // A field that is not the last of a form offers Next on the keyboard: it
    // is what the key means here, and it is what makes Enter walk the form
    // rather than submit from the middle of it.
    final TextInputAction action = modifier.inputMultiline
        ? TextInputAction.newline
        : (scope != null && !scope.isLast(_focus)
            ? TextInputAction.next
            : TextInputAction.done);
    // The value is drawn in the style the modifier gives, as every other DVText
    // is; what it leaves unset comes from the theme, as before.
    final bool styled = modifier.textColor != null || modifier.fontSizeValue != null || modifier.fontWeightValue != null || modifier.letterSpacingValue != null || modifier.fontFamilyValue != null;
    final Widget field = TextField(
      controller: _controller,
      focusNode: _focus,
      obscureText: _obscure,
      style: styled
          ? TextStyle(
              color: modifier.textColor,
              fontSize: modifier.fontSizeValue,
              fontWeight: modifier.fontWeightValue,
              letterSpacing: modifier.letterSpacingValue,
              fontFamily: modifier.fontFamilyValue,
            )
          : null,
      maxLines: modifier.inputMultiline ? null : 1,
      minLines: modifier.inputMultiline ? 3 : 1,
      textInputAction: action,
      keyboardType: modifier.inputKind == null
          ? null
          : (modifier.inputMultiline
              ? TextInputType.multiline
              : modifier.inputKind!.keyboardType),
      autofillHints: modifier.inputKind?.autofillHints,
      textCapitalization:
          modifier.inputKind?.textCapitalization ?? TextCapitalization.none,
      decoration: InputDecoration(
        labelText: modifier.inputLabelValue,
        hintText: modifier.inputHintValue,
        helperText: modifier.inputErrorText == null
            ? modifier.inputHelperValue
            : null,
        // The message a refused save left on this field. Also read out with
        // it, so a reader is told what is wrong where they are rather than
        // being sent to a line under the form to find it.
        errorText: modifier.inputErrorText,
        suffixIcon: _toggle(),
      ),
      onChanged: modifier.inputChanged,
      onSubmitted: modifier.inputSubmitted == null && scope == null
          ? null
          : _onSubmitted,
    );
    if (modifier.inputKind != DVInputKind.smsCode) return field;
    return DVSmsCodeAutofill(onCode: _codeArrived, child: field);
  }

  /// A texted code read from the message: typed in, as the person would,
  /// then Enter -- the next field, or the submit.
  void _codeArrived(String code) {
    _controller.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    widget.modifier.inputChanged?.call(code);
    _onSubmitted(code);
  }
}

/// A grid's or a masonry's cells, each keyed one found again wherever it is
/// laid out.
///
/// A grid builds a row per [columns] cells and a masonry a column per
/// column, so a cell put first moves every cell after it into another row or
/// column. A local key is only matched among the children of one parent, so
/// a field moved to the next row lost its text, focus and semantics node as
/// surely as an unkeyed one. Each child with a key (a field's from
/// DVBox._identified, or the application's) is given a global key of its own
/// for as long as it is in the collection, and Flutter moves its element to
/// wherever the cell is drawn now. A child whose own key is global already
/// moves by itself; a key given twice is left to Flutter to report.
class _DVMovingCells extends StatefulWidget {
  const _DVMovingCells({required this.children, required this.builder});

  final List<Widget> children;
  final Widget Function(List<Widget> children) builder;

  @override
  State<_DVMovingCells> createState() => _DVMovingCellsState();
}

class _DVMovingCellsState extends State<_DVMovingCells> {
  final Map<Key, GlobalKey> _global = <Key, GlobalKey>{};

  @override
  Widget build(BuildContext context) {
    final Set<Key> present = <Key>{};
    final List<Widget> cells = <Widget>[
      for (final Widget child in widget.children)
        switch (child.key) {
          final LocalKey key when present.add(key) => KeyedSubtree(
              key: _global.putIfAbsent(key, () => GlobalKey(debugLabel: '$key')),
              child: child,
            ),
          _ => child,
        },
    ];
    _global.removeWhere((Key key, GlobalKey _) => !present.contains(key));
    return widget.builder(cells);
  }
}

/// The key DVBox gives a field that has none (DVBox._identified): what the
/// field is called, and how many fields before it in the same collection are
/// called the same, so two fields with one label are still two keys.
@immutable
class _DVFieldKey extends LocalKey {
  const _DVFieldKey(this.name, this.before);

  final String name;
  final int before;

  @override
  bool operator ==(Object other) =>
      other is _DVFieldKey && other.name == name && other.before == before;

  @override
  int get hashCode => Object.hash(name, before);

  @override
  String toString() => '[field $name #$before]';
}

class DVText extends StatelessWidget with DVModifierChain<DVText> {
  final String text;
  final DVModifier? _modifier;

  const DVText(this.text, [DVModifier? modifier]) : _modifier = modifier;

  /// Layers [mod] over this text's modifier, as [DVBox.modifier] does.
  DVText modifier(DVModifier mod) =>
      DVText(text, _modifier?.merge(mod) ?? mod);
  DVText styleModifier(DVModifier mod) => modifier(mod);

  @override
  DVModifier? get chainModifier => _modifier;

  /// This text with [modifier] in place of its own; every chain step goes
  /// through here.
  @override
  DVText withModifier(DVModifier modifier) => DVText(text, modifier);

  @override
  Widget build(BuildContext context) {
    final modifier = _modifier;
    Widget result;
    if (modifier?.inputValue == true) {
      // The text is the field's value, not a placeholder for it. Passing it
      // as a hint drew every populated field as empty grey text, so a form
      // over a stored record looked like a blank record.
      result = _DVInputField(value: text, modifier: modifier!);
    } else {
      result = Text(
        text,
        style: TextStyle(
          color: modifier?.textColor,
          fontSize: modifier?.fontSizeValue,
          fontWeight: modifier?.fontWeightValue,
          letterSpacing: modifier?.letterSpacingValue,
          decoration: modifier?.decorationValue,
          fontFamily: modifier?.fontFamilyValue,
          height: modifier?.lineHeightValue,
        ),
        maxLines: modifier?.maxLinesValue,
        overflow: modifier?.maxLinesValue == null
            ? modifier?.overflowValue
            : modifier?.overflowValue ?? TextOverflow.ellipsis,
      );
    }

    if (modifier != null &&
        modifier.onTapCallback != null &&
        modifier.inputValue == false) {
      // A `DVText` a person can press is a control, and is built as one:
      // reachable with Tab, pressed with Enter or Space, named to a screen
      // reader, and showing where the focus is. `DVBox` does the same for a
      // tap on the box, so a button is a button whichever of the two an
      // application reached for.
      //
      // The press is the whole box, as `DVBox` and Flutter's own buttons
      // have it: the padding, the fill and the border are drawn inside the
      // control, not round it. Drawn outside, only the words took a press
      // and the button's semantics node -- what a screen reader focuses and
      // the server-rendered page turns into the clickable element -- was the
      // size of the words ("only clicking directly on the text works",
      // owner, 24 Dec 2026; dartvel.dev's "On this page" entries).
      if (modifier.hasBoxStyling) {
        result = DVBox(result).modifier(
          modifier._copyWith(clearInteraction: true),
        );
      }
      result = _DVPressable(
        onTap: modifier.onTapCallback!,
        onLongPress: modifier.onLongPressCallback,
        // A control with text is named by its text (WCAG 2.5.3); the tooltip
        // still shows on hover, focus and long press.
        name: modifier.semanticLabelValue ?? text,
        tooltip: modifier.tooltipValue ?? text,
        site: modifier.tapSite,
        trackEvent: modifier.trackEventValue,
        untracked: modifier.untrackedValue ?? false,
        button: modifier.semanticButtonValue ?? true,
        borderRadius: modifier.borderRadius,
        child: result,
      );
    }

    // Semantics on the text itself, not only on a DVBox wrapping it. A
    // heading is text, so `DVText(...).modifier(DVModifier().semanticHeading(2))`
    // is where the call naturally goes -- and it did nothing, because this
    // build never looked at the semantic fields. Merged so the level and the
    // words are one node: unmerged, a screen reader announces "heading" and
    // then the text, and anything reading the tree sees a heading with no
    // name.
    // A pressable text already carries its name and its button role on the
    // pressable's own node; declaring them again here nested a second button
    // around it, and a reader heard the control twice.
    final bool textPressable = modifier != null &&
        modifier.onTapCallback != null &&
        modifier.inputValue == false;
    if (modifier != null &&
        ((!textPressable && modifier.semanticLabelValue != null) ||
            modifier.semanticHintValue != null ||
            (!textPressable && modifier.semanticButtonValue != null) ||
            modifier.semanticHeadingValue != null ||
            modifier.semanticRoleValue != null)) {
      // A role has to name the node itself. Merging the text's own node into
      // it loses the identifier -- Flutter does not carry one through a merge
      // -- so a role with no explicit label takes the text as its label and
      // excludes the child. Otherwise the role arrives on a node with nothing
      // in it, which is how the first version of this reported an empty
      // identifier.
      final bool ownsLabel = modifier.semanticRoleValue != null &&
          modifier.semanticLabelValue == null;
      // An input is never excluded: the child is the text field itself, and
      // excluding it left one empty node with no text-field flag and no tap
      // action. On the web that node sat over the field and took the click,
      // so a labelled search box could not be typed into. Its label is merged
      // into the field's own node instead.
      final bool isInput = modifier.inputValue == true;
      result = Semantics(
        label: ownsLabel
            ? text
            : (textPressable ? null : modifier.semanticLabelValue),
        hint: modifier.semanticHintValue,
        button: textPressable ? null : modifier.semanticButtonValue,
        headingLevel: modifier.semanticHeadingValue,
        identifier: modifier.semanticRoleValue,
        excludeSemantics: !isInput &&
            (ownsLabel ||
                (!textPressable && modifier.semanticLabelValue != null)),
        child: result,
      );
      // Merged only when the node does not already own its text. A
      // MergeSemantics around a node carrying an identifier reports the merged
      // node instead, and the identifier is not carried through -- which is
      // how a role that was plainly set arrived as an empty string.
      if (isInput || (!ownsLabel && modifier.semanticLabelValue == null)) {
        result = MergeSemantics(child: result);
      }
    }

    // The box half, drawn by the thing that draws boxes rather than by a
    // second copy of it here. Only when one was asked for: a container round
    // every DVText in every application, for the styling most of them do not
    // use, is a cost nobody chose.
    //
    // The tap and the semantics are cleared on the way, because this build
    // has already applied them and its handling of a role that owns its own
    // label is the careful one. Left in, the box would carry them too: a
    // callback that runs twice and a screen reader saying "heading" and then
    // "heading".
    // Double tap, swipes and a custom gesture on text, as on a box; the
    // swipes are offered to a screen reader outside the text's own label.
    // A row of a list whose length changes by request (pageRow): a node of
    // its own around the text, which keeps its own role and slot.
    if (modifier?.pageRowValue != null) {
      result = Semantics(container: true, identifier: modifier!.pageRowValue, child: result);
    }
    final DVGestureSet? gestures = modifier?.gestureSet;
    if (gestures != null) result = gestures.announce(gestures.wrap(result));

    // A tooltip on text nobody presses: a field, or a status word. The
    // pressable above already shows its own; the box half below is built
    // with the interaction cleared, so without this the words given to
    // .tooltip() were dropped and a field named that way showed nothing.
    // Never on a long press in a field, where a long press selects text.
    final String? tooltip = modifier?.tooltipValue?.trim();
    if (modifier != null && !textPressable && tooltip != null && tooltip.isNotEmpty) {
      result = DVTooltipTarget(
        label: tooltip,
        required: false,
        longPressShows: modifier.inputValue != true,
        child: result,
      );
    }

    // A pressed text already has its box, inside the press (above).
    if (modifier != null && modifier.hasBoxStyling && !textPressable) {
      result = DVBox(result).modifier(
        modifier._copyWith(clearInteraction: true),
      );
    }

    return result;
  }
}

// ==========================================
// Riverpod-powered Signals & State
// ==========================================

final _signalProviders = Expando<List<StateProvider<Object?>>>();

/// Position of the next `context.signal(...)` call within the current build,
/// per element. Rewound by a post-frame callback so each build walks the
/// provider list from the top in call order.
final _signalCursor = Expando<int>();
final _signalListeners =
    Expando<Map<StateProvider<Object?>, ProviderSubscription<Object?>>>();

/// A reactive value that can be read, whether it stores its own state or is
/// derived from signals that do.
///
/// Exists so that a derivation can take signals and other derivations without
/// caring which it was handed: `(a + b) * c` is the same shape at every step.
abstract class DVReadableSignal<T> {
  /// The current value, subscribing the reading element to changes.
  T get value;

  /// The current value without subscribing.
  T read();
}

class DVSignal<T> implements DVReadableSignal<T> {
  final ProviderContainer container;
  final StateProvider<T> provider;
  final Element element;

  DVSignal(this.container, this.provider, this.element);

  @override
  T read() => container.read(provider);

  @override
  T get value {
    final listeners = _signalListeners[element] ??= {};
    if (!listeners.containsKey(provider)) {
      final sub = container.listen<T>(provider, (prev, next) {
        if (element.mounted) {
          element.markNeedsBuild();
        }
      });
      listeners[provider] = sub;
    }
    return container.read(provider);
  }

  set value(T newValue) {
    container.read(provider.notifier).state = newValue;
  }

  void update(T Function(T) cb) {
    container.read(provider.notifier).update(cb);
  }
}

/// A signal produced by operating on other signals.
///
/// Never constructed directly and never named in application code — it is what
/// `a + b`, `price * quantity` or `first + last` evaluate to. Operating on
/// signals yields a signal, so a derived value is simply a value, and there is
/// no separate derived-value constructor to reach for.
///
/// Reactivity rides on the sources. Reading `a.value` inside the derivation
/// subscribes the element exactly as it would in a build method, so a derived
/// signal stays current without subscription bookkeeping of its own — and
/// derivations compose, because a derivation over a derivation still bottoms
/// out in stored signals.
class DVDerivedSignal<T> implements DVReadableSignal<T> {
  final T Function() _derive;

  const DVDerivedSignal(this._derive);

  @override
  T get value => _derive();

  @override
  T read() => _derive();
}

/// Resolves an operand that may be a signal or a plain value.
///
/// Reading happens at derivation time rather than when the operator runs, so
/// `total * rate` tracks `rate` rather than capturing whatever it held once.
num _dvNum(Object other) {
  if (other is DVReadableSignal<num>) return other.value;
  if (other is num) return other;
  throw ArgumentError.value(other, 'other',
      'Expected a numeric signal or a num');
}

bool _dvBool(Object other) {
  if (other is DVReadableSignal<bool>) return other.value;
  if (other is bool) return other;
  throw ArgumentError.value(other, 'other',
      'Expected a boolean signal or a bool');
}

Object? _dvAny(Object? other) =>
    other is DVReadableSignal<Object?> ? other.value : other;

/// Arithmetic and comparison over numeric signals.
///
/// Each operator returns a [DVDerivedSignal] rather than a number, so the
/// result is itself reactive and can be operated on again. The right-hand side
/// may be another signal or a plain number.
extension DVNumericSignalX on DVReadableSignal<num> {
  DVDerivedSignal<num> operator +(Object other) =>
      DVDerivedSignal<num>(() => value + _dvNum(other));

  DVDerivedSignal<num> operator -(Object other) =>
      DVDerivedSignal<num>(() => value - _dvNum(other));

  DVDerivedSignal<num> operator *(Object other) =>
      DVDerivedSignal<num>(() => value * _dvNum(other));

  DVDerivedSignal<double> operator /(Object other) =>
      DVDerivedSignal<double>(() => value / _dvNum(other));

  DVDerivedSignal<int> operator ~/(Object other) =>
      DVDerivedSignal<int>(() => value ~/ _dvNum(other));

  DVDerivedSignal<num> operator %(Object other) =>
      DVDerivedSignal<num>(() => value % _dvNum(other));

  DVDerivedSignal<bool> operator <(Object other) =>
      DVDerivedSignal<bool>(() => value < _dvNum(other));

  DVDerivedSignal<bool> operator <=(Object other) =>
      DVDerivedSignal<bool>(() => value <= _dvNum(other));

  DVDerivedSignal<bool> operator >(Object other) =>
      DVDerivedSignal<bool>(() => value > _dvNum(other));

  DVDerivedSignal<bool> operator >=(Object other) =>
      DVDerivedSignal<bool>(() => value >= _dvNum(other));
}

/// Concatenation over string signals.
extension DVStringSignalX on DVReadableSignal<String> {
  DVDerivedSignal<String> operator +(Object other) =>
      DVDerivedSignal<String>(() => '$value${_dvAny(other)}');
}

/// Logic over boolean signals.
///
/// `&` and `|` are Dart's non-short-circuiting operators, which is what a
/// derivation wants: both sides are read, so both stay tracked.
extension DVBooleanSignalX on DVReadableSignal<bool> {
  DVDerivedSignal<bool> operator &(Object other) =>
      DVDerivedSignal<bool>(() => value && _dvBool(other));

  DVDerivedSignal<bool> operator |(Object other) =>
      DVDerivedSignal<bool>(() => value || _dvBool(other));

  DVDerivedSignal<bool> operator ^(Object other) =>
      DVDerivedSignal<bool>(() => value ^ _dvBool(other));
}

/// The Riverpod container backing signals reached through [context].
///
/// Riverpod being an implementation detail means the application never has to
/// know it is there, and that includes not having to mount its scope. This
/// used to call `ProviderScope.containerOf` directly, which asserts one is
/// above it -- and nothing in Dartvel puts one there. A generated app is
/// `runApp(createDartvelApp())` over a MaterialApp.router, so the spec's
/// headline state primitive, `final counter = context.signal(0)`, threw with
/// "No ProviderScope found" in the exact application shape Dartvel generates.
///
/// An application that does mount its own scope still gets that one: the
/// fallback must not shadow a real scope, or provider overrides installed for
/// a test would be silently ignored.
ProviderContainer dvSignalContainerOf(BuildContext context) {
  final InheritedElement? scope = context
      .getElementForInheritedWidgetOfExactType<UncontrolledProviderScope>();
  if (scope != null) return ProviderScope.containerOf(context);
  return _dvAmbientContainer ??= ProviderContainer();
}

/// One container for the whole process when the tree has no scope.
///
/// Not per-element: signals are keyed by element already, and a container per
/// element would make DV.global -- which is keyed by type across the whole
/// application -- resolve differently in every widget that read it.
ProviderContainer? _dvAmbientContainer;

/// Drops the ambient container, so a test starts from nothing.
void dvResetAmbientSignals() {
  _dvAmbientContainer?.dispose();
  _dvAmbientContainer = null;
}

extension DVSignalContextX on BuildContext {
  DVSignal<T> signal<T>(T initialValue) {
    final element = this as Element;
    final container = dvSignalContainerOf(this);

    final list = _signalProviders[element] ??= [];

    // Signals map to providers by call order within a build, the same
    // contract hooks use. Matching by type — the previous behaviour — made
    // the spec's own example impossible: `context.signal(1)` and
    // `context.signal(2)` in one build collapsed into a single int signal.
    final index = _signalCursor[element] ?? 0;
    _signalCursor[element] = index + 1;
    if (index == 0) {
      // First signal call of this build: rewind the cursor when the frame
      // ends so the next build walks the provider list from the top again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _signalCursor[element] = null;
      });
    }

    if (index < list.length && list[index] is StateProvider<T>) {
      return DVSignal<T>(
        container,
        list[index] as StateProvider<T>,
        element,
      );
    }

    final provider = StateProvider<T>((ref) => initialValue);
    if (index < list.length) {
      // The call at this position changed type — a hot-reload edit. Keep the
      // positions behind it intact and replace just this slot.
      list[index] = provider;
    } else {
      list.add(provider);
    }
    return DVSignal<T>(container, provider, element);
  }

  T global<T>({String namespace = ''}) {
    final key = _DVGlobalKey(namespace, T);
    // The registry stores Object?, because one map holds every type. The cast
    // therefore belongs on the value that comes out, not on the provider:
    // casting a StateProvider<Object?> to StateProvider<T> is not a widening
    // Dart permits, so `context.global<Cart>()` threw a TypeError for every T
    // that was not Object? -- which is every real use of it.
    final provider = _globalProviders.putIfAbsent(
      key,
      () => StateProvider<Object?>((ref) => DV.global<T>(null, namespace)),
    );

    final container = dvSignalContainerOf(this);
    DV.container = container;
    final element = this as Element;
    final listeners = _signalListeners[element] ??= {};
    if (!listeners.containsKey(provider)) {
      final sub = container.listen<Object?>(provider, (prev, next) {
        if (element.mounted) {
          element.markNeedsBuild();
        }
      });
      listeners[provider] = sub;
    }
    return container.read(provider) as T;
  }
}

final _globalProviders = <_DVGlobalKey, StateProvider<Object?>>{};

class _DVGlobalKey {
  const _DVGlobalKey(this.namespace, this.type);

  final String namespace;
  final Type type;

  @override
  bool operator ==(Object other) =>
      other is _DVGlobalKey &&
      other.namespace == namespace &&
      other.type == type;

  @override
  int get hashCode => Object.hash(namespace, type);
}

extension DVModelSignalX<T> on T {
  DVSignal<T> signal(BuildContext context) {
    return context.signal<T>(this);
  }
}

DVSignal<T> signal<T>(BuildContext context, T value) =>
    context.signal<T>(value);

// ==========================================
// Model Forms
// ==========================================

class DVForm<T> extends StatefulWidget {
  final T? initialValue;
  final Widget Function(DVFormControls)? builder;

  /// Called on submit with the model the fields describe.
  ///
  /// Without this a form is display-only: the edits live in the widget and
  /// nothing else can see them.
  final FutureOr<void> Function(T value)? onSubmit;

  const DVForm([this.initialValue, this.onSubmit]) : builder = null;

  const DVForm.builder(
    Widget Function(DVFormControls) this.builder, [
    this.initialValue,
    Key? key,
    this.onSubmit,
  ]) : super(key: key);

  @override
  State<DVForm<T>> createState() => _DVFormState<T>();
}

extension DVFormAliasX<T> on T {
  Widget Form() => DVForm<T>(this);
}

class _DVFormState<T> extends State<DVForm<T>> {
  late T formValue;
  late T _initialValue;
  final Map<String, String> _fieldValues = <String, String>{};

  /// The key the form's own fields are registered under, so a refused submit
  /// can find the field it named.
  final GlobalKey<_DVFormScopeState> _scopeKey = GlobalKey<_DVFormScopeState>(
    debugLabel: 'DVFormScope',
  );

  /// What the last submit was refused for, said in the form's own words.
  ///
  /// Null whenever the last submit was accepted, so an accepted save takes the
  /// message with it rather than leaving a reader with a stale complaint.
  String? _problem;

  /// The field [_problem] is about, named as the form labels it.
  String? _problemField;

  /// What the last submit was refused for, field by field: the model's own
  /// rules ([DVModelRuleError]) or the server's ([DVValidationException]).
  /// Each message is drawn under the input it is about, which announces it
  /// with the field and marks the field invalid.
  DVErrorBag _fieldErrors = DVErrorBag.empty;
  bool _busy = false;

  /// The form's spam protection (dartvel.forms): its stamp, the document's
  /// honeypot and the challenge, carried by every request its save sends.
  final DVFormSpamGuard _spam = DVFormSpamGuard(action: 'form');

  @override
  void initState() {
    super.initState();
    formValue = widget.initialValue ?? _instantiateDefault();
    _initialValue = formValue;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only a form that saves asks for a stamp: a display has nothing to send.
    if (widget.onSubmit != null) _spam.start(context);
  }

  @override
  void dispose() {
    _spam.dispose();
    super.dispose();
  }

  /// Whether this form has an input for [field].
  ///
  /// A generated model registers the fields its form may show, which leaves
  /// out every `@DVModel.sensitiveField()` not opted back in with
  /// `showInForms: true`. A model registered by hand without that list shows
  /// what its serializer returns, as it always did.
  bool _shows(String field) {
    final Set<String>? shown = dvModelFormFields[T];
    return shown == null || shown.contains(field) || _writeOnly(field);
  }

  /// Whether [field] is write-only: a `@DVModel.sensitiveField()`, drawn like
  /// a password field. Its input is obscured and always starts empty, so the
  /// value the model holds is never on screen; something typed into it is
  /// saved, and nothing typed keeps what the record holds.
  bool _writeOnly(String field) =>
      dvModelWriteOnlyFields[T]?.contains(field) ?? false;

  /// Bumped on every save and reset, so a write-only input is rebuilt empty
  /// rather than keeping what was typed into it on screen.
  int _writeOnlyGeneration = 0;

  T _instantiateDefault() {
    final model = createDVModel<T>();
    if (model == null) {
      throw StateError(
        'No generated model factory registered for $T. '
        'Run dartvel build after annotating the model with @DVModel().',
      );
    }
    return model;
  }

  @override
  Widget build(BuildContext context) {
    final factory = formControlsFactories[T];
    final formControls = factory != null
        ? factory(formValue, onSubmit: _submit, onReset: _reset)
        : DVFormControls(formValue, onSubmit: _submit, onReset: _reset);

    // Wrapping the builder's own layout, not only the generated one: a form
    // laid out by hand has the same keyboard obligations as a generated one,
    // and the scope is what makes Enter chain and the last field submit.
    if (widget.builder != null) {
      return _formScope(child: Column(mainAxisSize: .min, children: [
        widget.builder!(formControls),
        if (widget.onSubmit != null) _spam.challenge(),
        if (_busy) const CircularProgressIndicator(),
        if (_problem != null) Semantics(liveRegion: true, child: Text(_problem!)),
      ]));
    }

    final fields = <Widget>[];
    final jsonMap = serializeDVModel<T>(formValue);
    if (jsonMap != null) {
      jsonMap.forEach((key, value) {
        // The serializer is the model's internal one and carries every
        // field, a sensitive one included. A field the model keeps out of
        // forms gets no input, so its value is neither drawn nor prefilled.
        if (!_shows(key)) return;
        if (_writeOnly(key)) {
          // Never the stored value, and never read back into the input:
          // it starts empty on every build of a new generation.
          fields.add(
            KeyedSubtree(
              key: ValueKey<String>('dv-form-$key-$_writeOnlyGeneration'),
              child: const DVText('').modifier(
                const DVModifier().input(
                  label: key.toUpperCase(),
                  helper: widget.initialValue == null
                      ? null
                      : 'Leave empty to keep the current value',
                  // A password field, so it gets the eye by default. The
                  // previous call passed `.eye` explicitly, which was the same
                  // answer with one more thing for an application to write.
                  obscureText: true,
                  error: _errorFor(key),
                  onChanged: (nextValue) {
                    setState(() => _fieldValues[key] = nextValue);
                  },
                ),
              ),
            ),
          );
          return;
        }
        final initialText = _fieldValues[key] ?? value?.toString() ?? '';
        fields.add(
          DVText(initialText).modifier(
            const DVModifier().input(
              label: key.toUpperCase(),
              error: _errorFor(key),
              onChanged: (nextValue) {
                setState(() => _fieldValues[key] = nextValue);
              },
            ),
          ),
        );
      });
    } else {
      fields.add(DVText('No generated form controls registered for $T.'));
    }

    // The refusal, where a reader meets it and where a screen reader announces
    // it: a live region, because it appears after the person has decided the
    // form was ready and nothing else on the page has changed to draw the eye.
    if (_problem != null) {
      fields.add(
        KeyedSubtree(
          key: const ValueKey<String>('dv-form-error'),
          child: Semantics(
            liveRegion: true,
            child: DVText(
              _problem!,
              const DVModifier().semanticLabel(_problem!),
            ),
          ),
        ),
      );
    }

    // Fields with nothing to press are a display, not a form. The controls
    // appear once a caller has asked for the value, because that is the only
    // point at which submitting means anything.
    if (widget.onSubmit != null) {
      // The captcha, where the project names one; nothing otherwise.
      fields.add(_spam.challenge());
      fields.add(
        _busy
            ? const FilledButton(
                onPressed: null,
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : const DVText('Save').modifier(
          const DVModifier()
              .semanticButton()
              .onTap(_submit)
              .minimumTapTarget(width: 48, height: 48),
        ),
      );
      fields.add(
        const DVText('Reset').modifier(
          const DVModifier()
              .semanticButton()
              .onTap(_reset)
              .minimumTapTarget(width: 48, height: 48),
        ),
      );
    }

    return _formScope(
      child: Form(
        key: const ValueKey<String>('dv-form'),
        child: DVBox.list(fields),
      ),
    );
  }

  Widget _formScope({required Widget child}) =>
      DVFormScope(key: _scopeKey, onSubmit: _submit, child: child);

  /// The refusal shown on [field], or null when this form has none, or it is
  /// about another field.
  String? _errorFor(String field) =>
      _fieldErrors.has(field)
          ? _fieldErrors.get(field).join(' ')
          : (_problemField == field ? _problem : null);

  /// The model the fields currently describe.
  ///
  /// The typed values live in [_fieldValues] as text, so the edited model is
  /// built by writing them over the serialized form and reading it back —
  /// which is also what makes the field types the model's own rather than
  /// strings.
  T _edited() {
    if (_fieldValues.isEmpty) return formValue;
    final serialized = serializeDVModel<T>(formValue);
    if (serialized == null) {
      throw _DVFormRefusal(
        'No generated serializer registered for $T, so the edits to this '
        'form cannot be read back. Run dartvel build after annotating the '
        'model with @DVModel().',
      );
    }
    final json = Map<String, Object?>.of(serialized);
    for (final entry in _fieldValues.entries) {
      // Only a field the form shows takes a typed value. A field kept out
      // of it keeps the value the model already holds -- an edit that
      // never showed a password hash neither blanks nor replaces it.
      if (!_shows(entry.key)) continue;
      // A write-only field left empty keeps the value the model holds, as a
      // password field left empty keeps the password.
      if (_writeOnly(entry.key) && entry.value.isEmpty) continue;
      json[entry.key] = entry.value;
    }
    try {
      final value = deserializeDVModel<T>(json);
      if (value == null) {
        throw _DVFormRefusal(
          'No generated deserializer registered for $T, so this form can '
          'show a $T but cannot return an edited one. Run dartvel build '
          'after annotating the model with @DVModel().',
        );
      }
      // Rebuilt from JSON, the edit remembers no read; it inherits the
      // one the model it edits was loaded at, or its save is refused as a
      // write with no read version.
      carryDVModelRead<T>(formValue, value);
      return value;
    } on FormatException catch (error) {
      // A half-typed number reaches here as text the model cannot hold.
      // Naming the field beats a bare "Invalid radix-10 number" — but which
      // field is only inferable from the value, and parsers disagree about
      // where they put it: num.parse reports the input as the message and
      // leaves source null, while int.parse sets source.
      final reported = <String>{
        if (error.source is String) error.source! as String,
        error.message,
      };
      final offending = _fieldValues.entries
          .where((MapEntry<String, String> e) => reported.contains(e.value))
          .toList(growable: false);
      final where = offending
          .map((MapEntry<String, String> e) => e.key)
          .join(', ');
      final value = offending.isEmpty ? error.message : offending.first.value;
      throw _DVFormRefusal(
        'Cannot build $T from this form: '
        '${where.isEmpty ? 'a field' : where} '
        'holds "$value", which is not a valid value for it.',
        // One field, when there is one to name: the focus goes there rather
        // than to the first field, which on a long form is nowhere near the
        // thing the reader just got wrong.
        field: offending.isEmpty ? null : offending.first.key,
      );
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final value = _edited();
      await _spam.submit<void>(() => widget.onSubmit?.call(value));
      if (!mounted) return;
      setState(() {
        formValue = value;
        _initialValue = value;
        _fieldValues.clear();
        _writeOnlyGeneration++;
        // An accepted submit takes any previous refusal with it.
        _problem = null;
        _problemField = null;
        _fieldErrors = DVErrorBag.empty;
      });
    } on _DVFormRefusal catch (refusal) {
      _refuse(refusal.message, field: refusal.field);
    } on DVFormRefused catch (refusal) {
      // The spam check: the same plain words whatever caught it.
      _refuse(refusal.message);
    } on Object catch (error) {
      // The caller's own save refused this -- the model's `@DVModel.validate`
      // rules, a policy, a conflict. It has already said what is wrong in
      // words meant for a person; this makes sure the person is told, is told
      // where the focus should be, and is not left with a form that silently
      // did nothing.
      if (error is DVValidationFailed) {
        // The model's rules, every field at once. [DVModelRuleError] is one.
        _refuseFields(error.errors, error.message);
      } else if (error is DVValidationException) {
        // The server's rules, heard through the generated client function:
        // the same bag, so the same fields light up.
        _refuseFields(error.errors, error.message);
      } else {
        final named = _fieldNamedBy('$error');
        _refuse(
          named == null
              ? 'Could not save. Try again.'
              : 'Check $named and try again.',
          field: named,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows each message of [errors] under the input it is about, announces
  /// [summary], and puts the focus on the first input that has one.
  ///
  /// A message for a path inside a field (`address.zip`) belongs to the field
  /// it starts with. A message for a field this form has no input for is not
  /// lost: the summary says it, and so does the live region.
  void _refuseFields(DVErrorBag errors, String summary) {
    if (!mounted) return;
    final Map<String, List<String>> byInput = <String, List<String>>{};
    String? first;
    for (final String path in errors.fields) {
      final String input = path.split('.').first;
      if (_shows(input)) {
        byInput.putIfAbsent(input, () => <String>[]).addAll(errors.get(path));
        first ??= input;
      }
    }
    final _DVFormScopeState? scope = _scopeKey.currentState;
    final FocusNode? target = scope?.fieldNamed(first?.toUpperCase()) ?? scope?.first;
    setState(() {
      _fieldErrors = DVErrorBag(byInput);
      _problem = summary;
      _problemField = null;
    });
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) target.requestFocus();
    });
  }

  /// Shows [message] on the field it names, announces it, and puts the focus
  /// there.
  ///
  /// The focus is the part that cannot be left to the application: a person
  /// who pressed Enter on the last field and was refused is looking at a form
  /// that looks unchanged, and the fix is somewhere above the fold.
  void _refuse(String message, {String? field}) {
    if (!mounted) return;
    final _DVFormScopeState? scope = _scopeKey.currentState;
    // The field the message names, or the first one: a refusal that names no
    // field is still about the form, and the first field is where a reader
    // starts.
    final String? named = field ?? _fieldNamedBy(message);
    final FocusNode? target =
        scope?.fieldNamed(named?.toUpperCase()) ?? scope?.first;
    setState(() {
      _problem = message;
      _problemField = named;
    });
    if (target == null) return;
    // After the frame: the field has to be laid out before it can take focus,
    // and a message that is about a field is drawn on the frame this sets.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) target.requestFocus();
    });
  }

  /// The field [message] names, when it names one.
  ///
  /// The models' own refusals say which field: `DVModelRuleError` carries the
  /// field, and the wording names it. Matching on the word is what is left
  /// when a caller throws its own error, and a wrong guess costs a person
  /// looking at the wrong field rather than a wrong save.
  String? _fieldNamedBy(String message) {
    final String lower = message.toLowerCase();
    final Iterable<String> shown =
        serializeDVModel<T>(formValue)?.keys.where(_shows) ?? const <String>[];
    for (final String field in shown) {
      if (lower.contains(field.toLowerCase())) return field;
    }
    return null;
  }

  void _reset() {
    if (_busy) return;
    setState(() {
      formValue = _initialValue;
      _fieldValues.clear();
      _writeOnlyGeneration++;
      // A reset returns the form to the record it opened, so a complaint
      // about what was typed into it is no longer true.
      _problem = null;
      _problemField = null;
      _fieldErrors = DVErrorBag.empty;
    });
  }
}

/// A refusal this form raises itself, rather than one a caller's save raised.
///
/// Carries the field so the focus lands on the thing at fault instead of the
/// first one. Anything else is a plain message, and the form says it and puts
/// the focus where a reader would look.
class _DVFormRefusal implements Exception {
  const _DVFormRefusal(this.message, {this.field});

  final String message;
  final String? field;

  @override
  String toString() => message;
}

// ==========================================
// Platform, Auth, Theme, Tenants & SEO
// ==========================================

class DVNativeBridge {
  static final Map<String, FutureOr<Object?> Function(Object?)> _handlers = {};

  static Future<T?> invoke<T>(String method, [Object? arguments]) async {
    final handler = _handlers[method];
    if (handler == null) return null;
    final value = await handler(arguments);
    return value is T ? value : null;
  }

  static Future<T> require<T>(String method, [Object? arguments]) async {
    final handler = _handlers[method];
    if (handler == null) {
      throw StateError(
        'Native binding "$method" is not registered. Generate and register an FFI/ffigen or JNI/jnigen binding before calling this API.',
      );
    }
    final value = await handler(arguments);
    if (value is! T) {
      throw StateError(
        'Native binding "$method" returned ${value.runtimeType}, expected $T.',
      );
    }
    return value;
  }

  static void register(
    String method,
    FutureOr<Object?> Function(Object?) handler,
  ) {
    _handlers[method] = handler;
  }

  /// Every binding a handler is registered for, sorted: what this build on
  /// this platform can actually do, as opposed to the names declared.
  static List<String> get registered => _handlers.keys.toList()..sort();

  static void unregister(String method) {
    _handlers.remove(method);
  }

  /// Whether [method] has a registered binding.
  ///
  /// For deciding what to advertise, not for deciding whether to call: an
  /// API that degrades still calls, and one that cannot still throws through
  /// [require]. Windowing capability reads this because Flutter's desktop
  /// windowing is experimental, so claiming the capability before the binding
  /// exists would be a promise the next call breaks.
  static bool isRegistered(String method) => _handlers.containsKey(method);
}

class DVCamera {
  const DVCamera();

  Future<List<int>> takePhoto() async {
    final bytes =
        await DVNativeBridge.require<List<Object?>>('camera.takePhoto');
    return bytes.cast<int>();
  }
}

class DVMedia {
  const DVMedia();

  /// The contents of a photo or recording a camera or `recordAudio`/
  /// `recordVideo` produced. On a device that is the private file at
  /// [DVFile.path]; in a browser the path is a key into the page's capture
  /// store, which no file API can open, so this is the way to the bytes on
  /// every target -- to decode a frame (a QR code, a document) or upload it.
  Future<Uint8List> readCapture(DVFile file) async {
    // A file picked in a browser is kept in the page's store as a capture is.
    final Uint8List? picked = DVWebCaptureStore.instance.bytesOf(file.path);
    if (picked != null) return picked;
    final DVCaptureFiles files = DVMediaBackends.captureFiles;
    if (files is DVWebCaptureStore) {
      final Uint8List? bytes = files.bytesOf(file.path);
      if (bytes == null) throw StateError('No capture is stored under ${file.path}.');
      return bytes;
    }
    return Uint8List.fromList(await capture_platform.dvReadPickedPath(file.path));
  }

  /// What this target can record, as its capture binding reports it. Nothing
  /// on a target with no binding registered.
  DVCaptureCapabilities get captureCapabilities =>
      DVMediaBackends.capture.capabilities;

  /// What this target's camera can do, as its binding reports it, without
  /// opening it.
  DVCameraCapabilities get cameraCapabilities =>
      DVMediaBackends.cameraCapabilities;

  /// What this target can record and stream with `DVWidgetRecorder`.
  DVFrameEncoderCapabilities get recordingCapabilities =>
      DVMediaBackends.frameEncoderCapabilities;

  /// The cameras and screens this target can open now, for a picker: pass
  /// one's id to `DVBox.camera(device: ...)`. Empty where none is bound.
  Future<List<DVCameraDevice>> cameras() async {
    final DVCameraBackend? backend = DVMediaBackends.createCamera();
    if (backend == null) return const <DVCameraDevice>[];
    try {
      return await backend.devices();
    } finally {
      await backend.dispose();
    }
  }

  /// Fetches [source] before anything plays it: the first [bytes], or all
  /// of it, into the disk cache -- or, in a browser, into the browser's
  /// cache. False where this target can do neither, or the source is not a
  /// progressive URL.
  Future<bool> precache(DVMediaSource source, {int? bytes}) =>
      DVMediaBackends.precache(source, bytes: bytes);

  /// Empties the media disk cache.
  Future<void> clearCache() async => DVMediaBackends.cache?.clear();

  /// Records audio. Await the session for the [DVFile]; hold it to stop early.
  ///
  /// Permission goes through `DV.Platform.permissions`; a refusal is a typed
  /// [DVCapturePermissionRefused]. The recording stops if the application is
  /// backgrounded, and is written where only this account can read it.
  DVCaptureSession recordAudio({
    DVAudioFormat format = DVAudioFormat.aac,
    Duration? maxDuration,
  }) =>
      DVMediaBackends.capture
          .recordAudio(format: format, maxDuration: maxDuration);

  /// Records video. See [recordAudio].
  DVCaptureSession recordVideo({
    DVVideoQuality quality = DVVideoQuality.hd720,
    Duration? maxDuration,
  }) =>
      DVMediaBackends.capture
          .recordVideo(quality: quality, maxDuration: maxDuration);

  /// Whether this target has a picker for photos and files.
  bool get canPick => DVNativeBridge.isRegistered('media.pick');

  /// Asks the person for an existing photo with the device's own picker.
  /// Null when they cancel.
  ///
  /// The same [DVFile] a capture gives: on a device the file where it is, in
  /// a browser the picked bytes, and [readCapture] opens either. A target
  /// with no picker throws [DVPickUnsupported]; check [canPick] to decide
  /// whether to offer it.
  Future<DVFile?> pickImage() async {
    final List<DVFile> files = await _pickFiles(type: 'image', types: const <String>[], multiple: false);
    return files.isEmpty ? null : files.first;
  }

  /// Asks the person for files. [types] narrows the picker: kinds (`image`,
  /// `video`, `audio`), media types (`application/pdf`) or extensions
  /// (`.csv`). Cancelling answers an empty list. Like [pickImage] it gives
  /// [DVFile]s, read with [readCapture], and throws [DVPickUnsupported] where
  /// there is no picker.
  Future<List<DVFile>> pickFiles({
    List<String> types = const <String>[],
    bool multiple = false,
  }) =>
      _pickFiles(type: 'file', types: types, multiple: multiple);

  Future<List<DVFile>> _pickFiles({
    required String type,
    required List<String> types,
    required bool multiple,
  }) async {
    if (!canPick) {
      throw const DVPickUnsupported(
        'this target has no picker for photos or files. Check '
        'DV.Platform.media.canPick before offering one.',
      );
    }
    final Object? answer = await DVNativeBridge.require<Object?>(
      'media.pick',
      dvPickArguments(type: type, types: types, multiple: multiple),
    );
    return dvPickedFiles(answer);
  }

  Future<List<Map<String, Object?>>> pick({
    String type = 'image',
    bool multiple = false,
  }) async {
    final items = await DVNativeBridge.invoke<List<Object?>>(
      'media.pick',
      {'type': type, 'multiple': multiple},
    );
    if (items == null) {
      throw StateError(
        'Native binding "media.pick" is not registered. Generate and register an FFI/ffigen or JNI/jnigen binding before calling this API.',
      );
    }
    return items
        .whereType<Map<Object?, Object?>>()
        .map((item) => Map<String, Object?>.from(item))
        .toList();
  }
}

class DVFiles {
  const DVFiles();

  Future<void> writeBytes(String path, List<int> bytes) async {
    final handled = await DVNativeBridge.require<bool>(
      'files.writeBytes',
      {'path': path, 'bytes': bytes},
    );
    if (!handled) {
      throw StateError('Native file binding rejected writeBytes.');
    }
  }

  Future<List<int>> readBytes(String path) async {
    final bytes = await DVNativeBridge.require<List<Object?>>(
      'files.readBytes',
      {'path': path},
    );
    return bytes.cast<int>();
  }

  Future<void> delete(String path) async {
    final handled = await DVNativeBridge.require<bool>(
      'files.delete',
      {'path': path},
    );
    if (!handled) {
      throw StateError('Native file binding rejected delete.');
    }
  }
}

class DVLocation {
  const DVLocation();

  Future<Map<String, double>> getCoordinates() async {
    final result =
        await DVNativeBridge.require<Map<Object?, Object?>>('location.current');
    return {
      'latitude': (result['latitude'] as num?)?.toDouble() ?? 0,
      'longitude': (result['longitude'] as num?)?.toDouble() ?? 0,
    };
  }
}

class DVNotifications extends DVNotificationsService {
  const DVNotifications();
  static final List<Map<String, String>> _sent = [];

  Future<void> sendLocalNotification(String title, String body) async {
    // Object?, not bool. The platforms disagree about how much they know:
    // Linux answers with the notification id the daemon assigned -- a number,
    // and the one a future close-by-id would need -- while web, Windows and
    // Android answer true. require<bool> turned Linux's extra information into
    // "returned int, expected bool" and made the feature unusable on the
    // desktop where it is most complete.
    //
    // So the question this asks is "did it go", and anything but a refusal is
    // a yes. null is a refusal: a kiosk holding the screen suppresses the
    // banner and answers null, and that must not read as delivered merely
    // because it is not false.
    final Object? handled = await DVNativeBridge.invoke<Object?>(
      'notifications.sendLocal',
      {'title': title, 'body': body},
    );
    if (handled == null || handled == false) {
      throw StateError('Native notification binding rejected the request.');
    }
    _sent.add({'title': title, 'body': body});
  }

  /// Shorter alias for [sendLocalNotification].
  Future<void> sendLocal(String title, String body) =>
      sendLocalNotification(title, body);

  List<Map<String, String>> get sentNotifications => List.unmodifiable(_sent);
}

class DVUpdates {
  const DVUpdates();

  Future<DVUpdateInfo> check({
    DVUpdateChannel channel = DVUpdateChannel.production,
  }) async {
    final result = await DVNativeBridge.require<Map<Object?, Object?>>(
      'updates.check',
      {'channel': channel.name},
    );
    return decide(DVUpdateInfo.fromMap(result));
  }

  /// The clock the timing rules are read against. For tests.
  static DateTime Function() now = DateTime.now;

  /// Every rule with a say in [update], in one answer.
  ///
  /// The staged rollout, the version this application pinned, the version
  /// somebody skipped, and -- when this application is a kiosk -- the hours
  /// its declaration allows it to restart in. These were separate decisions
  /// joined nowhere, and the kiosk's was a function nobody called, so a
  /// kiosk that declared a maintenance window updated at midday like
  /// anything else and the declaration was a sentence in a file.
  DVUpdateInfo decide(DVUpdateInfo update) {
    if (!update.available) return update;

    final DVUpdateInfo staged = update.forDevice(_deviceId);
    if (!staged.available) return staged;

    // A required update is a minimum supported version rather than a new
    // one: a pin and a skip are preferences, and this is not.
    if (!update.required) {
      final String? version = update.version;
      if (_lockedVersion != null && version != _lockedVersion) {
        return staged.heldBack(DVUpdateHold.versionLock);
      }
      if (_skippedVersion != null && version == _skippedVersion) {
        return staged.heldBack(DVUpdateHold.skipped);
      }
    }

    final DVKioskPolicy? policy = DV.Platform.display.kiosk?.policy;
    if (policy == null || !policy.enabled) return staged;

    final DVKioskUpdateDecision decision = policy.decideUpdate(
      update: staged,
      state: DV.Platform.display.kiosk!.state.value,
      now: now(),
    );
    return switch (decision.action) {
      DVKioskUpdateAction.apply => staged,
      DVKioskUpdateAction.resetThenApply => staged.afterReset(),
      // Only reachable if the policy disagreed with the check above about
      // whether anything is on offer, which it cannot: an update nobody is
      // offering was returned unchanged before any of this.
      DVKioskUpdateAction.none => staged,
      DVKioskUpdateAction.defer => staged.heldBack(
          policy.updatesApply == DVKioskUpdateApply.staffMode
              ? DVUpdateHold.staffMode
              : DVUpdateHold.maintenanceWindow,
          notBefore: decision.notBefore,
        ),
    };
  }

  static String? _deviceId;

  /// Names this device, so a staged rollout can decide the same way every
  /// time it is asked.
  ///
  /// The name has to be stable across restarts -- a hardware serial, a
  /// provisioning id, anything the device keeps. One generated at startup
  /// would put the device in a different place in the queue on every launch,
  /// which is the flapping a staged rollout exists to avoid. Pass null to
  /// forget it, in which case rollouts include the device rather than
  /// leaving it behind unnamed.
  static void identifyDevice(String? deviceId) => _deviceId = deviceId;

  /// The name this device answers a rollout by, if it has been given one.
  static String? get deviceIdentity => _deviceId;

  /// Where this device falls in the queue for [version], 0 to 99.
  ///
  /// A release reaches the buckets below its percentage, so this is also the
  /// rollout percentage at which the device starts being offered [version]:
  /// the number to look at when a device has not updated and nobody can say
  /// whether that is a fault or simply its turn not yet coming.
  static int rolloutBucket(String version) => DVUpdateRollout.bucketOf(
        deviceId: _deviceId ?? '',
        version: version,
      );

  /// Applies [update], or refuses it and says why.
  ///
  /// [update] is what [check] answered. Passing one it held back is refused
  /// rather than quietly skipped: an application applying an update its own
  /// declaration forbids is a bug, and a call that does nothing is how it
  /// stays one. Called with nothing, it applies whatever the channel offers,
  /// which is the shape the specification's own example uses.
  Future<void> apply({
    DVUpdateInfo? update,
    DVUpdateChannel channel = DVUpdateChannel.production,
  }) async {
    final DVUpdateInfo decided = update == null ? await check(channel: channel) : update;
    final DVUpdateHold? hold = decided.hold;
    if (hold != null) {
      throw StateError(_refusal(decided, hold));
    }
    if (!decided.available) {
      throw StateError('There is no update to apply.');
    }
    // Before, not after: the specification says a forced update resets the
    // session first, and the reason is the order -- landing it on top of a
    // half-finished order is the thing being avoided.
    if (decided.resetsSession) {
      await DV.Platform.display.kiosk?.resetSession();
    }
    final handled = await DVNativeBridge.require<bool>(
      'updates.apply',
      {'channel': channel.name},
    );
    if (!handled) {
      throw StateError('Native update binding rejected the update request.');
    }
    dvPurgeRenderedPages();
  }

  /// Why an update was refused, in terms somebody can act on.
  String _refusal(DVUpdateInfo update, DVUpdateHold hold) {
    final String version = update.version ?? 'the update';
    final DVKioskPolicy? policy = DV.Platform.display.kiosk?.policy;
    final String when = update.notBefore == null
        ? ''
        : ' It will be applied from ${update.notBefore}.';
    return switch (hold) {
      DVUpdateHold.rollout =>
        'This device is not in the ${update.rolloutPercent}% of the fleet '
            '$version has been let out to yet.',
      DVUpdateHold.versionLock =>
        'This application is pinned to $_lockedVersion, and $version is not '
            'it. Call unlockVersion() to accept another.',
      DVUpdateHold.skipped => '$version was skipped.',
      DVUpdateHold.staffMode =>
        'This kiosk applies updates only while staff are present.',
      DVUpdateHold.maintenanceWindow =>
        'This kiosk applies updates inside '
            '${policy?.updatesWindow ?? 'its maintenance window'} and it is '
            'shut.$when',
    };
  }

  Future<void> rollback({
    DVUpdateChannel channel = DVUpdateChannel.production,
  }) async {
    final handled = await DVNativeBridge.require<bool>(
      'updates.rollback',
      {'channel': channel.name},
    );
    if (!handled) {
      throw StateError('Native update binding rejected the rollback request.');
    }
    dvPurgeRenderedPages();
  }

  static String? _lockedVersion;
  static String? _skippedVersion;

  /// The version [check] and [apply] are pinned to, or null when unpinned.
  String? get lockedVersion => _lockedVersion;

  /// Pins the application to [version]: [apply] refuses any other update
  /// until [unlockVersion] is called. A kiosk fleet mid-audit is the use
  /// case — updates keep arriving, the device keeps declining them.
  void lockVersion(String version) {
    _lockedVersion = version.trim().isEmpty ? null : version.trim();
  }

  /// Removes the version pin.
  void unlockVersion() => _lockedVersion = null;

  /// Skips [version]: [shouldApply] declines exactly that version and no
  /// other, so "remind me next release" means what it says.
  void skipImmediateNextVersion(String version) {
    _skippedVersion = version.trim().isEmpty ? null : version.trim();
  }

  /// Whether [update] should be applied now.
  ///
  /// The same answer [check] gives, as a boolean, for a caller holding an
  /// update it read earlier. One implementation, because two that could
  /// disagree is how the kiosk policy came to be enforced in neither.
  bool shouldApply(DVUpdateInfo update) => decide(update).available;

  /// What [applyPages] did, so a caller can report it rather than guess.
  ///
  /// A no-op is not a failure: an OTA patch can be delivered more than once,
  /// and a device under a version lock is declining on purpose.
  ///
  /// With [signedBy] -- the P-256 public key the bundles are sealed with --
  /// only a sealed bundle that verifies against it is applied, and anything
  /// else throws. The dev client opens its bundles with the same check, so a
  /// bundle is trusted the same way whichever mechanism delivered it.
  Future<DVPageUpdateResult> applyPages({
    required Uri from,
    Map<String, String> headers = const <String, String>{},
    DVPageBundleInstaller installer = const DVPageBundleInstaller(),
    List<int>? signedBy,
  }) async {
    final response = await dvSendHttpRequest(
      DVHttpRequest(url: from, method: 'GET', headers: headers),
    );
    if (response.statusCode == 404) {
      return const DVPageUpdateResult._(DVPageUpdateOutcome.none);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Fetching the page bundle from $from failed with HTTP '
        '${response.statusCode}.',
      );
    }

    final DVPageBundle bundle;
    if (signedBy != null) {
      try {
        bundle = DVPageBundle.fromJson(
          DVSignedBundle.open(response.body, publicKey: signedBy).bundle,
        );
      } on DVSignedBundleException catch (error) {
        throw StateError(
          '$from served a page bundle that was refused: ${error.message}',
        );
      }
    } else {
      try {
        bundle = DVPageBundle.decode(response.body);
      } on FormatException catch (error) {
        throw StateError(
          '$from did not return a page bundle: ${error.message}',
        );
      }
    }

    // Page bundles obey the same lock and skip the code path does. A kiosk
    // pinned mid-audit is declining *this release*, and content is part of a
    // release; two independent notions of "pinned" would be a trap.
    if (_lockedVersion != null && bundle.version != _lockedVersion) {
      return DVPageUpdateResult._(
        DVPageUpdateOutcome.declined,
        version: bundle.version,
      );
    }

    final applied = await installer.apply(bundle);
    return DVPageUpdateResult._(
      applied ? DVPageUpdateOutcome.applied : DVPageUpdateOutcome.alreadyApplied,
      version: bundle.version,
      pages: bundle.pages.length,
      removedRoutes: bundle.removedRoutes.length,
    );
  }

  /// Versions of page bundles this installation has applied, newest last.
  Future<List<String>> appliedPageVersions({
    DVPageBundleInstaller installer = const DVPageBundleInstaller(),
  }) =>
      installer.appliedVersions();
}

/// What a page bundle fetch resulted in.
enum DVPageUpdateOutcome {
  /// The bundle was applied and its documents are now live.
  applied,

  /// The bundle's version had already been applied, so nothing was written.
  /// Re-applying would undo edits made since.
  alreadyApplied,

  /// A version lock is in force and this bundle is not the pinned version.
  declined,

  /// The source has no bundle to serve.
  none,
}

class DVPageUpdateResult {
  final DVPageUpdateOutcome outcome;
  final String? version;
  final int pages;
  final int removedRoutes;

  const DVPageUpdateResult._(
    this.outcome, {
    this.version,
    this.pages = 0,
    this.removedRoutes = 0,
  });

  bool get changedAnything => outcome == DVPageUpdateOutcome.applied;

  @override
  String toString() => 'DVPageUpdateResult(${outcome.name}'
      '${version == null ? '' : ', version: $version'}'
      '${pages == 0 ? '' : ', pages: $pages'}'
      '${removedRoutes == 0 ? '' : ', removedRoutes: $removedRoutes'})';
}

class DVBluetooth {
  const DVBluetooth();

  /// Whether any adapter's radio is on.
  ///
  /// The first question when a paired peripheral stops answering, and the
  /// one nobody thinks to ask.
  Future<bool> isEnabled() async =>
      DVNativeBridge.require<bool>('bluetooth.isEnabled');

  Stream<List<String>> scanDevices() async* {
    final devices =
        await DVNativeBridge.require<List<Object?>>('bluetooth.scanDevices');
    yield devices.cast<String>();
  }

  /// The adapters this machine has.
  Future<List<DVBluetoothAdapter>> adapters() async {
    final List<Object?> found =
        await DVNativeBridge.require<List<Object?>>('bluetooth.adapters');
    return <DVBluetoothAdapter>[
      for (final Object? adapter in found)
        if (adapter is Map<Object?, Object?>) DVBluetoothAdapter.fromMap(adapter),
    ];
  }

  /// Every device the machine knows about: paired, connected, or seen.
  ///
  /// Not a scan. This is what is already known, which is what answers "is the
  /// card reader still paired" without turning the radio on and waiting.
  Future<List<DVBluetoothDevice>> devices() async {
    final List<Object?> found =
        await DVNativeBridge.require<List<Object?>>('bluetooth.devices');
    return <DVBluetoothDevice>[
      for (final Object? device in found)
        if (device is Map<Object?, Object?>) DVBluetoothDevice.fromMap(device),
    ];
  }

  /// Pairs the device at [address].
  ///
  /// True when the device is paired at the end of the call, which includes
  /// the case where it already was. A caller told that a device it asked for
  /// is a failure, when the device is paired and working, retries forever.
  ///
  /// Pairing needs an agent to answer for it, and a device with nobody
  /// standing at it has none -- which is said in those words rather than as
  /// a pairing failure, because it sends whoever reads it somewhere else
  /// entirely.
  Future<bool> pair(String address) async => DVNativeBridge.require<bool>(
      'bluetooth.pair', <String, Object?>{'address': address});

  /// Connects to the device at [address].
  ///
  /// Refused for something unpaired, and said to be: the radio is not used
  /// at all in that case, so a timeout would be the wrong diagnosis.
  Future<bool> connect(String address) async => DVNativeBridge.require<bool>(
      'bluetooth.connect', <String, Object?>{'address': address});

  /// Disconnects the device at [address]. Already disconnected is success.
  Future<bool> disconnect(String address) async => DVNativeBridge.require<bool>(
      'bluetooth.disconnect', <String, Object?>{'address': address});

  /// Unpairs the device at [address] and forgets it.
  ///
  /// The other half of pairing, and the one a fleet needs when a reader is
  /// replaced: a device left paired to hardware that is gone is a slot the
  /// new one cannot take.
  Future<bool> forget(String address) async => DVNativeBridge.require<bool>(
      'bluetooth.forget', <String, Object?>{'address': address});
}

class DVNfc {
  const DVNfc();
  Future<bool> isAvailable() async =>
      DVNativeBridge.require<bool>('nfc.isAvailable');
  Future<String> readTag() async =>
      DVNativeBridge.require<String>('nfc.readTag');

  /// Writes [value] to the tag currently on the reader.
  ///
  /// A value that is a URI in a scheme a reader can follow is written as a
  /// URI record, and everything else as text. That distinction is not
  /// cosmetic: a link written into a text record reads back as exactly the
  /// characters somebody typed and does nothing when a phone touches it.
  ///
  /// [language] is the NDEF text record's language code, which the format
  /// requires and some readers show an empty record without.
  ///
  /// False rather than an exception when the tag will not take it -- there
  /// is no tag on the reader, it is locked, it was taken away mid-write --
  /// because this is called from a screen somebody is standing at.
  Future<bool> writeTag(String value, {String language = 'en'}) async =>
      DVNativeBridge.require<bool>('nfc.writeTag',
          <String, Object?>{'value': value, 'language': language});
}

class DVHardwareCapability {
  final String id;
  final String label;
  final bool available;
  final Map<String, String> metadata;

  const DVHardwareCapability({
    required this.id,
    required this.label,
    required this.available,
    this.metadata = const <String, String>{},
  });

  factory DVHardwareCapability.fromMap(Map<Object?, Object?> map) {
    final rawMetadata = map['metadata'];
    return DVHardwareCapability(
      id: map['id']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      available: map['available'] == true,
      metadata: rawMetadata is Map
          ? rawMetadata.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const <String, String>{},
    );
  }

  Map<String, Object> toMap() => <String, Object>{
        'id': id,
        'label': label,
        'available': available,
        'metadata': metadata,
      };
}

class DVHardwareCapabilityManifest {
  final String deviceId;
  final List<DVHardwareCapability> capabilities;

  const DVHardwareCapabilityManifest({
    required this.deviceId,
    required this.capabilities,
  });

  factory DVHardwareCapabilityManifest.fromMap(Map<Object?, Object?> map) {
    final rawCapabilities = map['capabilities'];
    return DVHardwareCapabilityManifest(
      deviceId: map['deviceId']?.toString() ?? '',
      capabilities: rawCapabilities is List
          ? rawCapabilities
              .whereType<Map<Object?, Object?>>()
              .map(DVHardwareCapability.fromMap)
              .toList(growable: false)
          : const <DVHardwareCapability>[],
    );
  }
}

class DVDeviceHealth {
  final bool healthy;
  final DateTime checkedAt;
  final Map<String, String> diagnostics;

  const DVDeviceHealth({
    required this.healthy,
    required this.checkedAt,
    this.diagnostics = const <String, String>{},
  });

  factory DVDeviceHealth.fromMap(Map<Object?, Object?> map) {
    final rawDiagnostics = map['diagnostics'];
    return DVDeviceHealth(
      healthy: map['healthy'] == true,
      checkedAt: DateTime.tryParse(map['checkedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      diagnostics: rawDiagnostics is Map
          ? rawDiagnostics.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const <String, String>{},
    );
  }
}

class DVFleetProvisioningRequest {
  final String deviceId;
  final String fleetId;
  final Map<String, String> labels;

  const DVFleetProvisioningRequest({
    required this.deviceId,
    required this.fleetId,
    this.labels = const <String, String>{},
  });

  Map<String, Object> toMap() => <String, Object>{
        'deviceId': deviceId,
        'fleetId': fleetId,
        'labels': labels,
      };
}

class DVDeviceProvisioningResult {
  final String deviceId;
  final String fleetId;
  final bool provisioned;

  const DVDeviceProvisioningResult({
    required this.deviceId,
    required this.fleetId,
    required this.provisioned,
  });

  factory DVDeviceProvisioningResult.fromMap(Map<Object?, Object?> map) {
    return DVDeviceProvisioningResult(
      deviceId: map['deviceId']?.toString() ?? '',
      fleetId: map['fleetId']?.toString() ?? '',
      provisioned: map['provisioned'] == true,
    );
  }
}

class DVDeviceDiagnosticsBundle {
  final String deviceId;
  final Map<String, String> logs;
  final Map<String, String> metrics;

  const DVDeviceDiagnosticsBundle({
    required this.deviceId,
    this.logs = const <String, String>{},
    this.metrics = const <String, String>{},
  });

  factory DVDeviceDiagnosticsBundle.fromMap(Map<Object?, Object?> map) {
    Map<String, String> stringMap(Object? value) {
      if (value is! Map) return const <String, String>{};
      return value.map((key, item) => MapEntry('$key', '$item'));
    }

    return DVDeviceDiagnosticsBundle(
      deviceId: map['deviceId']?.toString() ?? '',
      logs: stringMap(map['logs']),
      metrics: stringMap(map['metrics']),
    );
  }
}

/// A serial port this machine has.
///
/// [path] is what to open. [name] is the stable name udev keeps for it, which
/// is what an installation writes down: `ttyUSB0` is whichever adapter was
/// plugged in first, and changes when somebody unplugs two and puts them back
/// in the other order.
class DVSerialPort {
  const DVSerialPort({required this.path, this.name});

  final String path;
  final String? name;

  factory DVSerialPort.fromMap(Map<Object?, Object?> map) => DVSerialPort(
        path: '${map['path']}',
        name: map['name']?.toString(),
      );
}

/// An open serial port.
class DVSerialConnection {
  const DVSerialConnection(this.handle, this.path);

  /// The binding's handle for this port.
  final int handle;

  /// The device this port was opened on.
  final String path;

  /// Writes [bytes] and returns how many the device took.
  ///
  /// Fewer than were given is not an error: a serial device has a buffer and
  /// it can be full. The caller decides whether to wait and send the rest,
  /// because only the caller knows whether the protocol allows a pause in
  /// the middle of a frame.
  Future<int> write(Uint8List bytes) => DVNativeBridge.require<int>(
        'device.serial.write',
        <String, Object?>{'handle': handle, 'bytes': bytes},
      );

  /// Waits up to [timeout] for bytes and returns what arrived.
  ///
  /// The isolate waits with it: nothing else in the app runs until bytes arrive
  /// or the timeout passes, so a read in a loop belongs to [listen] instead. A
  /// zero [timeout] looks once and returns what is already there.
  ///
  /// Empty means the timeout passed with the device quiet, which is a normal
  /// thing for a device to do and not a failure. A port that has been closed
  /// throws instead: no bytes from a shut port and no bytes from a silent
  /// device are the same observation and different faults.
  Future<Uint8List> read({
    int max = 4096,
    Duration timeout = const Duration(seconds: 1),
  }) async {
    final List<Object?> bytes = await DVNativeBridge.require<List<Object?>>(
      'device.serial.read',
      <String, Object?>{
        'handle': handle,
        'max': max,
        'timeoutMs': timeout.inMilliseconds,
      },
    );
    return Uint8List.fromList(<int>[
      for (final Object? b in bytes)
        if (b is int) b,
    ]);
  }

  /// What arrives, as it arrives, without ever blocking the isolate.
  ///
  /// [read] waits for bytes for up to its timeout, and while it waits nothing else
  /// in the app runs: no timer, no frame, no tap. A loop of those is an app that
  /// does not respond. This looks every [every] with no waiting and gives the
  /// bytes it finds, so the application stays responsive and a device that is
  /// quiet costs nothing. Cancel the subscription to stop. The stream ends with
  /// an error when the port is closed or unplugged under it, which is a fault
  /// and not a quiet device.
  Stream<Uint8List> listen({Duration every = const Duration(milliseconds: 20), int max = 4096}) {
    late final StreamController<Uint8List> controller;
    Timer? timer;
    bool looking = false;
    controller = StreamController<Uint8List>(
      onListen: () {
        timer = Timer.periodic(every, (_) async {
          if (looking) return;
          looking = true;
          try {
            final Uint8List bytes = await read(max: max, timeout: Duration.zero);
            if (bytes.isNotEmpty && !controller.isClosed) controller.add(bytes);
          } on Object catch (error) {
            timer?.cancel();
            if (!controller.isClosed) {
              controller.addError(error);
              await controller.close();
            }
          } finally {
            looking = false;
          }
        });
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }

  Future<void> close() async {
    await DVNativeBridge.require<bool>(
      'device.serial.close',
      <String, Object?>{'handle': handle},
    );
  }
}

/// A device on the bus.
class DVUsbDevice {
  const DVUsbDevice({
    required this.path,
    required this.vendorId,
    required this.productId,
    this.manufacturer,
    this.product,
    this.serial,
    this.bus,
    this.address,
  });

  /// The kernel's name for it: `1-1`, `usb2`, `3-1.4`.
  final String path;

  /// The USB vendor and product ids, as the numbers everyone quotes them by.
  final int vendorId;
  final int productId;

  /// What the device says about itself, when it says anything. A hub or a
  /// cheap adapter often says nothing.
  final String? manufacturer;
  final String? product;
  final String? serial;

  final int? bus;
  final int? address;

  Map<String, Object?> toMap() => <String, Object?>{
        'path': path,
        'vendorId': vendorId,
        'productId': productId,
        if (manufacturer != null) 'manufacturer': manufacturer,
        if (product != null) 'product': product,
        if (serial != null) 'serial': serial,
        if (bus != null) 'bus': bus,
        if (address != null) 'address': address,
      };

  /// `1d6b:0002`, the way lsusb prints it and the way a datasheet quotes it.
  String get id => '${_hex(vendorId)}:${_hex(productId)}';

  static String _hex(int value) =>
      value.toRadixString(16).padLeft(4, '0');
}

/// A Bluetooth adapter on this machine.
class DVBluetoothAdapter {
  const DVBluetoothAdapter({
    required this.path,
    required this.address,
    this.name,
    this.powered = false,
    this.discovering = false,
  });

  /// BlueZ's object path: `/org/bluez/hci0`.
  final String path;
  final String address;
  final String? name;

  /// Whether the radio is on. The first question when a paired peripheral
  /// stops answering.
  final bool powered;
  final bool discovering;

  Map<String, Object?> toMap() => <String, Object?>{
        'path': path,
        'address': address,
        if (name != null) 'name': name,
        'powered': powered,
        'discovering': discovering,
      };

  static DVBluetoothAdapter fromMap(Map<Object?, Object?> map) =>
      DVBluetoothAdapter(
        path: '${map['path']}',
        address: '${map['address']}',
        name: map['name']?.toString(),
        powered: map['powered'] == true,
        discovering: map['discovering'] == true,
      );
}

/// A Bluetooth device this machine knows about: paired, connected, or seen.
class DVBluetoothDevice {
  const DVBluetoothDevice({
    required this.path,
    required this.address,
    this.name,
    this.paired = false,
    this.connected = false,
    this.rssi,
    this.adapter,
  });

  final String path;
  final String address;

  /// Null for a device that has never said its name -- one out of range
  /// advertises an address and nothing else.
  final String? name;

  final bool paired;
  final bool connected;

  /// Signal strength in dBm, when it has been heard recently.
  final int? rssi;

  /// The adapter that knows it.
  final String? adapter;

  Map<String, Object?> toMap() => <String, Object?>{
        'path': path,
        'address': address,
        if (name != null) 'name': name,
        'paired': paired,
        'connected': connected,
        if (rssi != null) 'rssi': rssi,
        if (adapter != null) 'adapter': adapter,
      };

  static DVBluetoothDevice fromMap(Map<Object?, Object?> map) =>
      DVBluetoothDevice(
        path: '${map['path']}',
        address: '${map['address']}',
        name: map['name']?.toString(),
        paired: map['paired'] == true,
        connected: map['connected'] == true,
        rssi: map['rssi'] is int ? map['rssi']! as int : null,
        adapter: map['adapter']?.toString(),
      );
}

/// The USB bus, under `DV.Platform.device.usb`.
class DVUsb {
  const DVUsb();

  /// The devices on the bus.
  ///
  /// What is plugged in, not what can be talked to: a fleet asking why a
  /// kiosk stopped scanning needs to know whether the scanner is there at
  /// all, and that is a different question from opening it.
  Future<List<DVUsbDevice>> devices() async {
    final List<Object?> found =
        await DVNativeBridge.require<List<Object?>>('device.usb.devices');
    return <DVUsbDevice>[
      for (final Object? device in found)
        if (device is Map<Object?, Object?>) _deviceFrom(device),
    ];
  }

  static DVUsbDevice _deviceFrom(Map<Object?, Object?> map) => DVUsbDevice(
        path: '${map['path']}',
        vendorId: map['vendorId'] is int ? map['vendorId']! as int : 0,
        productId: map['productId'] is int ? map['productId']! as int : 0,
        manufacturer: map['manufacturer']?.toString(),
        product: map['product']?.toString(),
        serial: map['serial']?.toString(),
        bus: map['bus'] is int ? map['bus']! as int : null,
        address: map['address'] is int ? map['address']! as int : null,
      );

  /// Opens the device on [bus] at [address], returning a handle.
  ///
  /// Listing is a reader and this is not: it needs write access to the
  /// device node, which on most distributions means a udev rule. A refusal
  /// says that in those words rather than as a permission error, because it
  /// is not a fault in the calling code.
  Future<int> open({required int bus, required int address}) async =>
      DVNativeBridge.require<int>(
          'device.usb.open', <String, Object?>{'bus': bus, 'address': address});

  /// Claims an interface so transfers on it belong to this process.
  ///
  /// The kernel will not let two things drive one interface. That is the
  /// point rather than an obstacle: a scanner usbhid is already reading
  /// would otherwise deliver half its bytes here and half to the input
  /// layer, and neither half is a barcode.
  Future<bool> claim(int handle, int interface) async =>
      DVNativeBridge.require<bool>('device.usb.claim',
          <String, Object?>{'handle': handle, 'interface': interface});

  /// Writes to an endpoint, answering how many bytes the device took.
  Future<int> write(int handle, int endpoint, List<int> bytes,
          {int timeoutMs = 1000}) async =>
      DVNativeBridge.require<int>('device.usb.write', <String, Object?>{
        'handle': handle,
        'endpoint': endpoint,
        'bytes': bytes,
        'timeoutMs': timeoutMs,
      });

  /// Reads from an endpoint. The direction bit is set for you.
  Future<List<int>> read(int handle, int endpoint,
          {int max = 512, int timeoutMs = 1000}) async =>
      DVNativeBridge.require<List<int>>('device.usb.read', <String, Object?>{
        'handle': handle,
        'endpoint': endpoint,
        'max': max,
        'timeoutMs': timeoutMs,
      });

  /// Releases every claimed interface and closes the handle.
  ///
  /// The claims go back first. A descriptor closed with an interface still
  /// claimed leaves the kernel driver unbound until the device is replugged,
  /// so the next run finds hardware that no longer works and nothing that
  /// says why.
  Future<bool> close(int handle) async => DVNativeBridge.require<bool>(
      'device.usb.close', <String, Object?>{'handle': handle});
}

/// The serial ports, under `DV.Platform.device.serial`.
class DVSerial {
  const DVSerial();

  /// The serial ports this machine has.
  Future<List<DVSerialPort>> ports() async {
    final List<Object?> found =
        await DVNativeBridge.require<List<Object?>>('device.serial.ports');
    return <DVSerialPort>[
      for (final Object? port in found)
        if (port is Map) DVSerialPort.fromMap(port),
    ];
  }

  /// Opens [path] at [baud], in raw mode.
  ///
  /// Raw is not an option here. A serial line left in a terminal's default
  /// mode turns carriage returns into newlines and stops at the first 0x1a,
  /// so a text protocol works and the first binary frame arrives short --
  /// which is the sort of fault that is blamed on the device for a week.
  Future<DVSerialConnection> open(String path, {int baud = 9600}) async {
    final int handle = await DVNativeBridge.require<int>(
      'device.serial.open',
      <String, Object?>{'path': path, 'baud': baud},
    );
    return DVSerialConnection(handle, path);
  }
}

class DVDeviceControls {
  const DVDeviceControls();

  /// The serial ports, and what is on them.
  DVSerial get serial => const DVSerial();

  /// What is plugged into this machine.
  DVUsb get usb => const DVUsb();

  Future<DVHardwareCapabilityManifest> capabilityManifest() async {
    final result = await DVNativeBridge.require<Map<Object?, Object?>>(
      'device.capabilityManifest',
    );
    return DVHardwareCapabilityManifest.fromMap(result);
  }

  Future<DVDeviceHealth> health() async {
    final result =
        await DVNativeBridge.require<Map<Object?, Object?>>('device.health');
    return DVDeviceHealth.fromMap(result);
  }

  Future<void> armWatchdog({
    required Duration timeout,
    String reason = 'runtime',
  }) async {
    final handled = await DVNativeBridge.require<bool>(
      'device.watchdog.arm',
      <String, Object>{
        'timeoutMs': timeout.inMilliseconds,
        'reason': reason,
      },
    );
    if (!handled) throw StateError('Native watchdog binding rejected arm.');
  }

  Future<void> heartbeat() async {
    final handled = await DVNativeBridge.require<bool>(
      'device.watchdog.heartbeat',
    );
    if (!handled) {
      throw StateError('Native watchdog binding rejected heartbeat.');
    }
  }

  Future<DVDeviceProvisioningResult> provision(
    DVFleetProvisioningRequest request,
  ) async {
    final result = await DVNativeBridge.require<Map<Object?, Object?>>(
      'device.fleet.provision',
      request.toMap(),
    );
    return DVDeviceProvisioningResult.fromMap(result);
  }

  Future<DVDeviceDiagnosticsBundle> collectDiagnostics() async {
    final result = await DVNativeBridge.require<Map<Object?, Object?>>(
      'device.diagnostics.collect',
    );
    return DVDeviceDiagnosticsBundle.fromMap(result);
  }
}

/// An app installed on the device that can be launched.
class DVInstalledApp {
  const DVInstalledApp({required this.packageName, required this.label, this.icon});

  /// The package, e.g. `com.termux`: what [DVApps.open] takes.
  final String packageName;

  /// The name the device shows under the app's icon.
  final String label;

  /// The app's icon as PNG bytes, or null when it was not asked for or the
  /// app has none.
  final Uint8List? icon;
}

/// One of another app's own shortcuts, as a launcher shows them when that
/// app's icon is long-pressed: "New chat", "Scan a document". Android's
/// LauncherApps lists them for the phone's home app only.
class DVInstalledAppShortcut {
  const DVInstalledAppShortcut({required this.packageName, required this.id, required this.label, this.icon});

  /// The app the shortcut belongs to.
  final String packageName;

  /// The app's own id for it: what [DVApps.openShortcut] starts.
  final String id;

  /// Its short name, as the app gives it.
  final String label;

  /// Its icon as PNG bytes, or null when it has none.
  final Uint8List? icon;
}

/// What happened to an installed package, as Android broadcast it.
enum DVPackageChangeKind {
  /// Newly installed.
  added,

  /// Uninstalled.
  removed,

  /// Updated to a new version (an update is not an uninstall and an install).
  replaced,

  /// Enabled, disabled, or one of its components changed.
  changed,
}

/// One install, uninstall, update or change of a package while the app runs.
class DVPackageChange {
  const DVPackageChange(this.kind, this.packageName);

  final DVPackageChangeKind kind;
  final String packageName;
}

/// The pages of the phone's own Settings an app can open, each with the
/// words a search finds it by.
enum DVSystemSettingsPage {
  main('Settings', <String>['settings', 'system', 'preferences']),
  wifi('Wi-Fi', <String>['wifi', 'wi-fi', 'wireless', 'network', 'internet']),
  internet('Network & internet', <String>['network', 'internet', 'mobile data', 'sim', 'airplane', 'hotspot']),
  bluetooth('Bluetooth', <String>['bluetooth', 'pair', 'headphones', 'devices']),
  display('Display', <String>['display', 'brightness', 'screen', 'dark mode', 'font size', 'wallpaper']),
  sound('Sound', <String>['sound', 'volume', 'ringtone', 'vibrate', 'do not disturb']),
  notifications('Notifications', <String>['notifications', 'alerts', 'badges']),
  battery('Battery', <String>['battery', 'power', 'saver', 'charging']),
  apps('Apps', <String>['apps', 'applications', 'permissions', 'default apps']),
  homeApp('Home app', <String>['home app', 'launcher', 'default home']),
  storage('Storage', <String>['storage', 'space', 'memory', 'files']),
  location('Location', <String>['location', 'gps']),
  security('Security & privacy', <String>['security', 'privacy', 'lock screen', 'password', 'fingerprint']),
  accessibility('Accessibility', <String>['accessibility', 'talkback', 'magnification', 'text size']),
  language('Languages & input', <String>['language', 'keyboard', 'input']),
  dateTime('Date & time', <String>['date', 'time', 'time zone', 'clock']),
  developer('Developer options', <String>['developer', 'usb debugging', 'adb']),
  about('About phone', <String>['about', 'phone', 'android version', 'build number', 'model']);

  const DVSystemSettingsPage(this.title, this.keywords);

  /// The page's name, as the phone's Settings calls it.
  final String title;

  /// Lower-case words a search for the page matches.
  final List<String> keywords;
}

/// What an app is for on the phone, as Android's default apps are chosen.
enum DVAppRole { phone, messages, browser, camera, email, maps }

/// Something the system told a home app, as it happened: which signal, when
/// (elapsed realtime, in milliseconds), and what came with it.
///
/// The names: `home` (Home reached the app), `homeByService` (the Recents
/// service pressed Home to close the system's Recents; not a Home press),
/// `back` (Back reached the activity), `recents` (the system's
/// "recentapps" broadcast), `recentsReplaced` (the opt-in Recents service
/// brought the app forward; [detail] is what it saw: `key`, `button` or
/// `window`), `closeSystemDialogs` ([detail] is the broadcast's reason),
/// `pause`, `stop`, `userLeaveHint`, `focus` ([detail] `gained` or `lost`)
/// and `window` (the Recents service saw a window open; [detail] is its
/// package and class).
class const DVHomeAppSignal(final String name, final int at, [final String detail = '']);

/// The `dev.dartvel/system_keys` channel. The MainActivity
/// `dartvel.android.launcher: true` writes sends `<name>:<stamp>[:<detail>]`
/// as each signal happens: Android does not pause or resume a home app that
/// is already in front when Home is pressed, so they cannot wait for a
/// lifecycle change.
abstract final class _DVSystemKeys {
  static const String channel = 'dev.dartvel/system_keys';
  static final StreamController<DVHomeAppSignal> _keys = StreamController<DVHomeAppSignal>.broadcast();

  static Stream<DVHomeAppSignal> get heard {
    // Set on every listen: a test binding, or a hot restart, can swap the
    // messenger, and setting the same handler again is harmless.
    ServicesBinding.instance.defaultBinaryMessenger.setMessageHandler(channel, (ByteData? message) async {
      final List<String> parts = (const StringCodec().decodeMessage(message) ?? '').split(':');
      if (parts.length >= 2 && parts.first.isNotEmpty) {
        _keys.add(DVHomeAppSignal(parts.first, int.tryParse(parts[1]) ?? 0, parts.skip(2).join(':')));
      }
      return null;
    });
    return _keys.stream;
  }

  /// Asks the MainActivity [question] over `dev.dartvel/home_app`; null
  /// where nothing answers (not Android, not a home app, an older build).
  static Future<String?> ask(String question) async {
    final ByteData? answer = await ServicesBinding.instance.defaultBinaryMessenger.send('dev.dartvel/home_app', const StringCodec().encodeMessage(question));
    return const StringCodec().decodeMessage(answer);
  }
}

/// The apps installed on this device that can be launched, and opening them.
///
/// Android only, through JNI: no other platform lets one app see and start
/// the others. Elsewhere [isSupported] is false and the calls throw
/// [UnsupportedError], so an application can show its own message rather
/// than an empty list that looks like a device with no apps.
///
/// Seeing other apps needs the `<queries>` declaration Android 11 requires,
/// which `dartvel.android.launcher: true` writes into the manifest.
/// What a home app is told when it asks the phone to stop an app, with enough
/// about the phone to see why it did or did not: for a diagnostics screen.
/// [DVApps.closeAppReport] returns one; nothing in it is private to the
/// person (the phone's make, Android's version, one app's package).
class DVAppCloseReport {
  const DVAppCloseReport({
    required this.package,
    this.sdkInt = 0,
    this.manufacturer = '',
    this.brand = '',
    this.display = '',
    this.permissionGranted,
    this.requested = false,
    this.skipped,
    this.error,
    this.wasStopped,
    this.isSystemApp,
  });

  factory DVAppCloseReport.fromMap(String package, Map<Object?, Object?>? map) {
    if (map == null) return DVAppCloseReport(package: package);
    bool? flag(String name) => map[name] is bool ? map[name] as bool : null;
    String text(String name) => map[name] is String ? map[name] as String : '';
    String? note(String name) => map[name] is String && (map[name] as String).isNotEmpty ? map[name] as String : null;
    return DVAppCloseReport(
      package: package,
      sdkInt: map['sdk'] is num ? (map['sdk'] as num).toInt() : 0,
      manufacturer: text('manufacturer'),
      brand: text('brand'),
      display: text('display'),
      permissionGranted: flag('permissionGranted'),
      requested: map['requested'] == true,
      skipped: note('skipped'),
      error: note('error'),
      wasStopped: flag('stopped'),
      isSystemApp: flag('system'),
    );
  }

  /// The app asked about.
  final String package;

  /// Android's API level (Build.VERSION.SDK_INT); 0 when the phone did not say.
  final int sdkInt;

  /// Build.MANUFACTURER, Build.BRAND and Build.DISPLAY (the phone maker's build id).
  final String manufacturer;
  final String brand;
  final String display;

  /// Whether `android.permission.KILL_BACKGROUND_PROCESSES` is granted to this
  /// app; null when the phone did not say.
  final bool? permissionGranted;

  /// Whether the system was asked to stop the app's background processes.
  final bool requested;

  /// Why no request was made, when none was (an empty package, this app, Android 14 and later).
  final String? skipped;

  /// The error the system raised for the request, when it raised one.
  final String? error;

  /// Whether the system had the app in its stopped state before the call (set
  /// by Force stop; a background kill does not set it); null when unknown.
  final bool? wasStopped;

  /// Whether the app is part of the phone's system image; null when unknown.
  final bool? isSystemApp;

  /// The request was made and the system raised nothing. The system does not
  /// say whether the app stopped.
  bool get worked => requested && error == null;
}

/// What the system says about one installed app, with no special permission:
/// [DVApps.appState].
class DVAppState {
  const DVAppState({this.isInstalled = false, this.isStopped, this.isSystemApp});

  factory DVAppState.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const DVAppState();
    return DVAppState(
      isInstalled: map['installed'] == true,
      isStopped: map['stopped'] is bool ? map['stopped'] as bool : null,
      isSystemApp: map['system'] is bool ? map['system'] as bool : null,
    );
  }

  /// False for an app that is gone or that this app is not allowed to see.
  final bool isInstalled;

  /// The system's stopped state: true after Force stop, until the app is
  /// started again. A background kill does not set it. Null when unknown.
  final bool? isStopped;

  /// Whether the app is part of the phone's system image; null when unknown.
  final bool? isSystemApp;
}

/// How [DVApps.forceStop] ended.
enum DVForceStopResult {
  /// The app's App info page was opened, Force stop and its dialog pressed,
  /// and the phone now has the app in its stopped state.
  stopped('The app was force stopped.'),

  /// Force stop stayed disabled: the phone says the app is not running.
  wasNotRunning('The phone says the app was not running.'),

  /// The accessibility service is off, so nothing can press the buttons.
  serviceOff('The Recents service is off, so Force stop cannot be pressed for you.'),

  /// The service is on but sees no window: Android asks the person to turn it
  /// off and on again after an update that adds a capability.
  noWindowAccess('The service cannot read windows yet. Turn Dev Launcher Recents off and on again in Accessibility settings.'),

  /// The App info page did not open or was never in front.
  settingsNotShown('The app\'s info page did not come up.'),

  /// The App info page was open and no Force stop button was found on it.
  buttonNotFound('No Force stop button was found on this phone\'s app info page.'),

  /// Force stop was pressed and the phone did not confirm the app stopped.
  notConfirmed('Force stop was pressed but the phone did not confirm the app stopped.'),

  /// The App info page could not be started.
  openFailed('The phone would not open the app\'s info page.'),

  /// Another Force stop was already under way.
  busy('Another app was still being closed.'),

  /// Nothing answered, or the answer was one this version does not know.
  unavailable('Force stop is not available on this phone.');

  const DVForceStopResult(this.explanation);

  /// One plain sentence for the person.
  final String explanation;

  /// The app is stopped, or was not running: nothing more to do.
  bool get didStop => this == stopped || this == wasNotRunning;
}

class DVApps {
  const DVApps();

  /// Whether this platform can list and open installed apps.
  bool get isSupported => DVNativeBridge.isRegistered('apps.list');

  /// Every launchable app, sorted by name ignoring case. [icons] false skips
  /// drawing the icons, which is most of the cost on a phone with many apps.
  Future<List<DVInstalledApp>> list({bool icons = true}) async {
    if (!isSupported) {
      throw UnsupportedError('Listing installed apps is available on Android only.');
    }
    final List<Object?> raw = await DVNativeBridge.require<List<Object?>>('apps.list', <String, Object?>{'icons': icons});
    final List<DVInstalledApp> apps = <DVInstalledApp>[
      for (final Object? item in raw)
        if (item is Map && '${item['package'] ?? ''}'.isNotEmpty)
          DVInstalledApp(
            packageName: '${item['package']}',
            // A blank name would be an icon with nothing under it.
            label: '${item['label'] ?? ''}'.trim().isEmpty ? '${item['package']}' : '${item['label']}'.trim(),
            icon: item['icon'] is Uint8List && (item['icon'] as Uint8List).isNotEmpty ? item['icon'] as Uint8List : null,
          ),
    ];
    apps.sort((DVInstalledApp a, DVInstalledApp b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return apps;
  }

  /// [packageName]'s launcher icon as PNG bytes, or null when it cannot be
  /// drawn. One at a time, so a launcher can list names with
  /// `list(icons: false)` at once and fill icons in after the first frame.
  Future<Uint8List?> icon(String packageName) async {
    if (!DVNativeBridge.isRegistered('apps.icon')) {
      throw UnsupportedError('Reading app icons is available on Android only.');
    }
    final Object? bytes = await DVNativeBridge.require<Object?>('apps.icon', <String, Object?>{'package': packageName});
    return bytes is Uint8List && bytes.isNotEmpty ? bytes : null;
  }

  /// Whether this app is the phone's home app (what the home button opens).
  /// Needs `dartvel.android.launcher: true` in pubspec.yaml to ever be true.
  Future<bool> isDefaultLauncher() async {
    if (!DVNativeBridge.isRegistered('apps.isDefaultLauncher')) {
      throw UnsupportedError('Being the home app is possible on Android only.');
    }
    return DVNativeBridge.require<bool>('apps.isDefaultLauncher');
  }

  /// Asks the person to make this app the phone's home app. Android has no
  /// permission for it: the system shows its own question (Android 10 and
  /// later) or its Home app settings, and the person decides. Check
  /// [isDefaultLauncher] again when the app is resumed.
  Future<void> requestDefaultLauncher() async {
    if (!DVNativeBridge.isRegistered('apps.requestDefaultLauncher')) {
      throw UnsupportedError('Being the home app is possible on Android only.');
    }
    final bool shown = await DVNativeBridge.require<bool>('apps.requestDefaultLauncher');
    if (!shown) throw StateError('This device has no screen for choosing the home app.');
  }

  /// The app the phone opens for [role], as the person set it: their default
  /// browser for a web link, their messaging app for a text. When no default
  /// is set, the first app that handles the role; null when none does. A
  /// launcher builds its dock from these rather than from a list of package
  /// names, which is wrong on every phone where someone chose another app.
  Future<String?> defaultFor(DVAppRole role) async {
    if (!DVNativeBridge.isRegistered('apps.defaultFor')) {
      throw UnsupportedError('Reading the default apps is available on Android only.');
    }
    final Object? package = await DVNativeBridge.require<Object?>('apps.defaultFor', <String, Object?>{'role': role.name});
    return package is String && package.isNotEmpty ? package : null;
  }

  /// One event each time the person presses Home and lands on this app as
  /// the phone's home app: while it is already in front (where a launcher
  /// closes its drawer and goes back to its first page) and when Home brings
  /// it back from another app.
  ///
  /// Android hands that press to the home app as a new intent. From Android
  /// 10, a home app that is already in front gets the intent and nothing
  /// else: no pause and no resume, so nothing that waits for a resume ever
  /// hears it. The MainActivity `dartvel.android.launcher: true` writes
  /// stamps the intent and tells the app at once (the
  /// `dev.dartvel/system_keys` channel); the stamp read on resume catches a
  /// press made while the engine was not listening, and the same stamp is
  /// never two events. Where no binding is registered (not Android, or not a
  /// home app) the stream is empty.
  Stream<void> get homePresses {
    if (!DVNativeBridge.isRegistered('apps.homePressedAt')) return const Stream<void>.empty();
    late final StreamController<void> controller;
    AppLifecycleListener? listener;
    StreamSubscription<DVHomeAppSignal>? keys;
    int? seen;
    void heard(int stamp) {
      final int? before = seen;
      seen = stamp;
      if (before != null && stamp != 0 && stamp != before && !controller.isClosed) controller.add(null);
    }

    Future<int> stamp() async {
      final Object? value = await DVNativeBridge.invoke<Object?>('apps.homePressedAt');
      return value is int ? value : 0;
    }

    controller = StreamController<void>(
      onListen: () {
        // What is there before anyone listened is not a press they missed.
        stamp().then((int value) => seen ??= value);
        keys = _DVSystemKeys.heard.where((DVHomeAppSignal key) => key.name == 'home').listen((DVHomeAppSignal key) => heard(key.at));
        listener = AppLifecycleListener(onResume: () => unawaited(stamp().then(heard)));
      },
      onCancel: () {
        keys?.cancel();
        keys = null;
        listener?.dispose();
        listener = null;
      },
    );
    return controller.stream;
  }

  /// One event each time the person presses Recents while this home app is
  /// in front and the system shows nothing over it.
  ///
  /// Where the system's Recents answers, it covers the app and this stream
  /// stays quiet. Phones whose own launcher hosts Recents can show nothing
  /// when another app is the home app; when the press still reaches the app
  /// as the system's "recentapps" broadcast, the MainActivity
  /// `dartvel.android.launcher: true` writes tells the app at once (the
  /// `dev.dartvel/system_keys` channel). A press after which the app is
  /// still in front a moment later went unanswered, and the app can show its
  /// own recent apps. A phone that sends nothing at all for the press (the
  /// button is the system's, not a key the app receives) gives no event:
  /// no app can hear it there. Where no binding is registered the stream is
  /// empty.
  Stream<void> get recentsPresses {
    if (!DVNativeBridge.isRegistered('apps.recentsPressedAt')) return const Stream<void>.empty();
    late final StreamController<void> controller;
    AppLifecycleListener? listener;
    StreamSubscription<DVHomeAppSignal>? keys;
    Timer? pending;
    int? seen;
    int? replacedSeen;
    final AppLifecycleState? now = WidgetsBinding.instance.lifecycleState;
    bool inFront = now == null || now == AppLifecycleState.resumed;
    Future<int> stamp() async {
      final Object? value = await DVNativeBridge.invoke<Object?>('apps.recentsPressedAt');
      return value is int ? value : 0;
    }

    void heard(int value) {
      if (!inFront || value == 0 || value == seen) return;
      seen = value;
      // Answered presses cover the app at once; wait to see.
      pending?.cancel();
      pending = Timer(const Duration(milliseconds: 600), () {
        if (inFront && !controller.isClosed) controller.add(null);
      });
    }

    void leave() {
      inFront = false;
      pending?.cancel();
    }

    controller = StreamController<void>(
      onListen: () {
        stamp().then((int value) => seen ??= value);
        keys = _DVSystemKeys.heard.listen((DVHomeAppSignal key) {
          if (key.name == 'recents') heard(key.at);
          // The Recents service already put the app in front, in place of
          // the system's Recents: nothing to wait for.
          // Kept apart from [seen]: the resume that follows the service's
          // new intent reads the same stamp, and may read it first.
          if (key.name == 'recentsReplaced' && key.at != replacedSeen && !controller.isClosed) {
            replacedSeen = key.at;
            pending?.cancel();
            controller.add(null);
          }
        });
        listener = AppLifecycleListener(
          onInactive: leave,
          onHide: leave,
          onPause: leave,
          onResume: () {
            // A press made while covered was answered by what covered it.
            stamp().then((int value) {
              seen = value;
              inFront = true;
            });
          },
        );
      },
      onCancel: () {
        keys?.cancel();
        keys = null;
        pending?.cancel();
        listener?.dispose();
        listener = null;
      },
    );
    return controller.stream;
  }

  /// Everything the system tells this home app, as it happens: Home,
  /// Recents, the reason of each close-system-dialogs broadcast, pauses,
  /// stops, focus changes and what the Recents service sees. Phones differ
  /// in what they send for the Recents button; a diagnostics screen that
  /// lists these shows what one phone really does. Empty where the app is
  /// not an Android home app.
  Stream<DVHomeAppSignal> get homeAppSignals =>
      DVNativeBridge.isRegistered('apps.homePressedAt') ? _DVSystemKeys.heard : const Stream<DVHomeAppSignal>.empty();

  /// Whether the person has turned on this app's Recents service
  /// (`dartvel.android.recentsService: true`), the accessibility service
  /// that shows the app's own Recents in place of the system's. False
  /// where there is none.
  Future<bool> get isRecentsServiceOn async {
    if (!DVNativeBridge.isRegistered('apps.homePressedAt')) return false;
    return await _DVSystemKeys.ask('recentsService.isOn') == 'true';
  }

  /// Opens the system's Accessibility settings, where the person turns the
  /// Recents service on or off. Android lets no app turn it on itself.
  Future<void> openRecentsServiceSettings() async {
    if (!DVNativeBridge.isRegistered('apps.homePressedAt') || await _DVSystemKeys.ask('recentsService.settings') != 'true') {
      throw UnsupportedError('The Recents service exists on an Android home app built with dartvel.android.recentsService: true.');
    }
  }

  /// [packageName]'s own shortcuts (static ones from its manifest and the
  /// dynamic ones it publishes), in the app's order, as every launcher shows
  /// them on a long press. Android's LauncherApps answers only the phone's
  /// home app: anything else gets a [StateError] that says so. Unsupported
  /// where there is no home-app activity to ask (not Android, an older build).
  Future<List<DVInstalledAppShortcut>> shortcuts(String packageName) async {
    final String? answer = await _askHomeApp('shortcuts.list:$packageName');
    if (answer == null) throw UnsupportedError('App shortcuts are read by an Android home app (dartvel.android.launcher: true).');
    if (answer == 'denied') throw StateError('Only the phone\'s home app can read other apps\' shortcuts. Make this app the home app first.');
    final Object? decoded;
    try {
      decoded = jsonDecode(answer);
    } on FormatException {
      return const <DVInstalledAppShortcut>[];
    }
    if (decoded is! List) return const <DVInstalledAppShortcut>[];
    final List<DVInstalledAppShortcut> found = <DVInstalledAppShortcut>[];
    for (final Object? item in decoded) {
      if (item is! Map) continue;
      final String id = '${item['id'] ?? ''}';
      final String label = '${item['label'] ?? ''}'.trim();
      // One with no id cannot be started, and one with no name is a blank row.
      if (id.isEmpty || label.isEmpty) continue;
      Uint8List? icon;
      if (item['icon'] is String && (item['icon'] as String).isNotEmpty) {
        try {
          icon = base64Decode(item['icon'] as String);
        } on FormatException {
          icon = null;
        }
      }
      found.add(DVInstalledAppShortcut(packageName: packageName, id: id, label: label, icon: icon));
    }
    return found;
  }

  /// Starts [shortcut] the way the app's own launcher entry would.
  Future<void> openShortcut(DVInstalledAppShortcut shortcut) async {
    final String? answer = await _askHomeApp('shortcuts.open:${shortcut.packageName}:${shortcut.id}');
    if (answer == null) throw UnsupportedError('App shortcuts are opened by an Android home app (dartvel.android.launcher: true).');
    if (answer != 'true') throw StateError('Could not open "${shortcut.label}" in ${shortcut.packageName}.');
  }

  /// One event for each app installed, uninstalled, updated or changed while
  /// this home app runs, as Android broadcasts it: a launcher's drawer
  /// follows at once instead of waiting to be brought back to the front.
  /// Empty where the app is not an Android home app.
  Stream<DVPackageChange> get packageChanges {
    if (!DVNativeBridge.isRegistered('apps.homePressedAt')) return const Stream<DVPackageChange>.empty();
    return _DVSystemKeys.heard.where((DVHomeAppSignal signal) => signal.name == 'package').map((DVHomeAppSignal signal) {
      final int colon = signal.detail.indexOf(':');
      if (colon <= 0) return null;
      final String kind = signal.detail.substring(0, colon);
      final String package = signal.detail.substring(colon + 1);
      final DVPackageChangeKind? known = DVPackageChangeKind.values.where((DVPackageChangeKind each) => each.name == kind).firstOrNull;
      return known == null || package.isEmpty ? null : DVPackageChange(known, package);
    }).where((DVPackageChange? change) => change != null).cast<DVPackageChange>();
  }

  /// Pulls down the phone's notification shade, as a swipe down on a home
  /// screen does. False when the phone would not (or nothing answers).
  Future<bool> expandNotifications() async => await _askHomeApp('notifications.expand') == 'true';

  /// Locks the screen, as a double tap on a home screen does on most
  /// launchers. Android lets an app lock the screen only through an
  /// accessibility service the person turned on: here the opt-in Recents
  /// service (`dartvel.android.recentsService: true`). False while it is off;
  /// [openRecentsServiceSettings] is where the person turns it on.
  Future<bool> lockScreen() async => await _askHomeApp('screen.lock') == 'true';

  /// Opens the phone's wallpaper picker (its own, or a chooser of the apps
  /// that set wallpapers).
  Future<void> pickWallpaper() async {
    if (!DVNativeBridge.isRegistered('apps.pickWallpaper')) throw UnsupportedError('Choosing the wallpaper is available on Android only.');
    if (!await DVNativeBridge.require<bool>('apps.pickWallpaper')) throw StateError('This phone has no wallpaper picker.');
  }

  /// Opens [page] of the phone's own Settings.
  Future<void> openSystemSettings([DVSystemSettingsPage page = DVSystemSettingsPage.main]) async {
    if (!DVNativeBridge.isRegistered('apps.openSystemSettings')) throw UnsupportedError('Opening the system settings is available on Android only.');
    if (!await DVNativeBridge.require<bool>('apps.openSystemSettings', <String, Object?>{'page': page.name})) {
      throw StateError('This phone has no ${page.title} settings page.');
    }
  }

  /// How many notifications each app is showing, by package, for badges on
  /// its icon: what is showing when listening starts, then each change.
  /// Ongoing ones (music, downloads) and those whose channel turned badges
  /// off are not counted. Needs `dartvel.android.notificationBadges: true`
  /// and the person's notification access ([isNotificationAccessOn]); until
  /// then it is one empty map.
  Stream<Map<String, int>> get notificationCounts {
    Map<String, int> parse(String? text) {
      try {
        final Object? decoded = jsonDecode(text ?? '{}');
        if (decoded is! Map) return <String, int>{};
        return <String, int>{
          for (final MapEntry<Object?, Object?> entry in decoded.entries)
            if (entry.value is num && (entry.value as num) > 0) '${entry.key}': (entry.value as num).toInt(),
        };
      } on FormatException {
        return <String, int>{};
      }
    }

    late final StreamController<Map<String, int>> controller;
    StreamSubscription<DVHomeAppSignal>? keys;
    controller = StreamController<Map<String, int>>(
      onListen: () {
        if (DVNativeBridge.isRegistered('apps.homePressedAt')) {
          keys = _DVSystemKeys.heard.where((DVHomeAppSignal signal) => signal.name == 'badges').listen((DVHomeAppSignal signal) {
            if (!controller.isClosed) controller.add(parse(signal.detail));
          });
        }
        unawaited(_askHomeApp('badges.current').then((String? text) {
          if (!controller.isClosed) controller.add(parse(text));
        }));
      },
      onCancel: () {
        keys?.cancel();
        keys = null;
      },
    );
    return controller.stream;
  }

  /// Whether the person gave this app notification access (the badge
  /// service). False where there is none.
  Future<bool> get isNotificationAccessOn async => await _askHomeApp('badges.isOn') == 'true';

  /// Opens the system page where the person gives this app notification
  /// access. Android lets no app give it to itself.
  Future<void> openNotificationAccessSettings() async {
    if (await _askHomeApp('badges.settings') != 'true') {
      throw UnsupportedError('Notification badges need an Android home app built with dartvel.android.notificationBadges: true.');
    }
  }

  /// [question] for the home-app activity; null where it is not one.
  Future<String?> _askHomeApp(String question) async {
    if (!DVNativeBridge.isRegistered('apps.homePressedAt')) return null;
    return _DVSystemKeys.ask(question);
  }

  /// Starts the app [packageName] the way tapping its icon would.
  Future<void> open(String packageName) => _ask('apps.open', packageName, 'open');

  /// Opens the system's info page for [packageName]: storage, permissions,
  /// force stop.
  Future<void> openSettings(String packageName) => _ask('apps.openSettings', packageName, 'show the settings of');

  /// Asks the system to uninstall [packageName]. The system shows its own
  /// confirmation; nothing is removed without it.
  Future<void> uninstall(String packageName) => _ask('apps.uninstall', packageName, 'uninstall');

  /// Whether this platform has a way to ask the phone to stop another app.
  /// True on Android, whatever its version; [closeApp] says whether this
  /// phone's Android would do it.
  bool get canClose => DVNativeBridge.isRegistered('apps.closeApp');

  /// Asks the system to stop [packageName], as the system's Recents does when
  /// an app is swiped away (`ActivityManager.killBackgroundProcesses`, with
  /// `android.permission.KILL_BACKGROUND_PROCESSES`, a normal permission that
  /// `dartvel.android.launcher: true` declares). True when the request was
  /// made; false when this phone would not: Android 14 and later let an app
  /// stop only its own processes, so there it is false for every other app,
  /// and an empty name or this app's own package is false too. The system
  /// does not say whether the process was running or has stopped. It stops
  /// background processes only: an app in the foreground, or kept alive by a
  /// foreground service, is not one, and the system may start a stopped app's
  /// services again as after a memory kill. An error the system raises
  /// reaches the caller, so a launcher can keep the app's card.
  Future<bool> closeApp(String packageName) async {
    if (!canClose) {
      throw UnsupportedError('Closing other apps is available on Android only.');
    }
    if (packageName.isEmpty) return false;
    return await DVNativeBridge.require<bool>('apps.closeApp', <String, Object?>{'package': packageName});
  }

  /// [closeApp] with everything the phone says about it, for a diagnostics
  /// screen: the phone and Android version, whether the permission is granted,
  /// whether the app was already stopped, whether the request was made, and
  /// the error the system raised. The error is in the report, not thrown. An
  /// empty package is a report that says so, without asking the phone.
  Future<DVAppCloseReport> closeAppReport(String packageName) async {
    if (!DVNativeBridge.isRegistered('apps.closeReport')) {
      throw UnsupportedError('Closing other apps is available on Android only.');
    }
    if (packageName.isEmpty) return const DVAppCloseReport(package: '', skipped: 'no package');
    final Object? raw = await DVNativeBridge.require<Object?>('apps.closeReport', <String, Object?>{'package': packageName});
    return DVAppCloseReport.fromMap(packageName, raw is Map ? raw : null);
  }

  /// What the system says about [packageName]: installed, stopped, a system
  /// app. No special permission; Android hides other apps' processes, so
  /// whether an app is running is not among the answers.
  Future<DVAppState> appState(String packageName) async {
    if (!DVNativeBridge.isRegistered('apps.state')) {
      throw UnsupportedError('Reading an app\'s state is available on Android only.');
    }
    final Object? raw = await DVNativeBridge.require<Object?>('apps.state', <String, Object?>{'package': packageName});
    return DVAppState.fromMap(raw is Map ? raw : null);
  }

  /// Stops [packageName] the way the person does in Settings: opens its App
  /// info page, presses Force stop and then the dialog's button, checks that
  /// the phone has the app in its stopped state, and goes back. It works for
  /// any app on any Android version, including the ones [closeApp] cannot
  /// stop (a foreground service, Android 14 and later), and it needs the
  /// opt-in Recents accessibility service (`dartvel.android.recentsService:
  /// true`, turned on by the person), which then reads the Settings screen
  /// while this runs and not otherwise. Takes up to about 15 seconds and shows
  /// Settings for a moment. Buttons are found by resource id first, then by
  /// their English label; a phone with other wording answers
  /// [DVForceStopResult.buttonNotFound]. The result says what happened; this
  /// does not throw for a phone that would not.
  Future<DVForceStopResult> forceStop(String packageName) async {
    if (!DVNativeBridge.isRegistered('apps.homePressedAt')) {
      throw UnsupportedError('Force stopping apps is available on Android only.');
    }
    if (packageName.isEmpty) return DVForceStopResult.unavailable;
    final String? answer = await _DVSystemKeys.ask('forceStop:$packageName');
    return DVForceStopResult.values.where((DVForceStopResult each) => each.name == answer).firstOrNull ?? DVForceStopResult.unavailable;
  }

  /// The apps that show a foreground-service notification right now: an app
  /// with one is the kind [closeApp] cannot stop. Read from the notification
  /// listener (`dartvel.android.notificationBadges: true`, with the person's
  /// notification access); null while that is off, when the phone cannot say.
  Future<Set<String>?> get foregroundServiceApps async {
    final String? text = await _askHomeApp('foreground.current');
    if (text == null || text == 'off') return null;
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is! List) return null;
      return <String>{for (final Object? each in decoded) if (each is String && each.isNotEmpty) each};
    } on FormatException {
      return null;
    }
  }

  Future<void> _ask(String binding, String packageName, String verb) async {
    if (!DVNativeBridge.isRegistered(binding)) {
      throw UnsupportedError('Opening installed apps is available on Android only.');
    }
    final bool done = await DVNativeBridge.require<bool>(binding, <String, Object?>{'package': packageName});
    // false is the device saying no: the app was removed, or it has no
    // launcher activity. Swallowing it would leave a tap that does nothing.
    if (!done) throw StateError('Could not $verb $packageName.');
  }
}

class DVClipboard {
  const DVClipboard();

  Future<void> copy(String text) async {
    // Before the binding, not after. A kiosk that has locked the clipboard
    // has locked it for the application too, and asking the platform first
    // would put the text on the clipboard and then report a failure.
    dvRefuseIfClipboardBlocked('copy');
    final handled =
        await DVNativeBridge.require<bool>('clipboard.copy', {'text': text});
    if (!handled) {
      throw StateError('Native clipboard binding rejected copy.');
    }
  }

  // `async`, and that is the point of it rather than a style choice. The
  // refusal used to be thrown before the future existed, so a caller who
  // wrote `clipboard.paste().catchError(...)` -- which the signature invites
  // -- never saw it and the error left their frame entirely.
  Future<String?> paste() async {
    // Both directions. A kiosk that blocks copying and allows pasting is a
    // kiosk somebody can type into from whatever the last person left on the
    // clipboard, which is the half that carries other people's data.
    dvRefuseIfClipboardBlocked('paste');
    return DVNativeBridge.require<String?>('clipboard.paste');
  }

  /// Puts [text] on the PRIMARY selection, which a middle-click pastes.
  ///
  /// A second selection, not a second name for the clipboard. On X11 and
  /// Wayland the text a user highlights goes here and stays out of the way of
  /// whatever they last pressed Ctrl+C on, and an application that only ever
  /// writes the clipboard is missing half of how text moves around a Linux
  /// desktop.
  ///
  /// Windows and macOS have no such selection, so this throws there rather
  /// than falling back to [copy]: silently overwriting what the user had
  /// copied is a worse answer than saying the platform has no PRIMARY.
  Future<void> writeSelection(String text) async {
    dvRefuseIfClipboardBlocked('writing the selection');
    final handled = await DVNativeBridge.require<bool>(
      'clipboard.writeSelection',
      {'text': text},
    );
    if (!handled) {
      throw StateError('Native clipboard binding rejected the selection.');
    }
  }

  /// What is on the PRIMARY selection, or null when nothing is highlighted
  /// anywhere on the desktop.
  Future<String?> readSelection() async {
    // The same rule as [paste], for the same reason: this is the other way
    // text somebody else left behind gets into a kiosk.
    dvRefuseIfClipboardBlocked('reading the selection');
    return DVNativeBridge.require<String?>('clipboard.readSelection');
  }
}

class DVShare {
  const DVShare();
  static String? _lastSharedText;

  Future<void> shareText(String text) async {
    final handled =
        await DVNativeBridge.require<bool>('share.text', {'text': text});
    if (!handled) {
      throw StateError('Native share binding rejected the request.');
    }
    _lastSharedText = text;
  }

  String? get lastSharedText => _lastSharedText;
}

class DVSensors {
  const DVSensors();
  Stream<Map<String, double>> get accelerometer async* {
    final value = await DVNativeBridge.require<Map<Object?, Object?>>(
        'sensors.accelerometer');
    yield _sensorMap(value);
  }

  Stream<Map<String, double>> get gyroscope async* {
    final value = await DVNativeBridge.require<Map<Object?, Object?>>(
        'sensors.gyroscope');
    yield _sensorMap(value);
  }

  Map<String, double> _sensorMap(Map<Object?, Object?>? value) => {
        'x': (value?['x'] as num?)?.toDouble() ?? 0,
        'y': (value?['y'] as num?)?.toDouble() ?? 0,
        'z': (value?['z'] as num?)?.toDouble() ?? 0,
      };
}

class DVBiometrics {
  const DVBiometrics();
  Future<bool> canAuthenticate() async =>
      DVNativeBridge.require<bool>('biometrics.canAuthenticate');

  /// Shows the platform's fingerprint or face prompt, titled [reason] where
  /// the platform shows one (Android's title, iOS's localizedReason).
  ///
  /// True on a pass. A prompt that ends any other way throws
  /// [DVBiometricException], whose [DVBiometricFailure] says why --
  /// cancelled, nothing enrolled, sensor unavailable, locked out, not
  /// recognised -- and whose message is a plain sentence to show.
  Future<bool> authenticate({String? reason}) async =>
      DVNativeBridge.require<bool>('biometrics.authenticate', <String, Object?>{
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      });
}

class DVDeepLinks {
  const DVDeepLinks();
  static final StreamController<String> _links =
      StreamController<String>.broadcast();

  Future<String?> getInitialLink() =>
      DVNativeBridge.require<String?>('deepLinks.initial');
  Stream<String> getLinkStream() => _links.stream;
  void dispatch(String link) => _links.add(link);
}

class DVHaptics {
  const DVHaptics();
  Future<void> vibrate() async {
    await DVNativeBridge.require<bool>('haptics.vibrate');
  }

  Future<void> lightVibrate() async {
    await DVNativeBridge.require<bool>('haptics.lightVibrate');
  }

  Future<void> impact() async {
    await DVNativeBridge.require<bool>('haptics.impact');
  }
}

class DVContacts {
  const DVContacts();
  Future<List<Map<String, String>>> getContacts() async {
    final contacts =
        await DVNativeBridge.require<List<Object?>>('contacts.getContacts');
    return contacts
        .whereType<Map<Object?, Object?>>()
        .map((contact) => contact.map(
              (key, value) => MapEntry('$key', '$value'),
            ))
        .toList();
  }
}

class DVPermissions {
  const DVPermissions();
  static final Map<String, bool> _grants = {};

  Future<bool> request(String permission) async {
    final result = await DVNativeBridge.invoke<bool>(
      'permissions.request',
      {'permission': permission},
    );
    if (result == null) {
      throw StateError(
        'Native binding "permissions.request" is not registered. Generate and register an FFI/ffigen or JNI/jnigen binding before calling this API.',
      );
    }
    _grants[permission] = result;
    return result;
  }

  Future<bool> isGranted(String permission) async {
    final result = await DVNativeBridge.invoke<bool>(
      'permissions.isGranted',
      {'permission': permission},
    );
    if (result != null) return result;
    final cached = _grants[permission];
    if (cached != null) return cached;
    throw StateError(
      'Native binding "permissions.isGranted" is not registered. Generate and register an FFI/ffigen or JNI/jnigen binding before calling this API.',
    );
  }
}

/// The width bands Dartvel lays out against.
///
/// One ladder for the whole framework. When a grid, a page shell and an
/// application component each decide "small" for themselves, they disagree at
/// the edges and the layout comes apart at exactly the widths nobody tests.
enum DVBreakpoint { mobile, tablet, desktop, wide }

/// The breakpoint a logical [width] falls in.
DVBreakpoint dvBreakpointFor(double width) {
  if (width >= 1600) return DVBreakpoint.wide;
  if (width >= 1200) return DVBreakpoint.desktop;
  if (width >= 840) return DVBreakpoint.tablet;
  return DVBreakpoint.mobile;
}

/// The shape of the surface being drawn on.
///
/// Watches are round and embedded panels are often taller than they are wide;
/// a layout that assumes a landscape rectangle is wrong on both.
enum DVScreenShape {
  square,
  verticalRectangle,
  horizontalRectangle,
  round,
  custom,
}

/// What the current surface looks like, as a value.
///
/// Obtained from `context.screen`, which reads MediaQuery and therefore
/// registers a dependency: a widget that asks about the screen is rebuilt when
/// the screen changes. `DV.Platform.screen` answers the same questions without
/// a context, but it reads the raw window and cannot rebuild anything, so it is
/// for code that has no context to offer -- not for build methods.
/// Whether a fold lies flat or is bent.
enum DVFoldState { flat, halfOpened, unknown }

/// How a foldable is being held, from its first fold.
///
/// [book] is a fold down the middle, half open like a book; [tabletop] a fold
/// across it, the phone standing half open on a table. Everything else, a
/// fully open foldable and every phone without a fold, is [flat].
enum DVPosture { flat, book, tabletop }

/// A fold or hinge through the screen, as the platform reports it.
///
/// Android foldables report theirs through Flutter's display features. The
/// iPhone Duo's reserved regions and hinge arrive through the same list once
/// the iOS side supplies them.
@immutable
class DVFold {
  const DVFold({
    required this.bounds,
    required this.state,
    required this.occludes,
  });

  /// Where the fold is, in the window's logical coordinates. A fold has no
  /// width; a hinge that covers pixels does.
  final Rect bounds;

  final DVFoldState state;

  /// True when the fold hides pixels, so nothing should be laid out in it.
  final bool occludes;

  /// A vertical fold splits the screen into left and right.
  bool get isVertical => bounds.height >= bounds.width;

  static DVFold? fromDisplayFeature(ui.DisplayFeature feature) {
    if (feature.type != ui.DisplayFeatureType.fold &&
        feature.type != ui.DisplayFeatureType.hinge) {
      return null;
    }
    return DVFold(
      bounds: feature.bounds,
      // Compared, not switched on: the web engine's DisplayFeatureState has
      // values the VM's does not (postureFlipped), and an exhaustive switch
      // that compiles for one fails dart2js for the other.
      state: feature.state == ui.DisplayFeatureState.postureFlat
          ? DVFoldState.flat
          : feature.state == ui.DisplayFeatureState.postureHalfOpened
              ? DVFoldState.halfOpened
              : DVFoldState.unknown,
      occludes: feature.bounds.width > 0 && feature.bounds.height > 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DVFold &&
      other.bounds == bounds &&
      other.state == state &&
      other.occludes == occludes;

  @override
  int get hashCode => Object.hash(bounds, state, occludes);

  @override
  String toString() => 'DVFold($bounds, $state)';
}

class DVScreenInfo {
  const DVScreenInfo({
    required this.size,
    required this.safeArea,
    required this.orientation,
    required this.reducedMotion,
    required this.textScale,
    this.folds = const <DVFold>[],
  });

  /// Logical size of the surface, honouring any MediaQuery an ancestor
  /// narrowed -- a pane or a dialog, not necessarily the whole window.
  final Size size;

  /// Notches, home indicators, and rounded corners to keep content clear of.
  final EdgeInsets safeArea;

  final Orientation orientation;

  /// True when the reader has asked for less movement: Remove animations
  /// (Android, the web's prefers-reduced-motion), Reduce Motion (iOS,
  /// `MediaQueryData.reduceMotion`), or an explicit
  /// [DVAccessibility.useReducedMotion]. Every animation Dartvel runs itself
  /// jumps to its end state when this is true.
  final bool reducedMotion;

  final double textScale;

  /// Folds and hinges through the screen, first to last. Empty on every
  /// screen that does not fold.
  final List<DVFold> folds;

  /// True when the app spans a fold.
  bool get isSpanned => folds.isNotEmpty;

  /// How the device is held, read from its first fold.
  DVPosture get posture {
    if (folds.isEmpty) return DVPosture.flat;
    final DVFold fold = folds.first;
    if (fold.state != DVFoldState.halfOpened) return DVPosture.flat;
    return fold.isVertical ? DVPosture.book : DVPosture.tabletop;
  }

  double get width => size.width;
  double get height => size.height;

  DVBreakpoint get breakpoint => dvBreakpointFor(size.width);

  /// The spec spelling, as a plain string, matching `DVScreen.breakPoints`.
  String get breakPoints => breakpoint.name;

  bool get isMobile => breakpoint == DVBreakpoint.mobile;
  bool get isTablet => breakpoint == DVBreakpoint.tablet;
  bool get isDesktop =>
      breakpoint == DVBreakpoint.desktop || breakpoint == DVBreakpoint.wide;
  bool get isWide => breakpoint == DVBreakpoint.wide;

  /// True from [DVBreakpoint.tablet] upward. The common test: "is there room
  /// for two columns", which a tablet answers yes to and a phone does not.
  bool get isAtLeastTablet => !isMobile;

  bool get isPortrait => orientation == Orientation.portrait;
  bool get isLandscape => orientation == Orientation.landscape;

  DVScreenShape get shape {
    if (size.width <= 0 || size.height <= 0) return DVScreenShape.custom;
    final double ratio = size.width / size.height;
    if ((ratio - 1).abs() <= 0.05) return DVScreenShape.square;
    return ratio > 1
        ? DVScreenShape.horizontalRectangle
        : DVScreenShape.verticalRectangle;
  }

  /// Safe areas in the map shape `DV.Platform.screen.safeAreaBounds` uses.
  Map<String, double> get safeAreaBounds => <String, double>{
        'top': safeArea.top,
        'bottom': safeArea.bottom,
        'left': safeArea.left,
        'right': safeArea.right,
      };

  /// Picks the value for the current breakpoint.
  ///
  /// Only [mobile] is required, and larger breakpoints fall back down the
  /// ladder to it. Falling *down* rather than up is deliberate: an unset
  /// tablet value takes the phone's, because laying a phone-sized column out
  /// with desktop measurements is what overflows, while the reverse merely
  /// looks roomy.
  T value<T>({required T mobile, T? tablet, T? desktop, T? wide}) {
    switch (breakpoint) {
      case DVBreakpoint.wide:
        return wide ?? desktop ?? tablet ?? mobile;
      case DVBreakpoint.desktop:
        return desktop ?? tablet ?? mobile;
      case DVBreakpoint.tablet:
        return tablet ?? mobile;
      case DVBreakpoint.mobile:
        return mobile;
    }
  }
}

/// `context.screen` -- the reactive screen surface.
extension DVScreenContextX on BuildContext {
  /// What the surface this widget is being built on looks like.
  ///
  /// Every field is read through a targeted MediaQuery aspect, so the widget
  /// depends on size, padding, orientation, animation and text-scale changes
  /// and is rebuilt when they change. View insets are deliberately not among
  /// them: depending on the keyboard would rebuild every widget on a page the
  /// moment a field is focused, which is a heavy default for a value most
  /// layouts never read.
  DVScreenInfo get screen => DVScreenInfo(
        size: MediaQuery.sizeOf(this),
        safeArea: MediaQuery.paddingOf(this),
        orientation: MediaQuery.orientationOf(this),
        // Either platform setting -- Remove animations (Android, the web's
        // prefers-reduced-motion) or Reduce Motion (iOS, Flutter 3.50) -- or
        // the application's own override.
        reducedMotion: dvReducedMotion(this),
        textScale: MediaQuery.textScalerOf(this).scale(1),
        folds: <DVFold>[
          for (final ui.DisplayFeature feature
              in MediaQuery.displayFeaturesOf(this))
            ?DVFold.fromDisplayFeature(feature),
        ],
      );
}

class DVScreen {
  final DVPlatform _platform;
  const DVScreen(this._platform);

  Size get size => Size(_platform.screenWidth, _platform.screenHeight);
  Map<String, double> get safeAreaBounds => _platform.safeAreas;
  String get breakPoints => _platform.breakpoint;
  String get shape => _platform.screenShape;

  /// What kind of screen the app is on: watch, phone, tablet, desktop, tv or
  /// billboard. Read from the real screen, not the scaled layout.
  DVScreenClass get screenClass => dvCurrentScreenClass;

  /// The factor the whole interface is drawn at: 1 on phones, tablets and
  /// desktops, larger on a television or signage panel, smaller on a watch.
  double get uiScale => dvCurrentUiScale;

  /// How the interface is sized for the screen. Defaults to `dartvel: display:
  /// scaling:` in pubspec (auto when unset); assigning redraws the app.
  DVDisplayScaling get scaling => dvDisplayScaling;
  set scaling(DVDisplayScaling value) => dvDisplayScaling = value;

  /// Keeps the screen from dimming and locking while [on] (a recipe, a
  /// boarding pass, a video call); `keepAwake(false)` lets it sleep again.
  /// Only while this app is in front. False where the platform cannot.
  Future<bool> keepAwake([bool on = true]) => dvKeepAwake(on);

  /// Whether the last [keepAwake] that worked turned it on.
  bool get keptAwake => DVScreenState.keptAwake;

  /// Which way the screen is, as a signal (`watch(context)`), and the lock
  /// (`lock(.portrait)`, `unlock()`).
  DVScreenOrientation get orientation => const DVScreenOrientation();

  /// The screen's brightness, 0 to 1, or null where nothing reports it.
  Future<double?> brightness() => dvBrightness();

  /// Sets the brightness while this app is in front, 0 to 1; null gives it
  /// back to the system. Never changes the phone's own setting.
  Future<bool> setBrightness(double? level) => dvSetBrightness(level);
}


/// One entry of the tray menu.
///
/// The plain constructor is an item the user chooses, as it always was.
/// [checked] gives it a check mark (null: no mark at all), [radio] draws the
/// mark as one of a group where the desktop has a radio mark, and
/// [children] makes it a submenu, whose own id is then never chosen. The
/// named constructors are the two entries that are never chosen: a
/// [DVTrayMenuItem.separator] and a [DVTrayMenuItem.header] -- a status
/// line or a section title, drawn disabled.
class DVTrayMenuItem {
  final String id;
  final String label;
  final bool enabled;

  /// Whether the check mark is on; null where the item has none.
  final bool? checked;

  /// Draws [checked] as a radio mark where the desktop distinguishes one.
  final bool radio;

  /// Items of a submenu. Non-empty makes this item a submenu.
  final List<DVTrayMenuItem> children;

  final _DVTrayEntryType _type;

  const DVTrayMenuItem({
    required this.id,
    required this.label,
    this.enabled = true,
    this.checked,
    this.radio = false,
    this.children = const <DVTrayMenuItem>[],
  }) : _type = _DVTrayEntryType.item;

  /// A line between groups of items.
  const DVTrayMenuItem.separator()
      : id = '',
        label = '',
        enabled = false,
        checked = null,
        radio = false,
        children = const <DVTrayMenuItem>[],
        _type = _DVTrayEntryType.separator;

  /// A label nobody chooses: the status line of a VPN's menu, a section
  /// title above a list. Its [id] is only for finding it again.
  const DVTrayMenuItem.header(this.label, {this.id = ''})
      : enabled = false,
        checked = null,
        radio = false,
        children = const <DVTrayMenuItem>[],
        _type = _DVTrayEntryType.header;

  bool get isSeparator => _type == _DVTrayEntryType.separator;
  bool get isHeader => _type == _DVTrayEntryType.header;
  bool get isSubmenu => _type == _DVTrayEntryType.item && children.isNotEmpty;

  /// Whether choosing it reaches the application.
  bool get isChoosable => _type == _DVTrayEntryType.item && children.isEmpty && enabled;

  /// What crosses the bridge. A plain item is the three keys it always was;
  /// everything else is said only where it differs from that.
  Map<String, Object> toMap() {
    if (isSeparator) return const <String, Object>{'type': 'separator'};
    return <String, Object>{
      if (isHeader) 'type': 'header',
      if (isSubmenu) 'type': 'submenu',
      'id': id,
      'label': label,
      'enabled': enabled,
      'checked': ?checked,
      if (radio) 'radio': true,
      if (isSubmenu)
        'children': <Map<String, Object>>[
          for (final DVTrayMenuItem child in children) child.toMap(),
        ],
    };
  }
}

enum _DVTrayEntryType { item, separator, header }

/// The tray icon: the macOS status bar, the Windows notification area, a
/// StatusNotifierItem on Linux.
///
/// [show] puts it up; [update] changes the icon, tooltip or menu of the one
/// that is up, in place, without taking it down -- a VPN swapping its
/// connected and disconnected icons does not flicker. A click on the icon
/// itself reaches `onActivate` where the desktop has such a click (Windows
/// and Linux; a macOS status item always opens its menu).
class DVTray {
  const DVTray();

  static Set<String> _ids = const <String>{};
  static void Function(String id)? _onSelected;
  static void Function()? _onActivate;
  static Map<String, Object>? _shown;
  static final StreamController<String> _selected =
      StreamController<String>.broadcast();
  static final StreamController<void> _activated =
      StreamController<void>.broadcast();

  /// Every tray menu item chosen, by id.
  Stream<String> get selected => _selected.stream;

  /// Every click on the icon itself, where the desktop sends one and
  /// `onActivate` was given.
  Stream<void> get activated => _activated.stream;

  /// Whether the icon is up.
  bool get isShown => _shown != null;

  /// For platform bindings: an item of the shown menu was chosen. An id the
  /// menu does not have -- a stale command after hide, a submenu, a header,
  /// a disabled item -- reaches nobody.
  static void dispatch(String id) {
    if (!_ids.contains(id)) return;
    _onSelected?.call(id);
    _selected.add(id);
  }

  /// For platform bindings: the icon itself was clicked. Reaches nobody
  /// when no `onActivate` was given, because the binding then opened the
  /// menu instead.
  static void activate() {
    final void Function()? handler = _onActivate;
    if (handler == null) return;
    handler();
    _activated.add(null);
  }

  static void reset() {
    _ids = const <String>{};
    _onSelected = null;
    _onActivate = null;
    _shown = null;
  }

  /// Shows the icon with [menu], and runs [onSelected] with the id of any
  /// item chosen from it.
  ///
  /// [icon] is a generated `DVAsset` value, so a renamed or unlisted file is
  /// a compile error rather than an empty tray slot on a desktop. An asset
  /// that is not an image is refused, naming it. [template] marks it a
  /// template image on macOS -- drawn in the menu bar's own colour, light or
  /// dark -- and is ignored elsewhere. [onActivate] makes a click on the
  /// icon an action (on Windows and Linux; the menu is then on a
  /// right-click) rather than opening the menu.
  ///
  /// Showing again while shown changes the icon in place.
  Future<void> show({
    required DVAssetRef icon,
    String? tooltip,
    List<DVTrayMenuItem> menu = const <DVTrayMenuItem>[],
    void Function(String id)? onSelected,
    bool template = false,
    void Function()? onActivate,
  }) async {
    if (icon.kind != DVAssetKind.image) {
      throw ArgumentError.value(
        icon.path,
        'icon',
        'is a ${icon.kind.name}, and the tray shows an image',
      );
    }
    final Map<String, Object> arguments = <String, Object>{
      'icon': icon.path,
      'tooltip': ?tooltip,
      'menu': menu.map((DVTrayMenuItem item) => item.toMap()).toList(growable: false),
      if (template) 'template': true,
      if (onActivate != null) 'activate': true,
    };
    await _send(arguments, _choosableIds(menu));
    _onSelected = onSelected;
    _onActivate = onActivate;
  }

  /// Changes the icon, tooltip or menu of the icon that is up, keeping
  /// whatever is not given and the handlers [show] was given. Refused when
  /// nothing is shown: an update that put up an icon would be a show
  /// nobody asked for.
  Future<void> update({
    DVAssetRef? icon,
    String? tooltip,
    List<DVTrayMenuItem>? menu,
    bool? template,
  }) async {
    final Map<String, Object>? current = _shown;
    if (current == null) {
      throw StateError('DVTray.update needs a tray shown with DVTray.show first.');
    }
    if (icon != null && icon.kind != DVAssetKind.image) {
      throw ArgumentError.value(icon.path, 'icon', 'is a ${icon.kind.name}, and the tray shows an image');
    }
    final Map<String, Object> arguments = <String, Object>{
      ...current,
      'icon': ?icon?.path,
      'tooltip': ?tooltip,
      if (menu != null)
        'menu': menu.map((DVTrayMenuItem item) => item.toMap()).toList(growable: false),
    };
    if (template != null) {
      template ? arguments['template'] = true : arguments.remove('template');
    }
    await _send(arguments, menu == null ? _ids : _choosableIds(menu));
  }

  static Future<void> _send(Map<String, Object> arguments, Set<String> ids) async {
    final bool handled = await DVNativeBridge.require<bool>('tray.show', arguments);
    if (!handled) throw StateError('Native tray binding rejected show.');
    _ids = ids;
    _shown = arguments;
  }

  /// Every id that can be chosen, submenus' included. Refuses an id twice
  /// anywhere in the tree, and a choosable item with no id, before any
  /// binding is asked.
  static Set<String> _choosableIds(List<DVTrayMenuItem> menu) {
    final Set<String> all = <String>{};
    final Set<String> choosable = <String>{};
    void walk(List<DVTrayMenuItem> items) {
      for (final DVTrayMenuItem item in items) {
        if (item.isSeparator) continue;
        if (item.id.isEmpty) {
          if (item.isHeader) continue;
          throw ArgumentError.value(item.label, 'id', 'a tray menu item that can be chosen needs an id');
        }
        if (!all.add(item.id)) {
          throw ArgumentError.value(item.id, 'id', 'appears more than once in the tray menu');
        }
        if (item.isChoosable) choosable.add(item.id);
        walk(item.children);
      }
    }

    walk(menu);
    return choosable;
  }

  Future<void> hide() async {
    final handled = await DVNativeBridge.require<bool>('tray.hide');
    if (!handled) throw StateError('Native tray binding rejected hide.');
    reset();
  }
}

class DVMenuItem {
  final String id;
  final String label;
  final String? shortcut;
  final List<DVMenuItem> children;
  final bool enabled;

  const DVMenuItem({
    required this.id,
    required this.label,
    this.shortcut,
    this.children = const <DVMenuItem>[],
    this.enabled = true,
  });

  Map<String, Object> toMap() => <String, Object>{
        'id': id,
        'label': label,
        if (shortcut != null) 'shortcut': shortcut!,
        'enabled': enabled,
        'children':
            children.map((item) => item.toMap()).toList(growable: false),
      };
}

class DVApplicationMenu {
  final List<DVMenuItem> items;

  const DVApplicationMenu(this.items);

  Map<String, Object> toMap() => <String, Object>{
        'items': items.map((item) => item.toMap()).toList(growable: false),
      };
}

class DVMenus {
  const DVMenus();

  /// The ids of the menu currently set, and the handler given with it.
  static Set<String> _ids = const <String>{};
  static void Function(String id)? _onSelected;
  static final StreamController<String> _selected =
      StreamController<String>.broadcast();

  /// Selections, by item id, for code that did not set the menu.
  Stream<String> get selected => _selected.stream;

  /// What a native binding calls when an item is chosen.
  ///
  /// An id that is not in the current menu is ignored rather than an error:
  /// a binding can report an item from a menu that has since been replaced.
  static void dispatch(String id) {
    if (!_ids.contains(id)) return;
    _onSelected?.call(id);
    _selected.add(id);
  }

  /// Drops the menu and its handler. Tests use this so one cannot receive
  /// another's selections.
  static void reset() {
    _ids = const <String>{};
    _onSelected = null;
  }

  /// Installs [menu] as the application menu and runs [onSelected] with the
  /// id of whatever the user chooses.
  ///
  /// Every id in the tree must be unique -- two items with one id and a
  /// selection cannot say which was chosen -- and that is checked before the
  /// binding sees anything. The handler is stored only once the binding has
  /// the menu, so a refused menu leaves nothing waiting for a click that
  /// cannot come.
  Future<void> setApplicationMenu(
    DVApplicationMenu menu, {
    void Function(String id)? onSelected,
  }) async {
    final Set<String> ids = <String>{};
    void collect(DVMenuItem item) {
      if (!ids.add(item.id)) {
        throw ArgumentError.value(
            item.id, 'id', 'appears more than once in the application menu');
      }
      item.children.forEach(collect);
    }
    menu.items.forEach(collect);

    final handled = await DVNativeBridge.require<bool>(
      'menus.setApplicationMenu',
      menu.toMap(),
    );
    if (!handled) {
      throw StateError('Native menus binding rejected setApplicationMenu.');
    }
    _ids = ids;
    _onSelected = onSelected;
  }
}

class DVGlobalShortcut {
  final String id;
  final String accelerator;

  const DVGlobalShortcut({
    required this.id,
    required this.accelerator,
  });

  Map<String, Object> toMap() => <String, Object>{
        'id': id,
        'accelerator': accelerator,
      };
}

class DVShortcuts {
  const DVShortcuts();

  /// Handlers by shortcut id, given at register time.
  static final Map<String, void Function()> _handlers = <String, void Function()>{};

  /// Every press, by id, for code that did not register the shortcut.
  static final StreamController<String> _pressed =
      StreamController<String>.broadcast();

  /// Presses, by shortcut id.
  Stream<String> get pressed => _pressed.stream;

  /// The ids currently registered, in registration order.
  static List<String> get registered => List<String>.unmodifiable(_handlers.keys);

  /// What a native binding calls when a grabbed key is pressed.
  ///
  /// An unknown id is ignored rather than an error: a binding can report a
  /// key it grabbed before the application unregistered it.
  static void dispatch(String id) {
    _handlers[id]?.call();
    if (_handlers.containsKey(id)) _pressed.add(id);
  }

  /// Drops every handler. Tests use this so one cannot fire another's.
  static void reset() => _handlers.clear();

  /// Grabs [shortcut] system-wide and runs [onPressed] when it is pressed.
  ///
  /// The accelerator is parsed here and the binding receives its canonical
  /// spelling, so two spellings of one shortcut grab one key and the binding
  /// does not have to know that. An accelerator that does not parse never
  /// reaches the binding.
  Future<void> register(
    DVGlobalShortcut shortcut, {
    void Function()? onPressed,
  }) async {
    final DVAccelerator accelerator =
        DVAccelerator.parse(shortcut.accelerator, primaryIsMeta: _primaryIsMeta);
    final handled = await DVNativeBridge.require<bool>(
      'shortcuts.register',
      <String, Object>{'id': shortcut.id, 'accelerator': accelerator.canonical},
    );
    if (!handled) {
      throw StateError('Native shortcuts binding rejected register.');
    }
    // Registered only once the binding has the grab, so a refused shortcut
    // has no handler waiting for a press that cannot come.
    if (onPressed != null) {
      _handlers[shortcut.id] = onPressed;
    } else {
      _handlers[shortcut.id] = () {};
    }
  }

  /// Releases the grab and drops the handler, or a stale closure fires for an
  /// id the application thinks is gone.
  Future<void> unregister(String id) async {
    _handlers.remove(id);
    final handled = await DVNativeBridge.require<bool>(
      'shortcuts.unregister',
      {'id': id},
    );
    if (!handled) {
      throw StateError('Native shortcuts binding rejected unregister.');
    }
  }

  /// CmdOrCtrl means Cmd on Apple platforms and Ctrl everywhere else.
  static bool get _primaryIsMeta =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS);
}

class DVFullscreenOptions {
  final bool hideSystemUi;
  final bool lockOrientation;

  const DVFullscreenOptions({
    this.hideSystemUi = true,
    this.lockOrientation = false,
  });

  Map<String, Object> toMap() => <String, Object>{
        'hideSystemUi': hideSystemUi,
        'lockOrientation': lockOrientation,
      };
}

class DVKioskOptions {
  final bool fullscreen;
  final bool disableBackGesture;
  final bool keepScreenAwake;
  final List<String> allowedExitKeys;

  const DVKioskOptions({
    this.fullscreen = true,
    this.disableBackGesture = true,
    this.keepScreenAwake = true,
    this.allowedExitKeys = const <String>[],
  });

  Map<String, Object> toMap() => <String, Object>{
        'fullscreen': fullscreen,
        'disableBackGesture': disableBackGesture,
        'keepScreenAwake': keepScreenAwake,
        'allowedExitKeys': allowedExitKeys,
      };
}

class DVDisplayState {
  final bool isFullscreen;
  final bool isKiosk;

  const DVDisplayState({
    required this.isFullscreen,
    required this.isKiosk,
  });
}

class DVDisplayControls {
  const DVDisplayControls();

  /// The device-scope kiosk under the declared policy, or null when this
  /// build declares none. Installed by the generated runtime at start.
  DVDeviceKiosk? get kiosk => DVPlatform._deviceKiosk;

  static bool _isFullscreen = false;
  static bool _isKiosk = false;

  /// What the platform is holding for the declared policy, or null when no
  /// policy is installed or the kiosk has been left.
  ///
  /// [DVDeviceKiosk.enforced] is null between exit and resume, which is
  /// exactly the window in which the device is no longer a kiosk.
  static DVKioskEnforced? get _policyEnforcement =>
      DVPlatform._deviceKiosk?.enforced;

  /// Whether the surface is fullscreen.
  ///
  /// Two sources, because there are two ways in. `enterFullscreen()` and
  /// `enableKiosk()` set the flag; a build whose kiosk policy was installed at
  /// startup never calls either, and this read false on a device sitting in
  /// fullscreen kiosk mode. The policy side reports what the platform said it
  /// took, not what the policy asked for -- a kiosk on a target that could not
  /// go fullscreen must not claim it did.
  bool get isFullscreen =>
      _isFullscreen || (_policyEnforcement?.fullscreen ?? false);

  /// Whether this is specifically kiosk mode, as opposed to plain fullscreen.
  ///
  /// True while a declared policy is being held as well as after an
  /// `enableKiosk()` call: installing the policy is the ordinary way a kiosk
  /// build enters, and it goes nowhere near `enableKiosk()`.
  bool get isKiosk => _isKiosk || _policyEnforcement != null;

  DVDisplayState get currentState => DVDisplayState(
        isFullscreen: isFullscreen,
        isKiosk: isKiosk,
      );

  // Each of the four calls below names its binding at the call site rather
  // than passing the name to a helper. The helper is what let this whole
  // namespace go unchecked: the declaration test scans for a name literal
  // beside `require(`, and `_requireDisplayBinding('display.exitFullscreen')`
  // does not look like one. Four names the specification pins were undeclared
  // and registered by nothing, and both directions of the check read clean.

  Future<void> enterFullscreen([
    DVFullscreenOptions options = const DVFullscreenOptions(),
  ]) async {
    final browserHandled = await display_platform.enterFullscreen();
    if (!browserHandled) {
      _checkDisplayBinding(
        'display.enterFullscreen',
        await DVNativeBridge.require<bool>(
          'display.enterFullscreen',
          options.toMap(),
        ),
      );
    }
    _isFullscreen = true;
  }

  Future<void> exitFullscreen() async {
    final browserHandled = await display_platform.exitFullscreen();
    if (!browserHandled) {
      _checkDisplayBinding(
        'display.exitFullscreen',
        await DVNativeBridge.require<bool>('display.exitFullscreen'),
      );
    }
    _isFullscreen = false;
  }

  /// Enters kiosk mode: fullscreen plus the escape combos held.
  ///
  /// The specification calls this sugar over `DV.Platform.display.kiosk`, and
  /// that is now literally how it works. A platform that binds
  /// `display.enableKiosk` itself owns the behaviour; every platform that does
  /// not gets the kiosk layer it already binds. Before, this went straight to
  /// a name nothing registers anywhere, so `enableKiosk()` threw on Linux,
  /// Windows, macOS, Android and the web while `kiosk.enforce` sat registered
  /// beside it doing the same job.
  Future<void> enableKiosk([
    DVKioskOptions options = const DVKioskOptions(),
  ]) async {
    if (DVNativeBridge.isRegistered('display.enableKiosk')) {
      _checkDisplayBinding(
        'display.enableKiosk',
        await DVNativeBridge.require<bool>(
          'display.enableKiosk',
          options.toMap(),
        ),
      );
    } else if (DVNativeBridge.isRegistered('kiosk.enforce')) {
      await DVNativeBridge.invoke<Object?>(
        'kiosk.enforce',
        _kioskEnforcementFor(options),
      );
    } else {
      throw StateError(
        'Native binding "display.enableKiosk" is not registered, and this '
        'platform binds no "kiosk.enforce" to fall back on. Generate and '
        'register an FFI/ffigen or JNI/jnigen binding before calling this '
        'API.',
      );
    }
    _isKiosk = true;
    if (options.fullscreen) _isFullscreen = true;
  }

  Future<void> disableKiosk() async {
    if (DVNativeBridge.isRegistered('display.disableKiosk')) {
      _checkDisplayBinding(
        'display.disableKiosk',
        await DVNativeBridge.require<bool>('display.disableKiosk'),
      );
    } else if (DVNativeBridge.isRegistered('kiosk.release')) {
      await DVNativeBridge.invoke<Object?>('kiosk.release');
    } else {
      throw StateError(
        'Native binding "display.disableKiosk" is not registered, and this '
        'platform binds no "kiosk.release" to fall back on. Generate and '
        'register an FFI/ffigen or JNI/jnigen binding before calling this '
        'API.',
      );
    }
    _isKiosk = false;
  }

  /// [options], in the argument shape every `kiosk.enforce` binding reads.
  ///
  /// The whole of [DVKioskOptions] used to be serialised into a map handed to
  /// a binding that did not exist, which made every field decoration --
  /// `allowedExitKeys: ['Escape']` named a key that nothing ever let through,
  /// because nothing ever grabbed any key. Here the list is what it says: the
  /// combos named are left ungrabbed and still leave the kiosk.
  ///
  /// The accessibility exemption is applied on top and is not the caller's to
  /// give up, matching the declared-policy path in [DVKiosk.enforce].
  Map<String, Object?> _kioskEnforcementFor(DVKioskOptions options) {
    final Set<String> allowed = <String>{
      for (final String key in options.allowedExitKeys)
        DVAccelerator.parse(key).canonical,
    };
    return <String, Object?>{
      ...options.toMap(),
      'combos': <String>[
        for (final DVAccelerator combo in DVKioskEscapeKeys.combos)
          if (!allowed.contains(combo.canonical) &&
              !DVAccessibilityKeys.isExempt(DVKioskEscapeKeys.logical(combo)))
            combo.canonical,
      ],
      'confinePointer': true,
      'suppressNotifications': true,
    };
  }

  void _checkDisplayBinding(String method, bool handled) {
    if (!handled) {
      throw StateError(
          'Native display binding "$method" rejected the request.');
    }
  }
}

/// What a dual-mode application should do at startup.
///
/// Returned rather than performed: the prompt is an outcome the caller acts
/// on, which keeps every branch testable without a TTY and keeps the policy in
/// one readable place instead of spread through a main().
enum DVLaunchOutcome {
  gui,
  terminal,

  /// Offer the terminal and let the person decide. See
  /// [dvTerminalFallbackPrompt].
  askToUseTerminal,
}

/// What the application says when it has no display but can use a terminal.
///
/// The wording is part of the feature. A prompt nobody understands is a worse
/// outcome than either silent answer, so it names what is missing, what is on
/// offer, and which way Enter goes.
const String dvTerminalFallbackPrompt =
    'No display server is available.\n'
    'This app can run in your terminal instead. Continue in TUI mode? [Y/n]';

/// Decides where a launch should start.
///
/// [linked] is what the build actually contains — resolved at build time from
/// the `-cli`/`-tui` suffix or a `dartvel.terminal` opt-in, never probed here.
///
/// The rules, in order:
///
/// 1. One backend means no decision. A GUI-only build starts the GUI and fails
///    to find a display exactly as it does today; an application that opted
///    into nothing gains no prompt, no flag and no branch.
/// 2. `--tui` starts the terminal. The explicit path, and the one to reach for
///    over SSH.
/// 3. A display means the GUI. A terminal is where the command was typed, not
///    necessarily where the application belongs.
/// 4. No display, and someone is there to answer: ask. Both silent answers are
///    wrong — quietly redrawing as text is indistinguishable from a bug at the
///    moment it happens, and failing outright wastes a capability the
///    application was built with.
/// 5. No display and nobody to ask: take the terminal. A prompt with no human
///    at the other end is a hang, and the terminal is the only surface that
///    can work.
DVLaunchOutcome resolveLaunchSurface({
  required Set<DVRenderSurface> linked,
  required List<String> arguments,
  required bool displayAvailable,
  bool interactive = true,
}) {
  if (linked.isEmpty) {
    throw ArgumentError.value(
      linked,
      'linked',
      'A build must contain at least one rendering backend. An empty set is a '
          'build configuration error, not a runtime condition.',
    );
  }

  final hasTerminal = linked.contains(DVRenderSurface.terminal);
  final hasGui = linked.contains(DVRenderSurface.gui);

  if (!hasTerminal) return DVLaunchOutcome.gui;
  if (!hasGui) return DVLaunchOutcome.terminal;

  if (arguments.contains('--tui')) return DVLaunchOutcome.terminal;
  if (displayAvailable) return DVLaunchOutcome.gui;
  return interactive
      ? DVLaunchOutcome.askToUseTerminal
      : DVLaunchOutcome.terminal;
}

/// Where an application's frames are landing.
///
/// Decided at build time from what was linked — the `-cli`/`-tui` suffix or a
/// `dartvel.terminal` opt-in — and never by probing at startup. Probing would
/// make the presentation a runtime question, which is exactly what would force
/// every application to ship both backends.
enum DVRenderSurface { gui, terminal }

/// Something a render backend attached to the running application: the
/// terminal a terminal build is drawing into, for one.
///
/// The framework only keeps it so a layout can ask which surface it is on and
/// the owner of the attachment can read it back; what it is lives in the
/// package that installed it.
abstract interface class DVAttachedSurface {
  void dispose();
}

/// Whether this process can open a window. See [dvDisplayAvailableIn].
bool dvDisplayAvailable() => display_availability.dvDisplayAvailable();

class DVPlatform {
  const DVPlatform();

  /// Registers the environment the application can be hosted in (a package
  /// does this once at startup). A host with the same id is replaced.
  void registerHost(DVPlatformHost host) => DVPlatformHosts.register(host);

  /// Forgets the host named [id].
  void unregisterHost(String id) => DVPlatformHosts.unregister(id);

  /// Every registered host. Empty unless a package registered one.
  List<DVPlatformHost> get hosts => DVPlatformHosts.all;

  /// The registered hosts the application is running inside right now.
  List<DVPlatformHost> get activeHosts => DVPlatformHosts.active;

  /// The registered host named [id], active or not.
  DVPlatformHost? host(String id) => DVPlatformHosts.byId(id);

  /// The credential an active host provides for signing in with [provider].
  DVHostCredential? hostSignInCredential(String provider) =>
      DVPlatformHosts.signInCredential(provider);

  static DVDeviceKiosk? _deviceKiosk;

  /// Installs the declared device-scope kiosk policy: makes the kiosk,
  /// enters it and asks the platform to hold it. A disabled policy installs
  /// nothing. Called by the generated runtime at start.
  ///
  /// [clear] performs `session.clearOnReset`. Without one the framework's own
  /// default runs, which empties the client cache, signs out and empties the
  /// shared store as the policy names them. That default was missing
  /// entirely: the runtime called a callback nobody supplied, so every entry
  /// in clearOnReset was read, validated, reported by doctor and then
  /// dropped. An application that knows its own session state supplies this
  /// and replaces the default rather than adding to it.
  static Future<DVDeviceKiosk?> installKioskPolicy(
    DVKioskPolicy policy, {
    Future<String?> Function(String name)? readSecret,
    Future<void> Function(Set<DVKioskClearable> what)? clear,
  }) async {
    await uninstallKioskPolicy();
    if (!policy.enabled) return null;
    final DVDeviceKiosk kiosk = DVDeviceKiosk(
      runtime: DVKioskRuntime(
        policy,
        readSecret: readSecret,
        lifecycle: DV.lifecycle,
        clear: clear ?? dvClearKioskSession,
      ),
      target: DVWindowManager.kioskTargetHere(),
    );
    _deviceKiosk = kiosk;
    await kiosk.resume();
    return kiosk;
  }

  /// Stops and releases the installed kiosk, if any. For tests and shutdown.
  static Future<void> uninstallKioskPolicy() async {
    final DVDeviceKiosk? current = _deviceKiosk;
    _deviceKiosk = null;
    await current?.dispose();
  }

  static DVRenderSurface? _surfaceOverride;
  static DVAttachedSurface? _attached;

  /// Where this application's frames are landing.
  ///
  /// The GUI unless a terminal backend was linked and installed itself at
  /// startup. An application that opted into nothing sees exactly what it
  /// always saw.
  DVRenderSurface get surface => _surfaceOverride ?? DVRenderSurface.gui;

  /// What the render backend attached (the terminal being drawn into), or
  /// null when this is a GUI. Typed access to it comes with the package that
  /// installed it.
  DVAttachedSurface? get attachedSurface =>
      surface == DVRenderSurface.terminal ? _attached : null;

  /// Installs the surface the runtime actually started on.
  ///
  /// Called by the terminal backend during startup, and by tests. Passing null
  /// restores the default. Setting a GUI surface clears any terminal details,
  /// so a stale terminal can never end up describing a window.
  void useRenderSurface(
    DVRenderSurface? surface, {
    DVAttachedSurface? attached,
  }) {
    _surfaceOverride = surface;
    _attached = surface == DVRenderSurface.terminal ? attached : null;
  }

  static const String _platformOverride =
      String.fromEnvironment('DARTVEL_PLATFORM');
  static const String _deviceTypeOverride =
      String.fromEnvironment('DARTVEL_DEVICE_TYPE');

  String get currentPlatform {
    if (_platformOverride.isNotEmpty) return _platformOverride.toLowerCase();
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }

  // A Horizon OS app is an Android app and a Vision Pro one the iOS app,
  // so the bindings behind DV.Platform are the ones that run there.
  bool get isAndroid => dvIsAndroidFamily(currentPlatform);
  bool get isIOS => dvIsIOSFamily(currentPlatform);

  /// A Meta Quest, from `dartvel build horizon`: an Android app in a 2D panel.
  bool get isHorizonOS => currentPlatform == 'horizon';

  /// Apple Vision Pro, from `dartvel build visionos`: the iPad app, Designed
  /// for iPad. The same app built with `dartvel build ios` reports iOS there,
  /// because nothing at run time tells it apart without a native binding.
  bool get isVisionOS => currentPlatform == 'visionos';

  /// Whether this build is for a headset. A panel is an ordinary window, so
  /// this is for what to offer -- larger targets, a back button where hands
  /// have no back gesture -- never for whether a page works.
  /// `DV.Platform.window.capability.spatial` stays null until a registered
  /// `DVWindowSpaceBackend` reports what the headset can present.
  bool get isHeadset =>
      _deviceTypeOverride == 'headset' || dvIsHeadsetPlatform(currentPlatform);
  bool get isWindows => currentPlatform == 'windows';
  bool get isLinux => currentPlatform == 'linux';
  bool get isSonyELinux => currentPlatform == 'sony-elinux';
  bool get isMacOS => currentPlatform == 'macos';
  bool get isFuchsia => currentPlatform == 'fuchsia';
  bool get isWeb => currentPlatform == 'web';
  bool get isChromiumExtension =>
      DVPlatformHosts.hasFlag(DVPlatformHost.chromiumExtensionFlag);
  bool get isFirefoxExtension =>
      DVPlatformHosts.hasFlag(DVPlatformHost.firefoxExtensionFlag);

  bool get isTizen =>
      currentPlatform == 'tizen' || currentPlatform == 'tizenos';
  bool get isWebOS => currentPlatform == 'webos';
  bool get isAmazon =>
      currentPlatform == 'fireos' || currentPlatform == 'amazon';
  bool get isAndroidTV => currentPlatform == 'androidtv';
  /// Both spellings, because the build reports `tvos` and this getter has
  /// always compared against `appletv` — a value nothing produced, so it was
  /// never true on an actual Apple TV.
  bool get isAppleTV =>
      currentPlatform == 'appletv' || currentPlatform == 'tvos';
  bool get isTV =>
      _deviceTypeOverride == 'tv' ||
      isTizen ||
      isWebOS ||
      isAmazon ||
      isAndroidTV ||
      isAppleTV;
  bool get isWatch =>
      _deviceTypeOverride == 'watch' || currentPlatform.contains('watch');

  List<ui.DisplayFeature> get _foldFeatures {
    final view = _view;
    if (view == null) return const <ui.DisplayFeature>[];
    return view.displayFeatures
        .where(
          (feature) =>
              feature.type == ui.DisplayFeatureType.fold ||
              feature.type == ui.DisplayFeatureType.hinge,
        )
        .toList(growable: false);
  }

  bool get isFoldable =>
      _deviceTypeOverride == 'foldable' || _foldFeatures.isNotEmpty;
  bool get isDualFold => isFoldable && _foldFeatures.length == 1;
  bool get isTriFold => isFoldable && _foldFeatures.length >= 2;

  ui.FlutterView? get _view {
    final views = ui.PlatformDispatcher.instance.views;
    return views.isEmpty ? null : views.first;
  }

  double get screenWidth {
    final view = _view;
    if (view == null) return 0;
    return view.physicalSize.width / view.devicePixelRatio;
  }

  double get screenHeight {
    final view = _view;
    if (view == null) return 0;
    return view.physicalSize.height / view.devicePixelRatio;
  }

  Map<String, double> get safeAreas {
    final view = _view;
    if (view == null) {
      return {'top': 0, 'bottom': 0, 'left': 0, 'right': 0};
    }
    final ratio = view.devicePixelRatio;
    return {
      'top': view.padding.top / ratio,
      'bottom': view.padding.bottom / ratio,
      'left': view.padding.left / ratio,
      'right': view.padding.right / ratio,
    };
  }

  String get breakpoint {
    final width = screenWidth;
    if (width >= 1200) return 'desktop';
    if (width >= 840) return 'tablet';
    return 'mobile';
  }

  Orientation get orientation => screenWidth >= screenHeight
      ? Orientation.landscape
      : Orientation.portrait;

  String get deviceType {
    if (_deviceTypeOverride.isNotEmpty) return _deviceTypeOverride;
    return dvDeviceTypeFor(
      platform: currentPlatform,
      breakpoint: breakpoint,
      isTV: isTV,
      isWatch: isWatch,
      isWeb: isWeb,
      isFoldable: isFoldable,
    );
  }

  String get screenShape => isWatch ? 'round' : 'rectangle';
  String get type => deviceType;
  Orientation get deviceOrientation => orientation;
  DVScreen get screen => DVScreen(this);
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVWindowManager get window => DVWindowManager(this);
  @Deprecated('Use DV.Platform.window instead')
  DVWindowManager get Window => DVWindowManager(this);
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVTray get tray => const DVTray();
  @Deprecated('Use DV.Platform.tray instead')
  DVTray get Tray => const DVTray();
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVMenus get menus => const DVMenus();
  @Deprecated('Use DV.Platform.menus instead')
  DVMenus get Menus => const DVMenus();
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVShortcuts get shortcuts => const DVShortcuts();
  @Deprecated('Use DV.Platform.shortcuts instead')
  DVShortcuts get Shortcuts => const DVShortcuts();
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVPrinting get printing => const DVPrinting();
  @Deprecated('Use DV.Platform.printing instead')
  DVPrinting get Printing => const DVPrinting();

  /// The fonts installed on the machine, and loading one for Flutter text.
  DVSystemFonts get fonts => const DVSystemFonts();
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVDialogs get dialogs => const DVDialogs();
  @Deprecated('Use DV.Platform.dialogs instead')
  DVDialogs get Dialogs => const DVDialogs();

  /// What the desktop dropped onto the window.
  /// The lowerCamel name, matching the rest of `DV.*`.
  DVDragDrop get dragDrop => const DVDragDrop();
  @Deprecated('Use DV.Platform.dragDrop instead')
  DVDragDrop get DragDrop => const DVDragDrop();

  /// What this application opens: registering its own file types with the
  /// desktop, for the user running it.
  DVFileAssociations get associations => const DVFileAssociations();

  /// Starting this application when the user logs in: an XDG autostart
  /// entry, the per-user Run key, or a macOS login item.
  DVLaunchAtLogin get launchAtLogin => const DVLaunchAtLogin();

  DVCamera get camera => const DVCamera();
  DVMedia get media => const DVMedia();
  /// The app's private files through the `files.*` bindings (Android and
  /// web only). Superseded by [fileStorage], which is the same place on
  /// those two targets and works on every other one.
  @Deprecated('Use DV.Platform.fileStorage (put/get/delete); removed in the next release')
  DVFiles get files => const DVFiles();
  DVLocation get location => const DVLocation();
  DVNotifications get notifications => const DVNotifications();
  DVBluetooth get bluetooth => const DVBluetooth();
  DVNfc get nfc => const DVNfc();
  DVDeviceControls get device => const DVDeviceControls();
  DVClipboard get clipboard => const DVClipboard();
  /// The installed apps that can be launched (Android).
  DVApps get apps => const DVApps();
  DVShare get share => const DVShare();
  DVSensors get sensors => const DVSensors();
  DVBiometrics get biometrics => const DVBiometrics();
  DVDeepLinks get deepLinks => const DVDeepLinks();
  DVHaptics get haptics => const DVHaptics();
  DVContacts get contacts => const DVContacts();
  DVPermissions get permissions => const DVPermissions();

  /// The PWA install prompt, where the platform offers one.
  /// What this device can reach, as a signal: online, metered, offline,
  /// or unknown where no binding has reported. `since` is when it last
  /// changed.
  DVNetwork get network => const DVNetwork();

  DVInstall get install => const DVInstall();
  DVDisplayControls get display => const DVDisplayControls();

  /// The battery's level and whether it is charging, as a signal.
  DVBattery get battery => const DVBattery();

  /// The store's rating prompt.
  DVReview get review => const DVReview();

  /// Adding an event to the person's calendar.
  DVCalendar get calendar => const DVCalendar();

  /// A mail or a text message, written and sent by the person.
  DVCompose get compose => const DVCompose();

  /// Small secrets kept on this device, sealed under the platform keyring.
  DVSecureStorage get secureStorage => const DVSecureStorage();

  // The spec names these device namespaces in capitals, matching `Window`,
  // `Tray` and `Menus` above, and `DV` proxies each one at the top level. The
  // lowerCamel getters stay as-is so existing call sites keep working.
  @Deprecated('Use DV.Platform.camera instead')
  DVCamera get Camera => camera;
  @Deprecated('Use DV.Platform.media instead')
  DVMedia get Media => media;
  @Deprecated('Use DV.Platform.location instead')
  DVLocation get Location => location;
  @Deprecated('Use DV.Platform.bluetooth instead')
  DVBluetooth get Bluetooth => bluetooth;
  @Deprecated('Use DV.Platform.nfc instead')
  DVNfc get NFC => nfc;
  @Deprecated('Use DV.Platform.clipboard instead')
  DVClipboard get Clipboard => clipboard;
  @Deprecated('Use DV.Platform.share instead')
  DVShare get Share => share;
  @Deprecated('Use DV.Platform.sensors instead')
  DVSensors get Sensors => sensors;
  @Deprecated('Use DV.Platform.biometrics instead')
  DVBiometrics get Biometrics => biometrics;
  @Deprecated('Use DV.Platform.deepLinks instead')
  DVDeepLinks get DeepLinking => deepLinks;
  @Deprecated('Use DV.Platform.haptics instead')
  DVHaptics get Haptics => haptics;
  @Deprecated('Use DV.Platform.contacts instead')
  DVContacts get Contacts => contacts;

  /// `DV.FileStorage` on the device's own disk: the same calls (`put`,
  /// `get`, `delete`, `exists`, `list`), bound to the local adapter whatever
  /// the app's default adapter is. App-private by default; files and folders
  /// the person picks, and the access declared under `dartvel.fileStorage`,
  /// come through [DVDeviceStorage.pick], [DVDeviceStorage.pickDirectory]
  /// and [DVDeviceStorage.requestAccess].
  DVDeviceStorage get fileStorage => DVDeviceStorage.instance;
  @Deprecated('Use DV.Platform.fileStorage instead')
  DVDeviceStorage get FileStorage => fileStorage;

  @Deprecated('Use DV.Platform.notifications instead')
  DVNotifications get Notifications => notifications;
}

abstract class DVAuthProvider {
  Future<DVAuthUser> signInAnonymously();

  Future<DVAuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<DVAuthUser> signInWithProvider(String provider);

  Future<DVAuthUser> signInWithRawOAuth(Map<String, Object?> oauth);

  Future<DVAuthUser> signInWithPasskey();

  Future<DVAuthUser> signInWithBiometrics();

  Future<DVAuthUser> signInWithWeb3();

  Future<void> signOut();

  Future<DVAuthUser> signUp({
    String? email,
    String? password,
    Map<String, Object?> metadata,
  });
}

/// Explicit local provider for development and tests.
///
/// Production applications must configure a provider backed by their auth
/// service before calling [DV.Auth].
class _DVLocalCredential {
  final DVAuthUser user;
  final String passwordHash;

  const _DVLocalCredential(this.user, this.passwordHash);
}

/// Development and test auth adapter.
///
/// E-mail/password credentials are stored salted and hashed and are really
/// verified. Everything lives in memory with no recovery, verification or
/// session expiry, so this must not be mistaken for production authentication.
class DVLocalAuthProvider implements DVAuthProvider {
  static const int minimumPasswordLength = 8;

  final DVPasswordHasher _hasher;
  final Map<String, _DVLocalCredential> _accounts =
      <String, _DVLocalCredential>{};
  bool _signedIn = false;

  /// What a password is checked against when no account matches, so a miss
  /// does one verification like a wrong password does. Made once, by the same
  /// hasher, at construction: hashing on every miss would double the work a
  /// miss costs, and making it on the first miss would slow that one.
  final String _dummyHash;

  DVLocalAuthProvider({DVPasswordHasher? hasher})
      : this._(hasher ?? DVPasswordHasher(iterations: 10000));

  DVLocalAuthProvider._(this._hasher)
      : _dummyHash = _hasher.hash(String.fromCharCodes(
          List<int>.generate(32, (_) => 33 + math.Random.secure().nextInt(94)),
        ));

  /// Registered account e-mails, for test assertions and dev tooling.
  List<String> get accounts => List<String>.unmodifiable(_accounts.keys);

  /// Removes every registered account. Intended for test teardown.
  void reset() {
    _accounts.clear();
    _signedIn = false;
  }

  @override
  Future<DVAuthUser> signInAnonymously() async {
    return _setUser(provider: 'anonymous');
  }

  @override
  Future<DVAuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    if (key.isEmpty || password.isEmpty) {
      throw ArgumentError('Email and password are required.');
    }
    final stored = _accounts[key];
    // One verification either way, and one refusal: a missing account and a
    // wrong password are not told apart, which would list the e-mails that
    // have accounts.
    final matched =
        _hasher.verify(password, stored?.passwordHash ?? _dummyHash);
    if (stored == null || !matched) {
      throw AuthException.invalidCredentials;
    }
    _signedIn = true;
    return stored.user;
  }

  @override
  Future<DVAuthUser> signInWithProvider(String provider) async {
    final normalizedProvider = provider.trim();
    if (normalizedProvider.isEmpty) {
      throw ArgumentError('Provider is required.');
    }
    return _setUser(provider: normalizedProvider);
  }

  @override
  Future<DVAuthUser> signInWithRawOAuth(Map<String, Object?> oauth) async {
    return _setUser(
      id: (oauth['id'] ?? oauth['sub'] ?? _newId('oauth')).toString(),
      email: oauth['email']?.toString(),
      provider: oauth['provider']?.toString() ?? 'oauth',
      metadata: Map<String, Object?>.from(oauth),
    );
  }

  @override
  Future<DVAuthUser> signInWithPasskey() async {
    return _setUser(provider: 'passkey');
  }

  @override
  Future<DVAuthUser> signInWithBiometrics() async {
    final authenticated = await DV.Platform.biometrics.authenticate();
    if (!authenticated) {
      throw StateError('Biometric authentication was not completed.');
    }
    return _setUser(provider: 'biometric');
  }

  @override
  Future<DVAuthUser> signInWithWeb3() async {
    return _setUser(provider: 'web3');
  }

  @override
  Future<void> signOut() async {
    if (!_signedIn) return;
    _signedIn = false;
  }

  @override
  Future<DVAuthUser> signUp({
    String? email,
    String? password,
    Map<String, Object?> metadata = const <String, Object?>{},
  }) async {
    final normalizedEmail = email?.trim().toLowerCase();
    if ((normalizedEmail == null || normalizedEmail.isEmpty) &&
        metadata.isEmpty) {
      throw ArgumentError('Email or metadata is required to create a user.');
    }

    String? passwordHash;
    if (normalizedEmail != null && normalizedEmail.isNotEmpty) {
      // The password is judged, then hashed, before the address is looked
      // up: a check that only runs for a free address, or a taken address
      // that answers before the hash, says which addresses are taken.
      if (password != null && password.length < minimumPasswordLength) {
        throw const AuthException(
          AuthFailure.weakPassword,
          'Passwords must be at least $minimumPasswordLength characters.',
        );
      }
      if (password != null) passwordHash = _hasher.hash(password);
      if (_accounts.containsKey(normalizedEmail)) {
        throw const AuthException(
          AuthFailure.accountExists,
          'An account already exists for that e-mail address.',
        );
      }
    }

    final user = _setUser(
      email: normalizedEmail,
      provider: normalizedEmail == null ? 'custom' : 'email',
      metadata: metadata,
    );

    // Only an account created with a password can sign in with one later.
    if (normalizedEmail != null &&
        normalizedEmail.isNotEmpty &&
        passwordHash != null) {
      _accounts[normalizedEmail] = _DVLocalCredential(user, passwordHash);
    }
    return user;
  }

  DVAuthUser _setUser({
    String? id,
    String? email,
    required String provider,
    Map<String, Object?> metadata = const <String, Object?>{},
  }) {
    final user = DVAuthUser(
      id: id ?? _newId(provider),
      email: email,
      provider: provider,
      metadata: metadata,
      createdAt: DateTime.now(),
    );
    _signedIn = true;
    return user;
  }

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(0x10000)}${math.Random().nextInt(0x10000)}';
}

/// `DV.Auth.user`: the signed-in person, as a read-only signal.
///
/// Only `DV.Auth` changes it -- a sign-in, the start-up restore, a sign-out,
/// a session that ended elsewhere.
class DVAuthUserSignal implements DVLifecycleSignal<DVAuthUser?> {
  const DVAuthUserSignal();

  static final Expando<StreamSubscription<DVAuthUser?>> _watchers =
      Expando<StreamSubscription<DVAuthUser?>>('DV.Auth.user watchers');

  /// The signed-in person, rebuilding the widget [context] belongs to when
  /// it changes. One subscription per element, however often it rebuilds;
  /// the first change after the element went away ends it.
  DVAuthUser? watch(BuildContext context) {
    final Element element = context as Element;
    _watchers[element] ??= DVAuth._user.changes.listen((DVAuthUser? _) {
      if (element.mounted) {
        element.markNeedsBuild();
        return;
      }
      final StreamSubscription<DVAuthUser?>? subscription = _watchers[element];
      _watchers[element] = null;
      unawaited(subscription?.cancel());
    });
    return DVAuth._user.value;
  }

  @override
  DVAuthUser? get value => DVAuth._user.value;

  @override
  DVAuthUser? read() => DVAuth._user.read();

  @override
  Stream<DVAuthUser?> get changes => DVAuth._user.changes;

  @override
  StreamSubscription<DVAuthUser?> listen(
    FutureOr<void> Function(DVAuthUser? state) onState,
  ) =>
      DVAuth._user.listen(onState);
}

class DVAuth {
  const DVAuth();
  static DVAuthAppearance _appearance = const DVAuthAppearance();
  static bool _customAppearance = false;
  static DVRouteTarget? _signInTarget;
  static DVRouteTarget? _signUpTarget;
  static DVRouteTarget? _forgotPasswordTarget;
  static bool _pageRoutesConfigured = false;

  DVAuthAppearance get appearance => _appearance;
  set appearance(DVAuthAppearance value) {
    _customAppearance = true;
    _appearance = value;
  }

  /// Generated identity is the default; an application's widget slot wins.
  void installDefaultAppearance(DVAuthAppearance value) {
    if (!_customAppearance) _appearance = value;
  }

  /// The generated router installs the configured account routes.
  void configurePageRoutes({DVRouteTarget? signIn, DVRouteTarget? signUp, DVRouteTarget? forgotPassword}) {
    _pageRoutesConfigured = true;
    _signInTarget = signIn;
    _signUpTarget = signUp;
    _forgotPasswordTarget = forgotPassword;
  }

  static DVAuthProvider? _provider;
  static DVAuthProvider? _defaultProvider;

  /// The signed-in person, as a signal: [user] hands out the read-only half.
  static final DVMutableLifecycleSignal<DVAuthUser?> _user =
      DVMutableLifecycleSignal<DVAuthUser?>(null);
  static DVAuthUser? get _currentUser => _user.value;
  static set _currentUser(DVAuthUser? value) => _user.set(value);

  static Future<DVAuthUser?>? _restoring;
  static bool _restoreRunning = false;
  static final Expando<bool> _watchedClients = Expando<bool>('DV.Auth clients');

  /// The signed-in person as a read-only signal -- `DV.Auth.user.watch(context)`
  /// in a build rebuilds on sign-in, on the start-up [restore], on sign-out
  /// and when the session ends elsewhere. [currentUser] is its value.
  DVAuthUserSignal get user => const DVAuthUserSignal();

  /// Asks the application's own server who is signed in, once, at start.
  ///
  /// The generated runtime calls it as the app starts, on every target: in a
  /// browser the `HttpOnly` session cookie outlives a reload, and on a device
  /// the stored token does, but neither tells the page who the person is.
  /// One `GET /auth/session` answers both; a 401 leaves the person signed
  /// out without an error, and so does a server that cannot be reached.
  /// Calling it again returns the same answer without another request. A
  /// provider the application configured itself is not asked anything.
  ///
  /// It does not depend on when it is called. Asked before the generated
  /// runtime has installed the session client -- from an application's
  /// `@DVBoot`, which runs first -- there is nobody to ask yet, and that
  /// empty answer is not kept: the runtime's own call, made as soon as the
  /// client exists, is the one that counts. A failure other than "nobody is
  /// signed in" is logged as a warning, never swallowed.
  Future<DVAuthUser?> restore() {
    final Future<DVAuthUser?>? asked = _restoring;
    if (asked != null) return asked;
    if (_activeProvider is! DVSessionAuthProvider) {
      return Future<DVAuthUser?>.value(_currentUser);
    }
    return _restoring = _restore();
  }

  /// The start-up [restore]'s answer, or [currentUser] when none was asked
  /// for: what a guard awaits so a signed-in person is not sent to sign in
  /// while the answer is on its way.
  Future<DVAuthUser?> get restored =>
      _restoring ?? Future<DVAuthUser?>.value(_currentUser);

  /// Whether the start-up [restore] is still waiting for the server: a page
  /// can show neither the signed-in nor the signed-out state until it ends.
  bool get restoring => _restoreRunning;

  static Future<DVAuthUser?> _restore() async {
    final DVAuthProvider? provider = _activeProvider;
    if (provider is! DVSessionAuthProvider) return _currentUser;
    final DVSessionClient client = provider.client;
    if (_watchedClients[client] != true) {
      _watchedClients[client] = true;
      // A session that ends -- revoked elsewhere, refused on its next
      // request -- is the person signed out here too.
      client.session.changes.listen((DVSession? session) {
        if (session == null) _currentUser = null;
      });
    }
    _restoreRunning = true;
    try {
      final DVSession? session = await client.restore();
      // A sign-in that finished while this was on its way wins.
      if (session != null && _currentUser == null) _currentUser = client.user;
    } on Object catch (error) {
      DV.log(
        'The signed-in person could not be restored ($error); the app '
        'starts signed out.',
        level: DVLogLevel.warn,
      );
    } finally {
      _restoreRunning = false;
    }
    return _currentUser;
  }

  /// The provider `DV.Auth` uses when the application configured none. The
  /// generated runtime installs one signing in through the application's own
  /// backend; [configure] replaces it.
  static void installDefaultProvider(DVAuthProvider? provider) {
    _defaultProvider = provider;
    // Whatever was asked of an earlier provider is not this one's answer.
    _restoring = null;
  }

  /// Whether this build is served by its own generated server, which signs
  /// accounts up and in at `/auth/sign-in`.
  ///
  /// `dartvel build web-server` states it through `DARTVEL_WEB_SERVER`: the
  /// page cannot tell at run time what binary served it. When it is true the
  /// in-memory [DVLocalAuthProvider] -- a development adapter -- yields to the
  /// installed default provider, so the prebuilt account pages and every
  /// `DV.Auth` call reach the accounts the server keeps rather than a map in
  /// the browser tab. A provider the application wrote is never overridden.
  static bool servedByOwnServer = const bool.fromEnvironment(
    'DARTVEL_WEB_SERVER',
  );

  static DVAuthProvider? get _activeProvider {
    final DVAuthProvider? configured = _provider;
    final DVAuthProvider? fallback = _defaultProvider;
    if (servedByOwnServer &&
        fallback != null &&
        configured.runtimeType == DVLocalAuthProvider) {
      return fallback;
    }
    return configured ?? fallback;
  }

  /// A one-time code to send somebody: six digits unless [length] says
  /// otherwise, from a secure random, with its leading zeros kept.
  ///
  /// For the codes an application asks people to type back -- a sign-in
  /// link's short form, confirming an address, approving a payout. A code
  /// built from Random() rather than Random.secure() is one an attacker can
  /// predict from a couple of samples, which is the mistake this exists to
  /// stop every project making on its own.
  String code({int length = 6}) => DVOneTimeCode.create(length: length);

  /// Asks for the code that was sent, as a modal over the page.
  ///
  /// Answers with what was typed, or null when it was dismissed. Pass
  /// [verify] to check it without closing: answer with what to tell the
  /// person, and they can try again. For a flow with a page of its own,
  /// [AskForCodePage] asks the same thing without a dialog.
  ///
  /// [sentBy] says how the code went out, so the field offers it from the
  /// right app: a mailed code ([DVNotificationChannel.email], the default)
  /// from the mail app on Android, a texted one ([DVNotificationChannel.sms])
  /// from messages; iOS and the web fill both from `one-time-code`.
  ///
  /// [barrierBuilder] draws the barrier behind the dialog (Flutter 3.50's
  /// `RouteBarrierBuilder`): it is handed the default barrier to wrap -- in a
  /// blur, say -- or to replace. Whatever it draws, a tap outside still
  /// dismisses and a screen reader still announces "Dismiss": Dartvel keeps
  /// a clear barrier with those over what the app drew.
  Future<String?> askForCode(
    BuildContext context, {
    int length = 6,
    String title = 'Enter your code',
    String? message,
    DVCodeCheck? verify,
    DVNotificationChannel sentBy = DVNotificationChannel.email,
    RouteBarrierBuilder? barrierBuilder,
  }) => dvAskForCode(
    context,
    length: length,
    title: title,
    message: message,
    verify: verify,
    sentBy: sentBy,
    barrierBuilder: barrierBuilder,
  );

  /// The same question as a whole page.
  // ignore: non_constant_identifier_names -- a prebuilt page, as the others.
  Widget AskForCodePage({
    int length = 6,
    String title = 'Enter your code',
    String? message,
    DVNotificationChannel sentBy = DVNotificationChannel.email,
    required Future<String?> Function(String code) onCode,
  }) => DVAskForCodePage(
    length: length,
    title: title,
    message: message,
    sentBy: sentBy,
    onCode: onCode,
  );

  DVAuthUser? get currentUser => _currentUser;
  DVAuthAuthorization get authorization => const DVAuthAuthorization();

  /// The current organization's API keys, each operation asked of
  /// [authorization] on a `DVApiKeyResource`.
  DVApiKeyManagement get apiKeys =>
      DVPlatformApiAuth(authorization: authorization).apiKeys;

  /// The current organization's OAuth clients, each operation asked of
  /// [authorization] on a `DVOAuthClientResource`.
  DVOAuthClientManagement get oauthClients =>
      DVPlatformApiAuth(authorization: authorization).oauthClients;

  void configure(DVAuthProvider provider) {
    _provider = provider;
    _currentUser = null;
    _restoring = null;
  }

  void registerPolicy<TUser, TResource>(
    String action,
    DVPolicyCheck<TUser, TResource> check,
  ) {
    authorization.register<TUser, TResource>(action, check);
  }

  Future<bool> can<TUser, TResource>(
    TUser user,
    String action,
    TResource resource,
  ) {
    return authorization.can<TUser, TResource>(user, action, resource);
  }

  Future<void> authorize<TUser, TResource>(
    TUser user,
    String action,
    TResource resource,
  ) {
    return authorization.authorize<TUser, TResource>(user, action, resource);
  }

  Future<void> signIn() async {
    await _setCurrentUser(_configuredProvider.signInAnonymously());
  }

  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    await _setCurrentUser(
      _configuredProvider.signInWithEmailAndPassword(
      email: email,
      password: password,
      ),
    );
  }

  Future<void> signInWithProvider(String provider) async {
    await _setCurrentUser(_configuredProvider.signInWithProvider(provider));
  }

  Future<void> signInWithRawOAuth(Map<String, Object?> oauth) async {
    await _setCurrentUser(_configuredProvider.signInWithRawOAuth(oauth));
  }

  Future<void> signInWithPasskey() async {
    await _setCurrentUser(_configuredProvider.signInWithPasskey());
  }

  Future<void> signInWithBiometrics() async {
    await _setCurrentUser(_configuredProvider.signInWithBiometrics());
  }

  Future<void> signInWithFingerprint() => signInWithBiometrics();

  Future<void> signInWithFaceRecognition() => signInWithBiometrics();

  Future<void> signInWithWeb3() async {
    await _setCurrentUser(_configuredProvider.signInWithWeb3());
  }

  Future<void> signOut() async {
    // A device holds only what its session may read, so the offline data
    // models' copies and queues go with it. First, while the session can
    // still send them, whatever writes can reach the server are sent.
    await DVOfflineSync.signedOut();
    await _configuredProvider.signOut();
    _currentUser = null;
  }

  Future<void> signUp({
    String? email,
    String? password,
    Map<String, Object?> metadata = const <String, Object?>{},
  }) async {
    await _setCurrentUser(
      _configuredProvider.signUp(
      email: email,
      password: password,
      metadata: metadata,
      ),
    );
  }

  /// Presents a code from the account's authenticator, or one recovery code,
  /// for a sign-in that threw [DVMfaRequired]. The person is signed in once
  /// the server accepts it.
  Future<void> completeSecondFactor({
    String? code,
    String? recoveryCode,
  }) async {
    _currentUser = await _sessionClient.completeSecondFactor(
      code: code,
      recoveryCode: recoveryCode,
    );
  }

  /// Every device signed in as this person, newest first, with this one
  /// marked current.
  Future<List<DVSession>> sessions() async => _sessionClient.sessions();

  /// Revokes one device's session by its listed id. Its next request fails;
  /// revoking this device's own session signs this device out.
  Future<void> revoke(String sessionId) async {
    final DVSessionClient client = _sessionClient;
    final bool here = client.current?.id == sessionId;
    await client.revoke(sessionId);
    if (here) _currentUser = null;
  }

  /// Revokes every session of this person except this device's, and answers
  /// how many.
  Future<int> revokeOthers() async => _sessionClient.revokeOthers();

  /// Whether this person has an authenticator app, and how many unspent
  /// recovery codes.
  Future<DVSecondFactorStatus> secondFactors() async =>
      _sessionClient.secondFactors();

  /// Starts enrolling an authenticator app: the secret and the `otpauth://`
  /// URI to show as a QR code. Nothing is active until [confirmTotp].
  Future<DVTotpEnrollment> enrollTotp() async =>
      _sessionClient.beginTotpEnrollment();

  /// Activates the authenticator being enrolled with a [code] from it.
  Future<void> confirmTotp(String code) async =>
      _sessionClient.confirmTotpEnrollment(code);

  /// A new set of recovery codes, replacing every earlier one, to show once.
  /// Throws [DVMfaRequired] when the second factor is not recent.
  Future<DVRecoveryCodes> regenerateRecoveryCodes() async =>
      _sessionClient.regenerateRecoveryCodes();

  /// Removes the authenticator and every recovery code. Takes a [code] from
  /// the authenticator or one [recoveryCode], presented with the request.
  Future<void> removeSecondFactor({String? code, String? recoveryCode}) {
    if (code == null && recoveryCode == null) {
      throw ArgumentError(
        'Removing a second factor takes a code or a recovery code.',
      );
    }
    return _sessionClient.removeSecondFactor(
      code: code,
      recoveryCode: recoveryCode,
    );
  }

  DVSessionClient get _sessionClient {
    final DVAuthProvider? provider = _activeProvider;
    if (provider is DVSessionAuthProvider) return provider.client;
    return DVSessionClient.installed ??
        (throw StateError(
          'DV.Auth has no session client. The generated runtime installs one '
          'over the application\'s backend.',
        ));
  }

  DVAuthProvider get _configuredProvider {
    final provider = _activeProvider;
    if (provider == null) {
      throw StateError(
        'DV.Auth has no configured provider. Configure an auth adapter before signing in.',
      );
    }
    return provider;
  }

  Future<void> _setCurrentUser(Future<DVAuthUser> operation) async {
    _currentUser = await operation;
  }

  /// Signing in with an e-mail address and a password. Once signed in it goes
  /// to [from] when that is a path in this application -- where the generated
  /// account pages' gate was sending the person -- and to `/` otherwise.
  Widget SignInWithEmailAndPasswordPage({String? from}) =>
      _EmailPasswordAuthPage(auth: this, from: from);

  /// The second-factor challenge: a code from the authenticator app, or one
  /// recovery code, for this device's live session.
  ///
  /// Served at `dvSecondFactorRoute` by the generated router when a page
  /// declares `mfa:`. Once the server accepts the factor it goes to [from]
  /// when that is a path in this application, or `/` -- never to another
  /// site, whatever the query string says. Pushed with no [from], as the
  /// generated step-up does for a refused backend call, it pops with true.
  Widget SecondFactorPage({String? from}) =>
      _SecondFactorPage(auth: this, from: from);

  /// Makes a generated call refused for a missing second factor present
  /// [SecondFactorPage] over the current screen and send the call again once
  /// a factor is presented -- `DVStepUp.challenge`, unless the application
  /// installed its own. Installed by the generated runtime.
  ///
  /// With no router attached, or no navigator yet, nothing is presented and
  /// the refusal reaches the caller.
  static void installStepUp() {
    DVStepUp.challenge ??= (DVStepUpRequest request) async {
      final NavigatorState? navigator =
          DVNavigation._router?.routerDelegate.navigatorKey.currentState;
      if (navigator == null) return false;
      final bool? presented = await navigator.push<bool>(
        MaterialPageRoute<bool>(
          builder: (BuildContext context) => Scaffold(
            body: SafeArea(child: const DVAuth().SecondFactorPage()),
          ),
        ),
      );
      return presented ?? false;
    };
  }

  /// The signed-in person's account, including an address change waiting for
  /// its code.
  Future<DVAccount> account() async => _sessionClient.account();

  /// Asks for the account's address to become [email]. A code goes to that
  /// address, and nothing changes until [confirmEmailChange] presents it --
  /// an address that changed unverified is a takeover with a password reset
  /// attached.
  Future<void> requestEmailChange(String email) async =>
      _sessionClient.requestEmailChange(email);

  /// Presents the code sent to the new address; the address changes then.
  Future<void> confirmEmailChange(String code) async {
    final DVAccount account = await _sessionClient.confirmEmailChange(code);
    final DVAuthUser? current = _currentUser;
    _currentUser = DVAuthUser(
      id: account.id,
      email: account.email,
      provider: current?.provider ?? 'email',
      metadata: current?.metadata ?? const <String, Object?>{},
      createdAt: current?.createdAt ?? DateTime.now().toUtc(),
    );
  }

  /// Deletes the account. [confirmed] is the person's explicit confirmation,
  /// and nothing is sent without it; the server also asks for the
  /// [password], and a [code] or [recoveryCode] when there is a second
  /// factor, then hands the person to the project's Data Compliance erasure
  /// where one is configured. The device signs out once the server confirms.
  Future<DateTime?> deleteAccount({
    required String password,
    required bool confirmed,
    String? code,
    String? recoveryCode,
  }) {
    if (!confirmed) {
      throw ArgumentError.value(
        confirmed,
        'confirmed',
        'Deleting an account needs explicit confirmation',
      );
    }
    // When the account will be erased, for a deletion waiting out the
    // project's grace period -- signing in before then keeps it -- and null
    // for one erased at once.
    return _sessionClient
        .deleteAccount(
          password: password,
          code: code,
          recoveryCode: recoveryCode,
        )
        .then((DateTime? erasesAt) {
      _currentUser = null;
      return erasesAt;
    });
  }

  /// Changes the password. The server checks [currentPassword], breach-checks
  /// [newPassword], and on an account with an authenticator takes a [code] or
  /// [recoveryCode] -- or throws [DVMfaRequired] when neither was given and no
  /// factor was presented recently. This device keeps the rotated session;
  /// every other device signed in as this person is signed out, and the
  /// answer is how many.
  Future<int> changePassword({
    required String currentPassword,
    required String newPassword,
    String? code,
    String? recoveryCode,
  }) => _sessionClient.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
        code: code,
        recoveryCode: recoveryCode,
      );

  /// Two-factor status, enrollment with a QR code, recovery codes shown once,
  /// and removing the authenticator.
  Widget SecurityPage() => _SecurityPage(auth: this);

  /// Every device signed in as this person, with sign-out for each and for
  /// all the others.
  Widget SessionsPage() => _SessionsPage(auth: this);

  /// Confirms the address a mailed link was made for; [query] is the link's
  /// query string, as the page it opens received it. Spent here and nowhere
  /// else, so opening the page spends nothing. Throws [DVInvalidLink] for
  /// every way a link is refused. A device signed in as the person confirmed
  /// keeps the session the server rotated to, and reads as verified.
  Future<void> confirmEmail(String query) async {
    final bool thisPerson = await _sessionClient.confirmEmail(query);
    final DVAuthUser? current = _currentUser;
    if (current != null && thisPerson) {
      _currentUser = DVAuthUser(
        id: current.id,
        email: current.email,
        provider: current.provider,
        metadata: current.metadata,
        createdAt: current.createdAt,
        emailVerified: true,
      );
    }
  }

  /// Asks for a new confirmation link for [email]. The same answer whether or
  /// not the address has an account, and whether or not it is confirmed.
  Future<void> resendVerification(String email) async =>
      _sessionClient.resendVerification(email);

  /// The page a mailed confirmation link opens, served at `/verify-email`.
  ///
  /// [query] is the link's query string. Opening the page spends nothing --
  /// a mail scanner or a link preview fetches pages -- and the button posts.
  /// A refused link reads the same whatever the reason, and offers a new one;
  /// without a link the page asks for the address to send one to.
  // ignore: non_constant_identifier_names -- a prebuilt page, as the others.
  Widget VerifyEmailPage({String query = ''}) => _VerifyEmailPage(auth: this, query: query);

  /// Asks for a link to choose a new password, sent to [email]. The same
  /// answer whether or not the address has an account.
  Future<void> forgotPassword(String email) async =>
      _sessionClient.forgotPassword(email);

  /// Sets a new password with the link a mail carried; [query] is the link's
  /// query string. Spends the link and signs nobody in. See
  /// [DVSessionClient.resetPassword].
  Future<void> resetPassword({required String query, required String password}) async =>
      _sessionClient.resetPassword(query: query, password: password);

  /// Asking for a link to choose a new password, served at `/forgot-password`
  /// and linked from the sign-in form. It says the same thing for every
  /// address.
  // ignore: non_constant_identifier_names -- a prebuilt page, as the others.
  Widget ForgotPasswordPage() => _ForgotPasswordPage(auth: this);

  /// The page a mailed reset link opens, served at `/reset-password`.
  ///
  /// [query] is the link's query string. Opening the page spends nothing -- a
  /// mail scanner or a link preview fetches pages -- and the button posts. A
  /// password the rules refuse leaves the link usable; a refused link reads
  /// the same whatever the reason and offers a new one.
  // ignore: non_constant_identifier_names -- a prebuilt page, as the others.
  Widget ResetPasswordPage({String query = ''}) => _ResetPasswordPage(auth: this, query: query);

  /// Creating an account with an e-mail address and a password.
  Widget SignUpPage({String? from}) => _SignUpPage(auth: this, from: from);

  /// The account's address, changed only once the new one is verified.
  Widget ProfilePage() => _ProfilePage(auth: this);

  /// Deleting the account, behind typed confirmation, the password and the
  /// second factor.
  Widget DeletePage() => _DeletePage(auth: this);
  Widget SignInWithProviderPage() =>
      _ProviderAuthPage(auth: this, provider: 'provider');
  Widget SignInWithRawOAuthPage() =>
      _ProviderAuthPage(auth: this, provider: 'oauth');
  Widget SignInWithPasskeyPage() =>
      _ProviderAuthPage(auth: this, provider: 'passkey');
  Widget SignInWithWeb3Page() =>
      _ProviderAuthPage(auth: this, provider: 'web3');

  /// The screen a person answers a partner's OAuth request on, served at
  /// `/oauth/consent` when `dartvel.platformApi.oauth` is on.
  ///
  /// [query] is the authorization request the provider's authorization
  /// endpoint redirected here with, and [apiBase] the backend it lives on,
  /// such as `https://app.example.com/api`. The page asks the backend to
  /// describe the request, shows the client and each scope in the words its
  /// declaration gave it, and approves or denies nothing until the person
  /// presses a button. The answer is posted with [headers] -- the person's
  /// own credentials -- and a CSRF token, and the redirect the backend
  /// answers is opened with [open]. A refusal is shown and followed nowhere.
  ///
  /// [send] replaces the HTTP transport, for a test.
  Widget OAuthConsentPage({
    required Map<String, String> query,
    required Uri apiBase,
    Map<String, String> Function()? headers,
    Future<DVHttpResponse> Function(DVHttpRequest request)? send,
    void Function(String url)? open,
  }) => _OAuthConsentPage(
    query: query,
    apiBase: apiBase,
    headers: headers ?? () => const <String, String>{},
    send: send ?? dvSendHttpRequest,
    open: open ?? ((String url) => DVLinkOpener.open(url)),
  );
}

class _OAuthConsentPage extends StatefulWidget {
  const _OAuthConsentPage({
    required this.query,
    required this.apiBase,
    required this.headers,
    required this.send,
    required this.open,
  });

  final Map<String, String> query;
  final Uri apiBase;
  final Map<String, String> Function() headers;
  final Future<DVHttpResponse> Function(DVHttpRequest request) send;
  final void Function(String url) open;

  @override
  State<_OAuthConsentPage> createState() => _OAuthConsentPageState();
}

class _OAuthConsentPageState extends State<_OAuthConsentPage> {
  String? _client;
  List<String> _descriptions = const <String>[];

  /// Fixed text. Nothing the server answered is shown, since an error body
  /// is not written for the person reading this screen.
  String? _error;
  bool _loading = true;
  bool _busy = false;

  Uri _endpoint(String path, [Map<String, String>? query]) {
    String base = widget.apiBase.toString();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final Uri uri = Uri.parse('$base$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_describe());
  }

  Future<void> _describe() async {
    try {
      final DVHttpResponse response = await widget.send(
        DVHttpRequest(
          url: _endpoint('/oauth/authorize/request', widget.query),
          method: 'GET',
          headers: widget.headers(),
        ),
      );
      if (response.statusCode != 200) {
        throw const FormatException();
      }
      final Object? decoded = jsonDecode(response.body);
      final Map<Object?, Object?> body = decoded is Map
          ? decoded
          : throw const FormatException();
      final Object? client = body['client'];
      final Object? scopes = body['scopes'];
      if (client is! Map || scopes is! List) throw const FormatException();
      if (!mounted) return;
      setState(() {
        _client = '${client['name']}';
        _descriptions = <String>[
          for (final Object? scope in scopes)
            if (scope is Map) '${scope['description']}',
        ];
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _error = 'This authorization request cannot be answered.';
        _loading = false;
      });
    }
  }

  Future<void> _answer(String decision) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final DVHttpResponse response = await widget.send(
        DVHttpRequest(
          url: _endpoint('/oauth/authorize'),
          method: 'POST',
          headers: <String, String>{
            ...widget.headers(),
            'content-type': 'application/x-www-form-urlencoded',
            DVCSRF.headerName: const DVCSRF().token(),
          },
          body: utf8.encode(
            Uri(
              queryParameters: <String, String>{
                ...widget.query,
                'decision': decision,
              },
            ).query,
          ),
        ),
      );
      final Object? decoded = response.statusCode == 200
          ? jsonDecode(response.body)
          : null;
      final Object? redirect = decoded is Map ? decoded['redirect_to'] : null;
      if (redirect is! String || Uri.tryParse(redirect) == null) {
        throw const FormatException();
      }
      widget.open(redirect);
    } on Object {
      if (!mounted) return;
      setState(() {
        _error = 'Your answer could not be sent. Sign in and try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _button(String key, String label, VoidCallback onPressed) =>
      KeyedSubtree(
        key: ValueKey<String>(key),
        child: DVText(label).modifier(
          const DVModifier()
              .padding(12)
              .rounded(8)
              .backgroundColor(const Color(0xFF111827))
              .color(Colors.white)
              .onPressed(onPressed),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    final String? client = _client;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Material(
          type: .transparency,
          child: DVBox.list(<Widget>[
            if (_loading) const DVText('Loading the request...'),
            if (error != null)
              KeyedSubtree(
                key: const ValueKey<String>('dv-oauth-consent-error'),
                child: DVText(error),
              ),
            if (client != null) ...<Widget>[
              DVText('$client would like to:'),
              for (final String description in _descriptions)
                DVText(description),
              _button(
                'dv-oauth-consent-approve',
                'Allow',
                () => unawaited(_answer('approve')),
              ),
              _button(
                'dv-oauth-consent-deny',
                'Deny',
                () => unawaited(_answer('deny')),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class DVAuthUser {
  final String id;
  final String? email;
  final String provider;
  final Map<String, Object?> metadata;
  final DateTime createdAt;

  /// Whether the person proved they receive mail at [email]. Null when the
  /// server does not keep track, which is not the same as false.
  final bool? emailVerified;

  const DVAuthUser({
    required this.id,
    this.email,
    required this.provider,
    this.metadata = const {},
    required this.createdAt,
    this.emailVerified,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'email': email,
        'provider': provider,
        'metadata': metadata,
        'createdAt': createdAt.toIso8601String(),
        if (emailVerified != null) 'emailVerified': emailVerified,
      };
}

extension DVFlutterTestHarness on DVTestHarness {
  /// Installs [capability] as the windowing capability for this test.
  ///
  /// Explicit on purpose. Without it a test asserting that a route presents as
  /// a page passes on a CI runner for the wrong reason: not because the
  /// degradation logic works, but because nothing registered `window.open` and
  /// the capability was false anyway -- the same assertion would pass with
  /// that logic deleted.
  ///
  /// Replaces detection rather than merging with it, so what a test declares
  /// is all it gets. Cleared by [DVWindowManager.reset], which a test should
  /// call in tearDown: a capability that survived would make the next test
  /// pass or fail on this one's setup.
  void fakeWindowing(DVWindowingCapability capability) {
    DVWindowManager.capabilityOverride = capability;
  }

  DVAuthUser fakeAuthUser({
    String id = 'test-user',
    String? email = 'test@example.com',
    String provider = 'fake',
    Map<String, Object?> metadata = const <String, Object?>{},
    DateTime? createdAt,
  }) {
    return DVAuthUser(
      id: id,
      email: email,
      provider: provider,
      metadata: metadata,
      createdAt: createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Future<T> asUser<T>(
    DVAuthUser user,
    FutureOr<T> Function() callback,
  ) async {
    final previous = DVAuth._currentUser;
    DVAuth._currentUser = user;
    try {
      return await Future<T>.sync(callback);
    } finally {
      DVAuth._currentUser = previous;
    }
  }

  void resetAuth() {
    DVAuth._currentUser = null;
    DVAuth._restoring = null;
  }

  void resetAuthProvider() {
    DVAuth._currentUser = null;
    DVAuth._restoring = null;
    DVAuth._provider = null;
    DVAuth._defaultProvider = null;
    DVAuth.servedByOwnServer =
        const bool.fromEnvironment('DARTVEL_WEB_SERVER');
  }

  void resetBillingProvider() {
    DVBilling.reset();
  }

  DVMemoryFileStorageAdapter fakeStorage() {
    final adapter = DVMemoryFileStorageAdapter();
    DV.FileStorage.configure(adapter);
    return adapter;
  }

  MemoryDVDatabaseAdapter fakeDatabase() {
    final adapter = MemoryDVDatabaseAdapter();
    DV.Database.configure(adapter);
    return adapter;
  }

  LocalDVAIAdapter fakeAI() {
    const adapter = LocalDVAIAdapter();
    DV.AI.configure(adapter);
    const DVAIToolRegistry().clear();
    return adapter;
  }

  void fakeNativeBinding(
    String method,
    FutureOr<Object?> Function(Object?) handler,
  ) {
    DVNativeBridge.register(method, handler);
  }

  void resetNativeBindings() {
    DVNativeBridge._handlers.clear();
  }

  void resetStorage() {
    DV.FileStorage.configure(DVMemoryFileStorageAdapter());
  }

  void refreshDatabase() {
    fakeDatabase();
  }

  void resetDatabaseProvider() {
    const DVDatabase().unconfigure();
  }

  void resetAI() {
    DV.AI.configure(const LocalDVAIAdapter());
    const DVAIToolRegistry().clear();
  }

  void resetAIProvider() {
    DVAI._adapter = null;
  }
}

class _EmailPasswordAuthPage extends StatefulWidget {
  final DVAuth auth;
  final String? from;
  const _EmailPasswordAuthPage({required this.auth, this.from});

  @override
  State<_EmailPasswordAuthPage> createState() => _EmailPasswordAuthPageState();
}

class _EmailPasswordAuthPageState extends State<_EmailPasswordAuthPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  /// The sign-in form's spam protection (dartvel.forms).
  final DVFormSpamGuard _spam = DVFormSpamGuard(action: 'sign-in');

  @override
  void initState() {
    super.initState();
  // What was typed into the server-rendered form before the app painted.
    dvTakeOverServerField('Email', _email);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spam.start(context);
  }

  /// Whether the password was accepted and the account's second factor is
  /// being asked for.
  bool _awaitingCode = false;
  bool _busy = false;

  /// Fixed text chosen here. Nothing a server or provider said is shown.
  String? _error;

  /// Whether this sign-in cancelled a deletion the account was waiting out.
  bool _deletionCancelled = false;

  /// The password was right and the address is not confirmed yet.
  bool _unverified = false;
  bool _resent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _spam.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _unverified = false;
      _resent = false;
    });
    String? error;
    bool unverified = false;
    try {
      if (_awaitingCode) {
        await widget.auth.completeSecondFactor(code: _code.text.trim());
        _awaitingCode = false;
      } else {
        await _spam.submit<void>(() => widget.auth.signInWithEmailAndPassword(
              email: _email.text,
              password: _password.text,
            ));
        _savePassword();
      }
      _deletionCancelled =
          DVSessionClient.installed?.deletionCancelled ?? false;
      final String? from = widget.from;
      final GoRouter? router = DVNavigation._router;
      // Somewhere to go once signed in: where the gate was sending the
      // person, else home. Staying on the form after an accepted sign-in
      // looked as if nothing had happened. A sign-in that cancelled a
      // pending deletion with nowhere named stays to say so.
      if (!_awaitingCode &&
          router != null &&
          (from != null || !_deletionCancelled)) {
        DVNavigation.goOrLoad(router, DVPageMfa.safeReturn(from));
      }
    } on DVMfaRequired {
      // The password was right; the second factor is a separate question.
      _savePassword();
      _awaitingCode = true;
    } on DVEmailNotVerified {
      unverified = true;
    } on DVAccountDeleted catch (refusal) {
      error = refusal.message;
    } on AuthException catch (refusal) {
      error = refusal.failure == AuthFailure.invalidCredentials
          ? 'Wrong email or password'
          : 'Signing in failed. Check your details and try again.';
    } on DVVelocityRefusal catch (refusal) {
      error = refusal.message;
    } on DVSecondFactorRefused catch (refusal) {
      error = refusal.message;
    } on DVFormRefused catch (refusal) {
      error = refusal.message;
    } on Object {
      error = 'Signing in failed. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _unverified = unverified;
    });
  }

  Future<void> _resendLink() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? error;
    bool sent = false;
    try {
      await widget.auth.resendVerification(_email.text.trim());
      sent = true;
    } on DVVelocityRefusal {
      error = 'Too many attempts. Try again later.';
    } on Object {
      error = 'We could not send the link. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _resent = sent;
      _error = error;
    });
  }

  /// Tells the platform the sign-in form was submitted with a password the
  /// server accepted, which is when a browser or password manager offers to
  /// save it. Never before: a refused password offered for saving is saved
  /// by the reader who clicks yes without reading.
  void _savePassword() => TextInput.finishAutofillContext();

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    return _dvAutofillForm(
      DVAuthFrame(
        appearance: widget.auth.appearance,
        screen: _awaitingCode ? DVAuthScreen.secondFactor : DVAuthScreen.signIn,
        children: [
          _dvAccountHeading(widget.auth.appearance.titleFor(
            _awaitingCode ? DVAuthScreen.secondFactor : DVAuthScreen.signIn)),
          if (!_awaitingCode) ...[
              TextField(
                key: const ValueKey<String>('dv-auth-email'),
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                textInputAction: .next,
              autocorrect: false,
              autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                ],
              ),
              _DVPasswordField(
                fieldKey: const ValueKey<String>('dv-auth-password'),
                controller: _password,
                label: 'Password',
              errorText: error == null ? null : 'Password: $error',
              autofillHints: const [AutofillHints.password],
                textInputAction: .done,
                onSubmitted: (_) => unawaited(_submit()),
              ),
              // Under the field it belongs to, on every width: in a brand
              // panel it vanished on a phone.
              if (DVAuth._forgotPasswordTarget case final forgot?)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: DVNavLink(to: forgot, child: const Text('Forgot your password?')),
                ),
            ] else
              TextField(
                key: const ValueKey<String>('dv-auth-code'),
                controller: _code,
              decoration: InputDecoration(
                labelText: 'Authenticator code',
                errorText: error == null ? null : 'Code: $error',
                ),
                keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
                textInputAction: .done,
                onSubmitted: (_) => unawaited(_submit()),
              ),
            if (_unverified) ...<Widget>[
              _dvAccountKeyed(
                'dv-auth-unverified',
                Semantics(
                  liveRegion: true,
                  child: const DVText(
                      'Confirm your e-mail address first: open the link we sent you.'),
                ),
              ),
              if (_resent)
                _dvAccountKeyed(
                  'dv-auth-resend-sent',
                  Semantics(
                    liveRegion: true,
                    child: const DVText(
                        'If that address has an account that is not confirmed yet, a new link is on its way.'),
                  ),
                )
              else
                _dvAccountButton(
                  'dv-auth-resend',
                  'Send the link again',
                  () => unawaited(_resendLink()),
                  busy: _busy,
                ),
            ],
            if (_deletionCancelled)
            _dvAccountKeyed(
              'dv-auth-deletion-cancelled',
              const Text(
                'Your account is no longer being deleted: signing in cancelled it.',
              ),
              ),
          if (error != null)
            _dvAccountKeyed(
              'dv-auth-error',
              Semantics(liveRegion: true, child: DVText(error)),
            ),
          _dvAccountButton(
            'dv-auth-submit',
            _awaitingCode ? 'Continue' : 'Sign in',
            () => unawaited(_submit()),
            busy: _busy,
        ),
          if (!_awaitingCode)
            _dvAuthSwitch(context, signUp: true, from: widget.from),
        ],
      ),
    );
  }
}

class _SecondFactorPage extends StatefulWidget {
  const _SecondFactorPage({required this.auth, this.from});

  final DVAuth auth;
  final String? from;

  @override
  State<_SecondFactorPage> createState() => _SecondFactorPageState();
}

class _SecondFactorPageState extends State<_SecondFactorPage> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _recovery = TextEditingController();
  bool _useRecovery = false;
  bool _busy = false;

  /// Fixed text chosen here. Nothing the server said is shown.
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _recovery.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    bool done = false;
    try {
      if (_useRecovery) {
        await widget.auth.completeSecondFactor(recoveryCode: _recovery.text.trim());
      } else {
        await widget.auth.completeSecondFactor(code: _code.text.trim());
      }
      done = true;
    } on DVSecondFactorRefused catch (refusal) {
      error = refusal.message;
    } on DVVelocityRefusal catch (refusal) {
      error = refusal.message;
    } on DVSessionRequestFailed catch (failure) {
      error = failure.statusCode == 401
          ? 'Your session has ended. Sign in again.'
          : 'That did not work. Try again.';
    } on Object {
      error = 'That did not work. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (!done) return;
    final String? from = widget.from;
    if (from == null && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
      return;
    }
    final GoRouter? router = DVNavigation._router;
    final String target = DVPageMfa.safeReturn(from);
    if (router != null) {
      router.go(target);
    } else {
      unawaited(Navigator.of(context).maybePop(true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    return DVAuthFrame(appearance: widget.auth.appearance, screen: DVAuthScreen.secondFactor, children: [
      _dvAccountHeading('Verify your identity'),
      Text(_useRecovery ? 'Enter one of your recovery codes.'
          : 'Enter the code from your authenticator app.'),
      TextField(
        key: ValueKey<String>(_useRecovery ? 'dv-auth-recovery-code' : 'dv-auth-code'),
        controller: _useRecovery ? _recovery : _code,
        decoration: InputDecoration(labelText: _useRecovery ? 'Recovery code' : 'Code', errorText: error),
        autocorrect: false,
        keyboardType: _useRecovery ? TextInputType.text : TextInputType.number,
        autofillHints: _useRecovery ? null : const [AutofillHints.oneTimeCode],
        textInputAction: .done,
        onSubmitted: (_) => unawaited(_submit()),
      ),
      if (error != null) _dvAccountKeyed('dv-auth-error',
        Semantics(liveRegion: true, child: Text(error))),
      _dvAccountButton('dv-auth-submit', 'Continue',
        () => unawaited(_submit()), busy: _busy),
      _dvAccountKeyed('dv-auth-use-recovery', TextButton(
        onPressed: _busy ? null : () => setState(() {
          _useRecovery = !_useRecovery;
          _error = null;
        }),
        child: Text(_useRecovery ? 'Use an authenticator code instead'
            : 'Use a recovery code instead'),
      )),
    ]);
  }
}

/// A password field on an account page, with the eye every other password
/// field in Dartvel has.
///
/// These pages are Material [TextField]s rather than `DVText(...).input(...)`
/// because they are autofill-aware, and Material is where a browser and a
/// password manager get the hints they save against. That left them with no way
/// to check a mistyped character, which matters most for someone typing on a
/// keyboard and least able to reach for a mouse -- so the toggle is added here
/// rather than being something each page has to remember.
class _DVPasswordField extends StatefulWidget {
  const _DVPasswordField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.autofillHints,
    this.textInputAction = .next,
    this.onSubmitted,
    this.errorText,
  });

  /// On the [TextField] itself rather than on this widget, because it is the
  /// field these pages have always been found by, and a key on both widgets
  /// makes every finder for it match two.
  final Key fieldKey;

  final TextEditingController controller;
  final String label;
  final List<String> autofillHints;

  /// What the keyboard's action key does in this field. `.done` on the last
  /// field of a form, so Enter submits it rather than inserting a newline.
  final TextInputAction textInputAction;

  final ValueChanged<String>? onSubmitted;
  final String? errorText;

  @override
  State<_DVPasswordField> createState() => _DVPasswordFieldState();
}

class _DVPasswordFieldState extends State<_DVPasswordField> {
  @override
  Widget build(BuildContext context) => DVPasswordRevealBuilder(
        label: widget.label,
        controller: widget.controller,
        builder: (BuildContext context, bool obscured, Widget eye) =>
            _field(obscured, eye),
      );

  Widget _field(bool obscured, Widget eye) {
    return TextField(
      key: widget.fieldKey,
      controller: widget.controller,
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: widget.errorText,
        suffixIcon: eye,
      ),
      obscureText: obscured,
      keyboardType: TextInputType.visiblePassword,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
    );
  }
}

/// One form, as a browser or password manager sees it: the fields inside are
/// filled and saved together, which is what lets a manager recognise a
/// username beside a password at all.
///
/// Leaving the page cancels rather than commits. A form given up on, or one
/// the server refused, is not a password to offer for saving; a page commits
/// with [TextInput.finishAutofillContext] once the server has accepted it.
Widget _dvAutofillForm(Widget child) => AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: child,
    );

/// The account pages' shared frame: a column of at most 440 logical pixels,
/// scrolled when it is taller than the window, so no page overflows at any
/// window size.
/// What names an account page: its one level 1 heading, which a screen reader
/// announces and `dartvel build web` refuses a page without.
Widget _dvAccountHeading(String text) => Builder(
  builder: (context) => Semantics(
    header: true,
    headingLevel: 1,
    child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
  ),
);

Widget _dvAccountFrame(List<Widget> children) =>
    DVAuthFrame(appearance: DV.Auth.appearance, children: children);

/// A button in the account pages: text on dark, keyed for tests.
Widget _dvAccountButton(String key, String label, VoidCallback onPressed,
    {bool busy = false}) =>
    KeyedSubtree(
      key: ValueKey<String>(key),
      child: FilledButton(onPressed: busy ? null : onPressed,
        child: busy ? Semantics(label: 'Please wait', liveRegion: true,
          child: const SizedBox.square(dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2))) : Text(label)),
    );

Widget _dvAccountKeyed(String key, Widget child) =>
    KeyedSubtree(key: ValueKey<String>(key),
      child: key.contains('error') && child is! Semantics
          ? Semantics(liveRegion: true, child: child) : child);

Widget _dvAuthSwitch(BuildContext context, {required bool signUp, String? from}) {
  final label = signUp ? 'Create an account' : 'Already have an account? Sign in';
  final target = signUp ? DVAuth._signUpTarget : DVAuth._signInTarget;
  if (target == null && DVAuth._pageRoutesConfigured) return const SizedBox.shrink();
  if (target != null) {
    return DVNavLink(to: from == null ? target : target.withQuery({'from': DVPageMfa.safeReturn(from)}),
      child: Text(label));
  }
  return TextButton(onPressed: () {
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(
      body: SafeArea(child: signUp ? DV.Auth.SignUpPage(from: from)
          : DV.Auth.SignInWithEmailAndPasswordPage(from: from)),
    ))));
  }, child: Text(label));
}

/// Fixed text for a refused code or password. Nothing a server said is shown.
String _dvAccountRefusal(Object error, {required String fallback}) {
  if (error is DVSecondFactorRefused) return error.message;
  if (error is DVVelocityRefusal) return 'Too many attempts. Try again later.';
  if (error is AuthException &&
      error.failure == AuthFailure.invalidCredentials) {
    return 'That password is not right.';
  }
  if (error is DVSessionRequestFailed && error.statusCode == 401) {
    return 'Your session has ended. Sign in again.';
  }
  return fallback;
}

String _dvAccountTime(DateTime at) {
  final DateTime utc = at.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
      '${two(utc.hour)}:${two(utc.minute)} UTC';
}

// --- SecurityPage -------------------------------------------------------------

class _SecurityPage extends StatefulWidget {
  const _SecurityPage({required this.auth});

  final DVAuth auth;

  @override
  State<_SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<_SecurityPage> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _removeCode = TextEditingController();
  final TextEditingController _stepUpCode = TextEditingController();
  final TextEditingController _currentPassword = TextEditingController();
  final TextEditingController _newPassword = TextEditingController();
  final TextEditingController _passwordCode = TextEditingController();

  /// Fixed text chosen here about the password change, apart from the
  /// authenticator's, so neither hides the other.
  String? _passwordError;
  String? _passwordDone;

  DVSecondFactorStatus? _status;
  DVTotpEnrollment? _enrollment;

  /// The only copy of a new set of codes, cleared when the person says they
  /// saved them. Never read back from anywhere.
  List<String>? _codes;
  bool _needsStepUp = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _code.dispose();
    _removeCode.dispose();
    _stepUpCode.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _passwordCode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final DVSecondFactorStatus status = await widget.auth.secondFactors();
      if (mounted) setState(() => _status = status);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = _dvAccountRefusal(error,
            fallback: 'Your security settings could not be loaded.'));
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on DVMfaRequired {
      _needsStepUp = true;
      _error = 'Enter a code from your authenticator app to continue.';
    } on Object catch (error) {
      _error = _dvAccountRefusal(error, fallback: 'That did not work. Try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _enroll() => _run(() async {
        _enrollment = await widget.auth.enrollTotp();
      });

  Future<void> _confirm() => _run(() async {
        await widget.auth.confirmTotp(_code.text.trim());
        _enrollment = null;
        _code.clear();
      });

  Future<void> _generate() => _run(() async {
        final DVRecoveryCodes codes = await widget.auth.regenerateRecoveryCodes();
        _codes = codes.codes;
        _needsStepUp = false;
      });

  Future<void> _stepUp() => _run(() async {
        await widget.auth.completeSecondFactor(code: _stepUpCode.text.trim());
        _stepUpCode.clear();
        _needsStepUp = false;
        final DVRecoveryCodes codes = await widget.auth.regenerateRecoveryCodes();
        _codes = codes.codes;
      });

  Future<void> _remove() async {
    final String presented = _removeCode.text.trim();
    if (presented.isEmpty) {
      setState(() => _error =
          'Enter a code from your authenticator app or a recovery code.');
      return;
    }
    await _run(() async {
      final bool isCode = RegExp(r'^\d{6,8}$').hasMatch(presented);
      await widget.auth.removeSecondFactor(
        code: isCode ? presented : null,
        recoveryCode: isCode ? null : presented,
      );
      _removeCode.clear();
      _codes = null;
    });
  }

  Future<void> _changePassword() async {
    if (_busy) return;
    final String current = _currentPassword.text;
    final String next = _newPassword.text;
    if (current.isEmpty || next.isEmpty) {
      setState(() {
        _passwordDone = null;
        _passwordError = 'Enter your current password and a new one.';
      });
      return;
    }
    final String presented = _passwordCode.text.trim();
    final bool isCode = RegExp(r'^\d{6,8}$').hasMatch(presented);
    setState(() {
      _busy = true;
      _passwordError = null;
      _passwordDone = null;
    });
    String? error;
    String? done;
    try {
      final int revoked = await widget.auth.changePassword(
        currentPassword: current,
        newPassword: next,
        code: presented.isNotEmpty && isCode ? presented : null,
        recoveryCode: presented.isNotEmpty && !isCode ? presented : null,
      );
      // Nothing typed here outlives its use.
      _currentPassword.clear();
      _newPassword.clear();
      _passwordCode.clear();
      done = switch (revoked) {
        0 => 'Your password was changed.',
        1 => 'Your password was changed, and 1 other device was signed out.',
        _ => 'Your password was changed, and $revoked other devices were signed out.',
      };
    } on DVMfaRequired {
      error = 'Enter a code from your authenticator app to change your password.';
    } on DVBreachedPasswordRefusal catch (refusal) {
      error = refusal.message;
    } on AuthException catch (refusal) {
      error = refusal.failure == AuthFailure.weakPassword
          ? 'That new password is too weak. Choose a longer one.'
          : _dvAccountRefusal(refusal,
              fallback: 'Your password was not changed. Try again.');
    } on Object catch (failure) {
      error = _dvAccountRefusal(failure,
          fallback: 'Your password was not changed. Check both passwords and try again.');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _passwordError = error;
      _passwordDone = done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final DVSecondFactorStatus? status = _status;
    final DVTotpEnrollment? enrollment = _enrollment;
    final List<String>? codes = _codes;
    final String? error = _error;
    return _dvAccountFrame(<Widget>[
      _dvAccountHeading('Security'),
      const DVText('Authenticator app'),
      if (status == null && error == null) const DVText('Loading...'),
      if (status != null)
        status.totp
            ? _dvAccountKeyed('dv-security-totp-on', const DVText('On'))
            : _dvAccountKeyed('dv-security-totp-off', const DVText('Off')),
      if (status != null && !status.totp && enrollment == null)
        _dvAccountButton('dv-security-enroll', 'Set up an authenticator app',
            () => unawaited(_enroll()), busy: _busy),
      if (enrollment != null) ...<Widget>[
        const DVText(
            'Scan this code with your authenticator app, or enter the key by hand.'),
        Center(child: DVQrImage(data: enrollment.uri.toString(), size: 220)),
        DVText(enrollment.secret),
        TextField(
          key: const ValueKey<String>('dv-security-code'),
          controller: _code,
          decoration: const InputDecoration(labelText: 'Code from the app'),
          keyboardType: TextInputType.number,
          autofillHints: const <String>[AutofillHints.oneTimeCode],
        ),
        _dvAccountButton('dv-security-confirm', 'Turn on', () => unawaited(_confirm()), busy: _busy),
      ],
      if (status != null && status.totp) ...<Widget>[
        const DVText('Recovery codes'),
        _dvAccountKeyed('dv-security-recovery-remaining',
            DVText('Unused recovery codes: ${status.recoveryCodes}')),
        if (codes == null)
          _dvAccountButton('dv-security-recovery-generate',
              'Generate new recovery codes', () => unawaited(_generate()), busy: _busy),
        if (_needsStepUp) ...<Widget>[
          TextField(
            key: const ValueKey<String>('dv-security-stepup-code'),
            controller: _stepUpCode,
            decoration: const InputDecoration(labelText: 'Code from the app'),
            keyboardType: TextInputType.number,
          ),
          _dvAccountButton(
              'dv-security-stepup', 'Continue', () => unawaited(_stepUp()), busy: _busy),
        ],
        if (codes != null) ...<Widget>[
          const DVText(
              'Save these codes somewhere safe. Each works once, and they will '
              'not be shown again. Generating new ones replaces them.'),
          for (final String code in codes) DVText(code),
          _dvAccountButton('dv-security-recovery-copy', 'Copy', () {
            // Through the platform binding, as every clipboard use is. A copy
            // that failed says so, rather than leaving the person believing
            // the codes are somewhere they are not.
            unawaited(const DVClipboard().copy(codes.join('\n')).then<void>(
              (_) {},
              onError: (Object _) {
                if (mounted) {
                  setState(() => _error =
                      'The codes could not be copied. Write them down instead.');
                }
              },
            ));
          }, busy: _busy),
          _dvAccountButton('dv-security-recovery-done', 'I have saved them', () {
            setState(() => _codes = null);
            unawaited(_load());
          }, busy: _busy),
        ],
        const DVText('Remove the authenticator app'),
        TextField(
          key: const ValueKey<String>('dv-security-remove-code'),
          controller: _removeCode,
          decoration:
              const InputDecoration(labelText: 'Code from the app or a recovery code'),
          autocorrect: false,
        ),
        _dvAccountButton(
            'dv-security-remove', 'Remove', () => unawaited(_remove()), busy: _busy),
      ],
      const DVText('Password'),
      _DVPasswordField(
        fieldKey: const ValueKey<String>('dv-security-password-current'),
        controller: _currentPassword,
        label: 'Current password',
        autofillHints: const <String>[AutofillHints.password],
      ),
      _DVPasswordField(
        fieldKey: const ValueKey<String>('dv-security-password-new'),
        controller: _newPassword,
        label: 'New password',
        autofillHints: const <String>[AutofillHints.newPassword],
        // The last field of the password form, unless a second factor is on --
        // in which case the code below it is the last, and it submits.
        textInputAction: (status?.totp ?? false) ? .next : .done,
        onSubmitted: (status?.totp ?? false)
            ? null
            : (_) => unawaited(_changePassword()),
      ),
      if (status != null && status.totp)
        TextField(
          key: const ValueKey<String>('dv-security-password-code'),
          controller: _passwordCode,
          decoration: const InputDecoration(
              labelText: 'Code from the app or a recovery code'),
          autocorrect: false,
          autofillHints: const <String>[AutofillHints.oneTimeCode],
          // With a second factor in the way this is the last field of the
          // password form, so Enter is the button.
          textInputAction: .done,
          onSubmitted: (_) => unawaited(_changePassword()),
        ),
      const DVText('Changing your password signs out every other device.'),
      _dvAccountButton('dv-security-password-submit', 'Change password',
          () => unawaited(_changePassword()), busy: _busy),
      if (_passwordDone != null)
        _dvAccountKeyed('dv-security-password-done', DVText(_passwordDone!)),
      if (_passwordError != null)
        _dvAccountKeyed('dv-security-password-error', DVText(_passwordError!)),
      if (error != null) _dvAccountKeyed('dv-security-error', DVText(error)),
    ]);
  }
}

// --- SessionsPage -------------------------------------------------------------

class _SessionsPage extends StatefulWidget {
  const _SessionsPage({required this.auth});

  final DVAuth auth;

  @override
  State<_SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<_SessionsPage> {
  List<DVSession>? _sessions;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final List<DVSession> sessions = await widget.auth.sessions();
      if (mounted) setState(() => _sessions = sessions);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = _dvAccountRefusal(error,
            fallback: 'Your devices could not be loaded.'));
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      _error = _dvAccountRefusal(error, fallback: 'That did not work. Try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final List<DVSession>? sessions = _sessions;
    final String? error = _error;
    return _dvAccountFrame(<Widget>[
      _dvAccountHeading('Devices'),
      const DVText('Where you are signed in'),
      if (sessions == null && error == null) const DVText('Loading...'),
      if (sessions != null)
        for (final DVSession session in sessions)
          DVBox.list(<Widget>[
            DVText(session.device ?? 'Unknown device'),
            DVText('Last active ${_dvAccountTime(session.lastSeenAt)}'),
            if (session.isCurrent)
              _dvAccountKeyed(
                  'dv-sessions-current-${session.id}', const DVText('This device'))
            else
              _dvAccountButton('dv-sessions-revoke-${session.id}', 'Sign out',
                  () => unawaited(_run(() => widget.auth.revoke(session.id))), busy: _busy),
          ]),
      if (sessions != null && sessions.length > 1)
        _dvAccountButton('dv-sessions-revoke-others', 'Sign out everywhere else',
            () => unawaited(_run(() async {
                  await widget.auth.revokeOthers();
                })), busy: _busy),
      if (error != null) _dvAccountKeyed('dv-sessions-error', DVText(error)),
    ]);
  }
}

// --- SignUpPage ---------------------------------------------------------------

class _SignUpPage extends StatefulWidget {
  const _SignUpPage({required this.auth, this.from});

  final String? from;

  final DVAuth auth;

  @override
  State<_SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<_SignUpPage> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  @override
  void initState() {
    super.initState();
  // What was typed into the server-rendered form before the app painted.
    dvTakeOverServerField('Name (optional)', _name);
    dvTakeOverServerField('Email', _email);
  }

  /// The sign-up form's spam protection (dartvel.forms).
  final DVFormSpamGuard _spam = DVFormSpamGuard(action: 'sign-up');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spam.start(context);
  }
  bool _busy = false;
  bool _done = false;
  /// The server made the account and is holding it until the address is
  /// confirmed: nobody is signed in.
  bool _checkMail = false;
  String? _error;

  /// One text for an address that has an account and for every failure that
  /// is not about what was typed, so the page is not a way to find out
  /// which addresses have accounts.
  static const String _unavailable =
      'We could not create an account with those details. If you already '
      'have one, sign in instead.';

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _spam.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    // Nothing to send yet: say so here rather than ask the server to refuse
    // it. A refused request also took a detour through code that threw.
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'An e-mail address and a password are required.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final String name = _name.text.trim();
      await _spam.submit<void>(() => widget.auth.signUp(
            email: _email.text.trim(),
            password: _password.text,
            metadata: <String, Object?>{if (name.isNotEmpty) 'name': name},
          ));
      // Accepted: now the new password is worth offering to save.
      TextInput.finishAutofillContext();
      _done = true;
      final router = DVNavigation._router;
      if (router != null) {
        DVNavigation.goOrLoad(router, DVPageMfa.safeReturn(widget.from));
      }
    } on AuthException catch (refusal) {
      error = switch (refusal.failure) {
        AuthFailure.weakPassword => 'That password is too weak.',
        AuthFailure.invalidEmail => 'That e-mail address is not valid.',
        _ => _unavailable,
      };
    } on DVEmailVerificationRequired {
      TextInput.finishAutofillContext();
      _checkMail = true;
    } on DVBreachedPasswordRefusal {
      error = 'That password has appeared in a data breach. Choose another.';
    } on DVVelocityRefusal {
      error = 'Too many attempts. Try again later.';
    } on DVFormRefused catch (refusal) {
      // The spam check: nothing about what was typed, so on no field.
      error = refusal.message;
    } on Object {
      error = _unavailable;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    if (_checkMail) {
      return _dvAccountFrame(<Widget>[
        _dvAccountHeading(widget.auth.appearance.titleFor(DVAuthScreen.signUp)),
        _dvAccountKeyed(
          'dv-signup-check-mail',
          Semantics(
            liveRegion: true,
            child: const DVText(
                'Check your e-mail: we sent a link to confirm your address. Then sign in.'),
          ),
        ),
        _dvAuthSwitch(context, signUp: false, from: widget.from),
      ]);
    }
    if (_done) {
      return _dvAccountFrame(<Widget>[
        _dvAccountKeyed(
          'dv-signup-done',
          const DVText('Your account is ready.'),
        ),
      ]);
    }
    return _dvAutofillForm(
      DVAuthFrame(
        appearance: widget.auth.appearance,
        screen: DVAuthScreen.signUp,
        children: <Widget>[
      _dvAccountHeading(widget.auth.appearance.titleFor(DVAuthScreen.signUp)),
      TextField(
        key: const ValueKey<String>('dv-signup-name'),
        controller: _name,
        decoration: const InputDecoration(labelText: 'Name (optional)'),
            textInputAction: .next,
            textCapitalization: .words,
        autofillHints: const <String>[AutofillHints.name],
      ),
      TextField(
        key: const ValueKey<String>('dv-signup-email'),
        controller: _email,
        decoration: InputDecoration(labelText: 'Email',
          errorText: error?.contains('e-mail') == true ? 'Email: $error' : null),
        autocorrect: false,
        keyboardType: TextInputType.emailAddress,
        textInputAction: .next,
        autofillHints: const <String>[
          AutofillHints.username,
          AutofillHints.email,
        ],
      ),
      _DVPasswordField(
        fieldKey: const ValueKey<String>('dv-signup-password'),
        controller: _password,
        label: 'Password',
        errorText: error == null || error.contains('e-mail') || error == const DVFormRefused().message
            ? null
            : 'Password: $error',
        autofillHints: const <String>[AutofillHints.newPassword],
        textInputAction: .done,
        onSubmitted: (_) => unawaited(_submit()),
      ),
          if (error != null)
            _dvAccountKeyed(
              'dv-signup-error',
              Semantics(liveRegion: true, child: DVText(error)),
            ),
          // The captcha, where the project names one; nothing otherwise.
          _spam.challenge(),
          _dvAccountButton(
            'dv-signup-submit',
            'Create account',
            () => unawaited(_submit()),
            busy: _busy,
          ),
          _dvAuthSwitch(context, signUp: false, from: widget.from),
        ],
      ),
    );
  }
}

// --- VerifyEmailPage ----------------------------------------------------------

class _VerifyEmailPage extends StatefulWidget {
  const _VerifyEmailPage({required this.auth, required this.query});

  final DVAuth auth;
  final String query;

  @override
  State<_VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<_VerifyEmailPage> {
  final TextEditingController _email = TextEditingController();
  bool _busy = false;
  bool _done = false;
  bool _refused = false;
  bool _sent = false;

  /// Fixed text chosen here. Nothing a server said is shown.
  String? _resendError;

  bool get _hasLink => widget.query.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    // What was typed into the server-rendered form before the app painted.
    dvTakeOverServerField('Email', _email);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    bool done = false;
    bool refused = false;
    try {
      await widget.auth.confirmEmail(widget.query);
      done = true;
    } on Object {
      // Every failure reads as a link that did not work: a page that told
      // "expired" from "forged" from "used" would be an oracle.
      refused = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = done;
      _refused = refused;
    });
  }

  Future<void> _resend() async {
    if (_busy) return;
    final String email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _resendError = 'Enter the e-mail address you signed up with.');
      return;
    }
    setState(() {
      _busy = true;
      _resendError = null;
      _sent = false;
    });
    String? error;
    bool sent = false;
    try {
      await widget.auth.resendVerification(email);
      sent = true;
    } on DVVelocityRefusal {
      error = 'Too many attempts. Try again later.';
    } on AuthException catch (refusal) {
      error = refusal.failure == AuthFailure.invalidEmail
          ? 'That e-mail address is not valid.'
          : 'We could not send the link. Try again.';
    } on Object {
      error = 'We could not send the link. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sent = sent;
      _resendError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool offerResend = !_done && (_refused || !_hasLink);
    final String? resendError = _resendError;
    return _dvAutofillForm(
      _dvAccountFrame(<Widget>[
        _dvAccountHeading('Confirm your e-mail address'),
        if (_done) ...<Widget>[
          _dvAccountKeyed(
            'dv-verify-done',
            Semantics(liveRegion: true, child: const DVText('Your e-mail address is confirmed.')),
          ),
          if (DVAuth._signInTarget case final DVRouteTarget signIn)
            DVNavLink(to: signIn, child: const Text('Continue to sign in')),
        ] else if (_hasLink && !_refused) ...<Widget>[
          const DVText('Press the button to confirm this address for your account.'),
          _dvAccountButton(
            'dv-verify-confirm',
            'Confirm e-mail address',
            () => unawaited(_confirm()),
            busy: _busy,
          ),
        ],
        if (_refused)
          _dvAccountKeyed(
            'dv-verify-error',
            const DVText('This link is not valid, has expired or was already used. '
                'Enter your address to get a new one.'),
          ),
        if (offerResend) ...<Widget>[
          if (!_refused)
            const DVText('Enter the address you signed up with and we will send a link to confirm it.'),
          TextField(
            key: const ValueKey<String>('dv-verify-email'),
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.username, AutofillHints.email],
            onSubmitted: (_) => unawaited(_resend()),
          ),
          _dvAccountButton(
            'dv-verify-resend',
            'Send a new link',
            () => unawaited(_resend()),
            busy: _busy,
          ),
          if (resendError != null)
            _dvAccountKeyed('dv-verify-resend-error', DVText(resendError)),
          if (_sent)
            _dvAccountKeyed(
              'dv-verify-sent',
              Semantics(
                liveRegion: true,
                child: const DVText('If that address has an account that is not confirmed yet, '
                    'a new link is on its way.'),
              ),
            ),
        ],
      ]),
    );
  }
}

// --- ForgotPasswordPage and ResetPasswordPage ---------------------------------

class _ForgotPasswordPage extends StatefulWidget {
  const _ForgotPasswordPage({required this.auth});

  final DVAuth auth;

  @override
  State<_ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<_ForgotPasswordPage> {
  final TextEditingController _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;

  /// Fixed text chosen here. Nothing a server said is shown.
  String? _error;

  @override
  void initState() {
    super.initState();
    // What was typed into the server-rendered form before the app painted.
    dvTakeOverServerField('Email', _email);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter the e-mail address you signed up with.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _sent = false;
    });
    String? error;
    bool sent = false;
    try {
      await widget.auth.forgotPassword(email);
      sent = true;
    } on DVVelocityRefusal {
      error = 'Too many attempts. Try again later.';
    } on AuthException catch (refusal) {
      error = refusal.failure == AuthFailure.invalidEmail
          ? 'That e-mail address is not valid.'
          : 'We could not send the link. Try again.';
    } on Object {
      error = 'We could not send the link. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sent = sent;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    return _dvAutofillForm(
      _dvAccountFrame(<Widget>[
        _dvAccountHeading('Forgot your password?'),
        const DVText('Enter the address you signed up with and we will send a link to choose a new password.'),
        TextField(
          key: const ValueKey<String>('dv-forgot-email'),
          controller: _email,
          decoration: const InputDecoration(labelText: 'Email'),
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const <String>[AutofillHints.username, AutofillHints.email],
          onSubmitted: (_) => unawaited(_submit()),
        ),
        _dvAccountButton(
          'dv-forgot-submit',
          'Send reset link',
          () => unawaited(_submit()),
          busy: _busy,
        ),
        if (error != null) _dvAccountKeyed('dv-forgot-error', DVText(error)),
        if (_sent)
          _dvAccountKeyed(
            'dv-forgot-sent',
            Semantics(
              liveRegion: true,
              child: const DVText(
                  'If that address has an account, a link to choose a new password is on its way.'),
            ),
          ),
        _dvAuthSwitch(context, signUp: false),
      ]),
    );
  }
}

class _ResetPasswordPage extends StatefulWidget {
  const _ResetPasswordPage({required this.auth, required this.query});

  final DVAuth auth;
  final String query;

  @override
  State<_ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<_ResetPasswordPage> {
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  bool _done = false;
  bool _invalid = false;

  /// Fixed text chosen here. Nothing a server said is shown.
  String? _error;

  bool get _hasLink => widget.query.trim().isNotEmpty;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_password.text.isEmpty) {
      setState(() => _error = 'Choose a new password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    bool done = false;
    bool invalid = false;
    try {
      await widget.auth.resetPassword(query: widget.query, password: _password.text);
      done = true;
    } on DVInvalidLink {
      // Every way a link fails reads the same.
      invalid = true;
    } on AuthException catch (refusal) {
      error = refusal.failure == AuthFailure.weakPassword
          ? 'That password is too weak.'
          : 'We could not set that password. Choose another.';
    } on DVBreachedPasswordRefusal {
      error = 'That password has appeared in a data breach. Choose another.';
    } on DVVelocityRefusal {
      error = 'Too many attempts. Try again later.';
    } on Object {
      error = 'We could not set that password. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = done;
      _invalid = invalid;
      _error = error;
    });
  }

  Widget _newLink() {
    final DVRouteTarget? forgot = DVAuth._forgotPasswordTarget;
    return KeyedSubtree(
      key: const ValueKey<String>('dv-reset-new-link'),
      child: forgot == null
          ? const DVText('Ask for a new link from the sign-in page.')
          : DVNavLink(to: forgot, child: const Text('Send me a new link')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    return _dvAutofillForm(
      _dvAccountFrame(<Widget>[
        _dvAccountHeading('Choose a new password'),
        if (_done) ...<Widget>[
          _dvAccountKeyed(
            'dv-reset-done',
            Semantics(liveRegion: true, child: const DVText('Your password is changed. Sign in with it.')),
          ),
          if (DVAuth._signInTarget case final DVRouteTarget signIn)
            DVNavLink(to: signIn, child: const Text('Continue to sign in')),
        ] else if (!_hasLink || _invalid) ...<Widget>[
          _dvAccountKeyed(
            'dv-reset-invalid',
            DVText(_hasLink
                ? 'This link is not valid, has expired or was already used.'
                : 'This page needs the link from your e-mail.'),
          ),
          _newLink(),
        ] else ...<Widget>[
          const DVText('Choose a password you do not use anywhere else.'),
          _DVPasswordField(
            fieldKey: const ValueKey<String>('dv-reset-password'),
            controller: _password,
            label: 'New password',
            autofillHints: const <String>[AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => unawaited(_submit()),
          ),
          _dvAccountButton(
            'dv-reset-submit',
            'Set new password',
            () => unawaited(_submit()),
            busy: _busy,
          ),
          if (error != null) _dvAccountKeyed('dv-reset-error', DVText(error)),
        ],
      ]),
    );
  }
}

// --- ProfilePage --------------------------------------------------------------

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({required this.auth});

  final DVAuth auth;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  final TextEditingController _newEmail = TextEditingController();
  final TextEditingController _code = TextEditingController();
  DVAccount? _account;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _newEmail.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final DVAccount account = await widget.auth.account();
      if (mounted) setState(() => _account = account);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = _dvAccountRefusal(error,
            fallback: 'Your profile could not be loaded.'));
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (refusal) {
      _error = switch (refusal.failure) {
        AuthFailure.invalidEmail => 'That e-mail address is not valid.',
        AuthFailure.accountExists =>
          'That address cannot be used for this account.',
        _ => 'That did not work. Try again.',
      };
    } on Object catch (error) {
      _error = _dvAccountRefusal(error, fallback: 'That did not work. Try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final DVAccount? account = _account;
    final String? error = _error;
    final String? pending = account?.pendingEmail;
    return _dvAccountFrame(<Widget>[
      _dvAccountHeading('Profile'),
      if (account == null && error == null) const DVText('Loading...'),
      if (account != null) ...<Widget>[
        if (account.name != null) DVText(account.name!),
        const DVText('Email'),
        _dvAccountKeyed('dv-profile-email', DVText(account.email ?? '')),
        if (account.emailVerified == false && account.email != null) ...<Widget>[
          _dvAccountKeyed(
            'dv-profile-unverified',
            const DVText('This address is not confirmed yet. Open the link we sent you.'),
          ),
          _dvAccountButton(
            'dv-profile-resend',
            'Send the link again',
            () => unawaited(_run(() => widget.auth.resendVerification(account.email!))),
            busy: _busy,
          ),
        ],
        if (pending != null) ...<Widget>[
          _dvAccountKeyed(
            'dv-profile-pending',
            DVText('We sent a code to $pending. Your address changes once you '
                'enter it.'),
          ),
          TextField(
          key: const ValueKey<String>('dv-profile-email-code'),
          controller: _code,
          decoration: const InputDecoration(labelText: 'Code from the e-mail'),
          keyboardType: TextInputType.number,
          autofillHints: dvOneTimeCodeHints(DVNotificationChannel.email),
          textInputAction: .done,
          onSubmitted: (_) => unawaited(_run(() async {
                await widget.auth.confirmEmailChange(_code.text.trim());
                _code.clear();
              })),
        ),
          _dvAccountButton('dv-profile-verify-email', 'Confirm new address',
              () => unawaited(_run(() async {
                    await widget.auth.confirmEmailChange(_code.text.trim());
                    _code.clear();
                  })), busy: _busy),
        ],
        TextField(
          key: const ValueKey<String>('dv-profile-new-email'),
          controller: _newEmail,
          decoration: const InputDecoration(labelText: 'New email'),
          keyboardType: TextInputType.emailAddress,
          // The last field of the page, so Enter asks for the change instead of
          // leaving the keyboard user to find the button behind the field.
          textInputAction: .done,
          onSubmitted: (_) => unawaited(_run(() async {
                await widget.auth.requestEmailChange(_newEmail.text.trim());
                _newEmail.clear();
              })),
        ),
        _dvAccountButton('dv-profile-change-email', 'Change email',
            () => unawaited(_run(() async {
                  await widget.auth.requestEmailChange(_newEmail.text.trim());
                  _newEmail.clear();
                })), busy: _busy),
      ],
      if (error != null) _dvAccountKeyed('dv-profile-error', DVText(error)),
    ]);
  }
}

// --- DeletePage ---------------------------------------------------------------

class _DeletePage extends StatefulWidget {
  const _DeletePage({required this.auth});

  final DVAuth auth;

  @override
  State<_DeletePage> createState() => _DeletePageState();
}

class _DeletePageState extends State<_DeletePage> {
  /// What the person types to say they mean it.
  static const String _phrase = 'DELETE';

  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _hasFactor = false;
  bool _busy = false;
  bool _done = false;

  /// When a deletion waiting out the grace period erases the account.
  DateTime? _erasesAt;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _confirm.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final DVSecondFactorStatus status = await widget.auth.secondFactors();
      if (mounted) setState(() => _hasFactor = status.totp);
    } on Object {
      // Without an answer the server still asks for the factor if it wants
      // one; the page shows the field when it does.
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String password = _password.text;
    final String code = _code.text.trim();
    String? refusal;
    if (_confirm.text.trim() != _phrase) {
      refusal = 'Type $_phrase to confirm.';
    } else if (password.isEmpty) {
      refusal = 'Enter your password.';
    } else if (_hasFactor && code.isEmpty) {
      refusal = 'Enter a code from your authenticator app or a recovery code.';
    }
    if (refusal != null) {
      setState(() => _error = refusal);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final bool isCode = RegExp(r'^\d{6,8}$').hasMatch(code);
      _erasesAt = await widget.auth.deleteAccount(
        password: password,
        confirmed: true,
        code: code.isEmpty || !isCode ? null : code,
        recoveryCode: code.isEmpty || isCode ? null : code,
      );
      _done = true;
    } on DVMfaRequired {
      _hasFactor = true;
      error = 'Enter a code from your authenticator app or a recovery code.';
    } on Object catch (failure) {
      error = _dvAccountRefusal(failure,
          fallback: 'Your account could not be deleted. Try again.');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final String? error = _error;
    if (_done) {
      final DateTime? erasesAt = _erasesAt;
      if (erasesAt != null) {
        return _dvAccountFrame(<Widget>[
          _dvAccountKeyed(
            'dv-delete-scheduled',
            DVText('Your account will be deleted on ${_dvAccountTime(erasesAt)}, '
                'with the data held about you, and you have been signed out '
                'everywhere. Sign in before then to keep it.'),
          ),
        ]);
      }
      return _dvAccountFrame(<Widget>[
        _dvAccountKeyed(
            'dv-delete-done', const DVText('Your account has been deleted.')),
      ]);
    }
    return _dvAccountFrame(<Widget>[
      _dvAccountHeading('Delete your account'),
      const DVText(
          'This deletes your account and the data held about you, and signs '
          'you out everywhere. It cannot be undone.'),
      TextField(
        key: const ValueKey<String>('dv-delete-confirm-text'),
        controller: _confirm,
        decoration: const InputDecoration(labelText: 'Type $_phrase to confirm'),
        autocorrect: false,
        textInputAction: .next,
      ),
      _DVPasswordField(
        fieldKey: const ValueKey<String>('dv-delete-password'),
        controller: _password,
        label: 'Password',
        autofillHints: const <String>[AutofillHints.password],
        // The code below is the last field when there is one, so Enter there.
        textInputAction: _hasFactor ? .next : .done,
        onSubmitted: _hasFactor ? null : (_) => unawaited(_submit()),
      ),
      if (_hasFactor)
        TextField(
          key: const ValueKey<String>('dv-delete-code'),
          controller: _code,
          decoration:
              const InputDecoration(labelText: 'Code from the app or a recovery code'),
          autocorrect: false,
          textInputAction: .done,
          onSubmitted: (_) => unawaited(_submit()),
        ),
      if (error != null) _dvAccountKeyed('dv-delete-error', DVText(error)),
      _dvAccountButton('dv-delete-submit', _busy ? 'Deleting...' : 'Delete my account',
          () => unawaited(_submit()), busy: _busy),
    ]);
  }
}

class _ProviderAuthPage extends StatelessWidget {
  final DVAuth auth;
  final String provider;

  const _ProviderAuthPage({required this.auth, required this.provider});

  @override
  Widget build(BuildContext context) => Center(
        child: DVText('Continue with $provider').modifier(
          const DVModifier()
              .padding(12)
              .rounded(8)
              .backgroundColor(const Color(0xFF111827))
              .color(Colors.white)
              .onPressed(() {
            unawaited(auth.signInWithProvider(provider));
          }),
        ),
      );
}

/// `DV.Theme`: whether the application is drawn light, dark, or as the
/// device says.
class DVTheme {
  const DVTheme();

  /// The chosen mode; [ThemeMode.system] until [setMode] says otherwise.
  ThemeMode get mode => dvThemeMode;

  /// Draws the running application in [mode] from the next frame.
  ///
  /// The root is not rebuilt: the route, the page and its state stay, and
  /// the theme changes with the `MaterialApp`'s own animation. The choice
  /// lasts for the run; an application that keeps it across launches saves
  /// it and calls this again from a `@DVBoot` function.
  void setMode(ThemeMode mode) => dvSetThemeMode(mode);

  /// The mode, rebuilding the widget [context] belongs to when it changes:
  /// a settings control showing the current choice.
  ///
  /// One listener per element, however often it rebuilds; it goes with the
  /// first change after the element is unmounted.
  ThemeMode watch(BuildContext context) {
    final Element element = context as Element;
    if (_watchers[element] == null) {
      late final VoidCallback listener;
      listener = () {
        if (element.mounted) {
          element.markNeedsBuild();
          return;
        }
        _watchers[element] = null;
        dvThemeModeListenable.removeListener(listener);
      };
      dvThemeModeListenable.addListener(listener);
      _watchers[element] = listener;
    }
    return mode;
  }

  static final Expando<VoidCallback> _watchers = Expando<VoidCallback>('DV.Theme');
}

class DVAI {
  const DVAI();
  static DVAIAdapter? _adapter;
  static const DVAIToolRegistry _tools = DVAIToolRegistry();

  void configure(DVAIAdapter adapter) {
    _adapter = adapter;
  }

  void registerTool(
    String name,
    DVAIToolHandler handler, {
    String description = '',
    DVJsonObject parameters = const <String, DVJsonValue>{},
  }) {
    _tools.register(
      name,
      handler,
      description: description,
      parameters: parameters,
    );
  }

  bool hasTool(String name) => _tools.contains(name);

  List<String> get toolNames => _tools.names;

  Future<DVJsonValue> callTool(
    String name, [
    DVJsonObject input = const <String, DVJsonValue>{},
  ]) {
    return _tools.call(name, input);
  }

  /// [reasoning] and [extraBody] reach the configured adapter when it is one
  /// of the HTTP adapters (`DVHttpAIAdapter`); another adapter ignores them.
  Future<String> chat(
    String prompt, {
    String provider = 'gemini',
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) {
    final DVAIAdapter adapter = _configuredAdapter;
    if (adapter is DVHttpAIAdapter) {
      return adapter.chat(
        prompt,
        provider: provider,
        reasoning: reasoning,
        extraBody: extraBody,
      );
    }
    return adapter.chat(prompt, provider: provider);
  }

  Future<List<double>> embed(String text) => _configuredAdapter.embed(text);

  /// [reasoning] and [extraBody] reach the configured adapter when it is one
  /// of the HTTP adapters (`DVHttpAIAdapter`); another adapter ignores them.
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) {
    final DVAIAdapter adapter = _configuredAdapter;
    if (adapter is DVHttpAIAdapter) {
      return adapter.structuredOutput(
        prompt,
        schema,
        reasoning: reasoning,
        extraBody: extraBody,
      );
    }
    return adapter.structuredOutput(prompt, schema);
  }
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  }) =>
      _configuredAdapter.transcribe(
        audioBytes,
        mimeType: mimeType,
        language: language,
      );
  Future<DVAIAgentResult> runAgent(DVAIAgentRequest request) =>
      _configuredAdapter.runAgent(request);

  static DVAIAdapter get _configuredAdapter {
    final adapter = _adapter;
    if (adapter == null) {
      throw StateError(
        'DV.AI has no configured adapter. Configure an AI provider before use.',
      );
    }
    return adapter;
  }
}

class DVStorage {
  const DVStorage() : _bound = null;

  /// Storage bound to [adapter] for good, whatever `DV.FileStorage` is
  /// configured with. `DV.Platform.fileStorage` is one: the same calls, on
  /// the device's own disk.
  const DVStorage.bound(DVFileStorageAdapter adapter) : _bound = adapter;

  static DVFileStorageAdapter _adapter = DVMemoryFileStorageAdapter();

  final DVFileStorageAdapter? _bound;

  /// Swaps the storage behind `DV.FileStorage`. Defaults to
  /// [DVMemoryFileStorageAdapter]; pass an [S3FileStorageAdapter] for an
  /// object store.
  ///
  /// An active host's storage (a browser extension's, from a package that
  /// registers one) still takes precedence where the host provides it, since that is the only storage such a target can reach.
  void configure(DVFileStorageAdapter adapter) {
    if (_bound != null) {
      throw StateError(
        'This storage is bound to ${_bound.runtimeType} and cannot be '
        'reconfigured. DV.FileStorage.configure changes the app default; '
        'DV.Platform.fileStorage is always the device disk.',
      );
    }
    _adapter = adapter;
  }

  DVFileStorageAdapter get adapter => _bound ?? _adapter;

  // An active host's storage (a browser extension's) replaces the app
  // default only. A bound storage names its adapter on purpose.
  DVFileStorageAdapter? get _host =>
      _bound == null ? DVPlatformHosts.fileStorage : null;

  /// Writes [bytes] under [key]. Inside a `DV.transaction` the write is taken
  /// back if the transaction fails: a file it created is deleted again and one
  /// it replaced comes back as it was (without its content type, which an
  /// adapter does not report).
  Future<void> put(String key, List<int> bytes, {String? contentType}) =>
      dvTransactionalPut(_host ?? adapter, key, bytes, contentType: contentType);

  Future<List<int>> get(String key) async {
    final DVFileStorageAdapter? host = _host;
    if (host != null) return host.get(key);
    return adapter.get(key);
  }

  /// Deletes [key]. Inside a `DV.transaction` a failure brings the file back.
  Future<void> delete(String key) =>
      dvTransactionalDelete(_host ?? adapter, key);

  Future<bool> exists(String key) => adapter.exists(key);

  /// A temporary link to [route] that stops working after [expires], and
  /// after one use when [once] is set -- an e-mail verification link, a
  /// password reset, a preview, a one-time download.
  ///
  /// ```dart
  /// final String link = DV.FileStorage.signedRoute(
  ///   DVRoutes.verifyEmail.withQuery(<String, String>{'token': id}),
  ///   expires: const Duration(hours: 24),
  ///   once: true,
  /// );
  /// ```
  ///
  /// Signing needs the server's key, so this runs where one is installed (a
  /// backend function, a job); a device without one throws a [StateError]
  /// naming `DARTVEL_SIGNING_KEYS`. See [DVSignedRoutes] for what a link
  /// carries and the ways one is refused.
  String signedRoute(
    DVRouteTarget route, {
    required Duration expires,
    bool once = false,
  }) =>
      DVSignedRoutes.current.sign(route.path, expires: expires, once: once);

  /// Checks a link [signedRoute] made, spending it when it was single use and
  /// [consume] is true.
  Future<DVSignedRouteResult> verifySignedRoute(
    Object link, {
    bool consume = true,
  }) =>
      DVSignedRoutes.current.verify(link, consume: consume);

  Future<List<String>> list({String prefix = ''}) =>
      adapter.list(prefix: prefix);
}

class DVRustInt {
  final int value;
  const DVRustInt(this.value);

  DVRustInt operator +(DVRustInt other) => DVRustInt(value + other.value);
  DVRustInt operator -(DVRustInt other) => DVRustInt(value - other.value);
  DVRustInt operator *(DVRustInt other) => DVRustInt(value * other.value);

  @override
  String toString() => value.toString();
}

class DVRust {
  const DVRust();
  DVRustInt Int(int value) => DVRustInt(value);
}

class DVObservabilityAndLogging {
  const DVObservabilityAndLogging();

  /// Exports this app's traces, metrics and logs over OTLP as [config] says
  /// -- on a phone, a desktop, a TV or in a browser, through the same
  /// exporter a server uses. Returns the configuration in force.
  ///
  /// Point a client at a collector that accepts it: a browser needs the
  /// collector to answer CORS, and a header with a write key in it ships
  /// inside every copy of the app, so prefer a collector endpoint that takes
  /// no secret, or your own backend in front of one.
  DVOpenTelemetryConfig useOpenTelemetry(DVOpenTelemetryConfig config) =>
      DVOpenTelemetry.install(config);

  /// Sends everything queued for the collector now: before the app is put
  /// in the background, for instance.
  Future<void> flushTelemetry() => DVOpenTelemetry.forceFlush();


  /// One record, the same as `DV.log(...)`. It used to print the message
  /// and send the whole record to product analytics as an event -- logs in a
  /// store that is consented to for a different purpose, and no log at all.
  void log(
    String message, {
    DVLogLevel level = DVLogLevel.info,
    String? tag,
    Map<String, Object?> context = const <String, Object?>{},
    String? code,
    Object? error,
    StackTrace? stackTrace,
  }) =>
      const DVLog()(
        message,
        level: level,
        tag: tag,
        context: context,
        code: code,
        error: error,
        stackTrace: stackTrace,
      );

  Future<void> event(String name, [Map<String, Object>? parameters]) {
    return Analytics.logEvent(name, parameters);
  }

  Future<void> screen(String name, {String? screenClass}) {
    return Analytics.logScreenView(name, screenClass: screenClass);
  }

  Future<void> metric(
    String name,
    num value, {
    Map<String, Object>? tags,
  }) {
    return Analytics.logEvent('metric', <String, Object>{
      'name': name,
      'value': value,
      if (tags != null) 'tags': tags,
    });
  }

  Future<T> trace<T>(
    String name,
    FutureOr<T> Function() callback, {
    Map<String, Object>? context,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final result = await callback();
      stopwatch.stop();
      await Analytics.logEvent('trace', <String, Object>{
        'name': name,
        'durationMicroseconds': stopwatch.elapsedMicroseconds,
        'status': 'ok',
        if (context != null) 'context': context,
      });
      return result;
    } catch (error, stackTrace) {
      stopwatch.stop();
      await this.error(
        error,
        stackTrace: stackTrace,
        context: <String, Object>{
          'trace': name,
          'durationMicroseconds': stopwatch.elapsedMicroseconds,
          if (context != null) 'context': context,
        },
      );
      rethrow;
    }
  }

  Future<T> profile<T>(
    String name,
    FutureOr<T> Function() callback, {
    Map<String, Object>? context,
  }) {
    return trace<T>('profile:$name', callback, context: context);
  }

  /// An error as a log record at error level.
  Future<void> error(
    Object error, {
    StackTrace? stackTrace,
    Map<String, Object>? context,
  }) async {
    const DVLog().error('$error',
        error: error,
        stackTrace: stackTrace,
        context: context ?? const <String, Object?>{});
  }

  Future<void> diagnostic(
    String name,
    Map<String, Object> data,
  ) {
    return Analytics.logEvent('diagnostic', <String, Object>{
      'name': name,
      'data': data,
    });
  }
}

class DV {
  /// Generated application entry. Import the generated client barrel.
  static Future<void> run([List<String> args = const []]) async {
    throw StateError('DV.run requires the generated dartvel_client barrel. Run dartvel routes and import dartvel_client/dartvel_client.dart.');
  }

  static final _globals = <_DVGlobalKey, Object>{};

  /// The loads the bar across the top of the page shows: `track(future)`,
  /// or `start()` and the callback it returns.
  static final DVTopProgress progress = DVTopProgress.instance;
  static ProviderContainer? container;

  static T global<T>([T? instance, String namespace = '']) {
    final key = _DVGlobalKey(namespace, T);
    if (instance != null) {
      _globals[key] = instance as Object;
      // The provider reads the registry rather than closing over this
      // instance, so a container created later starts from the newest value
      // instead of the first one ever registered.
      final provider = _globalProviders.putIfAbsent(
        key,
        () => StateProvider<Object?>((ref) => _globals[key]),
      );
      final ProviderContainer? live = container;
      if (live != null) {
        try {
          live.read(provider.notifier).state = instance;
        } on StateError {
          // The scope that container belonged to has been disposed: an
          // application started again in the same process. The next scope
          // to read a global sets its own container, and reads the registry.
          container = null;
        }
      }
      return instance;
    }
    final inst = _globals[key];
    if (inst == null) {
      final scope = namespace.isEmpty ? 'app' : namespace;
      throw StateError('Global instance of type $T not registered in $scope');
    }
    return inst as T;
  }

  /// Read-only lifecycle signals: `DV.lifecycle.app`, `DV.lifecycle.build`.
  ///
  /// The framework owns the transitions; application code observes them.
  ///
  /// The registry itself is `dvLifecycle` in dartvel_core rather than one
  /// constructed here, because the specification says the CLI, Studio, the
  /// analyzer and external tools observe the same canonical state. A second
  /// instance here would mean the build pipeline advanced one object and the
  /// application read another -- which is what happened: the CLI cannot depend
  /// on Flutter, so it could not reach this at all, and the build signal was
  /// driven by nothing.
  static DVLifecycleRegistry get lifecycle => dvLifecycle;

  /// Mounted Dartvel modules. The generator emits typed `DV.Modules.<id>`
  /// accessors on top of this registry, and `<id>Routes` for its pages.
  static final DVModuleRegistry Modules = dvModuleRegistry;

  static final DVTransactionRunner _transactionRunner = DVTransactionRunner();

  /// Runs [body] as a reversible unit of work.
  ///
  /// Use `context.afterCommit(...)` for irreversible effects that must not
  /// happen unless the transaction commits, and `context.compensate(...)` to
  /// register the inverse of an external effect Dartvel cannot reverse itself.
  ///
  /// Nested calls join the active transaction unless [isolated] is set.
  ///
  /// On SQLite, PostgreSQL and MySQL the body's database writes are inside a
  /// real BEGIN and COMMIT, so they happen together or not at all. [attempts]
  /// runs the body again after a rollback when the database chose it as a
  /// deadlock victim (or when [retryIf] says so); a body that is run again
  /// must be safe to run again.
  static Future<T> transaction<T>(
    FutureOr<T> Function(DVContext context) body, {
    bool isolated = false,
    int attempts = 1,
    bool Function(Object error)? retryIf,
  }) =>
      _transactionRunner.call<T>(
        body,
        isolated: isolated,
        attempts: attempts,
        retryIf: retryIf,
      );

  static DVPlatform get Platform => const DVPlatform();
  static DVNavigation get Navigation => const DVNavigation();

  // Top-level proxies onto the `DV.Platform` device namespaces. Everything
  // still lives under `DV.Platform.*`; these only save a hop for the device
  // APIs the spec proxies by name.
  static DVLocation get Location => Platform.location;
  static DVBluetooth get Bluetooth => Platform.bluetooth;
  static DVNfc get NFC => Platform.nfc;
  static DVClipboard get Clipboard => Platform.clipboard;
  static DVShare get Share => Platform.share;
  static DVSensors get Sensors => Platform.sensors;
  static DVBiometrics get Biometrics => Platform.biometrics;
  static DVDeepLinks get DeepLinking => Platform.deepLinks;
  static DVHaptics get Haptics => Platform.haptics;
  static DVContacts get Contacts => Platform.contacts;

  static DVAuth get Auth => const DVAuth();

  /// `DV.Session`: this device's session as a read-only signal --
  /// `DV.Session.current`, `.id` and `.claims` -- changed only by what the
  /// server answers.
  static DVSessionSignal get Session => const DVSessionSignal();

  /// `DV.Analytics`: typed events checked against consent before they leave
  /// the device. Started by the generated runtime from `dartvel.analytics`,
  /// and throws in an application that declares none.
  static DVAnalyticsRuntime get Analytics => DVAnalyticsRuntime.current;

  /// `DV.Privacy`: erasure, export and retention over the declared models,
  /// with the framework's own adapters installed. Throws until configured,
  /// which the generated server does from `DARTVEL_PRIVACY_KEY`.
  static DVPrivacy get Privacy => DVPrivacyRuntime.current;

  /// `DV.Ads`: the ad settings every `DVAdSlot` reads and the visitor's
  /// choice about ads. Configured by the generated runtime from
  /// `dartvel.ads`.
  static DVAds get Ads => const DVAds();
  static DVTheme get Theme => const DVTheme();
  static DVAI get AI => const DVAI();
  static DVBilling get Billing => const DVBilling();

  /// `DV.Calls`: one-to-one audio calls over WebRTC, the descriptions carried
  /// between the sides by the application's own backend functions.
  static DVCalls get Calls => const DVCalls();

  /// `DV.Purchases`: store purchases, verified on the server. Throws until
  /// `DVPurchases.configure(...)` has run, rather than inventing a store that
  /// believes whatever it is told.
  static DVPurchases get Purchases {
    dvInstallPurchaseRuntime();
    return DVPurchases.current;
  }
  static DVDatabase get DB => const DVDatabase();
  static DVDatabase get Database => const DVDatabase();
  static DVCache get Cache => const DVCache();
  /// `DV.Validation`: the rules a data model field and a backend function
  /// parameter carry, for input that is neither. See [DVRule].
  static DVValidation get Validation => const DVValidation();
  // One storage, three names. FileStorage is canonical and BlobStorage is the
  // documented alias; Storage is the third name nothing needed, deprecated
  // rather than removed because 0.5.0 shipped with it.
  @Deprecated('Use DV.FileStorage. DV.Storage is removed in the next minor.')
  static DVStorage get Storage => const DVStorage();
  static DVStorage get FileStorage => const DVStorage();
  static DVStorage get BlobStorage => const DVStorage();
  static DVQueues get Queues => const DVQueues();
  static DVQueues get Jobs => const DVQueues();

  /// `DV.Events`: application events and their listeners. `listen<E>(...)`
  /// registers a typed listener (queued with `queue:`), `dispatch(event)`
  /// delivers it, and an event dispatched inside `DV.transaction` with
  /// `afterCommit: true` is held until the transaction commits.
  static DVEvents get Events => const DVEvents();

  /// `DV.Workers`: declared offloadable work off the UI isolate, on a pool
  /// sized from the device rather than by the application. In-process and
  /// gone with the process -- work that must outlive it is a job.
  static DVWorkers get Workers => DVWorkers.current;
  static DVNotificationsService get Notifications =>
      const DVNotificationsService();
  static DVNotificationsService get notifications => Notifications;
  static DVUpdates get Updates => const DVUpdates();
  static DVSecrets get Secrets => const DVSecrets();

  /// The Platform Memory factory: every `DV.Memory.allocate(...)` is an
  /// independent arena with its own budget, segments and lifecycle.
  static DVMemory get Memory => const DVMemory();
  static DVHttp get Http => const DVHttp();

  /// `DV.Webhooks`: the events this application sends to its customers'
  /// servers — declared, signed, delivered per endpoint and recorded.
  static DVWebhooks get Webhooks => const DVWebhooks();
  static DVTestHarness get Test => const DVTestHarness();
  static DVCSRF get CSRF => const DVCSRF();
  static DVCSRF get Csrf => const DVCSRF();
  static DVI18n get I18n => const DVI18n();
  static DVAccessibility get Accessibility => const DVAccessibility();

  /// `DV.Timers`: countdowns that ring with a sound and a notification,
  /// several at once, kept across a reload.
  static DVTimers get Timers => DVTimers.instance;
  static DVObservabilityAndLogging get ObservabilityAndLogging =>
      const DVObservabilityAndLogging();
  static DVTenants get Tenants => const DVTenants();

  /// The crash reporter: installed by the generated runtime, and where an
  /// application records a caught error with `DV.Crashes.record`.
  static DVCrashes get Crashes => const DVCrashes();

  /// Alias for `DV.Tenants.currentTenant`, as the spec defines it. Both read
  /// and write the same state, so setting one is visible through the other.
  static String get currentTenant => Tenants.currentTenant;
  static set currentTenant(String tenant) {
    Tenants.currentTenant = tenant;
  }

  /// Runs [callback] within the dynamic multi-tenant context of [tenant].
  static R withTenant<R>(String tenant, R Function() callback) =>
      Tenants.withTenant(tenant, callback);

  // --- Runtime backend URL ---------------------------------------------------
  // The generated `dartvel_client` wires the app's backend config into these
  // resolvers via [registerRuntime], so application code uses the short
  // `DV.baseUrl` / `DV.api(...)` API instead of the generated `DartvelRuntime`.
  static String Function()? _baseUrlResolver;
  static String Function()? _apiBasePathResolver;
  static Uri Function(String path)? _apiResolver;

  /// Wires the generated runtime into `DV`. Called automatically by the
  /// generated router/app bootstrap; application code does not call this.
  static void registerRuntime({
    required String Function() baseUrl,
    required String Function() apiBasePath,
    required Uri Function(String path) api,
  }) {
    _baseUrlResolver = baseUrl;
    _apiBasePathResolver = apiBasePath;
    _apiResolver = api;
  }

  static Never _runtimeNotConfigured() => throw StateError(
        'Dartvel runtime is not configured. Ensure the generated '
        'dartvel_client is imported and the app is initialized before '
        'accessing DV.baseUrl / DV.api(...).',
      );

  /// The resolved backend base URL for the current build/target.
  static String get baseUrl => (_baseUrlResolver ?? _runtimeNotConfigured())();

  /// The API base path segment (e.g. `/api`).
  static String get apiBasePath =>
      (_apiBasePathResolver ?? _runtimeNotConfigured())();

  /// Builds a full backend API [Uri] for [path].
  static Uri api(String path) =>
      (_apiResolver ?? _runtimeNotConfigured())(path);

  static Future<DVShellResult> $(
    String command, {
    Map<String, String> environment = const <String, String>{},
    String? workingDirectory,
  }) {
    return const DVShell().run(
      command,
      environment: environment,
      workingDirectory: workingDirectory,
    );
  }

  /// One structured log stream for application code, the framework and the
  /// platform: `DV.log('message', tag: ..., context: {...})`, a method per
  /// level (`DV.log.warn(...)`), `DV.log.export()` and `DV.log.share()`.
  static const DVLog log = DVLog();
}

// ==========================================
// Existing Routing & Page Transitions
// ==========================================


extension DartvelNavigationX on BuildContext {
  void navigateToPage(DVRouteTarget target) {
    final String location = DVNavigation.locationOf(target);
    // A route another host of dartvel.hosts owns is opened there.
    if (dvLeaveForOwningHost(location)) return;
    go(location);
  }
}

/// Context-free navigation over the generated route targets.
///
/// `go_router` is an implementation detail behind this surface: application
/// code navigates with `DV.Navigation` and `DVPages`/`DVRoutes` so the engine
/// can change without breaking call sites.
class DVNavigation {
  const DVNavigation();

  static GoRouter? _router;

  /// Called by the generated `createDartvelRouter()`. Navigation needs a
  /// handle to the live router because [to] is used in callbacks such as
  /// `onPressed`, where no `BuildContext` is in scope.
  static void attach(GoRouter router) {
    // A pushed page is a page with its own URL: the address bar, a copied
    // link and a reload must show it, not the page underneath. go_router
    // leaves the URL alone on push unless this is set, and it is global, so
    // it is set where every Dartvel router is attached.
    GoRouter.optionURLReflectsImperativeAPIs = true;
    _router = router;
    DVPlatformHosts.attachRouter(router);
    // The build's semantics read moves the running app between routes
    // through this, in a browser under automation only.
    dvInstallCaptureHook(router);
  }

  /// Forgets the attached router. Tests that build their own router should
  /// call this in teardown so one test cannot navigate another's.
  static void detach() {
    DVPlatformHosts.detachRouter();
    _router = null;
  }

  /// Stands in for a full page load in tests, where there is no browser.
  @visibleForTesting
  static void Function(String path)? debugLoadFromServer;

  /// Goes to [path], a path on this origin: through the router when it
  /// serves one there, and as a page load from the server when it does not.
  /// Studio at its mount is the server's, not the router's, and asking the
  /// router for it draws the application's own not-found page.
  static void goOrLoad(GoRouter router, String path) {
    if (router.configuration.findMatch(Uri.parse(path)).isNotEmpty) {
      router.go(path);
      return;
    }
    final void Function(String)? load = debugLoadFromServer;
    if (load != null) {
      load(path);
    } else if (kIsWeb) {
      dvOpenUrl(path);
    } else {
      router.go(path);
    }
  }

  static GoRouter get _active {
    final router = _router;
    if (router == null) {
      throw StateError(
        'DV.Navigation has no router. The generated createDartvelRouter() '
        'attaches one; call DVNavigation.attach(router) directly if you build '
        'a router yourself.',
      );
    }
    return router;
  }

  /// The location [target] is at in the attached router.
  ///
  /// Its own path, unless Dartvel's routes are mounted under a prefix in a
  /// host application's router (`dartvelRoutes(at: '/app')`): then a path
  /// Dartvel serves is placed under the prefix, and any other path is the
  /// host's and is left as it is.
  static String locationOf(DVRouteTarget target) =>
      dvMountedLocation(target.path);

  /// Whether a router has been attached. Navigating without one throws, so
  /// widgets built outside a Dartvel app can check first.
  bool get isAttached => _router != null;

  /// A callback that navigates to [target], for use directly in handlers:
  /// `DVBox(...).onPressed(DV.Navigation.to(DVPages.users))`.
  /// A callback that navigates to [target] when called.
  ///
  /// Built for the position it is usually written in --
  /// `onPressed: DV.Navigation.to(target)` -- where the handler wants a
  /// callback rather than a call.
  ///
  /// It does not navigate by itself, and that is the trap. Written as
  /// `onTap: () => DV.Navigation.to(target)` it compiles, runs, discards the
  /// callback it built and goes nowhere. The dartvel.dev header shipped
  /// exactly that: links that looked right and did nothing.
  ///
  /// `@useResult` makes the analyzer say so, so the next one is caught at the
  /// keyboard rather than in a browser. Use [navigate] where you want the
  /// call itself to move.
  @useResult
  VoidCallback to(DVRouteTarget target) => () => navigate(target);

  /// Navigates to [target] now, replacing the current location.
  ///
  /// With `dartvel.hosts`, a route another host owns is opened at its public
  /// URL on that host, in this tab: this host has no page there to show.
  void navigate(DVRouteTarget target) {
    final String location = locationOf(target);
    if (dvLeaveForOwningHost(location)) return;
    _active.go(location);
  }

  /// Pushes [target] onto the navigation stack, keeping the current page.
  /// A route another host of `dartvel.hosts` owns is opened there instead,
  /// and the future completes with null: this page is being left.
  Future<T?> push<T extends Object?>(DVRouteTarget target) {
    final String location = locationOf(target);
    if (dvLeaveForOwningHost(location)) return Future<T?>.value();
    return _active.push<T>(location);
  }

  /// Pops the top page when there is one to pop.
  void back<T extends Object?>([T? result]) {
    final router = _active;
    if (router.canPop()) router.pop<T>(result);
  }

  /// Whether [back] would do anything.
  bool get canGoBack => _active.canPop();

  /// Lets Back close what is on top (a drawer, a sheet, a panel) before it
  /// navigates. [handler] returns true when it handled Back; false hands Back
  /// to the router as if no handler were there. Returns the call that removes
  /// the handler: register it when the thing opens and remove it when it
  /// closes. The newest handler is asked first.
  ///
  /// An app's own observer of the system's Back never hears it: the router
  /// answers Back first.
  VoidCallback onBack(bool Function() handler) {
    // A child dispatcher that takes priority: Flutter's dispatcher answers
    // through exactly one callback (the router's), so a second callback on it
    // would break Back altogether. A child that declines hands Back to the
    // parent, and so to the router.
    final BackButtonDispatcher parent = _active.backButtonDispatcher;
    final ChildBackButtonDispatcher child = parent.createChildBackButtonDispatcher();
    final GoRouter router = _active;
    Future<bool> callback() async => handler();
    child.addCallback(callback);
    child.takePriority();
    // At the root, with nothing to pop, Flutter tells Android the app does not
    // handle Back and Android never sends it, so the handler would never run.
    // Claim Back while any handler is registered.
    _backHandlers++;
    SystemNavigator.setFrameworkHandlesBack(true);
    bool removed = false;
    return () {
      if (removed) return;
      removed = true;
      child.removeCallback(callback);
      parent.forget(child);
      _backHandlers--;
      if (_backHandlers == 0) SystemNavigator.setFrameworkHandlesBack(router.canPop());
    };
  }

  static int _backHandlers = 0;

  /// The current location, as the URL the router resolved.
  String get currentPath =>
      _active.routerDelegate.currentConfiguration.uri.toString();
}

class DartvelRouteState extends InheritedWidget {
  final Map<String, String> params;
  final Map<String, String> query;

  const DartvelRouteState({
    super.key,
    required this.params,
    required this.query,
    required super.child,
  });

  static DartvelRouteState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DartvelRouteState>()!;

  @override
  bool updateShouldNotify(DartvelRouteState old) =>
      params != old.params || query != old.query;
}

extension DartvelRouteX on BuildContext {
  Map<String, String> get dvParams => DartvelRouteState.of(this).params;
  Map<String, String> get dvQuery => DartvelRouteState.of(this).query;
}

/// A page's server state (NEW_SPEC "Server State").
extension DVServerStateContextX on BuildContext {
  /// What the page's `initServerState` produced, as the backend function
  /// declared it: `final DashboardState state = context.serverState;`.
  dynamic get serverState =>
      dependOnInheritedWidgetOfExactType<DvDataScope>()?.data;

  /// Runs the page's server state again and redraws it with the result.
  Future<void> refreshServerState() =>
      getInheritedWidgetOfExactType<DvDataScope>()?.refresh?.call() ??
      Future<void>.value();
}

class SeoProps {
  final String? title;
  final String? description;
  final String? canonicalUrl;
  final String? imageUrl;
  final String? siteName;
  final String? twitterHandle;
  final Map<String, String> extraMeta;

  /// The link-preview card the build draws for this page. Merged field by
  /// field like everything else here: the page's value over the app's
  /// (`dartvel.seo.card`), then the built-in default.
  final DVSeoCard? card;

  /// Explicit JSON-LD structured data. When null, [structuredDataJson]
  /// derives a schema.org WebPage from the other properties.
  final Map<String, Object?>? structuredData;

  const SeoProps({
    this.title,
    this.description,
    this.canonicalUrl,
    this.imageUrl,
    this.siteName,
    this.twitterHandle,
    this.extraMeta = const {},
    this.structuredData,
    this.card,
  });

  SeoProps merge(SeoProps other) => SeoProps(
        title: other.title ?? title,
        description: other.description ?? description,
        canonicalUrl: other.canonicalUrl ?? canonicalUrl,
        imageUrl: other.imageUrl ?? imageUrl,
        siteName: other.siteName ?? siteName,
        twitterHandle: other.twitterHandle ?? twitterHandle,
        extraMeta: {...extraMeta, ...other.extraMeta},
        structuredData: other.structuredData ?? structuredData,
        card: card == null ? other.card : card!.merge(other.card),
      );

  /// The JSON-LD document for this page, or null when there is nothing to
  /// say. Explicit [structuredData] wins (with `@context` filled in when
  /// omitted); otherwise a schema.org WebPage derives from the properties
  /// the page already declares — the spec's "structured data and content
  /// schema" without per-page authoring.
  String? structuredDataJson() {
    final explicit = structuredData;
    if (explicit != null) {
      return jsonEncode(<String, Object?>{
        '@context': 'https://schema.org',
        ...explicit,
      });
    }
    if (title == null && description == null && canonicalUrl == null) {
      return null;
    }
    return jsonEncode(<String, Object?>{
      '@context': 'https://schema.org',
      '@type': 'WebPage',
      if (title != null) 'name': title,
      if (description != null) 'description': description,
      if (canonicalUrl != null) 'url': canonicalUrl,
      if (imageUrl != null) 'image': imageUrl,
      if (siteName != null)
        'isPartOf': <String, Object?>{
          '@type': 'WebSite',
          'name': siteName,
        },
    });
  }

  static const empty = SeoProps();
}

typedef DVSeo = SeoProps;

enum DvTransition { none, fade, slideLeft, slideUp, scale, sharedAxis }

class PageTransitionSpec {
  final DvTransition type;
  final Duration duration;
  final Curve curve;

  const PageTransitionSpec({
    this.type = DvTransition.fade,
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeInOut,
  });

  static const none = PageTransitionSpec(
      type: DvTransition.none, duration: .zero, curve: Curves.linear);
}

abstract class DartvelPage extends StatelessWidget {
  const DartvelPage({super.key});

  DVPageScaffoldSpec get pageScaffold => const DVPageScaffoldSpec();

  SeoProps buildWebSeo(Map<String, String> params, Map<String, String> query) =>
      SeoProps.empty;

  PageTransitionSpec get transition => const PageTransitionSpec();

  /// The page's server state: the generated client function of the
  /// `@DVBackendFunction` that produces its data (`getDashboard()`), or null
  /// for a page with none. The route runs it before the page is shown, with
  /// the page's `.loading` and `.error` companions, and the page reads the
  /// result as `context.serverState`. It runs again on
  /// `context.refreshServerState()`, never because the page rebuilt.
  Future<Object?>? initServerState() => null;

  Future<Object?> loadData(
          Map<String, String> params, Map<String, String> query) async =>
      null;

  Future<List<Map<String, String>>> get staticPaths async => [];
}

/// A Dartvel page widget represented as a class.
abstract class DVClassWidget<T> extends DartvelPage {
  /// Default constructor.
  const DVClassWidget({super.key, this.pageScrollToTop = false});

  /// The page's server state, typed: `DVClassWidget<DashboardState>` returns
  /// `getDashboard()` here and reads `context.serverState` as a
  /// `DashboardState`.
  @override
  Future<T>? initServerState() => null;

  /// A round "To the bottom / Back to top" button at the bottom right of a
  /// long page, for the scroll view this widget builds. The same as
  /// `@DVFunctionalWidget(pageScrollToTop: true)`.
  final bool pageScrollToTop;

  @override
  StatelessElement createElement() => _DVPageScrollElement(this);
}

/// Puts [DVPageScrollFrame] round what a DVClassWidget or DartvelLayout
/// builds when its `pageScrollToTop` is on: an attribute of the class, not a
/// widget the app nests its page in.
class _DVPageScrollElement extends StatelessElement {
  _DVPageScrollElement(super.widget);

  @override
  Widget build() {
    Widget built = super.build();
    final Widget owner = widget;
    if (owner is DartvelLayout) {
      final Widget? header = owner.header;
      final Widget? footer = owner.footer;
      if (header != null || footer != null) {
        built = DVLayoutSlots(header: header, footer: footer, body: built);
      }
    }
    final bool on = owner is DVClassWidget
        ? owner.pageScrollToTop
        : owner is DartvelLayout && owner.pageScrollToTop;
    return on ? DVPageScrollFrame(child: built) : built;
  }
}

/// Every generated page's cached deferred-library future, so a test can drop
/// them all.
///
/// A generated page caches `loadLibrary()` in a static, which is right in
/// production -- the library is loaded once. In a widget test each case runs
/// in its own FakeAsync zone, so the future cached by the first test has its
/// completion callbacks scheduled in a zone that no longer exists. Every later
/// test then subscribes to a future that never delivers, the page sits on its
/// loading state, and the failure reads as "this page renders nothing" rather
/// than as a stale cache.
///
/// The first test passes and every one after it fails, which is the most
/// misleading shape a test failure has.
final List<void Function()> _dvDeferredPageResets = <void Function()>[];

/// Registers [reset], returning a function that unregisters it.
///
/// Generated pages call this; application code calls [dvResetDeferredPages].
void Function() dvRegisterDeferredPageReset(void Function() reset) {
  _dvDeferredPageResets.add(reset);
  return () => _dvDeferredPageResets.remove(reset);
}

/// Drops every generated page's cached library future.
///
/// Call it in a test `setUp` when widget-testing more than one generated page.
void dvResetDeferredPages() {
  // Over a copy: a reset that unregisters itself would otherwise mutate the
  // list being walked.
  for (final void Function() reset
      in List<void Function()>.of(_dvDeferredPageResets)) {
    reset();
  }
}

/// Loads every generated page's deferred library in real time, then drops
/// the cached futures (see [dvResetDeferredPages]).
///
/// For test/flutter_test_config.dart, which `dartvel routes` writes: a widget
/// test runs in fake time and, on Flutter 3.50, a deferred load finishes in
/// real time, so a page a test pumps without loading it first never leaves its
/// loading state. Once loaded here, each page's own load completes within the
/// test's fake time.
Future<void> dvLoadDeferredPages(
    Iterable<Future<void> Function()> loaders) async {
  for (final Future<void> Function() load in loaders) {
    await load();
  }
  dvResetDeferredPages();
}

abstract class DartvelLayout extends StatelessWidget {
  final Widget child;
  const DartvelLayout({super.key, required this.child, this.pageScrollToTop = true});

  /// A round "To the bottom / Back to top" button at the bottom right of a
  /// long page, for the scroll view this layout builds. The same as
  /// `@DVFunctionalWidget(pageScrollToTop: true)`.
  ///
  /// On unless the layout says `pageScrollToTop: false`: dartvel.dev had the
  /// button and dorxtra.com did not, because only one layout asked (owner,
  /// 1 Dec 2026). A short page still gets none.
  final bool pageScrollToTop;

  /// What stays at the top of every page in this layout while the page
  /// scrolls beneath it: a site header. Null, the default, for none.
  ///
  /// With a header or a [footer], the framework scrolls the page and then the
  /// footer below the header, so the layout writes no scroll view: what
  /// sigmadev and dartvel.dev each wrote by hand. A page that scrolls itself
  /// is not scrolled twice, and on a page shorter than the screen the footer
  /// sits at the bottom of the screen.
  Widget? get header => null;

  /// What comes after every page in this layout, scrolling with it: a site
  /// footer. Null, the default, for none. See [header].
  Widget? get footer => null;

  /// The page, by default. A layout with a [header] or [footer] overrides
  /// this only to wrap the page itself between them; a layout without them
  /// places [child] wherever it likes, as before.
  @override
  Widget build(BuildContext context) => child;

  @override
  StatelessElement createElement() => _DVPageScrollElement(this);
}

class DVPageScaffoldSpec {
  final String? title;
  final DVPageShellMode shell;
  final bool scaffold;
  final bool showAppBar;
  final bool safeArea;
  final bool centerTitle;
  final bool extendBody;
  final bool resizeToAvoidBottomInset;
  final int? backgroundColor;
  final int? appBarBackgroundColor;

  /// Whether the page's text can be selected.
  ///
  /// True, because a page whose text cannot be copied is a defect rather than
  /// a style: on a website the install command is the one thing a visitor
  /// needs off the page. Flutter has a widget for this and not using it was
  /// the bug.
  ///
  /// An app with its own drag gestures over text has reason to turn it off,
  /// which is why the escape hatch exists.
  final bool selectable;

  /// Whether the browser's own find reaches the page on the web.
  ///
  /// True, for the same reason as [selectable]: a page Ctrl+F finds nothing
  /// on reads as a broken page, and a page somebody has to remember to make
  /// findable is unfindable on the days they forget. The shell keeps a
  /// findable copy of the rendered text in the document and scrolls to what
  /// the browser matched. False keeps the copy out, for text that should
  /// never be anywhere but the canvas.
  final bool findable;

  /// Whether the shell scrolls the page when it is taller than the screen.
  ///
  /// True, because a page cut off at the bottom of the screen is a defect
  /// rather than a style (owner, 17 Nov 2026). The shell steps aside by
  /// itself for a page that brings its own scroll view or fills the screen
  /// (an Expanded in a column, a Scaffold, a map), so there is never a second
  /// scroll inside the first. False turns it off for a page that must never
  /// scroll, such as a kiosk screen sized to its display.
  /// The page's own interaction analytics (`@DVPage(analytics: ...)`), which
  /// wins over `dartvel.analytics.interactions`; null follows it.
  final DVPageAnalytics? analytics;

  final bool scroll;

  const DVPageScaffoldSpec({
    this.title,
    this.shell = DVPageShellMode.adaptive,
    this.scaffold = true,
    this.showAppBar = false,
    this.safeArea = true,
    this.centerTitle = false,
    this.extendBody = false,
    this.resizeToAvoidBottomInset = true,
    this.backgroundColor,
    this.appBarBackgroundColor,
    this.selectable = true,
    this.findable = true,
    this.scroll = true,
    this.analytics,
  });
}

/// How far from the leading edge an iOS back swipe starts: the width
/// Cupertino's page route listens on.
const double dvBackSwipeEdgeWidth = 20;

class DVPageShell extends StatefulWidget {
  final DVPageScaffoldSpec spec;
  final Widget child;

  const DVPageShell({
    super.key,
    required this.spec,
    required this.child,
  });

  @override
  State<DVPageShell> createState() => _DVPageShellState();
}

/// Hands the page's selectables to the selection area above only while the
/// page is on top, and to a registrar that keeps nothing while it is covered.
///
/// Never to no registrar at all. A lazy list or grid keeps each child alive
/// through a widget that becomes a selection scope when a registrar is above
/// it and plain again when there is none; taking the registrar away rebuilt
/// every one of those children into a different widget outside the sliver's
/// own layout, and the sliver asserted. `SelectionContainer.disabled` did
/// exactly that, so any page with a DVBox.grid threw once a route covered it.
class _DVSelectionWhileOnTop extends StatelessWidget {
  const _DVSelectionWhileOnTop({
    required this.onTop,
    required this.everOnTop,
    required this.child,
  });

  final bool onTop;

  /// Whether the page has been on top since it was built. One built beneath
  /// another -- a deep link to a page pushed over it -- has never been laid
  /// out, and has no registrar at all until it is shown: an inert one still
  /// lets a scroll view inside the page make a selection scope of its own,
  /// which sorted its text by screen position through the scroll view's
  /// overscroll transform, never laid out, and asserted. The grid problem
  /// above is a page that was laid out losing its registrar, which a page
  /// that never was cannot do.
  final bool everOnTop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final SelectionRegistrar? registrar = SelectionContainer.maybeOf(context);
    if (registrar == null) return child;
    if (!onTop && !everOnTop) return SelectionContainer.disabled(child: child);
    return SelectionRegistrarScope(
      registrar: onTop ? registrar : const _DVInertSelectionRegistrar(),
      child: child,
    );
  }
}

/// A registrar that keeps nothing: what a covered page selects into.
class _DVInertSelectionRegistrar implements SelectionRegistrar {
  const _DVInertSelectionRegistrar();

  @override
  void add(Selectable selectable) {}

  @override
  void remove(Selectable selectable) {}
}

class _DVPageShellState extends State<DVPageShell> implements DVFindPage {
  /// The selection area's focus node, kept out of the tab order.
  final FocusNode _selectionFocusNode =
      FocusNode(skipTraversal: true, debugLabel: 'DVPageShell selection');

  /// Keeps the page's own state when selection is switched off beneath a
  /// covering route and on again when it is uncovered.
  final GlobalKey _contentKey = GlobalKey(debugLabel: 'DVPageShell content');

  /// Whether this page has been on top since it was built.
  bool _everOnTop = false;

  DVPageScaffoldSpec get spec => widget.spec;
  Widget get child => widget.child;

  /// Whether the page was on top of its navigator when last built.
  bool _onTop = true;

  // The browser's own find, which every page gets on the web without asking
  // for it: a page Ctrl+F finds nothing on reads as broken, and a page
  // somebody has to remember to make findable is unfindable on the days they
  // forget. See find_in_page.dart.
  @override
  bool get findable => spec.findable;

  @override
  bool get findOnTop => _onTop;

  @override
  BuildContext? get findRoot => _contentKey.currentContext;

  @override
  void initState() {
    super.initState();
    // Flutter's menu on the web, where the browser's had nothing to offer.
    DVBrowserMenu.install();
    DVBrowserMenu.nativeMenuOn.addListener(_browserMenuSwitched);
    DVFindInPage.register(this);
    find_platform.dvFindInstall();
    DVBrowserClicks.listen(_browserClicks);
    WidgetsBinding.instance.addPostFrameCallback((_) => _followAddress());
  }

  /// The router whose address this page follows for a heading id, if any.
  GoRouter? _addressed;

  /// The heading id last scrolled to, so the same address is not followed
  /// twice.
  String? _followed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final GoRouter? router = GoRouter.maybeOf(context);
    if (identical(router, _addressed)) return;
    _addressed?.routeInformationProvider.removeListener(_followAddress);
    _addressed = router;
    router?.routeInformationProvider.addListener(_followAddress);
  }

  /// Whether a page view report is already waiting for the frame to end.
  bool _pageViewPending = false;

  /// Reports this page to [DVPageViews] once the frame is drawn, if it is
  /// still the page on top then.
  ///
  /// After the frame rather than during it: whoever listens is somebody
  /// else's code, and it does not run inside a build. Asked for on every
  /// build of a page that is on top -- the first, the one after a route
  /// above it is popped, the one after its address changes -- and the same
  /// address twice running is one view, which [DVPageViews] sees to.
  void _schedulePageView() {
    if (_pageViewPending) return;
    _pageViewPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pageViewPending = false;
      if (!mounted || !_onTop) return;
      DVPageViews.report(_pageAddress(), title: spec.title, analytics: spec.analytics);
    });
  }

  /// This page's own address: the route it was matched for, which for a page
  /// pushed over another is not the address the router reports.
  Uri _pageAddress() {
    try {
      return GoRouterState.of(context).uri;
    } on Object {
      return _addressed?.routeInformationProvider.value.uri ?? Uri.base;
    }
  }

  /// Scrolls to the heading the address names after `#`, if it names one.
  ///
  /// On the page's first frame and whenever the address changes, as a
  /// browser does with a link to an element. The page may still be drawing
  /// what its data brought, so a heading that is not there yet is looked for
  /// again on the next frames, for a while, rather than given up on. A text
  /// fragment (`#:~:text=`) is the browser's and find's, and `#/...` is a
  /// route under the hash URL strategy; neither is a heading.
  void _followAddress() {
    if (!mounted || !_onTop) return;
    final Uri address =
        _addressed?.routeInformationProvider.value.uri ?? Uri.base;
    final String id = Uri.decodeComponent(address.fragment);
    if (id.isEmpty || id.startsWith(':~:') || id.startsWith('/')) {
      _followed = null;
      return;
    }
    if (id == _followed) return;
    _followed = id;
    _revealHeading(id, 30, _followTicks);
  }

  /// How long the page keeps looking for what its address names: a comment
  /// or a review is often fetched after the page took over, and a link to it
  /// should still land on it once it arrives.
  /// Ten seconds, a quarter second at a time.
  static const int _followTicks = 40;

  /// Looks for [id] on each of the next [frames] frames, then every quarter
  /// second, [ticks] more times -- without asking for a frame of its own, so
  /// a page whose address names nothing it has does not keep drawing.
  void _revealHeading(String id, int frames, int ticks) {
    if (!mounted || _followed != id) return;
    unawaited(DVFindInPage.revealHeading(id).then((bool found) {
      if (found || !mounted || _followed != id) return;
      if (frames > 0) {
        WidgetsBinding.instance
          ..addPostFrameCallback((_) => _revealHeading(id, frames - 1, ticks))
          ..scheduleFrame();
        return;
      }
      if (ticks <= 0) return;
      Timer(const Duration(milliseconds: 250),
          () => _revealHeading(id, 0, ticks - 1));
    }));
  }

  /// What is selected, kept as it changes so the menu can copy it.
  SelectedContent? _selected;

  /// The selection area, one key for each shape it has (see
  /// DVBrowserMenu.nativeMenuOn): a new key is a new area, as switching
  /// needs, and the page reaches the area it has.
  final Map<bool, GlobalKey<SelectionAreaState>> _selectionAreaKeys = <bool, GlobalKey<SelectionAreaState>>{
    true: GlobalKey<SelectionAreaState>(),
    false: GlobalKey<SelectionAreaState>(),
  };

  /// A run of clicks the browser counted and Flutter may not have: selects
  /// the word or the paragraph under the last one, as Flutter does with a
  /// run it counts. See browser_clicks.dart.
  bool _browserClicks(int count, Offset position) {
    if (!mounted || !_onTop) return false;
    final SelectableRegionState? region = _selectionAreaKeys[DVBrowserMenu.nativeMenuOn.value]?.currentState?.selectableRegion;
    if (region == null || !region.mounted) return false;
    // Only on this page's text, and never in a field being typed in: a
    // field selects its own words.
    final RenderObject? box = region.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.size.contains(box.globalToLocal(position))) return false;
    final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null && (focused.widget is EditableText || focused.findAncestorWidgetOfExactType<EditableText>() != null)) return false;
    SelectionContainerDelegate? delegate;
    void visit(Element element) {
      if (delegate != null) return;
      final Widget widget = element.widget;
      if (widget is SelectionContainer && widget.delegate != null) {
        delegate = widget.delegate;
        return;
      }
      element.visitChildElements(visit);
    }

    (region.context as Element).visitChildElements(visit);
    final SelectionContainerDelegate? found = delegate;
    if (found == null) return false;
    // Cleared first: a paragraph already holding the collapsed caret the
    // last click left counts as selected, and would not be selected again.
    region.clearSelection();
    found.dispatchSelectionEvent(count == 2
        ? SelectWordSelectionEvent(globalPosition: position)
        : SelectParagraphSelectionEvent(globalPosition: position));
    final SelectedContent? content = found.getSelectedContent();
    _selected = content;
    DVSelectionMirror.write(content?.plainText);
    return true;
  }

  /// The selection menu on screen, if one is, so Esc can close it.
  final DVSelectionMenuTracker _menu = DVSelectionMenuTracker();

  /// The page's answer to Esc. See page_escape.dart.
  late final DVPageDismissAction _dismiss =
      DVPageDismissAction(outside: () => context, menu: _menu);

  /// The page's answers to Tab and Shift+Tab. See lazy_traversal.dart.
  final DVLazyNextFocusAction _nextFocus = DVLazyNextFocusAction();
  final DVLazyPreviousFocusAction _previousFocus = DVLazyPreviousFocusAction();

  /// The page's answer to Ctrl+C. See _DVPageCopyAction.
  late final _DVPageCopyAction _copy = _DVPageCopyAction(() => _selected);

  /// The selection menu: the platform's own items, and on the web More,
  /// which hands the next right-click to the browser.
  ///
  /// On the web a click on an item focused that button's semantics node, the
  /// selection area lost focus, and losing focus cleared the selection
  /// before the tap arrived: Copy copied nothing. The menu now takes no
  /// focus, and Copy copies what was selected when the menu opened.
  Widget _selectionMenu(
      BuildContext context, SelectableRegionState selection) {
    final String selected = _selected?.plainText ?? '';
    // Read once: Flutter hands the right-click position to the first reader
    // and forgets it, and a second read falls back to the selection edge.
    final TextSelectionToolbarAnchors anchors = selection.contextMenuAnchors;
    final Offset anchor = anchors.primaryAnchor;
    // A right-click on a link is about the link: where it goes, and opening
    // it beside this page. The page's own items stay under them.
    final String? link = DVPressedLinkTarget.at(anchor);
    // And on an image, about the image: open it, save it, copy its address.
    final String? image = DVPressedImageTarget.at(anchor);
    return ExcludeFocus(
      child: AdaptiveTextSelectionToolbar.buttonItems(
        anchors: anchors,
        buttonItems: <ContextMenuButtonItem>[
          if (image != null)
            ...dvImageMenuItems(image, close: selection.hideToolbar),
          if (link != null)
            ...dvLinkMenuItems(link, close: selection.hideToolbar),
          for (final ContextMenuButtonItem item
              in selection.contextMenuButtonItems)
            if (item.type == ContextMenuButtonType.copy && selected.isNotEmpty)
              ContextMenuButtonItem(
                type: ContextMenuButtonType.copy,
                onPressed: () {
                  unawaited(Clipboard.setData(ClipboardData(text: selected)));
                  selection.hideToolbar();
                },
              )
            else
              item,
          if (DVBrowserMenu.isWeb)
            ContextMenuButtonItem(
              label: 'More',
              onPressed: () {
                selection.hideToolbar();
                DVBrowserMenu.openNextNative();
                DVBrowserMenu.showHint(this.context, anchor);
              },
            ),
        ],
      ),
    );
  }

  /// The browser's menu went on or off: the selection area is rebuilt whole,
  /// keyed on it. See [DVBrowserMenu.nativeMenuOn].
  void _browserMenuSwitched() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    DVBrowserMenu.nativeMenuOn.removeListener(_browserMenuSwitched);
    DVFindInPage.unregister(this);
    DVBrowserClicks.unlisten(_browserClicks);
    _addressed?.routeInformationProvider.removeListener(_followAddress);
    // What this page had selected goes with it.
    if (_selected != null) DVSelectionMirror.write(null);
    _selectionFocusNode.dispose();
    super.dispose();
  }

  MediaQueryData? _mediaQuery;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData? current = MediaQuery.maybeOf(context);
    if (current != null && !current.size.isEmpty) {
      _mediaQuery = current;
    }
    final Widget page = Theme(
      data: dvWithPageScrollbars(Theme.of(context)),
      // The whole box, before the scaffold, its bars and the safe area take
      // their share, for DVPageSafeBox.
      child: dvMeasurePageOuterBox(DVHostFrame(child: Builder(builder: _buildPage))),
    );
    if (current != null && current.size.isEmpty && _mediaQuery != null) {
      return MediaQuery(data: _mediaQuery!, child: page);
    }
    return page;
  }

  Widget _buildPage(BuildContext context) {
    // The module this page belongs to may have replaced its chrome or taken
    // it away. Read here rather than passed in: the page widget between the
    // router and this one is generated from the module's own project and
    // knows nothing about being mounted.
    if (!spec.scaffold ||
        spec.shell == DVPageShellMode.none ||
        !DVPageChrome.of(context)) {
      return _body(child);
    }

    final mode = spec.shell == DVPageShellMode.adaptive
        ? _adaptiveShellMode(context)
        : spec.shell;
    if (mode == DVPageShellMode.cupertino) {
      return CupertinoPageScaffold(
        backgroundColor: _color(spec.backgroundColor),
        // The page's own choice, as on Material: Cupertino's default shrank
        // every page for the keyboard, whatever it declared.
        resizeToAvoidBottomInset: spec.resizeToAvoidBottomInset,
        // showAppBar alone. The title is what the browser tab and the SEO
        // head use, so every page has one; treating it as a request for a
        // bar meant showAppBar: false never took effect, and the site shipped
        // with a grey strip above its own header.
        navigationBar: spec.showAppBar
            ? CupertinoNavigationBar(
                middle: spec.title == null ? null : _barTitle(spec.title!),
                backgroundColor: _color(spec.appBarBackgroundColor),
              )
            : null,
        // CupertinoPageScaffold provides no Material, and on Material it is
        // Material that establishes the DefaultTextStyle. Without one, every
        // DVText under this shell falls back to Flutter's built-in default —
        // oversized, with the yellow double underline it uses to say there is
        // no text style here.
        //
        // It shipped that way on macOS, iOS and tvOS because nothing rendered
        // on an Apple platform until the runtime-verification screenshots.
        // Material's widgets assert a Material ancestor, and
        // CupertinoPageScaffold is not one. Dartvel's own primitives are
        // built on several of them -- a DVModifier input is a TextField --
        // so without this a page carrying a form threw "No Material widget
        // found" before its first frame on macOS, iOS and tvOS, while
        // working everywhere else.
        //
        // Transparency rather than a surface: this supplies the ancestor
        // those widgets look for without painting anything over the
        // Cupertino background.
        child: Material(
          type: .transparency,
          child: DefaultTextStyle(
            style: CupertinoTheme.of(context).textTheme.textStyle,
            child: _body(child),
          ),
        ),
      );
    }

    return Scaffold(
      // showAppBar alone; see the Cupertino branch above. The condition was
      // duplicated, so the bug was too.
      appBar: spec.showAppBar
          ? AppBar(
              title: spec.title == null ? null : _barTitle(spec.title!),
              centerTitle: spec.centerTitle,
              backgroundColor: _color(spec.appBarBackgroundColor),
            )
          : null,
      body: _body(child),
      backgroundColor: _color(spec.backgroundColor),
      extendBody: spec.extendBody,
      resizeToAvoidBottomInset: spec.resizeToAvoidBottomInset,
    );
  }

  /// The title in the bar, as the page's level-1 heading.
  ///
  /// It is what names the page. Both bars mark their title a header with no
  /// level, which the web draws as an `<h2>`, so every page with a bar had
  /// headings and none at level 1 -- and `dartvel build web` refused it for
  /// that, on every page of an application that used one.
  ///
  /// A bare Semantics rather than [DVModifier.semanticHeading], so the level
  /// lands on the bar's own node. The modifier merges its text into a node of
  /// its own, which is right in a page body and wrong here: it put the level
  /// on a child of the bar's route-naming header, and the web then drew
  /// neither node as a heading -- the page had none at all.
  Widget _barTitle(String title) =>
      Semantics(headingLevel: 1, child: DVText(title));

  Widget _body(Widget body) {
    // Inside the safe area, not outside it: a SelectionArea above would let a
    // drag begin in the notch or over the home indicator.
    // The page's preference, unless the deployment has decided otherwise.
    // A kiosk policy with textSelection: disabled has closed the question,
    // and a page declaring selectable: true is stating a preference rather
    // than overruling the device it is running on.
    // Nor on Studio's canvas, where a drag moves an element and a click
    // selects one: a selection area there fought both, and paints nothing.
    final bool selectable = spec.selectable &&
        !dvKioskBlocksTextSelection &&
        !DVPagePreviewScope.of(context);
    // A page covered by another route is not laid out, and a selection area
    // over it asked its text for sizes it did not have: a deep link to a page
    // pushed over another -- a book over its library, inside a tab -- threw
    // while building the page underneath. Selection there is off until the
    // page is on top again. The key keeps the page's state across the switch.
    final bool onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (onTop) _everOnTop = true;
    // The page the browser's find reads is the one on top.
    _onTop = onTop;
    // And the one a reader is looking at, which is a page view. Not on
    // Studio's canvas, where the page is a drawing of itself.
    if (onTop && !DVPagePreviewScope.of(context)) _schedulePageView();
    final Widget keyed = KeyedSubtree(key: _contentKey, child: body);
    // The arrow keys, Page Up, Page Down, Home, End and the space bar. Above
    // the page rather than inside it, so a focused control still gets its own
    // keys first and only what is left over scrolls -- and no page has to ask
    // for this, because a page a keyboard cannot move is a broken page rather
    // than a style.
    // The page's scroll view, which every page has without asking: a page
    // taller than the screen scrolls, and a page that scrolls itself or
    // fills the screen is left as it is. See page_viewport.dart. Not on
    // Studio's canvas, which draws the page as it is laid out.
    final Widget scrolled = spec.scroll && !DVPagePreviewScope.of(context)
        ? DVPageViewport(address: _pageAddress, onTop: onTop, child: keyed)
        : keyed;
    final Widget scrollable = DVKeyboardScroll(
      takesFocusFrom: selectable ? _selectionFocusNode : null,
      child: scrolled,
    );
    // And every other way somebody drives a page: a TV remote's D-pad and
    // select key, and one or two switches. On the same argument as the keys
    // above, and for the same reason no page asks for those -- a page one
    // input method cannot reach is a broken page rather than a style, and a
    // page somebody has to remember to wrap is unreachable on the days they
    // forget. Both are inert until they are needed: the switch keys are left
    // to the page until switch control is turned on, so an ordinary keyboard
    // user is never hijacked.
    // And the keyboard shortcuts set for the application in Studio, which
    // are nothing at all until somebody sets one. Not on Studio's canvas,
    // where the keys are Studio's.
    final Widget answering = DVPagePreviewScope.of(context)
        ? scrollable
        : DVStudioAppShortcuts(child: scrollable);
    final Widget reachable =
        DVHardwareKeys(child: DVSwitchControl(child: answering));
    final Widget selectionWrapped = selectable
        // Above the area: its copy action is overridable from its own
        // context upward, so this is where an override is found.
        ? Actions(
            actions: <Type, Action<Intent>>{CopySelectionTextIntent: _copy},
            child: SelectionArea(
            // A new area, not a changed one, when the browser's menu is
            // switched: Flutter's area has a different shape while that menu
            // is on, and changing shape in place left two selection
            // containers registered with it -- a null-check failure in a
            // release build when one of them left. The page beneath keeps its
            // state through _contentKey. See DVBrowserMenu.nativeMenuOn.
            key: _selectionAreaKeys[DVBrowserMenu.nativeMenuOn.value],
            // skipTraversal, because a SelectionArea is focusable and would
            // otherwise take the first tab stop on every page: the first Tab
            // went to the page instead of the first link, and every
            // subsequent one was off by one. It still takes focus when a
            // selection starts; it is simply not somewhere Tab stops.
            focusNode: _selectionFocusNode,
            contextMenuBuilder:
                (BuildContext context, SelectableRegionState selection) =>
                    DVTrackedSelectionMenu(
                      tracker: _menu,
                      region: selection,
                      child: _selectionMenu(context, selection),
                    ),
            // And told to the document, so the browser sees it too: see
            // selection_mirror.dart.
            onSelectionChanged: (SelectedContent? content) {
              _selected = content;
              DVSelectionMirror.write(content?.plainText);
            },
            child: _DVSelectionWhileOnTop(
              onTop: onTop,
              everOnTop: _everOnTop,
              // Esc beneath the selection area, which otherwise reports every
              // Esc handled and keeps it from the browser. See page_escape.dart.
              child: Actions(
                actions: <Type, Action<Intent>>{DismissIntent: _dismiss},
                // This selection menu offers the link items, so a link
                // under it leaves the menu to it rather than opening one
                // of its own over it.
                child: DVLinkMenuScope(child: reachable),
              ),
            ),
          ),
          )
        : reachable;
    // Tab and Shift+Tab reach the controls a lazy list has not built yet:
    // what is in the way is built before the focus moves on. See
    // lazy_traversal.dart. Round everything the page draws, layouts
    // included, so a footer is reached as well as the page.
    final Widget traversable = Actions(
      actions: <Type, Action<Intent>>{
        NextFocusIntent: _nextFocus,
        PreviousFocusIntent: _previousFocus,
      },
      child: selectionWrapped,
    );
    // Inside the safe area, the page's screen is the safe box. See
    // DVPageSafeBox: a page that sized itself from the screen ran under the
    // navigation bar by exactly the insets the SafeArea had taken away.
    // A page that does not shrink for the on-screen keyboard keeps the room
    // above the navigation bar while the keyboard covers the bar: Android then
    // reports the bar's padding as nothing, and the page grew under it, so
    // whatever sat on its bottom edge -- a dock, a bottom bar -- dropped by the
    // bar's height as the keyboard came up (owner, 25 Nov 2026, the Dev
    // Launcher's drawer search). Its insets are then measured from its own box.
    final bool keepsBox = !spec.resizeToAvoidBottomInset;
    final Widget safe = spec.safeArea
        ? SafeArea(
            maintainBottomViewPadding: keepsBox,
            child: DVPageSafeBox(
              keptBelow: keepsBox ? MediaQuery.viewPaddingOf(context).bottom : null,
              child: traversable,
            ),
          )
        : traversable;
    // The consent banner, over the page and outside its scroll view and its
    // layouts, so it sits at the bottom of the screen whatever the page is.
    // It was placed inside the page, where a layout's scroll view sized it to
    // the content and drew it at the end of a long page, out of sight. It is
    // the page alone in an application that declares no analytics, on
    // Studio's canvas, and on Studio's own screens.
    final Widget asked = DVPagePreviewScope.of(context) ||
            _pageAddress().path.startsWith('/__studio')
        ? safe
        : DVConsentBanner(child: safe);
    // The accessibility button, when the app opted into the controls and
    // left the button to the framework; not on Studio's canvas or screens,
    // like the consent banner.
    final bool floatsAccessibility = DVAccessibilityControls.instance.enabled &&
        DVAccessibilityControls.instance.floatingButton &&
        !DVPagePreviewScope.of(context) &&
        !_pageAddress().path.startsWith('/__studio');
    // What the application tracks through DV.progress, across the top of
    // the page, over whatever it is showing.
    final Widget framed = dvAccessibleTheme(context, Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        asked,
        if (floatsAccessibility) dvFloatingAccessibilityButton(),
        // Below the status bar or the notch, where it can be seen, on every
        // page: under the bar it was drawn where nobody could see it.
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            left: false,
            right: false,
            child: DVTrackedProgress(),
          ),
        ),
      ],
    ));
    if (!selectable || Theme.of(context).platform != TargetPlatform.iOS) {
      return framed;
    }
    // The strip iOS swipes back from, kept out of the selection area. The
    // area's drag recognizer entered the same gesture arena as the route's
    // back swipe and won it, so no selectable page -- every generated page,
    // by default -- could be swiped back from. A hit target over the strip
    // stops the pointer reaching the selection below it, and the route's own
    // detector, which sits above the page, still gets it.
    return Stack(
      fit: .passthrough,
      children: <Widget>[
        framed,
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: dvBackSwipeEdgeWidth,
          child: GestureDetector(
            behavior: .opaque,
            excludeFromSemantics: true,
          ),
        ),
      ],
    );
  }

  static DVPageShellMode _adaptiveShellMode(BuildContext context) {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS
        ? DVPageShellMode.cupertino
        : DVPageShellMode.material;
  }

  static Color? _color(int? value) => value == null ? null : Color(value);
}

class DvDataScope extends InheritedWidget {
  final Object? data;

  /// Runs the page's load again and redraws with the new value: what
  /// `context.refreshServerState()` calls. Null outside a route's loader.
  final Future<void> Function()? refresh;
  const DvDataScope({super.key, required this.data, this.refresh, required super.child});

  static DvDataScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DvDataScope>()!;

  @override
  bool updateShouldNotify(DvDataScope oldWidget) => data != oldWidget.data;
}

class const DvDataLoader({
  super.key,
  required final Future<Object?> Function() load,
  required final Widget child,
  final Widget? loading,
  final Widget? error,
  /// What the load depends on: the route's params and query. It runs again
  /// when this changes, and not when the page merely rebuilds with a new
  /// closure for [load].
  final Object? dependsOn,
}) extends StatefulWidget {
  @override
  State<DvDataLoader> createState() => _DvDataLoaderState();
}

class _DvDataLoaderState extends State<DvDataLoader> {
  late Future<Object?> _future;
  // The value a refresh produced. Kept apart from the future so a refresh
  // redraws the page in place, with the old value until the new one
  // arrives, rather than going back to the loading companion.
  Object? _refreshed;
  bool _hasRefreshed = false;
  bool _holdingFirstFrame = false;
  bool _releaseScheduled = false;
  // The build's semantics read waits while this is held. A route's page is a
  // deferred library, and while it is on the way, or compiling, the route
  // shows only its loading state: no request is out, nothing new is fetched
  // and the text is the shell's, which a read that waits for the page to hold
  // still takes for a page at rest. Held from the moment the load starts
  // until the frame that draws its result.
  DVCaptureHold? _captureHold;
  bool _captureReleaseScheduled = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    if (dvHoldWebFirstFrame && !binding.firstFrameRasterized) {
      dvWatchWebFirstFrame();
      binding.deferFirstFrame();
      _holdingFirstFrame = true;
    }
    _captureHold = DVCaptureHold.begin();
    _future = widget.load();
  }

  @override
  void didUpdateWidget(DvDataLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.dependsOn != oldWidget.dependsOn) {
      _captureHold ??= DVCaptureHold.begin();
      _future = widget.load();
      _hasRefreshed = false;
    }
  }

  /// Lets the capture read once the frame that draws the loaded page (or its
  /// error) is on screen.
  void _releaseCaptureAfterFrame() {
    if (_captureHold == null || _captureReleaseScheduled) return;
    _captureReleaseScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureReleaseScheduled = false;
      _captureHold?.release();
      _captureHold = null;
    });
  }

  Future<void> _refresh() async {
    final Object? value = await widget.load();
    if (!mounted) return;
    setState(() {
      _refreshed = value;
      _hasRefreshed = true;
    });
  }

  void _releaseFirstFrame() {
    if (!_holdingFirstFrame) return;
    _holdingFirstFrame = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void dispose() {
    _releaseFirstFrame();
    _captureHold?.release();
    _captureHold = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Object?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return widget.loading ?? const DvDefaultLoading();
        }
        _releaseCaptureAfterFrame();
        // The engine's first-frame event removes the server's picture. A
        // loading shell is not that picture: wait until the page (including
        // its deferred code) has laid out, or its error page is ready.
        if (_holdingFirstFrame && !_releaseScheduled) {
          _releaseScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _releaseScheduled = false;
            if (mounted) _releaseFirstFrame();
          });
        }
        if (snapshot.hasError) {
          return widget.error ?? const DvDefaultError();
        }
        return DvDataScope(
          data: _hasRefreshed ? _refreshed : snapshot.data,
          refresh: _refresh,
          child: widget.child,
        );
      },
    );
  }
}

class DartvelSeo extends StatelessWidget {
  final SeoProps props;
  final SeoProps defaults;
  final Widget child;

  const DartvelSeo({
    super.key,
    required this.props,
    required this.defaults,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    // A page drawn on Studio's canvas is not the page being visited: the
    // tab's title and meta tags stay Studio's.
    if (kIsWeb && !DVPagePreviewScope.of(context)) {
      final merged = defaults.merge(props);
      seo_platform.applySeo(merged);
      DVSeoCardPage.appDefaults = defaults.card;
      DVSeoCardPage.current = DVSeoCardPage(
        title: merged.title,
        description: merged.description,
        siteName: merged.siteName,
        pageImage: props.imageUrl,
        card: merged.card,
      );
    }
    return child;
  }
}

CustomTransitionPage<T> dvTransitionPage<T>({
  LocalKey? key,
  required Widget child,
  required PageTransitionSpec spec,
}) {
  if (spec.type == DvTransition.none) {
    return _DVTransitionPage<T>(
      key: key,
      child: child,
      transitionsBuilder: (c, a, sA, ch) => ch,
      transitionDuration: spec.duration,
      reverseTransitionDuration: spec.duration,
    );
  }

  Widget builder(
      BuildContext c, Animation<double> a, Animation<double> sA, Widget ch) {
    // The next page simply appears for a reader who asked for less motion,
    // or where the app turned motion off. Opacity and transform only
    // otherwise, so a page never reflows while it arrives.
    if (!DVMotion.allowed(c)) return ch;
    final curved = CurvedAnimation(parent: a, curve: spec.curve);
    switch (spec.type) {
      case DvTransition.fade:
        return FadeTransition(opacity: curved, child: ch);
      case DvTransition.slideLeft:
        return SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero)
                  .animate(curved),
          child: ch,
        );
      case DvTransition.slideUp:
        return SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
                  .animate(curved),
          child: ch,
        );
      case DvTransition.scale:
        return ScaleTransition(
          scale: Tween<double>(begin: 0.98, end: 1).animate(curved),
          child: ch,
        );
      case DvTransition.sharedAxis:
        final fade = FadeTransition(opacity: curved, child: ch);
        return SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
                  .animate(curved),
          child: fade,
        );
      case DvTransition.none:
        return ch;
    }
  }

  return _DVTransitionPage<T>(
    key: key,
    child: child,
    transitionsBuilder: builder,
    transitionDuration: spec.duration,
    reverseTransitionDuration: spec.duration,
  );
}

/// A [CustomTransitionPage] whose route takes no time at all when the reader
/// has asked for less movement (Remove animations, iOS Reduce Motion or the
/// application's override): the page is there on the next frame, in its
/// final place, and leaves the same way.
///
/// go_router's own route reads the duration from the page, fixed when the
/// page was built, with no context to ask; this route asks the navigator's
/// context as it is pushed and popped.
class _DVTransitionPage<T> extends CustomTransitionPage<T> {
  const _DVTransitionPage({
    super.key,
    required super.child,
    required super.transitionsBuilder,
    super.transitionDuration,
    super.reverseTransitionDuration,
  });

  @override
  PageRoute<T> createRoute(BuildContext context) => _DVTransitionRoute<T>(this);
}

class _DVTransitionRoute<T> extends PageRoute<T> {
  _DVTransitionRoute(_DVTransitionPage<T> page) : super(settings: page);

  _DVTransitionPage<T> get _page => settings as _DVTransitionPage<T>;

  bool get _still {
    final BuildContext? context = navigator?.context;
    return context != null && dvReducedMotion(context, listen: false);
  }

  @override
  Color? get barrierColor => _page.barrierColor;

  @override
  String? get barrierLabel => _page.barrierLabel;

  @override
  bool get barrierDismissible => _page.barrierDismissible;

  @override
  Duration get transitionDuration =>
      _still ? Duration.zero : _page.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      _still ? Duration.zero : _page.reverseTransitionDuration;

  @override
  bool get maintainState => _page.maintainState;

  @override
  bool get fullscreenDialog => _page.fullscreenDialog;

  @override
  bool get opaque => _page.opaque;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) =>
      Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: _page.child,
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      // Drawn at its end state too, in case the setting came on while the
      // route was already moving.
      dvReducedMotion(context)
          ? child
          : _page.transitionsBuilder(context, animation, secondaryAnimation, child);
}

class DvDefaultLoading extends StatelessWidget {
  const DvDefaultLoading({super.key});

  @override
  Widget build(BuildContext context) {
    // The bar across the top, as the web page has before its first frame:
    // a spinner in the middle of an empty page reads as the page, where a
    // bar reads as the page on its way.
    return const Align(
      alignment: .topCenter,
      child: DVTopProgressBar(),
    );
  }
}

class DvDefaultError extends StatelessWidget {
  final String? message;
  const DvDefaultError({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    final text = message ?? 'Something went wrong';
    return DVBox.list([
      const Icon(Icons.error_outline, color: Colors.redAccent),
      const SizedBox(height: 8),
      DVText(text),
    ]);
  }
}

class DvI18nScope extends InheritedWidget {
  final String localeTag;

  const DvI18nScope({
    super.key,
    required this.localeTag,
    required super.child,
  });

  /// The tag as a [Locale].
  ///
  /// Delegates rather than parsing again: this had its own copy, so the same
  /// tag could resolve one way here and another through [DvI18n].
  Locale get locale => DvI18n.parseLocale(localeTag);

  static DvI18nScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DvI18nScope>()!;

  @override
  bool updateShouldNotify(DvI18nScope oldWidget) =>
      localeTag != oldWidget.localeTag;
}

class LocaleTag {
  static const enUS = LocaleTag('en-US');
  static const frFR = LocaleTag('fr-FR');

  final String value;

  const LocaleTag(this.value);

  Locale get locale => DvI18n.parseLocale(value);

  bool get isRightToLeft {
    final language = value.split(RegExp('[-_]')).first.toLowerCase();
    return const <String>{
      'ar',
      'fa',
      'he',
      'ps',
      'ur',
      'yi',
    }.contains(language);
  }

  @override
  String toString() => value;
}

/// A translation key, typed rather than a bare string.
///
/// No `==` override, and that is load-bearing rather than an omission. Dart
/// refuses a key without primitive equality in a const map -- "does not have a
/// primitive equality" -- so overriding it made the catalogue shape the spec
/// documents impossible to write:
///
///     const DVTranslationCatalog(
///       messages: <DVTranslationKey, String>{AppText.settingsTitle: '...'},
///     )
///
/// Const instances canonicalise, so two `const DVTranslationKey('a')` are
/// identical and compare equal anyway. Keys built at runtime are matched by
/// value instead, because the catalogue is indexed by [value] when it is
/// loaded rather than looked up by object.
class DVTranslationKey {
  final String value;

  const DVTranslationKey(this.value);

  @override
  String toString() => value;
}

class DVTranslationCatalog {
  final LocaleTag locale;
  final Map<DVTranslationKey, String> messages;
  final Map<DVTranslationKey, DVPluralForms> plurals;

  const DVTranslationCatalog({
    required this.locale,
    this.messages = const <DVTranslationKey, String>{},
    this.plurals = const <DVTranslationKey, DVPluralForms>{},
  });
}

/// The plural forms a message has, in one language.
///
/// The CLDR categories, not English's. This used to offer zero/one/other and
/// select with `count == 1`, so every catalogue was really an English
/// catalogue: a French app rendered "0 messages" where French writes "0
/// message", and Polish -- which needs one, few and many chosen by the last
/// one or two digits -- could not be written correctly at all.
class DVPluralForms {
  /// An explicit override for "no messages", not a CLDR category in most
  /// languages. Left unset, 0 takes whatever the language's rule says.
  final String zero;

  final String one;
  final String two;
  final String few;
  final String many;
  final String other;

  const DVPluralForms({
    required this.other,
    this.zero = '',
    this.one = '',
    this.two = '',
    this.few = '',
    this.many = '',
  });

  /// The form for [count] in [locale].
  ///
  /// Falls back to [other] when the catalogue has no string for the category
  /// the language selected. A Polish catalogue written before anyone knew
  /// about `few` should read awkwardly rather than render nothing --
  /// [missingFor] is how a build finds that instead.
  String select(num count, {String locale = 'en'}) {
    // Checked before the language rule, because it is an override rather than
    // a category: "no messages" is a nicer English string than "0 messages",
    // and a catalogue that asks for it means it.
    if (count == 0 && zero.isNotEmpty) return zero;

    final DVPluralCategory category =
        dvPluralCategory(locale: locale, count: count);

    final String selected = switch (category) {
      DVPluralCategory.zero => zero,
      DVPluralCategory.one => one,
      DVPluralCategory.two => two,
      DVPluralCategory.few => few,
      DVPluralCategory.many => many,
      DVPluralCategory.other => other,
    };
    return selected.isNotEmpty ? selected : other;
  }

  /// The categories [locale] needs that this catalogue does not provide.
  ///
  /// So strict mode can fail a build rather than shipping a Polish string that
  /// silently reads as the wrong word on most numbers.
  Set<DVPluralCategory> missingFor(String locale) {
    final Set<DVPluralCategory> missing = <DVPluralCategory>{};
    for (final DVPluralCategory category in dvPluralCategoriesFor(locale)) {
      final String form = switch (category) {
        DVPluralCategory.zero => zero,
        DVPluralCategory.one => one,
        DVPluralCategory.two => two,
        DVPluralCategory.few => few,
        DVPluralCategory.many => many,
        DVPluralCategory.other => other,
      };
      // `other` is required by the constructor, so it is never missing; every
      // language uses it, and reporting it would make every catalogue look
      // incomplete.
      if (form.isEmpty && category != DVPluralCategory.other) {
        missing.add(category);
      }
    }
    return missing;
  }
}

/// A mail message as translation keys, rendered per recipient locale.
///
/// The i18n section promises localised mail and notification templates and
/// the mail layer took a finished subject and body, so every application
/// either sent English to everyone or built its own per-locale rendering
/// beside the catalogue that already held the translations.
class DVMailTemplate {
  const DVMailTemplate({required this.subject, required this.text, this.html});

  final DVTranslationKey subject;
  final DVTranslationKey text;
  final DVTranslationKey? html;
}

/// A notification as translation keys, rendered per recipient locale.
///
/// The other channels' half of localised templates: in-app, push and the
/// rest, where DV.Notifications.send took a finished title and body and a
/// French user got whatever the developer wrote in English.
class DVNotificationTemplate {
  const DVNotificationTemplate({required this.title, required this.body});

  final DVTranslationKey title;
  final DVTranslationKey body;
}

/// Rendering a [DVNotificationTemplate] through [DV.I18n].
extension DVNotificationTemplating on DVNotificationsService {
  /// Sends [template] to [recipient], rendered in [locale] (the current one
  /// when null) with [args] interpolated. Strict: a missing translation is an
  /// error rather than a notification whose title is a key name.
  /// Returns what each channel did, the same as [DVNotificationsService.send].
  /// A void return could not tell a caller whether the translated message
  /// reached anybody, which for a notification is the only question.
  Future<DVNotificationDelivery> sendTemplate(
    String recipient,
    DVNotificationTemplate template, {
    LocaleTag? locale,
    Map<String, String> args = const <String, String>{},
    Map<String, String> data = const <String, String>{},
    List<DVNotificationChannel> channels = const <DVNotificationChannel>[DVNotificationChannel.inApp],
  }) async {
    final DVI18n i18n = DV.I18n;
    final DVNotificationMessage message = DVNotificationMessage(
      title: i18n.t(template.title, args: args, locale: locale, strict: true),
      body: i18n.t(template.body, args: args, locale: locale, strict: true),
      data: data,
      channels: channels,
    );
    return send(recipient, message);
  }
}

/// Rendering a [DVMailTemplate] through [DV.I18n].
///
/// Lives here rather than in dartvel_core because the catalogue does. Strict:
/// a missing translation for the recipient's locale is an error, because the
/// silent alternative is an email whose subject is the key name.
extension DVMailTemplating on DVNotificationMail {
  /// Sends [template] to [to], rendered in [locale] (the current locale when
  /// null) with [args] interpolated the way a page's strings are.
  Future<void> sendTemplate(
    DVMailTemplate template, {
    required DVMailAddress from,
    required List<DVMailAddress> to,
    LocaleTag? locale,
    Map<String, String> args = const <String, String>{},
    DVMailPriority priority = DVMailPriority.normal,
    Map<String, String> headers = const <String, String>{},
  }) async {
    // async, so a missing translation is a failed future a caller awaits and
    // catches, rather than a synchronous throw from inside the argument list
    // of whatever awaited it.
    final DVI18n i18n = DV.I18n;
    final DVMailMessage message = DVMailMessage(
      from: from,
      to: to,
      subject: i18n.t(template.subject, args: args, locale: locale, strict: true),
      text: i18n.t(template.text, args: args, locale: locale, strict: true),
      html: template.html == null
          ? null
          : i18n.t(template.html!, args: args, locale: locale, strict: true),
      priority: priority,
      headers: headers,
    );
    await send(message);
  }

  /// Sends [template] to recipients who read different languages: one
  /// message per locale, addressed to everyone in it, rather than one per
  /// recipient or one for everyone.
  Future<void> sendTemplateTo(
    DVMailTemplate template, {
    required DVMailAddress from,
    required Map<DVMailAddress, LocaleTag> recipients,
    Map<String, String> args = const <String, String>{},
    DVMailPriority priority = DVMailPriority.normal,
    Map<String, String> headers = const <String, String>{},
  }) async {
    final Map<String, List<DVMailAddress>> byLocale = <String, List<DVMailAddress>>{};
    final Map<String, LocaleTag> tags = <String, LocaleTag>{};
    for (final MapEntry<DVMailAddress, LocaleTag> e in recipients.entries) {
      byLocale.putIfAbsent(e.value.value, () => <DVMailAddress>[]).add(e.key);
      tags[e.value.value] = e.value;
    }
    // Rendered for every locale before anything is sent, so a missing
    // translation for one group does not leave the others half-delivered.
    final List<Future<void> Function()> sends = <Future<void> Function()>[];
    for (final MapEntry<String, List<DVMailAddress>> group in byLocale.entries) {
      final LocaleTag locale = tags[group.key]!;
      final DVI18n i18n = DV.I18n;
      final DVMailMessage message = DVMailMessage(
        from: from,
        to: group.value,
        subject: i18n.t(template.subject, args: args, locale: locale, strict: true),
        text: i18n.t(template.text, args: args, locale: locale, strict: true),
        html: template.html == null
            ? null
            : i18n.t(template.html!, args: args, locale: locale, strict: true),
        priority: priority,
        headers: headers,
      );
      sends.add(() => send(message));
    }
    for (final Future<void> Function() s in sends) {
      await s();
    }
  }
}

class DVI18n {
  static LocaleTag _currentLocale = LocaleTag.enUS;

  /// Indexed by the key's string, not by the key object.
  ///
  /// DVTranslationKey has no `==` override, so two instances with the same
  /// string are equal only when both are const. Indexing by value means a key
  /// read from a config file or a database column resolves like a generated
  /// one, instead of silently missing every lookup and rendering its own name.
  static final Map<String, Map<String, String>> _messages =
      <String, Map<String, String>>{};
  static final Map<String, Map<String, DVPluralForms>> _plurals =
      <String, Map<String, DVPluralForms>>{};

  /// Interface text changed in Studio, by locale and key, as the server
  /// answers it (`/_dartvel/i18n/<locale>.json`, or the block it writes into
  /// the page). Consulted before the loaded catalogues.
  static final Map<String, Map<String, String>> _serverText =
      <String, Map<String, String>>{};
  static final Map<String, String> _serverVersions = <String, String>{};

  const DVI18n();

  /// Applies one language's changed interface text, as the server answers
  /// it: `{"locale", "version", "messages": {key: text}}`. True when
  /// anything changed, so the caller knows to rebuild; a body that is not
  /// that shape changes nothing. The framework calls this; an application
  /// does not need to.
  bool applyServerText(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return false;
    }
    if (decoded is! Map ||
        decoded['locale'] is! String ||
        decoded['messages'] is! Map) {
      return false;
    }
    final String locale = decoded['locale'] as String;
    final String version = '${decoded['version'] ?? ''}';
    if (version.isNotEmpty && _serverVersions[locale] == version) return false;
    _serverVersions[locale] = version;
    _serverText[locale] = <String, String>{
      for (final MapEntry<Object?, Object?> e
          in (decoded['messages'] as Map).entries)
        if (e.value is String) '${e.key}': e.value as String,
    };
    return true;
  }

  /// The version of [locale]'s changed interface text this app holds, or
  /// null when it holds none.
  String? serverTextVersion(String locale) => _serverVersions[locale];

  /// The changed text for [key] in [locale]: the exact tag, then its
  /// language (`fr` for `fr-FR`).
  String? _changed(String locale, String key) =>
      _serverText[locale]?[key] ??
      _serverText[locale.split(RegExp('[-_]')).first]?[key];


  LocaleTag get currentLocale => _currentLocale;

  TextDirection get textDirection =>
      _currentLocale.isRightToLeft ? TextDirection.rtl : TextDirection.ltr;

  void useLocale(LocaleTag locale) {
    if (_currentLocale.value == locale.value) return;
    _currentLocale = locale;
    // The new language's text changed in Studio, if the server has any.
    unawaited(dvLoadInterfaceText());
  }

  void load(DVTranslationCatalog catalog) {
    _messages[catalog.locale.value] = <String, String>{
      for (final MapEntry<DVTranslationKey, String> entry
          in catalog.messages.entries)
        entry.key.value: entry.value,
    };
    _plurals[catalog.locale.value] = <String, DVPluralForms>{
      for (final MapEntry<DVTranslationKey, DVPluralForms> entry
          in catalog.plurals.entries)
        entry.key.value: entry.value,
    };
  }

  void loadAll(Iterable<DVTranslationCatalog> catalogs) {
    for (final catalog in catalogs) {
      load(catalog);
    }
  }

  String t(
    DVTranslationKey key, {
    Map<String, String> args = const <String, String>{},
    LocaleTag? locale,
    bool strict = false,
  }) {
    final selected = locale ?? _currentLocale;
    // One formatter for every message, changed in Studio or compiled in, so a
    // key reads the same either way: ICU placeholders, plural and select.
    final String? template =
        _changed(selected.value, key.value) ?? _messages[selected.value]?[key.value];
    if (template == null) {
      if (strict) {
        throw StateError(
          'Missing Dartvel translation "${key.value}" for ${selected.value}.',
        );
      }
      return key.value;
    }
    return dvFormatMessage(template, args: args, locale: selected.value);
  }

  String translate(
    DVTranslationKey key, {
    Map<String, String> args = const <String, String>{},
    LocaleTag? locale,
    bool strict = false,
  }) {
    return t(key, args: args, locale: locale, strict: strict);
  }

  String plural(
    DVTranslationKey key,
    num count, {
    Map<String, String> args = const <String, String>{},
    LocaleTag? locale,
    bool strict = false,
  }) {
    final selected = locale ?? _currentLocale;
    final pluralArgs = <String, String>{
      ...args,
      'count': formatNumber(count, locale: selected),
    };
    final String? changed = _changed(selected.value, key.value);
    if (changed != null) {
      return dvFormatMessage(changed,
          args: pluralArgs, count: count, locale: selected.value);
    }
    final forms = _plurals[selected.value]?[key.value];
    if (forms == null) {
      if (strict) {
        throw StateError(
          'Missing Dartvel plural "${key.value}" for ${selected.value}.',
        );
      }
      return key.value;
    }
    // The locale goes in, or the CLDR rules cannot be applied and every
    // catalogue falls back to English's one/other.
    return dvFormatMessage(
      forms.select(count, locale: selected.value),
      args: pluralArgs,
      count: count,
      locale: selected.value,
    );
  }

  String formatNumber(num value, {LocaleTag? locale}) {
    final selected = locale ?? _currentLocale;
    final raw = value is int ? value.toString() : value.toStringAsFixed(2);
    final parts = raw.split('.');
    final separator = selected.value.startsWith('fr') ? ' ' : ',';
    final whole = parts.first;
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      final remaining = whole.length - i;
      buffer.write(whole[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(separator);
      }
    }
    if (parts.length > 1) {
      buffer.write(selected.value.startsWith('fr') ? ',' : '.');
      buffer.write(parts[1]);
    }
    return buffer.toString();
  }

  String formatCurrency(
    num value, {
    String code = 'USD',
    LocaleTag? locale,
  }) {
    final selected = locale ?? _currentLocale;
    final formatted = formatNumber(value, locale: selected);
    if (selected.value.startsWith('fr')) return '$formatted $code';
    return '$code $formatted';
  }

  String formatDate(DateTime value, {LocaleTag? locale}) {
    final selected = locale ?? _currentLocale;
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    final year = value.year.toString().padLeft(4, '0');
    if (selected.value.startsWith('fr')) return '$day/$month/$year';
    return '$month/$day/$year';
  }

  void reset() {
    _currentLocale = LocaleTag.enUS;
    _messages.clear();
    _plurals.clear();
    _serverText.clear();
    _serverVersions.clear();
  }

}

class DVAccessibilityCheck {
  final String name;
  final bool passed;
  final String message;

  const DVAccessibilityCheck({
    required this.name,
    required this.passed,
    required this.message,
  });
}

class DVContrastCheck extends DVAccessibilityCheck {
  final double ratio;
  final double requiredRatio;

  const DVContrastCheck({
    required super.name,
    required super.passed,
    required super.message,
    required this.ratio,
    required this.requiredRatio,
  });
}

class DVTappableTargetCheck extends DVAccessibilityCheck {
  final Size size;
  final Size minimumSize;

  const DVTappableTargetCheck({
    required super.name,
    required super.passed,
    required super.message,
    required this.size,
    required this.minimumSize,
  });
}

class DVAccessibilityReport {
  final List<DVAccessibilityCheck> checks;

  const DVAccessibilityReport(this.checks);

  bool get passed => checks.every((check) => check.passed);

  List<DVAccessibilityCheck> get failures =>
      List<DVAccessibilityCheck>.unmodifiable(
          checks.where((check) => !check.passed));
}

class DVAccessibility {
  /// Null means "no application override", not "off".
  ///
  /// This used to be a plain `false`, which made the getter report that the
  /// reader wanted motion unless the application had remembered to say
  /// otherwise -- so an operating-system reduce-motion setting was ignored by
  /// every app that did not explicitly wire it up. The platform is the source
  /// of truth; an application may override it, and can now take that override
  /// back off again.
  ///
  /// The platform answers through either of its settings: Remove animations
  /// (Android, and the web's prefers-reduced-motion) or Reduce Motion (iOS,
  /// which Flutter 3.50 reports separately and its own animations ignore).
  const DVAccessibility();

  bool get reducedMotion => dvPlatformReducedMotion();

  /// Switch control, on or off, for the whole application. See
  /// [DVSwitchControl] and [DVAccessibilityToggle].
  DVSwitchControlState get switchControl => DVAccessibilitySwitchControl.state;

  /// The reader's text size, high contrast and reduced motion, chosen in the
  /// accessibility panel (`dartvel.accessibility.defaultControls`). See
  /// [DVAccessibilityControls] and [DVAccessibilityButton].
  DVAccessibilityControls get controls => DVAccessibilityControls.instance;

  /// The device's speech engines, for voice mode: whether it can speak or
  /// listen, its voices, and speaking and listening. See [DVSpeech].
  DVSpeech get speech => DVSpeech.instance;

  void useReducedMotion(bool value) {
    dvReducedMotionOverride = value;
  }

  /// Drops the override and goes back to following the platform.
  void clearReducedMotion() {
    dvReducedMotionOverride = null;
  }

  DVContrastCheck contrast({
    required Color foreground,
    required Color background,
    double requiredRatio = 4.5,
    String name = 'contrast',
  }) {
    final ratio = _contrastRatio(foreground, background);
    final passed = ratio >= requiredRatio;
    return DVContrastCheck(
      name: name,
      passed: passed,
      message: passed
          ? 'Contrast ratio ${ratio.toStringAsFixed(2)} passes.'
          : 'Contrast ratio ${ratio.toStringAsFixed(2)} is below '
              '${requiredRatio.toStringAsFixed(2)}.',
      ratio: ratio,
      requiredRatio: requiredRatio,
    );
  }

  DVTappableTargetCheck tapTarget({
    required Size size,
    Size minimumSize = const Size(48, 48),
    String name = 'tapTarget',
  }) {
    final passed =
        size.width >= minimumSize.width && size.height >= minimumSize.height;
    return DVTappableTargetCheck(
      name: name,
      passed: passed,
      message: passed
          ? 'Tap target ${size.width}x${size.height} passes.'
          : 'Tap target ${size.width}x${size.height} is smaller than '
              '${minimumSize.width}x${minimumSize.height}.',
      size: size,
      minimumSize: minimumSize,
    );
  }

  DVAccessibilityReport report(Iterable<DVAccessibilityCheck> checks) {
    return DVAccessibilityReport(List<DVAccessibilityCheck>.unmodifiable(
      checks,
    ));
  }

  double _contrastRatio(Color a, Color b) {
    final first = a.computeLuminance();
    final second = b.computeLuminance();
    final lighter = math.max(first, second);
    final darker = math.min(first, second);
    return (lighter + 0.05) / (darker + 0.05);
  }
}

class DvI18n {
  static String normalize(String? raw, List<String> allowed, String fallback) {
    final tag = (raw ?? '').trim();
    if (tag.isEmpty) return fallback;
    for (final a in allowed) {
      if (a.toLowerCase() == tag.toLowerCase()) return a;
    }
    return allowed.isEmpty ? (tag.isNotEmpty ? tag : fallback) : fallback;
  }

  /// A BCP 47 language tag as a [Locale].
  ///
  /// The subtag after the language is not always a region. Four letters make
  /// it a script -- `zh-Hant`, `sr-Latn` -- while a region is two letters or
  /// three digits. Reading a script as a region produces a locale whose
  /// country code is `Hant`, which throws nothing and quietly fails to match
  /// any supported locale, so the app falls back to its default language
  /// looking as though it resolved one.
  ///
  /// Case is normalised to the conventional spelling because Flutter compares
  /// locales by exact subtag, so `en-us` has to land where `en-US` does.
  static Locale parseLocale(String tag) {
    final parts = tag
        .replaceAll('_', '-')
        .split('-')
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return const Locale('en');

    final language = parts.first.toLowerCase();
    String? script;
    String? country;

    for (final String part in parts.skip(1)) {
      if (script == null && part.length == 4 && _isAlpha(part)) {
        script = '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}';
      } else if (country == null &&
          ((part.length == 2 && _isAlpha(part)) ||
              (part.length == 3 && _isDigits(part)))) {
        country = part.toUpperCase();
      }
      // Anything else is a variant or extension, which a Locale cannot hold.
    }

    if (script == null && country == null) return Locale(language);
    return Locale.fromSubtags(
      languageCode: language,
      scriptCode: script,
      countryCode: country,
    );
  }

  static bool _isAlpha(String value) =>
      value.codeUnits.every((int unit) =>
          (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A));

  static bool _isDigits(String value) =>
      value.codeUnits.every((int unit) => unit >= 0x30 && unit <= 0x39);

  static void updateLang(BuildContext context, String param, String newLang) {
    final router = GoRouter.of(context);
    final state = GoRouterState.of(context);
    final uri = state.uri;
    final qp = Map<String, String>.from(uri.queryParameters);
    qp[param] = newLang;
    final newUri = uri.replace(queryParameters: qp);
    router.go(newUri.toString());
  }
}


/// Desktop operating systems, where the machine is a desktop whatever size its
/// window is.
const Set<String> _dvDesktopPlatforms = <String>{'linux', 'macos', 'windows'};

/// Platforms that are televisions, whatever their screen reports.
///
/// A 4K television is wide, so a width-derived answer calls it a desktop — or,
/// on tvOS, a tablet. It is neither: it is driven by a remote control, and an
/// application that takes the touch path there has no focus traversal and tap
/// targets sized for fingers.
///
/// `appletv` is here as well as `tvos` because the platform getters compare
/// against that spelling. Nothing ever produced it, which is part of why a
/// tvOS build reported itself as an iOS tablet.
const Set<String> _dvTelevisionPlatforms = <String>{
  'tvos',
  'appletv',
  'androidtv',
  'tizen',
  'webos',
  'fireos',
};

/// Whether [platform] is a headset build: `horizon` (Meta Quest, Horizon OS)
/// or `visionos` (Apple Vision Pro). Both present a Dartvel app as a 2D panel.
bool dvIsHeadsetPlatform(String platform) =>
    platform == 'horizon' || platform == 'visionos';

/// Whether [platform] runs Android, whatever it is called: Fire OS and
/// Horizon OS are both Android builds.
bool dvIsAndroidFamily(String platform) =>
    platform == 'android' || platform == 'fireos' || platform == 'horizon';

/// Whether [platform] runs the iOS app: an iPhone or iPad, or Vision Pro
/// running it as Designed for iPad. Not tvOS, which is its own embedder.
bool dvIsIOSFamily(String platform) => platform == 'ios' || platform == 'visionos';

/// What kind of device this is.
///
/// Separated from [DVPlatform] so it can be asserted on directly, and because
/// getting it wrong is invisible until an application takes a layout branch on
/// the wrong platform.
///
/// It used to answer from [breakpoint] alone, which meant the same desktop
/// application reported a different device depending on how wide its window
/// was. Running the example on two platforms and comparing the screenshots
/// showed it plainly: Linux at 1280px said `desktop`, Windows at 1024px said
/// `tablet`. Same framework, same app, same class of machine — the only
/// difference was the window, and anything branching on the result took the
/// tablet path on Windows.
///
/// Width is the right input for *layout*, which is what [breakpoint] remains
/// for and which is unchanged. It is the wrong input for what the device is.
String dvDeviceTypeFor({
  required String platform,
  required String breakpoint,
  bool isTV = false,
  bool isWatch = false,
  bool isWeb = false,
  bool isFoldable = false,
}) {
  // A headset first: Horizon OS reports Android and Vision Pro an iPad-sized
  // iOS window, so without this both read as a tablet.
  if (dvIsHeadsetPlatform(platform)) return 'headset';
  // The explicit kinds first: a television is a television at any width, and
  // calling it a desktop would send an application down the pointer-and-window
  // path on a device driven by a remote control.
  if (isTV || _dvTelevisionPlatforms.contains(platform)) return 'tv';
  if (isWatch) return 'watch';
  if (isWeb) return 'web';

  // The platform, before the window. A desktop OS is a desktop however narrow
  // the window has been dragged.
  if (_dvDesktopPlatforms.contains(platform)) return 'desktop';

  // On a mobile OS the screen genuinely is the signal, because the same system
  // runs on both phones and tablets.
  if (breakpoint == 'desktop' || breakpoint == 'tablet') return 'tablet';
  if (isFoldable) return 'foldable';
  return 'phone';
}

/// A module's own `DV.global` registry.
///
/// The specification gives modules scoped globals and adds no separate
/// dependency-injection primitive: a module's registry is the application's,
/// under the module's namespace. Two modules that each keep a Cart keep two
/// carts, which is what the namespace is for.
///
/// An extension rather than a method on DVModule: the registry lives in
/// dartvel_flutter and the module type in dartvel_core, and a core type
/// reaching up into the framework would be the dependency the other way
/// round.
extension DVModuleGlobals on DVModule {
  /// Registers [instance] in this module's namespace, or reads what the
  /// module shares.
  ///
  /// This accessor is the view from outside the module, so what it can read
  /// is what the declarations say crosses the boundary: a global the module
  /// exports, out of the module's own registry, or one the parent lets it
  /// inherit, out of the application's. Anything else throws naming the
  /// declaration that would allow it -- module code reading its own private
  /// globals asks its own registry directly.
  ///
  /// Reading something never registered throws too, as it does for the
  /// application's own globals: a null that spreads is worse than a mistake
  /// seen where it is made.
  T global<T>([T? instance]) {
    if (instance != null) return DV.global<T>(instance, id);
    final String name = dvGlobalName(T);
    if (exportedGlobals.contains(name)) return DV.global<T>(null, id);
    // What is inherited comes from the parent by definition; a module's own
    // value of that type is not what the declaration asked for.
    if (inheritedGlobals.contains(name)) return DV.global<T>(null);
    throw StateError(
      'Global $name of type $T is not shared by module $id. A module\'s '
      'globals are its own: add globals: { export: [$name] } under '
      'dartvel.module in the module\'s pubspec.yaml to share it, or '
      'globals: { inherit: [$name] } under dartvel.modules.$id in this '
      'application\'s pubspec.yaml to hand this one down to it.',
    );
  }
}

/// The name a global is declared by: the lowerCamel form of its type.
///
/// `export: [cart]` names `Cart`, which is how the declaration reads in the
/// specification and how anyone would write it down.
String dvGlobalName(Type type) {
  final String name = type.toString().split('<').first.trim();
  if (name.isEmpty) return name;
  return name[0].toLowerCase() + name.substring(1);
}

/// Ctrl+C (Cmd+C) on a page: the selected text to the clipboard, and nothing
/// at all when nothing is selected.
///
/// Flutter's selection area wrote its selection on every copy, and after a
/// click left an empty one that was an empty string over whatever the reader
/// had copied before (checked on dartvel.dev, 16 Nov 2026). Every browser and
/// editor leaves the clipboard alone then, and so does this. With text
/// selected it hands the copy back to the area's own action, unchanged.
class _DVPageCopyAction extends Action<CopySelectionTextIntent> {
  _DVPageCopyAction(this.selected);

  /// What the page has selected, as its selection area last reported it.
  final SelectedContent? Function() selected;

  @override
  Object? invoke(CopySelectionTextIntent intent) {
    final String text = selected()?.plainText ?? '';
    if (text.isEmpty) return null;
    return callingAction?.invoke(intent);
  }
}
