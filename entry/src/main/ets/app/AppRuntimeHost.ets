// Main runtime state holder for the phone app shell.
// It coordinates navigation, server selection, overlays, WebView state, and feature services.
import common from '@ohos.app.ability.common';
import web_webview from '@ohos.web.webview';
import { commentManager } from '@kit.AppGalleryKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { HaServerItem } from '../models/HaServerItem';
import { UrlGuardResult } from '../models/UrlGuardResult';
import { UrlService } from '../services/UrlService';
import { HaApiService } from '../services/HaApiService';
import {
  AuthRuntimeService
} from '../features/auth/AuthRuntimeService';
import { AuthFlowRuntimeService } from '../features/auth/AuthFlowRuntimeService';
import { ExternalAuthRuntimeService, ExternalAuthToken } from '../features/auth/ExternalAuthRuntimeService';
import { DiscoveryFlowRuntimeService } from '../features/discovery/DiscoveryFlowRuntimeService';
import { ServerAccountRuntimeService } from '../features/settings/ServerAccountRuntimeService';
import { SettingsSummaryService } from '../features/settings/SettingsSummaryService';
import { SettingsRouteService } from '../features/settings/SettingsRouteService';
import { SettingsChoiceRuntimeService } from '../features/settings/SettingsChoiceRuntimeService';
import { SettingsInteractionRuntimeService } from '../features/settings/SettingsInteractionRuntimeService';
import { GestureActionPresenter } from '../features/settings/GestureActionPresenter';
import { GestureRuntimeService } from '../features/settings/GestureRuntimeService';
import { ExternalAppProxy } from '../features/dashboard/ExternalAppProxy';
import { DashboardGestureService } from '../features/dashboard/DashboardGestureService';
import { DashboardRuntimeService } from '../features/dashboard/DashboardRuntimeService';
import { ConnectionError } from '../features/connection/ConnectionErrorModels';
import { AppLockRuntimeService } from '../features/security/AppLockRuntimeService';
import { AppLockUnlockRuntimeService } from '../features/security/AppLockUnlockRuntimeService';
import { SensorGroup, SensorUpdateFrequency } from '../features/sensors/SensorModels';
import { SensorRuntimeFlags } from '../features/sensors/SensorRuntimePresenter';
import { SensorRuntimeService, SensorRuntimeSnapshot } from '../features/sensors/SensorRuntimeService';
import { SensorRuntimeBridgeService } from '../features/sensors/SensorRuntimeBridgeService';
import { SensorSettingsLiveStateStore } from '../services/SensorSettingsLiveStateStore';
import { CardFormService } from '../features/cards/CardFormService';
import { CardEntityDetailLaunchService } from '../features/cards/CardEntityDetailLaunchService';
import { NotificationActionService } from '../features/notifications/NotificationActionService';
import { MobileAppRegistrationService } from '../features/registration/MobileAppRegistrationService';
import { RegistrationRuntimeService } from '../features/registration/RegistrationRuntimeService';
import { DeviceProfileInfo } from '../shared/device/DeviceProfile';
import { Localization } from '../shared/i18n/Localization';
import { StorageService, StoredServerInfo } from '../services/StorageService';
import { DiscoveryCacheService } from '../services/DiscoveryCacheService';
import { ManagedServer, ServerManager } from '../services/ServerManager';
import { ServerInstanceStore, ServerRuntimeState } from '../services/ServerInstanceStore';
import { ServerAuthRepository, ServerAuthSession } from '../services/ServerAuthRepository';
import { AppSettingsStore } from '../services/AppSettingsStore';
import { AppReviewPromptService } from '../services/AppReviewPromptService';
import { ExternalBusCommandPayload, ExternalBusService } from '../services/ExternalBusService';
import { HaConnectionPolicyService } from '../services/HaConnectionPolicyService';
import { SystemEventService } from '../services/SystemEventService';
import { HarmonySensorService } from '../services/HarmonySensorService';
import {
  FrontendUrlResolution,
  HomeNetworkSettings,
  HomeNetworkService,
  WirelessSnapshot
} from '../services/HomeNetworkService';
import { NetworkService } from '../services/NetworkService';
import { AppBackDispatcher } from './AppBackDispatcher';
import { AppRoute } from './AppRoute';
import { AppRoutePolicy } from './AppRoutePolicy';
import { AppRuntimeOverlayActions, AppRuntimeOverlaySnapshot } from './AppRuntimeOverlayModels';
import { AppRuntimeOverlayService } from './AppRuntimeOverlayService';
import { AppWebRuntimeService } from './AppWebRuntimeService';
import { AppSettingsRuntimeService } from './AppSettingsRuntimeService';
import { SettingsRuntimeActions } from '../features/settings/SettingsRuntimeCoordinatorModels';
import {
  AssistWakeWordRuntimeCallbacks,
  AssistWakeWordRuntimeService,
  AssistWakeWordRuntimeSnapshot,
  AssistWakeWordRuntimeStatus
} from '../features/assist/AssistWakeWordRuntimeService';
import { AssistLaunchService } from '../features/assist/AssistLaunchService';
import { WakeWordPromptSoundService } from '../features/assist/WakeWordPromptSoundService';
import { AssistOverlayLifecycleService } from '../features/assist/AssistOverlayLifecycleService';
import { AppOnboardingRuntimeService } from './AppOnboardingRuntimeService';
import { AppRuntimeShellHost } from './AppRuntimeShellHost';
import { AppRuntimeCallbackFactory } from './AppRuntimeCallbackFactory';
import { AppStorageDefaults } from './AppStorageDefaults';
import { AppDeviceRuntimeService } from './AppDeviceRuntimeService';
import { AppLifecycleRuntimeService } from './AppLifecycleRuntimeService';
import { AppNavigationRuntimeService } from './AppNavigationRuntimeService';
import { AppSessionRuntimeService } from './AppSessionRuntimeService';
import { HaColors } from '../shared/constants/HaStyle';
import { AppWindowRuntimeService } from './AppWindowRuntimeService';
import { ServerOption } from '../features/settings/SettingsSectionRuntimeService';
import { ImprovErrorCode, ImprovPhase, ImprovRuntimeSnapshot } from '../features/improv/ImprovModels';
import { ImprovRuntimeCallbacks, ImprovRuntimeService } from '../features/improv/ImprovRuntimeService';

AppStorageDefaults.register();

const DOMAIN = 0x0000;
const TAG = 'HACompanion';
const DASHBOARD_CONNECTION_WAIT_MS = 10000;
const DASHBOARD_POST_CONNECT_RENDER_FALLBACK_MS = 2000;
const DEFERRED_STARTUP_FALLBACK_MS = 2500;
const DEFERRED_STARTUP_AFTER_DASHBOARD_MS = 400;
const APP_REVIEW_PROMPT_DELAY_MS = 3000;

function initialRuntimeRoute(): AppRoute {
  const baseUrl = AppStorage.get<string>('haBaseUrl') ?? '';
  const accessToken = AppStorage.get<string>('haAccessToken') ?? '';
  if (baseUrl.trim().length > 0 && accessToken.trim().length > 0) {
    return AppRoute.DASHBOARD;
  }
  return AppRoute.WELCOME;
}

function initialStartupInsecureBlocked(): boolean {
  return initialRuntimeRoute() === AppRoute.DASHBOARD &&
    (AppStorage.get<boolean>('startupDashboardInsecureBlocked') ?? false);
}

function initialStartupMissingHomeSetup(): boolean {
  return initialRuntimeRoute() === AppRoute.DASHBOARD &&
    (AppStorage.get<boolean>('startupDashboardMissingHomeSetup') ?? false);
}

function initialStartupBlockedReason(): string {
  return initialRuntimeRoute() === AppRoute.DASHBOARD
    ? (AppStorage.get<string>('startupDashboardBlockedReason') ?? '')
    : '';
}

function initialStartupDashboardUrl(): string {
  if (initialRuntimeRoute() !== AppRoute.DASHBOARD || initialStartupInsecureBlocked()) {
    return '';
  }
  return (AppStorage.get<string>('startupDashboardUrl') ?? '').trim();
}

function initialStartupAppLocked(): boolean {
  return initialRuntimeRoute() === AppRoute.DASHBOARD &&
    (AppStorage.get<boolean>('startupAppLocked') ?? false);
}

function initialStartupHomeWifiSsids(): string[] {
  const raw = AppStorage.get<string>('startupHomeWifiSsidsJson') ?? '[]';
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    if (Array.isArray(parsed)) {
      const result: string[] = [];
      for (let i = 0; i < parsed.length; i++) {
        if (typeof parsed[i] === 'string') {
          result.push(parsed[i] as string);
        }
      }
      return result;
    }
  } catch (_) {
  }
  return [];
}

function initialStartupPrioritizeInternal(): boolean {
  return AppStorage.get<boolean>('startupPrioritizeInternal') ?? false;
}

function initialStartupHaVersion(): string {
  return AppStorage.get<string>('haServerVersion') ?? '';
}

function initialStartupResolvedDark(): boolean {
  return AppStorage.get<boolean>('appResolvedDark') ?? false;
}

function initialDashboardLoadingVisible(): boolean {
  return initialRuntimeRoute() === AppRoute.DASHBOARD && !initialStartupInsecureBlocked();
}

@Component
export struct AppRuntimeHost {
  backDispatcher: AppBackDispatcher | undefined = undefined;
  private firstAppearHandled: boolean = false;

  @StorageLink('haBaseUrl') haBaseUrl: string = '';
  @StorageLink('haAccessToken') haAccessToken: string = '';
  @StorageLink('haRefreshToken') haRefreshToken: string = '';
  @StorageLink('haWebhookId') haWebhookId: string = '';
  @StorageLink('haWebhookSecret') haWebhookSecret: string = '';
  @StorageLink('haCloudhookUrl') haCloudhookUrl: string = '';
  @StorageLink('haRemoteUiUrl') haRemoteUiUrl: string = '';
  @StorageLink('haMobileAppDeviceId') haMobileAppDeviceId: string = '';
  @StorageLink('serverNameOverride') @Watch('onAppSettingChanged') serverNameOverride: string = '';
  @StorageLink('serverExternalUrl') @Watch('onAppSettingChanged') serverExternalUrl: string = '';
  @StorageLink('serverInternalUrl') @Watch('onAppSettingChanged') serverInternalUrl: string = '';
  @StorageLink('homeNetworkName') @Watch('onAppSettingChanged') homeNetworkName: string = '';
  @StorageLink('trustServer') @Watch('onAppSettingChanged') trustServer: boolean = false;
  @StorageLink('appLockEnabled') @Watch('onAppSettingChanged') appLockEnabled: boolean = false;
  @StorageLink('appLockHomeBypass') @Watch('onAppSettingChanged') appLockHomeBypass: boolean = false;
  @StorageLink('sessionTimeout') @Watch('onAppSettingChanged') sessionTimeout: string = '0';
  @StorageLink('websocketMode') @Watch('onAppSettingChanged') websocketMode: string = 'system';
  @StorageLink('sensorBatterySOCEnabled') @Watch('onSensorPreferenceChanged') sensorBatterySOCEnabled: boolean = false;
  @StorageLink('sensorChargingStatusEnabled') @Watch('onSensorPreferenceChanged') sensorChargingStatusEnabled: boolean = false;
  @StorageLink('sensorPluggedTypeEnabled') @Watch('onSensorPreferenceChanged') sensorPluggedTypeEnabled: boolean = false;
  @StorageLink('sensorBearerTypesEnabled') @Watch('onSensorPreferenceChanged') sensorBearerTypesEnabled: boolean = false;
  @StorageLink('sensorLastUpdateTriggerEnabled') @Watch('onSensorPreferenceChanged') sensorLastUpdateTriggerEnabled: boolean = false;
  @StorageLink('sensorLocationEnabled') @Watch('onSensorPreferenceChanged') sensorLocationBackgroundEnabled: boolean = false;
  @StorageLink('sensorZoneBackgroundEnabled') @Watch('onSensorPreferenceChanged') sensorZoneBackgroundEnabled: boolean = false;
  @StorageLink('sensorAccurateLocationEnabled') @Watch('onSensorPreferenceChanged') sensorAccurateLocationEnabled: boolean = false;
  @StorageLink('sensorDirectEnabledJson') @Watch('onSensorDirectEnabledChanged') sensorDirectEnabledJson: string = '[]';
  @StorageLink('locationHistoryJson') locationHistoryJson: string = '[]';
  @StorageLink('locationSentMode') @Watch('onLocationSentModeChanged') locationSentMode: string = 'never';
  @StorageLink('locationDiagnosticsJson') locationDiagnosticsJson: string = '';
  @StorageLink('locationGeofenceStatus') locationGeofenceStatus: string = 'not_started';
  @StorageLink('sensorDefaultMigrationVersion') @Watch('onAppSettingChanged') sensorDefaultMigrationVersion: number = 0;
  @StorageLink('sensorUpdateFrequency') @Watch('onSensorUpdateFrequencyChanged') sensorUpdateFrequency: string = SensorUpdateFrequency.NORMAL;
  @StorageLink('fullScreenEnabled') @Watch('onAppSettingChanged') fullScreenEnabled: boolean = false;
  @StorageLink('screenOrientation') @Watch('onAppSettingChanged') screenOrientation: string = 'system';
  @StorageLink('keepScreenOnEnabled') @Watch('onAppSettingChanged') keepScreenOnEnabled: boolean = false;
  @StorageLink('pageZoomLevel') @Watch('onAppSettingChanged') pageZoomLevel: string = '100';
  @StorageLink('pinchToZoomEnabled') @Watch('onAppSettingChanged') pinchToZoomEnabled: boolean = false;
  @StorageLink('autoPlayVideoEnabled') @Watch('onAppSettingChanged') autoPlayVideoEnabled: boolean = false;
  @StorageLink('alwaysShowFirstViewOnAppStartEnabled') @Watch('onAppSettingChanged') alwaysShowFirstViewOnAppStartEnabled: boolean = false;
  @StorageLink('appLanguage') @Watch('onAppSettingChanged') appLanguage: string = 'default';
  @StorageLink('appTheme') @Watch('onAppSettingChanged') appTheme: string = 'system';
  @StorageLink('serviceCardUpdateFrequency') @Watch('onAppSettingChanged') serviceCardUpdateFrequency: string = 'default';
  @StorageLink('assistWakeDetectionEnabled') @Watch('onAppSettingChanged') assistWakeDetectionEnabled: boolean = false;
  @StorageLink('assistWakeWord') @Watch('onAppSettingChanged') assistWakeWord: string = 'wake_word_1';
  @StorageLink('assistProbabilityCutoff') @Watch('onAppSettingChanged') assistProbabilityCutoff: string = '';
  @StorageLink('assistWakeWordModelsJson') assistWakeWordModelsJson: string = '[]';
  @StorageLink('assistWakeWordStatus') assistWakeWordStatus: string = 'disabled';
  @StorageLink('assistWakeWordStatusText') assistWakeWordStatusText: string = '';
  @StorageLink('assistProbabilityCutoffStatusText') assistProbabilityCutoffStatusText: string = '';
  @StorageLink('notificationUnreadCount') @Watch('onNotificationUnreadCountChanged') notificationUnreadCount: number = 0;
  @StorageLink('appResolvedDark') appResolvedDark: boolean = false;
  @StorageLink('gestureSwipeLeftTwoAction') @Watch('onAppSettingChanged') gestureSwipeLeftTwoAction: string = GestureActionPresenter.defaultAction('swipe_left_two');
  @StorageLink('gestureSwipeLeftThreeAction') @Watch('onAppSettingChanged') gestureSwipeLeftThreeAction: string = GestureActionPresenter.defaultAction('swipe_left_three');
  @StorageLink('gestureSwipeRightTwoAction') @Watch('onAppSettingChanged') gestureSwipeRightTwoAction: string = GestureActionPresenter.defaultAction('swipe_right_two');
  @StorageLink('gestureSwipeRightThreeAction') @Watch('onAppSettingChanged') gestureSwipeRightThreeAction: string = GestureActionPresenter.defaultAction('swipe_right_three');
  @StorageLink('gestureSwipeUpTwoAction') @Watch('onAppSettingChanged') gestureSwipeUpTwoAction: string = GestureActionPresenter.defaultAction('swipe_up_two');
  @StorageLink('gestureSwipeUpThreeAction') @Watch('onAppSettingChanged') gestureSwipeUpThreeAction: string = GestureActionPresenter.defaultAction('swipe_up_three');
  @StorageLink('gestureSwipeDownTwoAction') @Watch('onAppSettingChanged') gestureSwipeDownTwoAction: string = GestureActionPresenter.defaultAction('swipe_down_two');
  @StorageLink('gestureSwipeDownThreeAction') @Watch('onAppSettingChanged') gestureSwipeDownThreeAction: string = GestureActionPresenter.defaultAction('swipe_down_three');
  @StorageLink('appForegroundTick') @Watch('onAppForegroundTick') appForegroundTick: number = 0;
  @StorageLink('appBackgroundTick') @Watch('onAppBackgroundTick') appBackgroundTick: number = 0;
  @StorageLink('appConfigTick') @Watch('onAppConfigurationTick') appConfigTick: number = 0;
  @StorageLink('cardPendingEntityDetailEntityId') cardPendingEntityDetailEntityId: string = '';
  @StorageLink('cardPendingEntityDetailServerInstanceId') cardPendingEntityDetailServerInstanceId: string = '';
  @StorageLink('cardPendingEntityDetailTick') @Watch('onCardPendingEntityDetailTick') cardPendingEntityDetailTick: number = 0;
  @StorageLink('assistPendingStartListening') assistPendingStartListening: boolean = true;
  @StorageLink('assistPendingLaunchTick') @Watch('onAssistPendingLaunchTick') assistPendingLaunchTick: number = 0;
  @StorageLink('nfcReaderCompleted') nfcCompleted: boolean = false;
  @StorageLink('nfcReaderError') nfcError: string = '';
  @StorageLink('nfcReaderTick') @Watch('onNfcReaderTick') nfcTick: number = 0;
  @StorageLink('nfcReaderPending') nfcReaderPending: boolean = false;
  @StorageLink('shortcutSettingsPending') shortcutSettingsPending: boolean = false;
  @StorageLink('notificationPendingUri')
  @Watch('onNotificationPendingUriTick') notificationPendingUri: string = '';
  @StorageLink('notificationPendingServerInstanceId')
  @Watch('onNotificationPendingUriTick') notificationPendingServerInstanceId: string = '';
  @StorageLink('notificationPendingUriTick')
  @Watch('onNotificationPendingUriTick') notificationPendingUriTick: number = 0;

  @State @Watch('onStepChanged') step: number = initialRuntimeRoute();
  @State loading: boolean = false;
  @State discovering: boolean = false;
  @State message: string = Localization.t('app_ready');
  @State configSummary: string = Localization.t('common_not_set');
  @State haVersion: string = initialStartupHaVersion();
  @State serverOptions: ServerOption[] = [];
  @State showServerSwitcherDialog: boolean = false;
  @State selectedServerSettingsId: string = '';
  @State selectedServerSettingsName: string = '';
  @State selectedServerSettingsInfo: StoredServerInfo = StorageService.emptyServerInfo();
  @State selectedServerSettingsActive: boolean = true;

  @State manualAddress: string = '';
  @State deviceName: string = 'HarmonyOS Device';
  @StorageLink('secureConnectionChoice') @Watch('onAppSettingChanged') secureConnectionChoice: string = '';
  @State settingsDetailTitle: string = '';
  @State settingsDetailSummary: string = '';
  @State settingsDetailBody: string = '';
  @State settingsDetailStatus: string = '';
  @State settingsDetailAction: string = '';
  @State settingsDetailKey: string = '';
  @State settingsEditValue: string = '';
  @State settingsOptionValue: string = '';
  @State nativeFeatureBackTarget: number = AppRoute.COMPANION_SETTINGS;
  @State showDeleteServerDialog: boolean = false;
  @State deletingServer: boolean = false;
  @State showServerEditDialog: boolean = false;
  @State serverEditKey: string = '';
  @State serverEditTitle: string = '';
  @State serverEditValue: string = '';
  @State discoveredServers: HaServerItem[] = [];
  @State homeWifiSsids: string[] = initialStartupHomeWifiSsids();
  @State homeSsidInput: string = '';
  @State dashboardInsecureBlocked: boolean = initialStartupInsecureBlocked();
  @State dashboardMissingHomeSetup: boolean = initialStartupMissingHomeSetup();
  @State dashboardBlockedReason: string = initialStartupBlockedReason();
  @State dashboardConnectionErrorVisible: boolean = false;
  @State dashboardLoadingVisible: boolean = initialDashboardLoadingVisible();
  @State prioritizeInternal: boolean = initialStartupPrioritizeInternal();
  @State secureConnectionFromSettings: boolean = false;
  @State appLocked: boolean = initialStartupAppLocked();
  @State appUnlocking: boolean = false;
  @State appLockAuthPending: boolean = false;

  @State showLoginWeb: boolean = false;
  @State authUrl: string = '';
  @State oauthState: string = '';
  @State handledAuthCode: string = '';
  @State connectionErrorUrl: string = '';
  @State connectionErrorCode: number = 0;
  @State connectionErrorDetail: string = '';
  @State connectionError: ConnectionError | undefined = undefined;
  @State connectionErrorBackTarget: number = AppRoute.MANUAL_SERVER;
  connectionProbeToken: number = 0;
  @State dashboardUrl: string = initialStartupDashboardUrl();
  @State dashboardLoadedUrl: string = '';
  @State dashboardCurrentUrl: string = initialStartupDashboardUrl();
  @State dashboardCurrentIsDashboardView: boolean = false;
  private dashboardHasHistoryDialog: boolean = false;
  private dashboardHasFrontendOverlay: boolean = false;
  @State dashboardClearHistoryPending: boolean = true;
  @State nativeSettingsReturnUrl: string = '';
  @State dashboardBackToHomePending: boolean = false;
  @State dashboardBridgeReady: boolean = false;
  @State dashboardAuthProvided: boolean = false;
  @State preferredThemeDark: boolean = initialStartupResolvedDark();
  @State discoverySpinAngle: number = 0;
  @State discoveryPulseScale: number = 1;
  @State showDiscoveredSheet: boolean = false;
  @State onboardingBackTarget: number = AppRoute.WELCOME;
  @State addingServerFromSettings: boolean = false;
  private homeNetworkRefreshSeq: number = 0;
  private overlaySensorGroupsCacheKey: string = '';
  private overlaySensorGroupsCache: SensorGroup[] = [];
  private overlaySnapshotCacheKey: string = '';
  private overlaySnapshotCache: AppRuntimeOverlaySnapshot | undefined = undefined;
  private overlayActionsCache: AppRuntimeOverlayActions | undefined = undefined;
  private settingsActionsCache: SettingsRuntimeActions | undefined = undefined;
  private applyingSensorFlags: boolean = false;
  private lastSensorPreferenceKey: string = '';
  private dashboardConnectionWaitToken: number = 0;
  private dashboardPostConnectFallbackToken: number = 0;
  private appReviewPromptToken: number = 0;
  private appReviewPromptInFlight: boolean = false;
  private dashboardFrontendConnected: boolean = false;
  private dashboardFrontendRendered: boolean = false;
  private wasBackgroundedWhileLoading: boolean = false;
  private hasBeenBackgrounded: boolean = false;
  private deferredStartupCompleted: boolean = false;
  private deferredStartupTimer: number = -1;
  @State viewportWidth: number = AppDeviceRuntimeService.defaultViewportWidth();
  @State viewportHeight: number = 0;
  @State settingsRefreshTick: number = 0;
  @State companionSettingsScrollOffset: number = 0;
  @State serverSettingsScrollOffset: number = 0;
  @State showCompanionChoiceDialog: boolean = false;
  @State companionChoiceDialogKey: string = '';
  @State assistOverlayVisible: boolean = false;
  @State assistStartListeningSignal: number = 0;
  @State assistStartListeningRequested: boolean = false;
  @State nfcOverlayVisible: boolean = false;
  @State improvOverlayVisible: boolean = false;
  @State improvPhase: ImprovPhase = 'idle';
  @State improvDeviceName: string = '';
  @State improvSsid: string = '';
  @State improvError: ImprovErrorCode = '';
  private pendingEntityDetailEntityId: string = '';
  private pendingEntityDetailRequestTick: number = 0;
  private pendingEntityDetailBaseUrl: string = '';
  private pendingEntityDetailScriptInFlight: boolean = false;
  private pendingEntityDetailDashboardNavigation: boolean = false;
  private entityDetailOpenedFromCard: boolean = false;
  private pendingNotificationUriProcessingTick: number = 0;
  discoveryAnimationToken: number = 0;
  discoveryAnimationRunning: boolean = false;
  discoverySheetPresented: boolean = false;
  addServerSnapshot: StoredServerInfo = StorageService.emptyServerInfo();
  private appLockIgnoreTransitionsUntil: number = 0;
  private restoringAppSettings: boolean = false;
  private systemEventService: SystemEventService = new SystemEventService();
  private sensorRuntimeService: SensorRuntimeService = new SensorRuntimeService();
  private assistWakeWordRuntimeService: AssistWakeWordRuntimeService = new AssistWakeWordRuntimeService();
  private wakeWordPromptSoundService: WakeWordPromptSoundService = new WakeWordPromptSoundService();
  private assistOverlayLifecycle: AssistOverlayLifecycleService = new AssistOverlayLifecycleService((): void => {
    this.closeAssistConversation();
  });
  private improvRuntimeService: ImprovRuntimeService = new ImprovRuntimeService();
  private improvCommandId: number = 0;
  private pendingImprovCommandIds: Set<number> = new Set<number>();
  private pendingImprovNavigatePaths: Map<number, string> = new Map<number, string>();
  private nextAssistAudioCaptureReady: Promise<void> | undefined = undefined;
  private assistAudioCaptureReady: Promise<void> = Promise.resolve();
  private mobileAppRegistrationInFlight: boolean = false;
  private pendingEntityDetailProcessingTick: number = 0;

  private webCtrl: web_webview.WebviewController = new web_webview.WebviewController();
  private externalAppProxy: ExternalAppProxy = new ExternalAppProxy(
    (payload: Object | string): void => {
      this.handleExternalGetAuth(payload);
    },
    (payload: Object | string): void => {
      this.handleExternalRevokeAuth(payload);
    },
    (payload: Object | string): void => {
      this.handleExternalBus(payload);
    }
  );

  initializeDeviceName(): void {
    if (this.deviceName.trim().length > 0 && this.deviceName !== 'HarmonyOS Device') { return; }
    const candidate = MobileAppRegistrationService.defaultDeviceName();
    if (candidate.length > 0) { this.deviceName = candidate; }
  }

  applySensorDefaultMigration(): void {
    if (this.sensorDefaultMigrationVersion >= 4) { return; }
    this.sensorDefaultMigrationVersion = 4;
  }

  sensorRuntimeSnapshot(): SensorRuntimeSnapshot {
    return {
      baseUrl: this.haBaseUrl,
      webhookId: this.haWebhookId,
      cloudhookUrl: this.haCloudhookUrl,
      registered: this.hasRegisteredCurrentDevice(),
      flags: SensorRuntimeBridgeService.flags(this),
      locationHistoryJson: this.locationHistoryJson,
      locationSentMode: this.locationSentMode,
      locationDiagnosticsJson: this.locationDiagnosticsJson,
      locationGeofenceStatus: this.locationGeofenceStatus,
      sensorUpdateFrequency: this.sensorUpdateFrequency
    };
  }

  subscribeBatteryEvents(onEvent: () => void): void { this.systemEventService.subscribeBatteryEvents(onEvent); }

  subscribeNetworkEvents(onEvent: () => void): void { this.systemEventService.subscribeNetworkEvents(onEvent); }

  subscribeDirectSensorEvents(onEvent: (reason: string) => void): void {
    this.systemEventService.subscribeDirectSensorEvents(onEvent);
  }

  subscribeHardwareSensorEvents(onEvent: (reason: string) => void): void {
    this.systemEventService.subscribeHardwareSensorEvents(onEvent);
  }

  refreshPeriodicSensorTimer(): void {
    this.sensorRuntimeService.refreshPeriodicSensorTimer(AppRuntimeCallbackFactory.sensors(this));
  }

  registerBackDispatcher(handler: () => boolean): void { if (this.backDispatcher) { this.backDispatcher.register(handler); } }

  clearBackDispatcher(): void { if (this.backDispatcher) { this.backDispatcher.clear(); } }

  unsubscribeSystemEvents(): void { this.systemEventService.unsubscribeAll(); }

  stopSensorRuntime(): void { this.sensorRuntimeService.stop(); }

  resetSensorRuntime(): void { this.sensorRuntimeService.reset(); }

  resetAddServerSnapshot(): void { this.addServerSnapshot = StorageService.emptyServerInfo(); }

  context(): common.Context { return this.getUIContext().getHostContext() as common.Context; }

  private persistCurrentAppSettings(): void {
    if (this.restoringAppSettings) {
      return;
    }
    AppSettingsStore.saveCurrentAppStorage(this.context()).catch((): void => {});
  }

  private persistHomeNetworkSettings(): void {
    if (this.restoringAppSettings) {
      return;
    }
    AppSettingsStore.saveHomeNetwork(
      this.context(),
      this.homeWifiSsids,
      this.prioritizeInternal
    ).catch((): void => {});
  }

  private onAppSettingChanged(): void {
    if (this.restoringAppSettings) {
      return;
    }
    this.persistCurrentAppSettings();
    this.refreshSettingsState();
    this.refreshHomeNetworkStatus();
    this.refreshPeriodicSensorTimer();
    this.refreshAssistWakeWordRuntime();
  }

  private onSensorDirectEnabledChanged(): void {
    this.onSensorPreferenceChanged();
  }

  private onSensorPreferenceChanged(): void {
    if (this.restoringAppSettings) {
      return;
    }
    if (this.applyingSensorFlags) {
      return;
    }
    this.applySensorPreferenceEffects(SensorRuntimeBridgeService.flags(this));
  }

  private onLocationSentModeChanged(): void {
    if (this.restoringAppSettings) {
      return;
    }
    this.refreshSensorLiveRows();
    this.systemEventService.refreshSensorEventSubscriptions();
    this.refreshPeriodicSensorTimer();
  }

  private onSensorUpdateFrequencyChanged(): void {
    if (this.restoringAppSettings) {
      return;
    }
    AppSettingsStore.saveSensorUpdateFrequency(this.context(), this.sensorUpdateFrequency).catch((): void => {});
    this.refreshSettingsState();
    this.refreshPeriodicSensorTimer();
  }

  private applySensorPreferenceEffects(flags: SensorRuntimeFlags): void {
    const key = this.sensorPreferenceKey(flags);
    if (this.lastSensorPreferenceKey === key) {
      return;
    }
    this.lastSensorPreferenceKey = key;
    if (!SensorSettingsLiveStateStore.hasPendingChecked()) {
      this.refreshSensorLiveRows();
    }
    this.systemEventService.refreshSensorEventSubscriptions();
    AppSettingsStore.saveSensorFlags(this.context(), flags).catch((): void => {});
    this.refreshPeriodicSensorTimer();
  }

  private sensorPreferenceKey(flags: SensorRuntimeFlags): string {
    return [
      flags.batterySOCEnabled ? '1' : '0',
      flags.chargingStatusEnabled ? '1' : '0',
      flags.pluggedTypeEnabled ? '1' : '0',
      flags.bearerTypesEnabled ? '1' : '0',
      flags.lastUpdateTriggerEnabled ? '1' : '0',
      flags.locationBackgroundEnabled ? '1' : '0',
      flags.zoneBackgroundEnabled ? '1' : '0',
      flags.accurateLocationEnabled ? '1' : '0',
      flags.directSensorIds.join(',')
    ].join('|');
  }

  private onNotificationUnreadCountChanged(): void {
    this.refreshSettingsState();
  }

  async restoreInstanceAppSettingsState(): Promise<void> {
    this.restoringAppSettings = true;
    try {
      const context = this.context();
      await AppSettingsStore.restoreToAppStorage(context);
      const homeNetwork = await AppSettingsStore.loadHomeNetwork(context);
      this.homeWifiSsids = homeNetwork.wifiSsids;
      this.prioritizeInternal = homeNetwork.prioritizeInternal;
    } finally {
      this.restoringAppSettings = false;
    }
    this.systemEventService.refreshSensorEventSubscriptions();
  }

  refreshHomeNetworkStatus(allowDashboardUrlReload: boolean = false): void {
    this.refreshHomeNetworkStatusNow('', allowDashboardUrlReload).catch((): void => {});
  }

  async refreshHomeNetworkStatusNow(
    currentUrlOverride: string = '',
    allowDashboardUrlReload: boolean = true
  ): Promise<void> {
    const seq = ++this.homeNetworkRefreshSeq;
    try {
      const snapshot = await NetworkService.wirelessSnapshot();
      if (seq !== this.homeNetworkRefreshSeq) {
        return;
      }
      const settings = this.currentHomeNetworkSettings();
      this.reconcileDashboardSecurity(snapshot, settings, currentUrlOverride, allowDashboardUrlReload);
    } catch (_) {
      if (seq !== this.homeNetworkRefreshSeq) {
        return;
      }
      const settings = this.currentHomeNetworkSettings();
      this.reconcileDashboardSecurity(
        HomeNetworkService.emptyWirelessSnapshot(),
        settings,
        currentUrlOverride,
        allowDashboardUrlReload
      );
    }
  }

  private currentHomeNetworkSettings(): HomeNetworkSettings {
    return {
      wifiSsids: this.homeWifiSsids,
      prioritizeInternal: this.prioritizeInternal
    };
  }

  private reconcileDashboardSecurity(
    snapshot: WirelessSnapshot,
    settings: HomeNetworkSettings,
    currentUrlOverride: string = '',
    allowDashboardUrlReload: boolean = true
  ): void {
    if (this.haAccessToken.trim().length === 0 || this.haBaseUrl.trim().length === 0) {
      this.clearDashboardSecurityBlock();
      return;
    }
    const currentUrl = currentUrlOverride.trim().length > 0 ? currentUrlOverride : this.currentDashboardUrl();
    const resolution: FrontendUrlResolution = HomeNetworkService.resolveFrontendUrl({
      externalUrl: this.serverExternalUrl.trim().length > 0 ? this.serverExternalUrl : this.haBaseUrl,
      internalUrl: this.serverInternalUrl,
      secureConnectionChoice: this.secureConnectionChoice,
      currentUrl: currentUrl,
      settings: settings,
      snapshot: snapshot
    });
    const wasBlocked = this.dashboardInsecureBlocked;
    if (resolution.kind === 'insecure_blocked') {
      this.dashboardInsecureBlocked = true;
      this.dashboardMissingHomeSetup = resolution.missingHomeSetup;
      this.dashboardBlockedReason = resolution.reason;
      this.dashboardBridgeReady = false;
      this.dashboardAuthProvided = false;
      this.dashboardFrontendConnected = false;
      this.dashboardFrontendRendered = false;
      this.dashboardLoadingVisible = false;
      this.dashboardConnectionErrorVisible = false;
      this.dashboardConnectionWaitToken += 1;
      this.dashboardPostConnectFallbackToken += 1;
      try {
        this.webCtrl.loadUrl('about:blank');
      } catch (_) {
      }
      return;
    }
    this.dashboardInsecureBlocked = false;
    this.dashboardMissingHomeSetup = false;
    this.dashboardBlockedReason = '';
    if (resolution.kind === 'success' && resolution.url.length > 0 && this.dashboardUrl !== resolution.url) {
      const shouldReload = this.step === AppRoute.DASHBOARD &&
        (wasBlocked ||
          (allowDashboardUrlReload && this.shouldReloadForResolvedDashboardUrl(resolution.url, currentUrl)));
      if (shouldReload || this.dashboardUrl.trim().length === 0) {
        this.dashboardUrl = resolution.url;
        this.dashboardCurrentUrl = resolution.url;
        this.dashboardClearHistoryPending = true;
        if (shouldReload || this.dashboardLoadedUrl.length === 0) {
          this.dashboardLoadedUrl = '';
        }
        this.dashboardBridgeReady = false;
        this.dashboardAuthProvided = false;
        if (!this.dashboardConnectionErrorVisible) {
          this.dashboardConnectionWaitToken += 1;
        }
      } else if (UrlService.isHttpLikeUrl(currentUrl)) {
        this.dashboardCurrentUrl = currentUrl;
      }
      if (shouldReload) {
        this.beginDashboardLoading();
        this.forceLoadDashboard(resolution.url);
      }
    }
  }

  private shouldReloadForResolvedDashboardUrl(resolutionUrl: string, currentUrl: string): boolean {
    const targetUrl = resolutionUrl.trim();
    const activeUrl = currentUrl.trim();
    if (UrlService.isHttpLikeUrl(activeUrl) && UrlService.endpointKey(activeUrl) === UrlService.endpointKey(targetUrl)) {
      return false;
    }
    const knownDashboardUrl = this.dashboardUrl.trim();
    if (
      UrlService.isHttpLikeUrl(knownDashboardUrl) &&
      UrlService.endpointKey(knownDashboardUrl) === UrlService.endpointKey(targetUrl)
    ) {
      return false;
    }
    return true;
  }

  private clearDashboardSecurityBlock(): void {
    this.dashboardInsecureBlocked = false;
    this.dashboardMissingHomeSetup = false;
    this.dashboardBlockedReason = '';
  }

  setStep(route: AppRoute): void { this.step = route; }

  setMessage(message: string): void { this.message = message; }

  currentDashboardUrl(): string {
    try {
      const url = this.webCtrl.getUrl();
      if (url && UrlService.isHttpLikeUrl(url)) {
        this.rememberDashboardUrl(url);
        return url;
      }
    } catch (_) {
    }
    return this.dashboardCurrentUrl;
  }

  canDashboardGoBack(): boolean {
    if (this.dashboardHasHistoryDialog || this.dashboardHasFrontendOverlay) {
      return true;
    }
    if (this.dashboardCurrentIsDashboardView) {
      return false;
    }
    try {
      return this.webCtrl.accessBackward();
    } catch (_) {
      return false;
    }
  }

  dashboardGoBack(): void {
    if (this.dashboardHasHistoryDialog) {
      try {
        if (this.webCtrl.accessBackward()) {
          this.dashboardHasHistoryDialog = false;
          this.dashboardHasFrontendOverlay = false;
          this.webCtrl.backward();
          return;
        }
      } catch (_) {
      }
    }
    if (this.dashboardHasFrontendOverlay || this.dashboardHasHistoryDialog) {
      this.dashboardHasHistoryDialog = false;
      this.dashboardHasFrontendOverlay = false;
      this.tryRunWebScript(DashboardRuntimeService.dismissFrontendOverlayScript());
      return;
    }
    try { this.webCtrl.backward(); } catch (_) {}
  }

  aboutToAppear(): void {
    if (this.firstAppearHandled) {
      this.refreshServerOptions();
      this.refreshHomeNetworkStatus();
      return;
    }
    this.firstAppearHandled = true;
    const preRestored = AppStorage.get<boolean>('startupSettingsRestored') ?? false;
    if (preRestored) {
      AppStorage.set<boolean>('startupSettingsRestored', false);
      this.homeWifiSsids = initialStartupHomeWifiSsids();
      this.prioritizeInternal = initialStartupPrioritizeInternal();
      this.finishInitialAppear();
      return;
    }
    this.restoreInstanceAppSettingsState()
      .then((): Promise<void> => this.refreshHomeNetworkStatusNow('', false))
      .catch((): void => {})
      .finally((): void => {
        this.finishInitialAppear();
      });
  }

  private finishInitialAppear(): void {
    AppLifecycleRuntimeService.aboutToAppear(this, AppRuntimeCallbackFactory.lifecycle(this));
    if (this.step === AppRoute.DASHBOARD && !this.dashboardInsecureBlocked) {
      this.handleDashboardConnectionLoadStarted();
    }
    this.openPendingNotificationUri();
    this.openPendingEntityDetailFromCard();
    this.openPendingAssistLaunch();
    this.openPendingNfcOverlay();
    this.openPendingShortcut();
    this.scheduleDeferredStartupTasks();
  }

  private scheduleDeferredStartupTasks(): void {
    if (this.deferredStartupCompleted || this.deferredStartupTimer >= 0) {
      return;
    }
    const waitingForDashboard = this.step === AppRoute.DASHBOARD &&
      this.dashboardLoadingVisible &&
      !this.dashboardInsecureBlocked &&
      !this.appLocked;
    const delayMs = waitingForDashboard ? DEFERRED_STARTUP_FALLBACK_MS : 150;
    this.deferredStartupTimer = setTimeout((): void => {
      this.deferredStartupTimer = -1;
      this.runDeferredStartupTasksOnce();
    }, delayMs);
  }

  private runDeferredStartupTasksOnce(): void {
    if (this.deferredStartupCompleted) {
      return;
    }
    this.deferredStartupCompleted = true;
    if (this.deferredStartupTimer >= 0) {
      clearTimeout(this.deferredStartupTimer);
      this.deferredStartupTimer = -1;
    }
    this.systemEventService.refreshSensorEventSubscriptions();
    AppLifecycleRuntimeService.startDeferredServices(this, AppRuntimeCallbackFactory.lifecycle(this));
    this.refreshServerOptions();
    this.refreshHomeNetworkStatus();
    this.refreshAssistWakeWordRuntime();
    this.loadSensorStates()
      .then((): void => this.refreshSensorLiveRows())
      .catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this.deferredStartupTimer >= 0) {
      clearTimeout(this.deferredStartupTimer);
      this.deferredStartupTimer = -1;
    }
    if (this.improvRuntimeService.isActive()) {
      this.closeImprovOverlay();
    }
    AppLifecycleRuntimeService.aboutToDisappear(AppRuntimeCallbackFactory.lifecycle(this));
  }

  startLocationSensorsIfNeeded(): void { this.sensorRuntimeService.startLocationSensorsIfNeeded(AppRuntimeCallbackFactory.sensors(this)); }

  reconcileBackgroundLocationPermission(): void {
    this.sensorRuntimeService.reconcileBackgroundLocationPermission(AppRuntimeCallbackFactory.sensors(this));
  }

  requestLocationPermissionAndEnable(reason: string, onFinished?: () => void): void {
    this.sensorRuntimeService.requestLocationPermissionAndEnable(reason, AppRuntimeCallbackFactory.sensors(this), onFinished);
  }

  stringifyError(err: Error | string | number | boolean | Object | ArrayBuffer): string {
    if (err instanceof Error) {
      return err.message ? `${err.name}: ${err.message}` : err.name;
    }
    try {
      return JSON.stringify(err);
    } catch (_) {
      return String(err);
    }
  }

  guardAndRewriteUrl(currentUrl: string): UrlGuardResult {
    const activeBaseUrl = this.step === AppRoute.DASHBOARD && this.dashboardUrl.trim().length > 0
      ? this.dashboardUrl
      : this.haBaseUrl;
    if (
      this.step === AppRoute.DASHBOARD &&
      UrlService.isHttpLikeUrl(currentUrl) &&
      UrlService.isHttpLikeUrl(activeBaseUrl)
    ) {
      const currentKey = UrlService.normalizeBaseUrl(currentUrl).toLowerCase();
      const knownServerUrls = [this.haBaseUrl, this.serverExternalUrl, this.serverInternalUrl, activeBaseUrl];
      let isKnownServerUrl = false;
      for (let i = 0; i < knownServerUrls.length; i++) {
        const knownUrl = UrlService.normalizeBaseUrl(knownServerUrls[i]).toLowerCase();
        if (knownUrl.length > 0 && knownUrl === currentKey) {
          isKnownServerUrl = true;
          break;
        }
      }
      if (!isKnownServerUrl) {
        this.openExternalUrl(currentUrl);
        return { intercept: true, rewrittenUrl: '' };
      }
    }
    return UrlService.guardAndRewriteUrl(currentUrl, activeBaseUrl);
  }

  selectServer(url: string): void { DiscoveryFlowRuntimeService.selectServer(this, AppRuntimeCallbackFactory.discovery(this), url); }

  connectManualAddress(): void { DiscoveryFlowRuntimeService.connectManualAddress(this, AppRuntimeCallbackFactory.discovery(this)); }

  retryOnboardingConnectionError(): void {
    DiscoveryFlowRuntimeService.retryConnectionError(this, AppRuntimeCallbackFactory.discovery(this));
  }

  rememberDashboardUrl(url: string): void {
    if (!url || !UrlService.isHttpLikeUrl(url)) {
      return;
    }
    this.dashboardCurrentUrl = url;
  }

  rememberDashboardLoadedUrl(url: string): void {
    if (!url || !UrlService.isHttpLikeUrl(url)) {
      return;
    }
    this.dashboardLoadedUrl = url;
  }

  private serverReportsLoaded(): boolean {
    return this.isHomeAssistantAtLeast(2026, 8);
  }

  private beginDashboardLoading(): void {
    this.dashboardFrontendConnected = false;
    this.dashboardFrontendRendered = false;
    this.dashboardPostConnectFallbackToken += 1;
    this.dashboardConnectionErrorVisible = false;
    this.dashboardLoadingVisible = !this.dashboardInsecureBlocked;
    if (!this.dashboardInsecureBlocked) {
      this.scheduleDashboardConnectionWait();
    }
  }

  private showDashboardContent(): void {
    this.dashboardFrontendConnected = true;
    this.dashboardFrontendRendered = true;
    this.dashboardLoadingVisible = false;
    this.dashboardConnectionErrorVisible = false;
    this.dashboardConnectionWaitToken += 1;
    this.dashboardPostConnectFallbackToken += 1;
    this.clearPendingDashboardHistory();
    this.scheduleAppReviewPrompt();
    if (!this.deferredStartupCompleted) {
      if (this.deferredStartupTimer >= 0) {
        clearTimeout(this.deferredStartupTimer);
      }
      this.deferredStartupTimer = setTimeout((): void => {
        this.deferredStartupTimer = -1;
        this.runDeferredStartupTasksOnce();
      }, DEFERRED_STARTUP_AFTER_DASHBOARD_MS);
    }
  }

  handleDashboardPageReady(): void {
    if (this.dashboardLoadingVisible && this.shouldSkipDashboardConnectionWait()) {
      this.showDashboardContent();
    }
  }

  handleDashboardFrontendLoaded(): void {
    if (this.dashboardInsecureBlocked) {
      return;
    }
    this.showDashboardContent();
  }

  handleDashboardFrontendRendered(): void {
    if (this.dashboardInsecureBlocked) {
      return;
    }
    this.dashboardFrontendRendered = true;
    if (this.dashboardLoadingVisible && this.dashboardFrontendConnected && !this.serverReportsLoaded()) {
      this.showDashboardContent();
    }
  }

  handleDashboardConnectionError(): void {
    if (this.dashboardInsecureBlocked || this.step !== AppRoute.DASHBOARD) {
      return;
    }
    if (this.dashboardConnectionErrorVisible) {
      return;
    }
    this.dashboardFrontendConnected = false;
    this.dashboardFrontendRendered = false;
    this.dashboardPostConnectFallbackToken += 1;
    this.dashboardBridgeReady = false;
    this.dashboardAuthProvided = false;
    this.scheduleDashboardConnectionWait();
  }

  handleDashboardConnectionLoadStarted(): void {
    if (this.dashboardInsecureBlocked || this.step !== AppRoute.DASHBOARD) {
      return;
    }
    this.dashboardFrontendConnected = false;
    this.dashboardFrontendRendered = false;
    this.dashboardPostConnectFallbackToken += 1;
    if (!this.dashboardConnectionErrorVisible) {
      this.scheduleDashboardConnectionWait();
    }
  }

  handleDashboardForegroundConnectionWait(): void {
    if (this.dashboardInsecureBlocked || this.step !== AppRoute.DASHBOARD || this.dashboardConnectionErrorVisible) {
      return;
    }
    this.scheduleDashboardConnectionWait();
  }

  handleDashboardConnectionStatus(connected: boolean): void {
    if (connected) {
      this.dashboardFrontendConnected = true;
      this.dashboardConnectionErrorVisible = false;
      if (!this.dashboardLoadingVisible) {
        this.showDashboardContent();
        return;
      }
      if (this.serverReportsLoaded()) {
        return;
      }
      if (this.dashboardFrontendRendered) {
        this.showDashboardContent();
        return;
      }
      this.scheduleDashboardPostConnectFallback();
      return;
    }
    if (this.dashboardInsecureBlocked || this.step !== AppRoute.DASHBOARD) {
      return;
    }
    this.dashboardFrontendConnected = false;
    this.dashboardFrontendRendered = false;
    this.dashboardPostConnectFallbackToken += 1;
    this.cancelAppReviewPrompt();
    this.scheduleDashboardConnectionWait();
  }

  private scheduleDashboardPostConnectFallback(): void {
    const token = this.dashboardPostConnectFallbackToken + 1;
    this.dashboardPostConnectFallbackToken = token;
    setTimeout((): void => {
      if (this.dashboardPostConnectFallbackToken !== token || !this.dashboardLoadingVisible) {
        return;
      }
      if (this.dashboardFrontendConnected) {
        this.showDashboardContent();
      }
    }, DASHBOARD_POST_CONNECT_RENDER_FALLBACK_MS);
  }

  waitDashboardConnection(): void {
    this.dashboardConnectionErrorVisible = false;
    this.scheduleDashboardConnectionWait();
  }

  retryDashboardConnection(): void {
    const targetUrl = this.dashboardExternalRefreshUrl();
    this.dashboardUrl = targetUrl;
    this.dashboardCurrentUrl = targetUrl;
    this.dashboardLoadedUrl = '';
    this.dashboardBridgeReady = false;
    this.dashboardAuthProvided = false;
    this.beginDashboardLoading();
    this.forceLoadDashboard(targetUrl);
  }

  private dashboardExternalRefreshUrl(): string {
    const externalBaseUrl = UrlService.normalizeBaseUrl(
      this.serverExternalUrl.trim().length > 0 ? this.serverExternalUrl : this.haBaseUrl
    );
    if (externalBaseUrl.length === 0) {
      return this.dashboardUrl.trim().length > 0 ? this.dashboardUrl : this.dashboardCurrentUrl;
    }
    const currentUrl = this.currentDashboardUrl();
    const targetUrl = UrlService.isHttpLikeUrl(currentUrl)
      ? UrlService.buildUrlWithBaseHost(externalBaseUrl, currentUrl)
      : UrlService.buildDashboardUrl(externalBaseUrl);
    return targetUrl.indexOf('external_auth=') >= 0
      ? targetUrl
      : UrlService.appendQueryParam(targetUrl, 'external_auth', '1');
  }

  private scheduleDashboardConnectionWait(): void {
    if (this.shouldSkipDashboardConnectionWait()) {
      return;
    }
    const token = this.dashboardConnectionWaitToken + 1;
    this.dashboardConnectionWaitToken = token;
    setTimeout((): void => {
      if (this.dashboardConnectionWaitToken !== token ||
        !this.isAppActive() || this.shouldSkipDashboardConnectionWait()) {
        return;
      }
      if (this.dashboardFrontendConnected) {
        if (this.dashboardLoadingVisible) {
          this.showDashboardContent();
        }
        return;
      }
      this.dashboardConnectionErrorVisible = true;
    }, DASHBOARD_CONNECTION_WAIT_MS);
  }

  private cancelDashboardConnectionWait(): void {
    this.dashboardConnectionWaitToken += 1;
  }

  private scheduleAppReviewPrompt(): void {
    AppReviewPromptService.isEligibleAfterDashboardConnection(this.context())
      .then((eligible: boolean): void => {
        if (!eligible || !this.canShowAppReviewPrompt()) {
          return;
        }
        const token = this.appReviewPromptToken + 1;
        this.appReviewPromptToken = token;
        setTimeout((): void => {
          if (this.appReviewPromptToken !== token || this.appReviewPromptInFlight || !this.canShowAppReviewPrompt()) {
            return;
          }
          this.appReviewPromptInFlight = true;
          this.showAppReviewPrompt();
        }, APP_REVIEW_PROMPT_DELAY_MS);
      });
  }

  private showAppReviewPrompt(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      commentManager.showCommentDialog(context)
        .then((): void => this.finishAppReviewPrompt())
        .catch((error: BusinessError): void => this.finishAppReviewPrompt(error));
    } catch (error) {
      this.finishAppReviewPrompt(error as BusinessError);
    }
  }

  private finishAppReviewPrompt(error?: BusinessError): void {
    if (error && error.code !== 1021500007 && error.code !== 1021500008 && error.code !== 1021500009) {
      this.appReviewPromptInFlight = false;
      return;
    }
    AppReviewPromptService.markPromptHandled(this.context())
      .then((): void => {
        this.appReviewPromptInFlight = false;
      });
  }

  private cancelAppReviewPrompt(): void {
    this.appReviewPromptToken += 1;
  }

  private canShowAppReviewPrompt(): boolean {
    return this.step === AppRoute.DASHBOARD &&
      this.dashboardFrontendConnected &&
      !this.dashboardInsecureBlocked &&
      this.isAppActive() &&
      !this.appLocked &&
      !this.dashboardConnectionErrorVisible;
  }

  private isAppActive(): boolean {
    return AppStorage.get<boolean>('appActive') ?? false;
  }

  private shouldSkipDashboardConnectionWait(): boolean {
    if (this.step !== AppRoute.DASHBOARD || this.dashboardInsecureBlocked || this.appLocked) {
      return true;
    }
    const firstSegment = this.firstDashboardPathSegment();
    return firstSegment === 'api' || firstSegment === 'local';
  }

  private firstDashboardPathSegment(): string {
    const rawUrl = this.dashboardCurrentUrl.trim().length > 0 ? this.dashboardCurrentUrl : this.dashboardUrl;
    const schemeEnd = rawUrl.indexOf('://');
    const pathStart = schemeEnd >= 0 ? rawUrl.indexOf('/', schemeEnd + 3) : rawUrl.indexOf('/');
    if (pathStart < 0 || pathStart + 1 >= rawUrl.length) {
      return '';
    }
    const path = rawUrl.substring(pathStart + 1);
    const end = path.indexOf('/');
    return (end >= 0 ? path.substring(0, end) : path).toLowerCase();
  }

  clearPendingDashboardHistory(): void {
    if (!this.dashboardClearHistoryPending) {
      return;
    }
    try {
      this.webCtrl.clearHistory();
    } catch (_) {
    }
    this.dashboardClearHistoryPending = false;
  }

  openAssistConversation(payload: Object | string): void {
    if (this.appLocked || this.appUnlocking) {
      return;
    }
    if (!this.assistOverlayLifecycle.isWakeSession()) {
      this.assistOverlayLifecycle.cancel();
    }
    this.assistAudioCaptureReady = this.nextAssistAudioCaptureReady ?? this.stopAssistWakeWordRuntime();
    this.nextAssistAudioCaptureReady = undefined;
    this.assistStartListeningRequested = this.assistOverlayVisible
      ? true
      : ExternalBusService.booleanPayload(payload, 'start_listening', true);
    this.assistStartListeningSignal += 1;
    this.assistOverlayVisible = true;
  }

  closeAssistConversation(): void {
    this.assistOverlayLifecycle.cancel();
    this.assistOverlayVisible = false;
    this.refreshAssistWakeWordRuntime();
  }

  closeNfcOverlay(): void {
    this.nfcOverlayVisible = false;
  }

  canSetupImprov(): boolean {
    return ExternalBusService.canSetupImprov();
  }

  closeImprovOverlay(): void {
    this.pendingImprovNavigatePaths.clear();
    this.improvRuntimeService.cancelAndReset(this.improvCallbacks());
  }

  submitImprovCredentials(ssid: string, password: string): void {
    this.improvRuntimeService.submitCredentials(ssid, password, this.improvCallbacks());
  }

  retryImprov(): void {
    this.improvRuntimeService.retry(this.improvCallbacks());
  }

  continueImprov(): void {
    this.improvRuntimeService.continueAfterSuccess(this.improvCallbacks());
  }

  private refreshImprovOverlay(): void {
    const snapshot: ImprovRuntimeSnapshot = this.improvRuntimeService.snapshot();
    this.improvOverlayVisible = snapshot.visible;
    this.improvPhase = snapshot.phase;
    this.improvDeviceName = snapshot.deviceName;
    this.improvSsid = snapshot.ssid;
    this.improvError = snapshot.error;
    this.overlaySnapshotCache = undefined;
    this.overlaySnapshotCacheKey = '';
  }

  private improvCallbacks(): ImprovRuntimeCallbacks {
    return {
      context: (): common.Context => this.context(),
      isTrustedOrigin: (): boolean => this.isTrustedImprovOrigin(),
      refresh: (): void => this.refreshImprovOverlay(),
      setMessage: (message: string): void => { this.message = message; },
      sendCommand: (command: string, payload?: ExternalBusCommandPayload): void => {
        this.sendImprovCommand(command, payload);
      },
      navigateToConfigFlow: (domain: string): void => this.navigateImprovToConfigFlow(domain)
    };
  }

  private isTrustedImprovOrigin(): boolean {
    if (!this.isWebControllerMounted()) {
      return false;
    }
    const currentUrl = this.currentDashboardUrl();
    const activeUrl = this.dashboardUrl.trim().length > 0 ? this.dashboardUrl : this.haBaseUrl;
    if (!UrlService.isHttpLikeUrl(currentUrl) || !UrlService.isHttpLikeUrl(activeUrl)) {
      return false;
    }
    return UrlService.normalizeBaseUrl(currentUrl).toLowerCase() === UrlService.normalizeBaseUrl(activeUrl).toLowerCase();
  }

  private sendImprovCommand(command: string, payload?: ExternalBusCommandPayload): void {
    this.improvCommandId += 1;
    const commandId = this.improvCommandId;
    this.pendingImprovCommandIds.add(commandId);
    if (this.pendingImprovCommandIds.size > 100) {
      const oldest = this.pendingImprovCommandIds.values().next();
      if (!oldest.done) {
        this.pendingImprovCommandIds.delete(oldest.value);
        this.pendingImprovNavigatePaths.delete(oldest.value);
      }
    }
    if (command === 'navigate' && payload && payload.path && payload.path.length > 0) {
      this.pendingImprovNavigatePaths.set(commandId, payload.path);
    }
    this.tryRunWebScript(ExternalBusService.buildCommandScript(commandId, command, payload));
  }

  private navigateImprovToConfigFlow(domain: string): void {
    const safeDomain = domain.trim();
    if (!/^[a-z0-9_]+$/.test(safeDomain)) {
      return;
    }
    const path = `/_my_redirect/config_flow_start?domain=${encodeURIComponent(safeDomain)}`;
    if (this.isHomeAssistantAtLeast(2025, 6)) {
      this.sendImprovCommand('navigate', { path });
      return;
    }
    this.loadImprovConfigFlowUrl(path);
  }

  private loadImprovConfigFlowUrl(path: string): void {
    const baseUrl = UrlService.normalizeBaseUrl(this.dashboardUrl || this.haBaseUrl);
    if (baseUrl.length > 0) {
      this.tryLoadWebUrl(`${baseUrl}${path}`);
    }
  }

  private isHomeAssistantAtLeast(major: number, minor: number): boolean {
    const parts = this.haVersion.trim().split('.');
    if (parts.length < 2) {
      return false;
    }
    const parsedMajor = Number(parts[0]);
    const parsedMinor = Number(parts[1]);
    if (!Number.isFinite(parsedMajor) || !Number.isFinite(parsedMinor)) {
      return false;
    }
    return parsedMajor > major || (parsedMajor === major && parsedMinor >= minor);
  }
  openCompanionSettings(): void {
    this.runDeferredStartupTasksOnce();
    this.showServerSwitcherDialog = false;
    this.settingsDetailTitle = '';
    this.settingsDetailSummary = '';
    this.settingsDetailBody = '';
    this.settingsDetailStatus = '';
    this.settingsDetailAction = '';
    this.settingsDetailKey = '';
    this.settingsEditValue = '';
    this.settingsOptionValue = '';
    this.showDeleteServerDialog = false;
    this.deletingServer = false;
    this.companionSettingsScrollOffset = 0;
    this.serverSettingsScrollOffset = 0;
    this.step = AppRoute.COMPANION_SETTINGS;
  }

  returnToHaSettingsPage(): void { this.dashboardBackToHomePending = false; this.step = 4; }

  returnToDashboardFromSettings(): void {
    this.dashboardBackToHomePending = false;
    this.dashboardCurrentIsDashboardView = false;
    this.dashboardHasHistoryDialog = false;
    this.dashboardHasFrontendOverlay = false;
    this.nativeSettingsReturnUrl = '';
    this.secureConnectionFromSettings = false;
    this.showDeleteServerDialog = false;
    this.deletingServer = false;
    this.showServerEditDialog = false;
    const dashboardHomeUrl = UrlService.buildDashboardUrl(UrlService.normalizeBaseUrl(this.haBaseUrl));
    this.dashboardUrl = dashboardHomeUrl;
    this.dashboardLoadedUrl = '';
    this.dashboardCurrentUrl = dashboardHomeUrl;
    this.dashboardBridgeReady = false;
    this.dashboardAuthProvided = false;
    this.step = AppRoute.DASHBOARD;
    this.beginDashboardLoading();
    this.applyThemePreferences();
    this.applyWindowPreferences();
    this.runPendingDashboardTasks();
    this.refreshHomeNetworkStatusNow(dashboardHomeUrl)
      .then((): void => {
        if (!this.dashboardInsecureBlocked) {
          this.forceLoadDashboard(this.dashboardUrl);
        }
      })
      .catch((): void => {
        if (!this.dashboardInsecureBlocked) {
          this.forceLoadDashboard(dashboardHomeUrl);
        }
      });
  }

  openServerSettings(): void {
    this.runDeferredStartupTasksOnce();
    this.showDeleteServerDialog = false;
    this.deletingServer = false;
    this.showServerEditDialog = false;
    this.secureConnectionFromSettings = false;
    this.step = 12;
  }

  openSecureConnectionFromSettings(): void {
    this.showDeleteServerDialog = false;
    this.deletingServer = false;
    this.showServerEditDialog = false;
    this.secureConnectionFromSettings = false;
    this.openServerSettings();
    this.openCompanionChoiceDialog('server_connection_security');
  }

  openServerSettingsFor(serverId: string): void {
    ServerManager.listServers(this.context())
      .then((servers: ManagedServer[]): Promise<ManagedServer | undefined> => {
        return ServerManager.getActiveServer(this.context())
          .then((active: ManagedServer | undefined): ManagedServer | undefined => {
            const activeId = active ? active.id : '';
            this.serverOptions = this.serverOptionsFromServers(servers, activeId);
            const selected = servers.find((server: ManagedServer): boolean => server.id === serverId) ?? active;
            if (selected) {
              this.applySelectedServerSettings(selected, activeId);
              this.openServerSettings();
              this.refreshServerNameFromServer(selected.id, selected.info);
            }
            return selected;
          });
      })
      .catch((): void => {});
  }

  startAddServerFromSettings(): void { DiscoveryFlowRuntimeService.startAddServerFromSettings(this, AppRuntimeCallbackFactory.discovery(this)); }

  deleteCurrentServer(): void {
    ServerAccountRuntimeService.deleteCurrentServer(
      this,
      AppRuntimeCallbackFactory.serverAccount(this),
      {
        id: this.selectedServerSettingsId,
        info: this.selectedServerSettingsId.length > 0 ? this.selectedServerSettingsInfo : this.currentStoredServerInfo()
      }
    );
  }

  private handleExternalBus(payload: Object | string): void {
    const type = ExternalBusService.type(payload);
    if (type === 'harmony_url_changed') {
      const url = ExternalBusService.stringPayload(payload, 'url', '');
      this.dashboardCurrentIsDashboardView = ExternalBusService.booleanPayload(payload, 'isDashboardView', false);
      this.dashboardHasHistoryDialog = ExternalBusService.booleanPayload(payload, 'hasHistoryDialog', false);
      this.dashboardHasFrontendOverlay = ExternalBusService.booleanPayload(payload, 'hasFrontendOverlay', false);
      this.rememberDashboardUrl(url);
      this.improvRuntimeService.handleDashboardUrlChanged(url);
      if (this.pendingEntityDetailDashboardNavigation) {
        if (!this.isPendingEntityDetailDashboardUrl(url)) {
          return;
        }
        this.pendingEntityDetailDashboardNavigation = false;
      }
      this.runPendingEntityDetailScript();
      return;
    }
    if (type === 'harmony_card_entity_detail_ready') {
      const entityId = ExternalBusService.stringPayload(payload, 'entityId', '');
      if (entityId.length === 0 || entityId === this.pendingEntityDetailEntityId.trim()) {
        this.runPendingEntityDetailScript();
      }
      return;
    }
    if (type === 'harmony_card_entity_detail_closed') {
      this.entityDetailOpenedFromCard = false;
      return;
    }
    if (type === 'connection-status') {
      this.handleDashboardConnectionStatus(ExternalBusService.stringPayload(payload, 'event', '') === 'connected');
      return;
    }
    if (type === 'frontend/loaded') {
      this.handleDashboardFrontendLoaded();
      return;
    }
    if (type === 'harmony_frontend_rendered') {
      this.handleDashboardFrontendRendered();
      return;
    }
    if (type === 'result') {
      const resultId = ExternalBusService.id(payload);
      if (this.pendingImprovCommandIds.has(resultId)) {
        this.pendingImprovCommandIds.delete(resultId);
        const fallbackPath = this.pendingImprovNavigatePaths.get(resultId);
        this.pendingImprovNavigatePaths.delete(resultId);
        const succeeded = ExternalBusService.booleanField(payload, 'success', true);
        if (!succeeded && fallbackPath && fallbackPath.length > 0) {
          this.loadImprovConfigFlowUrl(fallbackPath);
        }
        return;
      }
    }
    if (this.improvRuntimeService.handleExternalBus(payload, this.improvCallbacks())) {
      return;
    }
    ExternalAuthRuntimeService.handleExternalBus(payload, this, AppRuntimeCallbackFactory.externalAuth(this));
  }

  private handleExternalGetAuth(payload: Object | string): void { ExternalAuthRuntimeService.handleExternalGetAuth(payload, this, AppRuntimeCallbackFactory.externalAuth(this)); }

  private handleExternalRevokeAuth(payload: Object | string): void { ExternalAuthRuntimeService.handleExternalRevokeAuth(payload, this, AppRuntimeCallbackFactory.externalAuth(this)); }

  async refreshAccessToken(baseUrl: string): Promise<boolean> { return AuthFlowRuntimeService.refreshAccessToken(this, AppRuntimeCallbackFactory.authFlow(this), baseUrl); }

  async loadExternalAuthAccessToken(baseUrl: string, forceRefresh: boolean): Promise<ExternalAuthToken> {
    const context = this.context();
    const activeId = ServerManager.getActiveServerIdSync(context);
    const normalizedBaseUrl = UrlService.normalizeBaseUrl(baseUrl);
    let targetId = activeId;
    if (normalizedBaseUrl.length > 0 && activeId.length > 0) {
      const activeInfo = ServerManager.getServerInfoSync(context, activeId);
      const activeKey = UrlService.normalizeBaseUrl(activeInfo.baseUrl).toLowerCase();
      if (activeKey !== normalizedBaseUrl.toLowerCase()) {
        const matchedId = ServerManager.findServerIdByBaseUrlSync(context, normalizedBaseUrl);
        if (matchedId.length > 0) {
          targetId = matchedId;
        }
      }
    } else if (normalizedBaseUrl.length > 0) {
      targetId = ServerManager.findServerIdByBaseUrlSync(context, normalizedBaseUrl);
    }
    if (targetId.length === 0) {
      return { accessToken: '', expiresIn: 0 };
    }
    if (!forceRefresh) {
      const cachedInfo = ServerManager.getServerInfoSync(context, targetId);
      const cachedToken = cachedInfo.accessToken.trim();
      if (cachedToken.length > 0 &&
        (cachedInfo.refreshToken.trim().length === 0 || cachedInfo.accessTokenExpiresAt > Date.now())) {
        const expiresIn = cachedInfo.accessTokenExpiresAt > 0
          ? Math.max(0, Math.ceil((cachedInfo.accessTokenExpiresAt - Date.now()) / 1000))
          : 1800;
        return { accessToken: cachedToken, expiresIn };
      }
    }
    const session: ServerAuthSession = forceRefresh
      ? await ServerAuthRepository.refreshWithBaseUrl(context, targetId, normalizedBaseUrl)
      : await ServerAuthRepository.loadFreshWithBaseUrl(context, targetId, normalizedBaseUrl);
    const latestInfo = ServerManager.getServerInfoSync(context, targetId);
    if (targetId === activeId && StorageService.hasLogin(latestInfo)) {
      AppSessionRuntimeService.applyServerInfoToState(this, latestInfo);
    }
    const accessToken = session.accessToken.trim();
    const expiresIn = accessToken.length === 0 ? 0 : latestInfo.accessTokenExpiresAt > 0
      ? Math.max(0, Math.ceil((latestInfo.accessTokenExpiresAt - Date.now()) / 1000))
      : 1800;
    return { accessToken, expiresIn };
  }

  private hasRegisteredCurrentDevice(): boolean { return RegistrationRuntimeService.hasRegisteredCurrentDevice(this); }

  completeDeviceRegistration(): void { RegistrationRuntimeService.completeDeviceRegistration(this, AppRuntimeCallbackFactory.registration(this)); }

  ensureMobileAppRegistration(reason: string): void {
    if (this.mobileAppRegistrationInFlight) {
      return;
    }
    if (!StorageService.hasLogin(this.currentStoredServerInfo()) || this.hasRegisteredCurrentDevice()) {
      return;
    }
    this.mobileAppRegistrationInFlight = true;
    this.resolveAllowedServerBaseUrl('', this.haBaseUrl)
      .then((baseUrl: string): Promise<boolean> => {
        if (baseUrl.length === 0) {
          return Promise.resolve(false);
        }
        return RegistrationRuntimeService.ensureCurrentDeviceRegistered(
          this,
          AppRuntimeCallbackFactory.registration(this),
          reason,
          baseUrl
        );
      })
      .catch((error: Error | string | number | boolean | Object | ArrayBuffer): void => {
        this.message = this.stringifyError(error);
      })
      .finally((): void => {
        this.mobileAppRegistrationInFlight = false;
      });
  }

  async fetchHaConfig(): Promise<void> {
    const connectionBaseUrl = await this.resolveAllowedServerBaseUrl('', this.haBaseUrl);
    if (StorageService.hasLogin(this.currentStoredServerInfo()) && connectionBaseUrl.length === 0) {
      return;
    }
    await AuthFlowRuntimeService.fetchHaConfig(this, AppRuntimeCallbackFactory.authFlow(this), connectionBaseUrl);
    if (this.haVersion.trim().length > 0) {
      AppSettingsStore.saveServerHaVersion(this.context(), this.haVersion).catch((): void => {});
    }
    this.persistActiveServerNameFromConfig();
  }

  startOfficialLogin(): void { AuthFlowRuntimeService.startOfficialLogin(this); }

  handleAuthRedirect(url: string): void { AuthFlowRuntimeService.handleAuthRedirect(this, AppRuntimeCallbackFactory.authFlow(this), url); }

  startDiscoveryFlow(backTarget: AppRoute = AppRoute.WELCOME): void { DiscoveryFlowRuntimeService.startFlow(this, AppRuntimeCallbackFactory.discovery(this), backTarget); }

  startDiscoveryAnimation(): void { DiscoveryFlowRuntimeService.startAnimation(this); }

  stopDiscoveryAnimation(): void { DiscoveryFlowRuntimeService.stopAnimation(this); }

  cancelAddServerFromSettings(): void {
    const snapshot = this.addServerSnapshot;
    DiscoveryFlowRuntimeService.cancelAddServerFromSettings(this, AppRuntimeCallbackFactory.discovery(this));
    if (!StorageService.hasLogin(snapshot)) {
      return;
    }
    this.haVersion = '';
    this.fetchHaConfig().catch((): void => {});
    const dashboardHomeUrl = UrlService.buildDashboardUrl(UrlService.normalizeBaseUrl(snapshot.baseUrl));
    this.dashboardUrl = dashboardHomeUrl;
    this.dashboardLoadedUrl = '';
    this.dashboardCurrentUrl = dashboardHomeUrl;
    this.dashboardBridgeReady = false;
    this.dashboardAuthProvided = false;
  }

  handleBackNavigation(): boolean {
    if (this.showServerSwitcherDialog) {
      this.closeServerSwitcher();
      return true;
    }
    if (this.assistOverlayVisible) {
      this.closeAssistConversation();
      return true;
    }
    if (this.nfcOverlayVisible) {
      this.closeNfcOverlay();
      return true;
    }
    if (this.improvRuntimeService.isOverlayVisible()) {
      this.closeImprovOverlay();
      return true;
    }
    if (this.shouldCloseCardEntityDetailBeforeDashboardBack()) {
      this.entityDetailOpenedFromCard = false;
      this.tryRunWebScript(CardEntityDetailLaunchService.closeMoreInfoScript());
      return true;
    }
    return AppNavigationRuntimeService.handleBackNavigation(this, AppRuntimeCallbackFactory.navigation(this));
  }

  onBackPress(): boolean { return this.handleBackNavigation(); }

  moveAbilityToBackground(): void {
    try {
      const abilityContext = this.context() as common.UIAbilityContext;
      abilityContext.moveAbilityToBackground().catch((): void => {});
    } catch (_) {
    }
  }

  openDashboard(): void {
    this.ensureMobileAppRegistration('dashboard_opened');
    this.dashboardBackToHomePending = false;
    this.dashboardCurrentIsDashboardView = false;
    this.dashboardHasHistoryDialog = false;
    this.dashboardHasFrontendOverlay = false;
    this.nativeSettingsReturnUrl = '';
    DashboardRuntimeService.openDashboard(this, AppRuntimeCallbackFactory.dashboard(this));
    this.beginDashboardLoading();
    this.refreshHomeNetworkStatus();
  }

  private unlockApp(): void {
    AppLockUnlockRuntimeService.unlock(
      this.context(),
      this,
      (): void => this.ignoreAppLockTransitions(),
      (): void => {
        if (this.step === AppRoute.DASHBOARD && this.dashboardLoadingVisible && !this.dashboardFrontendConnected) {
          this.handleDashboardConnectionLoadStarted();
        }
        this.openPendingNotificationUri();
        this.openPendingAssistLaunch();
        this.openPendingNfcOverlay();
        this.openPendingShortcut();
      }
    );
  }

  setDiscoverySheetVisible(visible: boolean): void {
    this.showDiscoveredSheet = visible;
  }

  applyActiveTheme(): void {
    this.appResolvedDark = this.preferredThemeDark;
  }

  private refreshResolvedTheme(): void {
    AppWindowRuntimeService.refreshResolvedTheme(this.context(), this);
  }

  applyThemePreferences(): void {
    AppWindowRuntimeService.applyThemePreferences(this.context(), this);
  }

  installFrontendUrlObserver(): void {
    DashboardRuntimeService.installFrontendUrlObserver(this.webCtrl, this);
  }

  runPendingDashboardTasks(): void {
    if (this.pendingEntityDetailDashboardNavigation &&
      this.canOpenEntityDetailInCurrentDashboard(this.pendingEntityDetailBaseUrl)) {
      this.pendingEntityDetailDashboardNavigation = false;
    }
    this.runPendingEntityDetailScript();
  }

  refreshDashboardTheme(): void {
    DashboardRuntimeService.refreshDashboardTheme(this.webCtrl, this);
  }

  prewarmDiscovery(): void {
    DiscoveryCacheService.warm(this.context());
  }

  private onStepChanged(): void {
    this.applyWindowPreferences();
    if (this.step !== AppRoute.DASHBOARD && this.improvRuntimeService.isActive()) {
      this.closeImprovOverlay();
    }
    if (this.step === AppRoute.DASHBOARD) {
      this.syncPublicSensors('dashboard_opened');
    } else if (this.step === AppRoute.SENSOR_SETTINGS) {
      this.refreshCurrentLocationForDiagnostics('sensor_settings_opened');
    } else {
      this.dashboardConnectionWaitToken += 1;
      this.cancelAppReviewPrompt();
      this.dashboardConnectionErrorVisible = false;
      if (this.step === AppRoute.WELCOME || this.step === AppRoute.LOGIN) {
        this.dashboardLoadingVisible = false;
        this.dashboardFrontendConnected = false;
        this.dashboardFrontendRendered = false;
        this.dashboardPostConnectFallbackToken += 1;
      }
    }
  }

  isWebControllerMounted(): boolean { return DashboardRuntimeService.isWebControllerMounted(this); }

  tryRunWebScript(
    script: string,
    onResolve?: (raw: Object | string | number | ArrayBuffer) => void
  ): void {
    DashboardRuntimeService.runScript(this.webCtrl, script, onResolve);
  }

  tryLoadWebUrl(url: string): void { DashboardRuntimeService.loadUrl(this.webCtrl, url); }

  private forceLoadDashboard(url: string): void {
    const targetUrl = url.trim();
    if (targetUrl.length === 0) {
      return;
    }
    this.dashboardLoadedUrl = '';
    setTimeout((): void => {
      if (this.step === AppRoute.DASHBOARD && this.dashboardUrl === targetUrl) {
        this.dashboardClearHistoryPending = true;
        this.tryLoadWebUrl(targetUrl);
      }
    }, 0);
    setTimeout((): void => {
      if (this.step === AppRoute.DASHBOARD && this.dashboardUrl === targetUrl) {
        this.dashboardClearHistoryPending = true;
        this.tryLoadWebUrl(targetUrl);
      }
    }, 250);
  }

  maybeResetDashboardToFirstView(): void { DashboardRuntimeService.maybeResetDashboardToFirstView(this.webCtrl, this); }

  retryDashboardSecurity(): void {
    this.refreshHomeNetworkStatus();
  }

  openDashboardSecuritySettings(): void {
    this.openServerSettings();
  }

  changeDashboardSecurityLevel(): void {
    this.openSecureConnectionFromSettings();
  }

  configureDashboardHomeNetwork(): void {
    this.openServerSettings();
  }

  applyWindowPreferences(): void {
    AppWindowRuntimeService.applyPreferencesForState(this.context(), this);
  }

  private resetLoginState(): void {
    this.dashboardLoadingVisible = false;
    this.dashboardFrontendConnected = false;
    this.dashboardFrontendRendered = false;
    this.dashboardPostConnectFallbackToken += 1;
    AppSessionRuntimeService.resetLoginState(
      this.context(),
      this,
      (): void => this.syncCardServerConnection(),
      (): void => this.applyActiveTheme(),
      (): void => this.stopDiscoveryAnimation()
    );
  }

  onboardingContentMaxWidth(): number { return AppDeviceRuntimeService.onboardingContentMaxWidth(this); }

  private updateViewportSize(width: Length, height: Length): void { AppDeviceRuntimeService.updateViewportSize(this, width, height); }

  currentDeviceProfile(): DeviceProfileInfo { return AppDeviceRuntimeService.profile(this); }

  settingsContentMaxWidth(): number { return AppDeviceRuntimeService.settingsContentMaxWidth(this); }

  private isWearableProfile(): boolean { return AppDeviceRuntimeService.isWearableProfile(this); }

  private isSignedIn(): boolean { return AppSessionRuntimeService.hasLogin(this); }

  shouldLockApp(): boolean { return AppLockRuntimeService.shouldLock(this.appLockEnabled, this.isSignedIn()); }

  refreshSettingsState(): void { this.settingsRefreshTick += 1; }

  private assistWakeWordSnapshot(): AssistWakeWordRuntimeSnapshot {
    return {
      enabled: this.assistWakeDetectionEnabled,
      wakeWord: this.assistWakeWord,
      probabilityCutoff: this.assistProbabilityCutoff
    };
  }

  private assistWakeWordCallbacks(): AssistWakeWordRuntimeCallbacks {
    return {
      onDetected: (_wakeWordName: string, microphoneReleased: Promise<void>): void => {
        this.wakeWordPromptSoundService.play(this.context());
        this.nextAssistAudioCaptureReady = microphoneReleased
          .then((): void => {})
          .catch((): void => {});
        setTimeout((): void => {
          this.openAssistConversationFromWakeWord();
        }, 0);
      },
      onModelsChanged: (models): void => {
        this.assistWakeWordModelsJson = AssistWakeWordRuntimeService.modelsToJson(models);
        this.refreshSettingsState();
      },
      onStatus: (status: AssistWakeWordRuntimeStatus, message: string): void => {
        this.assistWakeWordStatus = status;
        this.assistWakeWordStatusText = this.assistWakeWordStatusMessage(status, message);
        this.refreshSettingsState();
      },
      onConfigChanged: (probabilityCutoff: number): void => {
        this.assistProbabilityCutoffStatusText = Localization.format(
          'assist_probability_cutoff_effective',
          'value',
          probabilityCutoff.toFixed(2)
        );
        this.refreshSettingsState();
      }
    };
  }

  refreshAssistWakeWordRuntime(): void {
    if (this.assistWakeDetectionEnabled) {
      this.wakeWordPromptSoundService.prepare(this.context());
    }
    this.assistWakeWordRuntimeService
      .refresh(this.context(), this.assistWakeWordSnapshot(), this.assistWakeWordCallbacks())
      .catch((err: Error | string | number | boolean | Object): void => {
        this.assistWakeWordStatus = 'error';
        this.assistWakeWordStatusText = this.stringifyError(err);
        this.refreshSettingsState();
      });
  }

  stopAssistWakeWordRuntime(): Promise<void> {
    return this.assistWakeWordRuntimeService.stop().catch((): void => {});
  }

  prepareAssistAudioCapture(): Promise<void> {
    return this.assistAudioCaptureReady;
  }

  markAssistOverlayActivity(): void {
    this.assistOverlayLifecycle.markActivity();
  }

  markAssistOverlayBusy(): void {
    this.assistOverlayLifecycle.markBusy();
  }

  armAssistOverlayDismiss(): void {
    this.assistOverlayLifecycle.armDismiss();
  }

  private assistWakeWordStatusMessage(status: AssistWakeWordRuntimeStatus, message: string): string {
    if (status === 'disabled') {
      return Localization.t('assist_wake_word_status_disabled');
    }
    if (status === 'starting') {
      return Localization.t('assist_wake_word_status_starting');
    }
    if (status === 'listening') {
      return message.length > 0
        ? Localization.format('assist_wake_word_status_listening_model', 'model', message)
        : Localization.t('assist_wake_word_status_listening');
    }
    if (status === 'stopped') {
      return Localization.t('assist_wake_word_status_stopped');
    }
    if (status === 'no_model') {
      return Localization.t('assist_wake_word_status_no_model');
    }
    if (status === 'permission_required') {
      return Localization.t('assist_wake_word_status_permission_required');
    }
    if (message.length > 0) {
      return Localization.format('assist_wake_word_status_error_detail', 'error', message);
    }
    return Localization.t('assist_wake_word_status_error');
  }

  ignoreAppLockTransitions(durationMs: number = 8000): void { this.appLockIgnoreTransitionsUntil = Date.now() + durationMs; }

  isIgnoringAppLockTransitions(): boolean { return this.appLockAuthPending || this.appUnlocking || Date.now() < this.appLockIgnoreTransitionsUntil; }

  private onAppForegroundTick(): void {
    if (!this.hasBeenBackgrounded) {
      this.openPendingNotificationUri();
      this.openPendingAssistLaunch();
      this.openPendingShortcut();
      return;
    }
    this.runDeferredStartupTasksOnce();
    AppLifecycleRuntimeService.onForeground(this, AppRuntimeCallbackFactory.lifecycle(this));
    this.refreshAssistWakeWordRuntime();
    if (this.step === AppRoute.DASHBOARD && !this.appLocked) {
      if (
        this.wasBackgroundedWhileLoading &&
        this.dashboardLoadingVisible &&
        !this.dashboardFrontendConnected &&
        !this.dashboardInsecureBlocked &&
        !this.dashboardConnectionErrorVisible &&
        this.dashboardUrl.trim().length > 0
      ) {
        this.wasBackgroundedWhileLoading = false;
        this.forceLoadDashboard(this.dashboardUrl);
      } else {
        this.wasBackgroundedWhileLoading = false;
      }
      this.handleDashboardForegroundConnectionWait();
    } else {
      this.wasBackgroundedWhileLoading = false;
    }
    this.openPendingNotificationUri();
    this.openPendingAssistLaunch();
    this.openPendingShortcut();
  }

  private onAppBackgroundTick(): void {
    this.hasBeenBackgrounded = true;
    this.wasBackgroundedWhileLoading = this.step === AppRoute.DASHBOARD &&
      this.dashboardLoadingVisible &&
      !this.dashboardFrontendConnected;
    if (this.improvRuntimeService.isActive()) {
      this.closeImprovOverlay();
    }
    AppLifecycleRuntimeService.onBackground(this, AppRuntimeCallbackFactory.lifecycle(this));
    this.cancelDashboardConnectionWait();
    this.cancelAppReviewPrompt();
    if (this.appLocked) {
      this.closeNfcOverlay();
    }
  }

  private onAppConfigurationTick(): void { AppLifecycleRuntimeService.onConfiguration(this, AppRuntimeCallbackFactory.lifecycle(this)); }

  private onCardPendingEntityDetailTick(): void { this.openPendingEntityDetailFromCard(); }

  private onNotificationPendingUriTick(): void {
    this.openPendingNotificationUri();
  }

  private onAssistPendingLaunchTick(): void {
    if (!(AppStorage.get<boolean>('appActive') ?? false)) {
      return;
    }
    this.openPendingAssistLaunch();
    this.openPendingNfcOverlay();
  }

  private onNfcReaderTick(): void {
    this.openPendingNfcOverlay();
  }

  private openPendingShortcut(): void {
    if (!this.shortcutSettingsPending || this.appLocked || this.appUnlocking) {
      return;
    }
    this.openCompanionSettings();
    this.shortcutSettingsPending = false;
  }

  private openPendingNotificationUri(): void {
    const uri = this.notificationPendingUri.trim();
    const tick = this.notificationPendingUriTick;
    if (tick <= 0 || uri.length === 0 || this.appLocked || this.appUnlocking) {
      return;
    }
    if (this.pendingNotificationUriProcessingTick === tick) {
      return;
    }
    this.pendingNotificationUriProcessingTick = tick;
    this.openNotificationUri(uri, this.notificationPendingServerInstanceId.trim(), tick)
      .catch((): void => {
        if (this.notificationPendingUriTick === tick) {
          this.clearPendingNotificationUri();
        }
      })
      .finally((): void => {
        if (this.pendingNotificationUriProcessingTick === tick) {
          this.pendingNotificationUriProcessingTick = 0;
        }
      });
  }

  private async openNotificationUri(uri: string, serverInstanceId: string, tick: number): Promise<void> {
    const context = this.context();
    const activeServerId = ServerManager.getActiveServerIdSync(context);
    let baseUrl = this.haBaseUrl;
    let serverSwitched = false;
    const isHomeAssistantNavigation = !UrlService.isHttpLikeUrl(uri) ||
      uri.startsWith('homeassistant://navigate/');
    if (serverInstanceId.length > 0 && isHomeAssistantNavigation) {
      const targetInfo = await ServerManager.getServerInfo(context, serverInstanceId);
      if (!StorageService.hasCredentials(targetInfo)) {
        throw new Error('notification target server is unavailable');
      }
      if (!this.isCurrentNotificationUri(tick)) {
        return;
      }
      if (serverInstanceId !== activeServerId) {
        const activatedInfo = await this.activateServerForNotificationUri(serverInstanceId, tick);
        if (!this.isCurrentNotificationUri(tick)) {
          return;
        }
        baseUrl = activatedInfo.baseUrl;
        serverSwitched = true;
      } else {
        baseUrl = targetInfo.baseUrl;
      }
    }
    const normalizedBaseUrl = UrlService.normalizeBaseUrl(baseUrl);
    if (normalizedBaseUrl.length === 0) {
      return;
    }
    const resolved = UrlService.resolveFrontendUrl(normalizedBaseUrl, uri);
    if (!UrlService.isHttpLikeUrl(resolved)) {
      return;
    }
    if (UrlService.endpointKey(resolved) !== UrlService.endpointKey(normalizedBaseUrl)) {
      this.openExternalUrl(resolved);
      this.clearPendingNotificationUri();
      return;
    }
    const targetUrl = UrlService.buildDashboardUrl(resolved);
    const reuseCurrentDashboard = !serverSwitched &&
      this.step === AppRoute.DASHBOARD && this.isWebControllerMounted();
    if (!reuseCurrentDashboard) {
      this.openDashboard();
    }
    this.dashboardUrl = targetUrl;
    this.dashboardCurrentUrl = targetUrl;
    this.dashboardConnectionErrorVisible = false;
    if (reuseCurrentDashboard) {
      this.dashboardClearHistoryPending = false;
      this.dashboardConnectionWaitToken += 1;
    } else {
      this.dashboardLoadedUrl = '';
      this.dashboardClearHistoryPending = true;
      this.dashboardFrontendConnected = false;
      this.dashboardBridgeReady = false;
      this.dashboardAuthProvided = false;
    }
    if (serverSwitched) {
      this.beginDashboardLoading();
      this.forceLoadDashboard(targetUrl);
      this.clearPendingNotificationUri();
      return;
    }
    this.tryRunWebScript(CardEntityDetailLaunchService.navigateToDashboardScript(targetUrl), (raw): void => {
      const result = String(raw);
      if (result === 'true' || result === '"true"') {
        this.showDashboardContent();
        return;
      }
      this.dashboardLoadedUrl = '';
      this.dashboardBridgeReady = false;
      this.dashboardAuthProvided = false;
      this.beginDashboardLoading();
      this.forceLoadDashboard(targetUrl);
    });
    this.clearPendingNotificationUri();
  }

  private async activateServerForNotificationUri(
    serverInstanceId: string,
    tick: number
  ): Promise<StoredServerInfo> {
    const context = this.context();
    await AppSettingsStore.saveCurrentAppStorage(context);
    if (!this.isCurrentNotificationUri(tick)) {
      throw new Error('stale notification URI request');
    }
    const info = await ServerManager.activateServer(context, serverInstanceId);
    if (!StorageService.hasCredentials(info)) {
      throw new Error('notification target server is unavailable');
    }
    await this.restoreInstanceAppSettingsState();
    if (!this.isCurrentNotificationUri(tick)) {
      throw new Error('stale notification URI request');
    }
    AppSessionRuntimeService.applyServerInfoToState(this, info);
    this.syncCardServerConnection();
    this.configSummary = Localization.t('common_not_set');
    this.haVersion = AppStorage.get<string>('haServerVersion') ?? '';
    this.applyThemePreferences();
    this.applyWindowPreferences();
    this.runPendingDashboardTasks();
    this.resetSensorRuntime();
    this.syncPublicSensors('server_switched');
    this.selectedServerSettingsId = serverInstanceId;
    this.selectedServerSettingsInfo = info;
    this.selectedServerSettingsName = SettingsSummaryService.serverDisplayName('', info.baseUrl);
    this.selectedServerSettingsActive = true;
    this.refreshServerOptions();
    this.fetchHaConfig().catch((): void => {});
    return info;
  }

  private isCurrentNotificationUri(tick: number): boolean {
    return this.notificationPendingUriTick === tick && this.notificationPendingUri.trim().length > 0;
  }

  private clearPendingNotificationUri(): void {
    AppStorage.setOrCreate<string>(NotificationActionService.PENDING_URI_KEY, '');
    AppStorage.setOrCreate<string>(NotificationActionService.PENDING_SERVER_INSTANCE_ID_KEY, '');
    AppStorage.setOrCreate<number>(NotificationActionService.PENDING_TICK_KEY, 0);
  }

  private openPendingNfcOverlay(): void {
    if (this.nfcTick > 0 && this.nfcReaderPending && !this.appLocked && !this.appUnlocking) {
      this.nfcOverlayVisible = true;
      this.nfcReaderPending = false;
    }
  }

  private openPendingAssistLaunch(): void {
    if (this.assistPendingLaunchTick <= 0 || this.appLocked || this.appUnlocking) {
      return;
    }
    this.openAssistConversation(JSON.stringify({
      start_listening: this.assistPendingStartListening
    }));
    this.assistPendingLaunchTick = 0;
  }

  private openAssistConversationFromWakeWord(): void {
    this.assistOverlayLifecycle.beginWakeSession();
    const context = this.context() as common.UIAbilityContext;
    if (this.appLocked || this.appUnlocking) {
      AssistLaunchService.publishPending(true);
      const microphoneReleased = this.nextAssistAudioCaptureReady ?? Promise.resolve();
      microphoneReleased
        .then((): void => {
          if (this.nextAssistAudioCaptureReady !== microphoneReleased) {
            return;
          }
          this.nextAssistAudioCaptureReady = undefined;
          if (this.appLocked || this.appUnlocking) {
            this.refreshAssistWakeWordRuntime();
          }
        });
      return;
    }
    if (AppStorage.get<boolean>('appActive') ?? false) {
      this.openAssistConversation('{}');
      return;
    }
    AssistLaunchService.start(context, true).catch((err: Error | string | number | boolean | Object): void => {
      this.assistOverlayLifecycle.cancel();
      this.nextAssistAudioCaptureReady = undefined;
      this.refreshAssistWakeWordRuntime();
      hilog.warn(DOMAIN, TAG, 'Failed to foreground assist conversation. Cause: %{public}s', this.stringifyError(err));
    });
  }

  private openPendingEntityDetailFromCard(): void {
    const entityId = this.cardPendingEntityDetailEntityId.trim();
    const tick = this.cardPendingEntityDetailTick;
    if (tick <= 0 || this.pendingEntityDetailProcessingTick > 0 ||
      !CardEntityDetailLaunchService.isValidEntityId(entityId)) {
      return;
    }
    const serverInstanceId = this.cardPendingEntityDetailServerInstanceId.trim();
    this.pendingEntityDetailProcessingTick = tick;
    this.openEntityDetailFromCard(entityId, serverInstanceId, tick)
      .then((): void => {
        const isCurrent = this.isCurrentPendingEntityDetailRequest(entityId, serverInstanceId, tick);
        this.pendingEntityDetailProcessingTick = 0;
        if (!isCurrent) {
          this.openPendingEntityDetailFromCard();
          return;
        }
        this.cardPendingEntityDetailEntityId = '';
        this.cardPendingEntityDetailServerInstanceId = '';
        this.cardPendingEntityDetailTick = 0;
      })
      .catch((err: Error): void => {
        const isCurrent = this.isCurrentPendingEntityDetailRequest(entityId, serverInstanceId, tick);
        this.pendingEntityDetailProcessingTick = 0;
        if (!isCurrent) {
          this.openPendingEntityDetailFromCard();
          return;
        }
        this.cardPendingEntityDetailEntityId = '';
        this.cardPendingEntityDetailServerInstanceId = '';
        this.cardPendingEntityDetailTick = 0;
        this.message = this.stringifyError(err);
      });
  }

  private isCurrentPendingEntityDetailRequest(entityId: string, serverInstanceId: string, tick: number): boolean {
    return this.cardPendingEntityDetailTick === tick &&
      this.cardPendingEntityDetailEntityId.trim() === entityId &&
      this.cardPendingEntityDetailServerInstanceId.trim() === serverInstanceId.trim();
  }

  private isCurrentEntityDetailScriptRequest(entityId: string, tick: number): boolean {
    return this.pendingEntityDetailRequestTick === tick &&
      this.pendingEntityDetailEntityId.trim() === entityId;
  }

  private async openEntityDetailFromCard(entityId: string, serverInstanceId: string, tick: number): Promise<void> {
    const context = this.context();
    const activeServerId = ServerManager.getActiveServerIdSync(context);
    let cardServerId = serverInstanceId.trim();
    let baseUrl = this.haBaseUrl;
    if (cardServerId.length > 0 && cardServerId !== activeServerId) {
      const info = await this.activateServerForEntityDetail(cardServerId, entityId, serverInstanceId, tick);
      if (!this.isCurrentPendingEntityDetailRequest(entityId, serverInstanceId, tick)) {
        return;
      }
      baseUrl = info.baseUrl;
    }
    if (cardServerId.length === 0) {
      cardServerId = activeServerId;
    }
    const resolvedBaseUrl = await this.resolveAllowedServerBaseUrl(cardServerId, baseUrl);
    if (!this.isCurrentPendingEntityDetailRequest(entityId, serverInstanceId, tick)) {
      return;
    }
    this.openEntityDetailDashboard(entityId, resolvedBaseUrl, tick);
  }

  private async activateServerForEntityDetail(
    serverInstanceId: string,
    entityId: string,
    requestServerInstanceId: string,
    tick: number
  ): Promise<StoredServerInfo> {
    const context = this.context();
    await AppSettingsStore.saveCurrentAppStorage(context);
    this.ensureCurrentPendingEntityDetailRequest(entityId, requestServerInstanceId, tick);
    const record = await ServerInstanceStore.load(context, serverInstanceId);
    this.ensureCurrentPendingEntityDetailRequest(entityId, requestServerInstanceId, tick);
    if (!record || !StorageService.hasCredentials(record.info)) {
      throw new Error('missing server login');
    }
    const previousRuntime = await ServerInstanceStore.loadRuntime(context);
    this.ensureCurrentPendingEntityDetailRequest(entityId, requestServerInstanceId, tick);
    await this.commitActiveServerForEntityDetail(context, previousRuntime, record.id, record.info);
    if (!this.isCurrentPendingEntityDetailRequest(entityId, requestServerInstanceId, tick)) {
      await this.restoreServerRuntimeForEntityDetail(context, previousRuntime);
      throw new Error('stale entity detail request');
    }
    await this.restoreInstanceAppSettingsState();
    if (!this.isCurrentPendingEntityDetailRequest(entityId, requestServerInstanceId, tick)) {
      await this.restoreServerRuntimeForEntityDetail(context, previousRuntime);
      throw new Error('stale entity detail request');
    }
    AppSessionRuntimeService.applyServerInfoToState(this, record.info);
    this.syncCardServerConnection();
    this.configSummary = Localization.t('common_not_set');
    this.haVersion = AppStorage.get<string>('haServerVersion') ?? '';
    this.applyThemePreferences();
    this.applyWindowPreferences();
    this.resetSensorRuntime();
    this.syncPublicSensors('server_switched');
    this.selectedServerSettingsId = serverInstanceId;
    this.selectedServerSettingsInfo = record.info;
    this.selectedServerSettingsName = SettingsSummaryService.serverDisplayName('', record.info.baseUrl);
    this.selectedServerSettingsActive = true;
    this.refreshServerOptions();
    this.fetchHaConfig().catch((): void => {});
    return record.info;
  }

  private ensureCurrentPendingEntityDetailRequest(entityId: string, serverInstanceId: string, tick: number): void {
    if (!this.isCurrentPendingEntityDetailRequest(entityId, serverInstanceId, tick)) {
      throw new Error('stale entity detail request');
    }
  }

  private async commitActiveServerForEntityDetail(
    context: common.Context,
    previousRuntime: ServerRuntimeState,
    serverInstanceId: string,
    info: StoredServerInfo
  ): Promise<void> {
    const runtime: ServerRuntimeState = {
      activeServerId: serverInstanceId,
      serverOrder: previousRuntime.serverOrder.slice()
    };
    if (!runtime.serverOrder.includes(serverInstanceId)) {
      runtime.serverOrder.push(serverInstanceId);
    }
    await ServerInstanceStore.saveRuntime(context, runtime);
    ServerManager.applyActiveToAppStorage(info);
  }

  private async restoreServerRuntimeForEntityDetail(
    context: common.Context,
    runtime: ServerRuntimeState
  ): Promise<void> {
    await ServerInstanceStore.saveRuntime(context, runtime);
    const info = runtime.activeServerId.length > 0 ?
      ServerManager.getServerInfoSync(context, runtime.activeServerId) :
      StorageService.emptyServerInfo();
    ServerManager.applyActiveToAppStorage(info);
    await this.restoreInstanceAppSettingsState();
  }

  private openEntityDetailDashboard(entityId: string, baseUrl: string, tick: number): void {
    const normalizedBaseUrl = UrlService.normalizeBaseUrl(baseUrl);
    if (normalizedBaseUrl.length === 0) {
      return;
    }
    this.pendingEntityDetailEntityId = entityId;
    this.pendingEntityDetailRequestTick = tick;
    this.pendingEntityDetailBaseUrl = normalizedBaseUrl;
    this.pendingEntityDetailScriptInFlight = false;
    this.pendingEntityDetailDashboardNavigation = false;
    this.entityDetailOpenedFromCard = false;
    if (this.canOpenEntityDetailInCurrentDashboard(normalizedBaseUrl)) {
      this.step = AppRoute.DASHBOARD;
      this.runPendingEntityDetailScript();
      return;
    }
    const dashboardUrl = this.dashboardUrlForEntityDetail(normalizedBaseUrl, entityId);
    this.pendingEntityDetailDashboardNavigation = true;
    this.openDashboard();
    this.dashboardUrl = dashboardUrl;
    this.dashboardLoadedUrl = '';
    this.dashboardCurrentUrl = dashboardUrl;
    this.dashboardBridgeReady = false;
    this.dashboardAuthProvided = false;
  }

  private canOpenEntityDetailInCurrentDashboard(baseUrl: string): boolean {
    if (!this.isWebControllerMounted() || this.dashboardInsecureBlocked) {
      return false;
    }
    const currentUrl = this.currentDashboardUrl();
    if (!UrlService.isHttpLikeUrl(currentUrl)) {
      return false;
    }
    return this.isCurrentHaFrontendUrlForEntityDetail(baseUrl, currentUrl);
  }

  private dashboardUrlForEntityDetail(baseUrl: string, entityId: string): string {
    const currentUrl = this.currentDashboardUrl();
    if (UrlService.isHttpLikeUrl(currentUrl) &&
      this.isCurrentHaFrontendUrlForEntityDetail(baseUrl, currentUrl)) {
      return UrlService.buildEntityDetailUrl(UrlService.normalizeBaseUrl(currentUrl), entityId);
    }
    return UrlService.buildEntityDetailUrl(baseUrl, entityId);
  }

  private isCurrentHaFrontendUrlForEntityDetail(baseUrl: string, currentUrl: string): boolean {
    if (!UrlService.isHttpLikeUrl(currentUrl)) {
      return false;
    }
    const currentKey = UrlService.endpointKey(currentUrl);
    if (currentKey === UrlService.endpointKey(baseUrl)) {
      return true;
    }
    const aliases = [this.haBaseUrl, this.serverExternalUrl, this.serverInternalUrl];
    for (let i = 0; i < aliases.length; i++) {
      const alias = UrlService.normalizeBaseUrl(aliases[i]);
      if (alias.length > 0 && currentKey === UrlService.endpointKey(alias)) {
        return true;
      }
    }
    return false;
  }

  private isPendingEntityDetailDashboardUrl(url: string): boolean {
    return this.pendingEntityDetailBaseUrl.length > 0 &&
      this.isCurrentHaFrontendUrlForEntityDetail(this.pendingEntityDetailBaseUrl, url);
  }

  private navigatePendingEntityDetailToDashboard(entityId: string, tick: number, panelUrl: string = ''): void {
    const baseUrl = this.pendingEntityDetailBaseUrl;
    if (baseUrl.length === 0 || !this.isCurrentEntityDetailScriptRequest(entityId, tick)) {
      return;
    }
    const panelPath = panelUrl.trim();
    const frontendPath = panelPath.length > 0 ? `/${panelPath.startsWith('/') ? panelPath.slice(1) : panelPath}` : '/';
    const dashboardUrl = UrlService.buildEntityDetailUrl(baseUrl, entityId, frontendPath);
    this.pendingEntityDetailDashboardNavigation = true;
    this.openDashboard();
    this.dashboardUrl = dashboardUrl;
    this.dashboardCurrentUrl = dashboardUrl;
    this.tryRunWebScript(CardEntityDetailLaunchService.navigateToDashboardScript(dashboardUrl), (raw): void => {
      if (!this.isCurrentEntityDetailScriptRequest(entityId, tick)) {
        return;
      }
      const result = String(raw);
      if (result === 'true' || result === '"true"') {
        if (this.isPendingEntityDetailDashboardUrl(this.currentDashboardUrl())) {
          this.pendingEntityDetailDashboardNavigation = false;
          this.runPendingEntityDetailScript();
        }
        return;
      }
      this.dashboardLoadedUrl = '';
      this.dashboardBridgeReady = false;
      this.dashboardAuthProvided = false;
      this.forceLoadDashboard(dashboardUrl);
    });
  }

  private runPendingEntityDetailScript(): void {
    const entityId = this.pendingEntityDetailEntityId.trim();
    const requestTick = this.pendingEntityDetailRequestTick;
    if (!CardEntityDetailLaunchService.isValidEntityId(entityId)) {
      return;
    }
    if (this.pendingEntityDetailDashboardNavigation || this.pendingEntityDetailScriptInFlight) {
      return;
    }
    this.pendingEntityDetailScriptInFlight = true;
    this.tryRunWebScript(CardEntityDetailLaunchService.moreInfoScript(entityId), (raw): void => {
      this.pendingEntityDetailScriptInFlight = false;
      if (!this.isCurrentEntityDetailScriptRequest(entityId, requestTick)) {
        this.runPendingEntityDetailScript();
        return;
      }
      const result = this.normalizeEntityDetailScriptResult(String(raw));
      if (result === 'opened' || result === 'true') {
        this.pendingEntityDetailEntityId = '';
        this.pendingEntityDetailRequestTick = 0;
        this.pendingEntityDetailBaseUrl = '';
        this.pendingEntityDetailDashboardNavigation = false;
        this.entityDetailOpenedFromCard = true;
        return;
      }
      if (result === 'missing_entity') {
        this.pendingEntityDetailEntityId = '';
        this.pendingEntityDetailRequestTick = 0;
        this.pendingEntityDetailBaseUrl = '';
        this.pendingEntityDetailDashboardNavigation = false;
        this.entityDetailOpenedFromCard = false;
        hilog.warn(DOMAIN, TAG, 'Pending entity detail target is missing. entity=%{public}s', entityId);
        return;
      }
      if (result === 'not_dashboard' || result.startsWith('not_dashboard:')) {
        this.navigatePendingEntityDetailToDashboard(entityId, requestTick, this.entityDetailDashboardPanelFromResult(result));
      }
    });
  }

  private normalizeEntityDetailScriptResult(result: string): string {
    if (result.length >= 2 && result.startsWith('"') && result.endsWith('"')) {
      return result.slice(1, result.length - 1);
    }
    return result;
  }

  private entityDetailDashboardPanelFromResult(result: string): string {
    const prefix = 'not_dashboard:';
    if (!result.startsWith(prefix)) {
      return '';
    }
    const encoded = result.slice(prefix.length).trim();
    if (encoded.length === 0) {
      return '';
    }
    try {
      return decodeURIComponent(encoded);
    } catch (_) {
      return encoded;
    }
  }

  private shouldCloseCardEntityDetailBeforeDashboardBack(): boolean {
    return this.entityDetailOpenedFromCard && this.step === AppRoute.DASHBOARD;
  }

  currentStoredServerInfo(): StoredServerInfo { return AppSessionRuntimeService.currentStoredServerInfo(this); }

  currentSettingsServerInfo(): StoredServerInfo {
    if (this.selectedServerSettingsId.length > 0) {
      return this.selectedServerSettingsInfo;
    }
    return this.currentStoredServerInfo();
  }

  private async resolveAllowedServerBaseUrl(serverId: string, fallbackBaseUrl: string): Promise<string> {
    const context = this.context();
    let targetId = serverId.trim();
    if (targetId.length === 0) {
      targetId = ServerManager.getActiveServerIdSync(context);
    }
    if (targetId.length === 0 && fallbackBaseUrl.trim().length > 0) {
      targetId = ServerManager.findServerIdByBaseUrlSync(context, fallbackBaseUrl);
    }
    if (targetId.length === 0) {
      return UrlService.normalizeBaseUrl(fallbackBaseUrl);
    }
    const policy = await HaConnectionPolicyService.resolveServerBaseUrl(context, targetId);
    return policy.allowed ? policy.baseUrl : '';
  }

  applySettingsServerInfo(info: StoredServerInfo): void {
    if (this.selectedServerSettingsId.length === 0) {
      this.applyStoredServerInfo(info);
      return;
    }
    this.selectedServerSettingsInfo = info;
    if (this.selectedServerSettingsActive) {
      AppSessionRuntimeService.applyServerInfoToState(this, info);
      ServerManager.applyActiveToAppStorage(info);
    }
    ServerManager.updateServerInfo(this.context(), this.selectedServerSettingsId, info)
      .then((): void => {
        this.refreshServerOptions();
      })
      .catch((): void => {});
  }

  updateSettingsServerName(name: string, info: StoredServerInfo): void {
    const value = name.trim();
    if (value.length === 0 || this.selectedServerSettingsId.length === 0) {
      return;
    }
    this.selectedServerSettingsName = value;
    ServerManager.updateServerName(this.context(), this.selectedServerSettingsId, value)
      .then((): void => {
        this.refreshServerOptions();
      })
      .catch((): void => {});
  }

  syncSettingsServerNameToHomeAssistant(name: string, info: StoredServerInfo): void {
    const value = name.trim();
    if (value.length === 0 || !StorageService.hasLogin(info)) {
      return;
    }
    this.resolveAllowedServerBaseUrl(this.selectedServerSettingsId, info.baseUrl)
      .then((baseUrl: string): Promise<void> => {
        if (baseUrl.length === 0) {
          return Promise.resolve();
        }
        return HaApiService.updateCoreLocationName(baseUrl, info.accessToken, value);
      })
      .then((): void => {
        this.message = Localization.t('server_name_synced');
        if (this.selectedServerSettingsId.length > 0) {
          this.refreshServerNameFromServer(this.selectedServerSettingsId, info);
        } else {
          this.fetchHaConfig().catch((): void => {});
        }
      })
      .catch((err: Error): void => {
        this.message = Localization.format('server_name_sync_failed', 'error', this.stringifyError(err));
      });
  }

  applyStoredServerInfo(info: StoredServerInfo): void {
    if (this.addingServerFromSettings) {
      AppSessionRuntimeService.applyServerInfoToState(this, info);
      ServerManager.applyActiveToAppStorage(info);
      if (StorageService.hasLogin(info) && info.accessToken !== this.addServerSnapshot.accessToken) {
        ServerManager.addServerAndActivate(this.context(), info)
          .then(async (): Promise<void> => {
            await this.fetchHaConfig().catch((): void => {});
            this.syncCardServerConnection();
            this.refreshServerOptions();
          })
          .catch((): void => {});
      }
      return;
    }
    AppSessionRuntimeService.applyStoredServerInfo(
      this.context(),
      this,
      info,
      (): void => {
        this.syncCardServerConnection();
        this.refreshServerOptions();
      }
    );
  }

  refreshServerOptions(): void {
    ServerManager.listServers(this.context())
      .then((servers: ManagedServer[]): Promise<ManagedServer | undefined> => {
        return ServerManager.getActiveServer(this.context())
          .then((active: ManagedServer | undefined): ManagedServer | undefined => {
            const activeId = active ? active.id : '';
            const nextServerOptions = this.serverOptionsFromServers(servers, activeId);
            let nextSelectedId = this.selectedServerSettingsId;
            let nextSelectedName = this.selectedServerSettingsName;
            let nextSelectedInfo = this.selectedServerSettingsInfo;
            let nextSelectedActive = this.selectedServerSettingsActive;
            if (this.selectedServerSettingsId.length > 0) {
              const selected = servers.find((server: ManagedServer): boolean => server.id === this.selectedServerSettingsId);
              if (selected) {
                nextSelectedId = selected.id;
                nextSelectedName = this.managedServerDisplayName(selected);
                nextSelectedInfo = selected.info;
                nextSelectedActive = selected.id === activeId;
              }
            } else if (active) {
              nextSelectedId = active.id;
              nextSelectedName = this.managedServerDisplayName(active);
              nextSelectedInfo = active.info;
              nextSelectedActive = true;
            }
            const changed = !this.sameServerOptions(this.serverOptions, nextServerOptions) ||
              nextSelectedId !== this.selectedServerSettingsId ||
              nextSelectedName !== this.selectedServerSettingsName ||
              nextSelectedActive !== this.selectedServerSettingsActive ||
              !this.sameStoredServerInfoForSettings(this.selectedServerSettingsInfo, nextSelectedInfo);
            if (changed) {
              this.serverOptions = nextServerOptions;
              this.selectedServerSettingsId = nextSelectedId;
              this.selectedServerSettingsName = nextSelectedName;
              this.selectedServerSettingsInfo = nextSelectedInfo;
              this.selectedServerSettingsActive = nextSelectedActive;
              this.refreshSettingsState();
            }
            return active;
          });
      })
      .catch((): void => {});
  }

  private sameServerOptions(current: ServerOption[], next: ServerOption[]): boolean {
    if (current.length !== next.length) {
      return false;
    }
    for (let i = 0; i < current.length; i++) {
      if (current[i].id !== next[i].id ||
        current[i].name !== next[i].name ||
        current[i].summary !== next[i].summary ||
        current[i].active !== next[i].active) {
        return false;
      }
    }
    return true;
  }

  private sameStoredServerInfoForSettings(current: StoredServerInfo, next: StoredServerInfo): boolean {
    return current.baseUrl === next.baseUrl &&
      current.accessToken === next.accessToken &&
      current.refreshToken === next.refreshToken &&
      current.accessTokenExpiresAt === next.accessTokenExpiresAt &&
      current.deviceName === next.deviceName &&
      current.mobileAppDeviceId === next.mobileAppDeviceId &&
      current.webhookId === next.webhookId &&
      current.webhookSecret === next.webhookSecret &&
      current.cloudhookUrl === next.cloudhookUrl &&
      current.remoteUiUrl === next.remoteUiUrl;
  }

  private serverOptionsFromServers(servers: ManagedServer[], activeId: string): ServerOption[] {
    return servers.map((server: ManagedServer): ServerOption => {
      if (this.shouldRefreshManagedServerName(server)) {
        this.refreshServerNameFromServer(server.id, server.info);
      }
      return {
        id: server.id,
        name: this.managedServerDisplayName(server),
        summary: this.serverDeviceSummary(server.info),
        active: server.id === activeId
      };
    });
  }

  private applySelectedServerSettings(server: ManagedServer, activeId: string): void {
    this.selectedServerSettingsId = server.id;
    this.selectedServerSettingsName = this.managedServerDisplayName(server);
    this.selectedServerSettingsInfo = server.info;
    this.selectedServerSettingsActive = server.id === activeId;
  }

  private managedServerDisplayName(server: ManagedServer): string {
    const name = server.name.trim();
    if (name.length > 0 && !this.isGeneratedServerName(name, server.info)) {
      return name;
    }
    return 'Home Assistant';
  }

  private shouldRefreshManagedServerName(server: ManagedServer): boolean {
    return StorageService.hasLogin(server.info) && this.isGeneratedServerName(server.name, server.info);
  }

  private isGeneratedServerName(name: string, info: StoredServerInfo): boolean {
    const value = name.trim().replace(/\/+$/, '');
    if (value.length === 0) {
      return true;
    }
    return value === info.baseUrl.trim().replace(/\/+$/, '');
  }

  private serverDeviceSummary(info: StoredServerInfo): string {
    const savedDeviceName = info.deviceName.trim();
    if (savedDeviceName.length > 0) {
      return savedDeviceName;
    }
    const currentDeviceName = this.deviceName.trim();
    if (currentDeviceName.length > 0 && currentDeviceName !== 'HarmonyOS Device') {
      return currentDeviceName;
    }
    return MobileAppRegistrationService.defaultDeviceName();
  }

  private persistActiveServerNameFromConfig(): void {
    const name = SettingsSummaryService.serverDisplayName('', this.configSummary).trim();
    if (name.length === 0 || name === Localization.t('common_not_set')) {
      return;
    }
    this.serverNameOverride = '';
    ServerManager.updateActiveServerName(this.context(), name)
      .then((): void => {
        this.refreshServerOptions();
      })
      .catch((): void => {});
  }

  private serverNameFromConfigSummary(summary: string): string {
    if (summary.indexOf('|') < 0) {
      return '';
    }
    const name = SettingsSummaryService.serverDisplayName('', summary).trim();
    return name === Localization.t('common_not_set') ? '' : name;
  }

  private refreshServerNameFromServer(serverId: string, info: StoredServerInfo): void {
    if (serverId.length === 0 || !StorageService.hasLogin(info)) {
      return;
    }
    this.resolveAllowedServerBaseUrl(serverId, info.baseUrl)
      .then((baseUrl: string) => {
        if (baseUrl.length === 0) {
          return Promise.reject(new Error('blocked_by_connection_policy'));
        }
        return AuthRuntimeService.fetchConfigWithRefresh(baseUrl, info.accessToken, info.refreshToken);
      })
      .then(async (result): Promise<void> => {
        let latestInfo: StoredServerInfo = info;
        if (result.refreshed && result.accessToken.length > 0) {
          latestInfo = StorageService.applyRefresh(info, result.accessToken, result.refreshToken, result.accessTokenExpiresAt);
          await ServerManager.updateServerInfo(this.context(), serverId, latestInfo);
        }
        const name = this.serverNameFromConfigSummary(result.summary);
        if (name.length === 0) {
          return;
        }
        await ServerManager.updateServerName(this.context(), serverId, name);
        if (this.selectedServerSettingsId === serverId) {
          this.selectedServerSettingsName = name;
          this.selectedServerSettingsInfo = latestInfo;
        }
        this.refreshServerOptions();
      })
      .catch((): void => {});
  }

  switchServer(serverId: string): void {
    this.showServerSwitcherDialog = false;
    this.pendingImprovCommandIds.clear();
    this.pendingImprovNavigatePaths.clear();
    if (this.improvRuntimeService.isActive()) {
      this.closeImprovOverlay();
    }
    const context = this.context();
    AppSettingsStore.saveCurrentAppStorage(context)
      .then((): Promise<StoredServerInfo> => ServerManager.activateServer(context, serverId))
      .then(async (info: StoredServerInfo): Promise<StoredServerInfo> => {
        await this.restoreInstanceAppSettingsState();
        return info;
      })
      .then((info: StoredServerInfo): void => {
        if (!StorageService.hasLogin(info)) {
          return;
        }
        this.applyStoredServerInfo(info);
        this.configSummary = Localization.t('common_not_set');
        this.haVersion = AppStorage.get<string>('haServerVersion') ?? '';
        const nextDashboardUrl = UrlService.buildDashboardUrl(info.baseUrl);
        this.dashboardUrl = nextDashboardUrl;
        this.dashboardLoadedUrl = '';
        this.dashboardCurrentUrl = nextDashboardUrl;
        this.dashboardBridgeReady = false;
        this.dashboardAuthProvided = false;
        this.nativeSettingsReturnUrl = '';
        this.dashboardBackToHomePending = false;
        this.applyThemePreferences();
        this.applyWindowPreferences();
        this.runPendingDashboardTasks();
        this.resetSensorRuntime();
        this.syncPublicSensors('server_switched');
        this.selectedServerSettingsId = serverId;
        this.selectedServerSettingsInfo = info;
        this.selectedServerSettingsName = SettingsSummaryService.serverDisplayName('', info.baseUrl);
        this.selectedServerSettingsActive = true;
        this.refreshServerOptions();
        this.fetchHaConfig().catch((): void => {});
        this.openDashboard();
        this.forceLoadDashboard(nextDashboardUrl);
      })
      .catch((err: Error): void => {
        this.message = err.message;
      });
  }

  private openSelectedServerDashboard(): void {
    const baseUrl = this.selectedServerSettingsInfo.baseUrl.trim().length > 0
      ? this.selectedServerSettingsInfo.baseUrl
      : this.haBaseUrl;
    const normalized = UrlService.normalizeBaseUrl(baseUrl);
    if (!normalized) {
      return;
    }
    const nextDashboardUrl = UrlService.buildDashboardUrl(normalized);
    this.dashboardUrl = nextDashboardUrl;
    this.dashboardLoadedUrl = '';
    this.dashboardCurrentUrl = nextDashboardUrl;
    this.dashboardBridgeReady = false;
    this.dashboardAuthProvided = false;
    this.nativeSettingsReturnUrl = '';
    this.dashboardBackToHomePending = false;
    this.runPendingDashboardTasks();
    this.openDashboard();
    this.forceLoadDashboard(nextDashboardUrl);
  }

  private activateSelectedServerOrRefresh(): void {
    if (this.selectedServerSettingsId.length === 0) {
      return;
    }
    const context = this.context();
    const activeId = ServerManager.getActiveServerIdSync(context);
    if (activeId === this.selectedServerSettingsId) {
      AppSettingsStore.saveCurrentAppStorage(context)
        .then((): void => this.openSelectedServerDashboard())
        .catch((): void => this.openSelectedServerDashboard());
      return;
    }
    this.switchServer(this.selectedServerSettingsId);
  }

  syncCardServerConnection(): void {
    CardFormService.refreshRegisteredForms(this.context()).catch((): void => {});
  }

  openCompanionChoiceDialog(key: string): void {
    SettingsChoiceRuntimeService.openDialog(this, key);
    this.refreshSettingsState();
  }

  closeCompanionChoiceDialog(): void {
    SettingsChoiceRuntimeService.closeDialog(this);
    this.refreshSettingsState();
  }

  selectCompanionChoice(value: string): void { SettingsChoiceRuntimeService.selectCompanionChoice(this, AppRuntimeCallbackFactory.settingsChoice(this), value); }

  selectSettingsDetailChoice(key: string, value: string): void { SettingsChoiceRuntimeService.selectSettingsDetailChoice(this, AppRuntimeCallbackFactory.settingsChoice(this), key, value); }

  applySensorFlags(flags: SensorRuntimeFlags): void {
    this.applyingSensorFlags = true;
    try {
      SensorRuntimeBridgeService.applyFlags(this, flags);
    } finally {
      this.applyingSensorFlags = false;
    }
    this.applySensorPreferenceEffects(flags);
  }

  setLocationHistoryJsonValue(value: string): void {
    if (this.locationHistoryJson === value) {
      return;
    }
    this.locationHistoryJson = value;
    AppSettingsStore.saveLocationHistoryJson(this.context(), value).catch((): void => {});
  }

  setLocationSentModeValue(value: string): void {
    this.locationSentMode = value;
    AppSettingsStore.saveLocationSentMode(this.context(), value).catch((): void => {});
  }

  setLocationDiagnosticsJsonValue(value: string): void {
    if (this.locationDiagnosticsJson === value) {
      return;
    }
    this.locationDiagnosticsJson = value;
    AppSettingsStore.saveLocationDiagnosticsJson(this.context(), value).catch((): void => {});
  }

  setLocationGeofenceStatusValue(value: string): void {
    if (this.locationGeofenceStatus === value) {
      return;
    }
    this.locationGeofenceStatus = value;
    AppSettingsStore.saveLocationGeofenceStatus(this.context(), value).catch((): void => {});
  }

  refreshLocationZones(syncAfterRefresh: boolean): void { this.sensorRuntimeService.refreshLocationZones(syncAfterRefresh, AppRuntimeCallbackFactory.sensors(this)); }

  refreshCurrentLocationForDiagnostics(trigger: string): void {
    this.sensorRuntimeService.refreshCurrentLocationForDiagnostics(trigger, AppRuntimeCallbackFactory.sensors(this));
  }

  syncPublicSensors(reason: string): void { this.sensorRuntimeService.syncPublicSensors(reason, AppRuntimeCallbackFactory.sensors(this)); }

  private loadSensorStates(): Promise<void> {
    return this.sensorRuntimeService.loadSensorStates(AppRuntimeCallbackFactory.sensors(this));
  }

  private refreshSensorStates(): void {
    this.sensorRuntimeService.refreshSensorStates(AppRuntimeCallbackFactory.sensors(this));
  }

  refreshSensorLiveRows(): void {
    SensorSettingsLiveStateStore.applySensorGroups(this.overlaySensorGroups());
  }

  toggleSensor(sensorId: string, enabled?: boolean): void {
    const flags = SensorRuntimeBridgeService.flags(this);
    let currentEnabled = false;
    let nextEnabled = false;
    if (HarmonySensorService.isSupportedPublicSensor(sensorId)) {
      currentEnabled = this.sensorRuntimeService.isSensorEnabled(sensorId, flags);
      nextEnabled = enabled ?? !currentEnabled;
      SensorSettingsLiveStateStore.beginPendingChecked(sensorId, nextEnabled);
    }
    const handled = SensorRuntimeBridgeService.toggleSensor(
      this.sensorRuntimeService,
      this,
      sensorId,
      enabled,
      AppRuntimeCallbackFactory.sensors(this),
      (): void => {
        setTimeout((): void => {
          SensorSettingsLiveStateStore.commitPendingChecked(
            sensorId,
            this.sensorRuntimeService.isSensorEnabled(sensorId, SensorRuntimeBridgeService.flags(this))
          );
          this.refreshSensorLiveRows();
          this.refreshSensorStates();
          this.syncPublicSensors('sensor_preferences_changed');
        }, 300);
      },
      (): void => {
        SensorSettingsLiveStateStore.revertPendingChecked(sensorId, currentEnabled);
        this.refreshSensorLiveRows();
      }
    );
    if (!handled) {
      SensorSettingsLiveStateStore.revertPendingChecked(sensorId, currentEnabled);
    }
  }

  overlaySensorGroups(): SensorGroup[] {
    const cacheKey = this.overlaySensorGroupsKey();
    if (this.overlaySensorGroupsCacheKey === cacheKey) {
      return this.overlaySensorGroupsCache;
    }
    this.overlaySensorGroupsCacheKey = cacheKey;
    this.overlaySensorGroupsCache = SensorRuntimeBridgeService.sensorGroups(this.sensorRuntimeService, this);
    return this.overlaySensorGroupsCache;
  }

  overlayDirectSensorIds(): string[] {
    return HarmonySensorService.directSensorIdsFromJson(this.sensorDirectEnabledJson);
  }

  private overlaySensorGroupsKey(): string {
    const flags = SensorRuntimeBridgeService.flags(this);
    return [
      this.appLanguage,
      flags.batterySOCEnabled ? '1' : '0',
      flags.chargingStatusEnabled ? '1' : '0',
      flags.pluggedTypeEnabled ? '1' : '0',
      flags.bearerTypesEnabled ? '1' : '0',
      flags.lastUpdateTriggerEnabled ? '1' : '0',
      flags.locationBackgroundEnabled ? '1' : '0',
      flags.zoneBackgroundEnabled ? '1' : '0',
      flags.accurateLocationEnabled ? '1' : '0',
      flags.directSensorIds.join(',')
    ].join('|');
  }

  private overlaySnapshot(): AppRuntimeOverlaySnapshot {
    const cacheKey = this.overlaySnapshotKey();
    if (this.overlaySnapshotCache && this.overlaySnapshotCacheKey === cacheKey) {
      return this.overlaySnapshotCache;
    }
    this.overlaySnapshotCacheKey = cacheKey;
    this.overlaySnapshotCache = AppRuntimeOverlayService.snapshot(this);
    return this.overlaySnapshotCache;
  }

  private overlaySnapshotKey(): string {
    const profile = this.currentDeviceProfile();
    const sensorGroups = this.overlaySensorGroups();
    return [
      this.step.toString(),
      this.haBaseUrl,
      this.haAccessToken,
      this.haRefreshToken,
      this.assistOverlayVisible ? '1' : '0',
      this.assistStartListeningSignal.toString(),
      this.assistStartListeningRequested ? '1' : '0',
      this.nfcOverlayVisible ? '1' : '0',
      this.nfcCompleted ? '1' : '0',
      this.nfcError,
      this.nfcTick.toString(),
      this.improvOverlayVisible ? '1' : '0',
      this.improvPhase,
      this.improvDeviceName,
      this.improvSsid,
      this.improvError,
      profile.widthVp.toString(),
      profile.heightVp.toString(),
      profile.formFactor.toString(),
      profile.sizeClass.toString(),
      profile.contentMaxWidth.toString(),
      profile.settingsMaxWidth.toString(),
      this.sensorUpdateFrequency,
      this.settingsContentMaxWidth().toString(),
      this.overlaySensorGroupsCacheKey,
      sensorGroups.length.toString()
    ].join('|');
  }

  private overlayActions(): AppRuntimeOverlayActions {
    if (!this.overlayActionsCache) {
      this.overlayActionsCache = AppRuntimeOverlayService.actions(this);
    }
    return this.overlayActionsCache;
  }

  private settingsActions(): SettingsRuntimeActions {
    if (!this.settingsActionsCache) {
      this.settingsActionsCache = AppSettingsRuntimeService.actions(this);
    }
    return this.settingsActionsCache;
  }

  openAssistSettings(): void { this.step = 13; }

  handleDashboardGesture(direction: string, fingers: number): void {
    if (this.step !== AppRoute.DASHBOARD ||
      this.appLocked ||
      this.appUnlocking ||
      this.assistOverlayVisible ||
      this.nfcOverlayVisible ||
      this.improvRuntimeService.isActive() ||
      this.dashboardConnectionErrorVisible ||
      this.dashboardInsecureBlocked ||
      this.showServerSwitcherDialog) {
      return;
    }
    const key = DashboardGestureService.resolveGestureKey(direction, fingers);
    if (key.length === 0) {
      return;
    }
    const action = GestureRuntimeService.value(this, key);
    if (action === 'none') {
      return;
    }
    if (action === 'show_sidebar') {
      this.improvCommandId += 1;
      this.tryRunWebScript(DashboardGestureService.buildShowSidebarScript(this.improvCommandId));
      return;
    }
    if (action === 'quickbar_default' ||
      action === 'quickbar_entities' ||
      action === 'quickbar_devices' ||
      action === 'quickbar_commands') {
      const script = DashboardGestureService.buildQuickbarScript(action, this.isHomeAssistantAtLeast(2026, 2));
      if (script.length > 0) {
        this.tryRunWebScript(script);
      }
      return;
    }
    if (action === 'open_assist') {
      this.openAssistConversation(JSON.stringify({ start_listening: true }));
      return;
    }
    if (action === 'navigate_forward') {
      try {
        if (this.webCtrl.accessForward()) {
          this.webCtrl.forward();
        }
      } catch (_) {
      }
      return;
    }
    if (action === 'navigate_dashboard') {
      const targetUrl = UrlService.buildDashboardUrl(UrlService.normalizeBaseUrl(this.haBaseUrl));
      if (targetUrl.length > 0) {
        this.dashboardCurrentUrl = targetUrl;
        this.tryLoadWebUrl(targetUrl);
      }
      return;
    }
    if (action === 'navigate_reload') {
      DashboardRuntimeService.refresh(this.webCtrl);
      return;
    }
    if (action === 'navigate_open_in_browser') {
      const targetUrl = this.currentDashboardBrowserUrl();
      if (targetUrl.length > 0) {
        this.openExternalUrl(targetUrl);
      }
      return;
    }
    if (action === 'server_list') {
      this.openServerSwitcherDialog();
      return;
    }
    if (action === 'server_next') {
      this.switchServerByOffset(1);
      return;
    }
    if (action === 'server_previous') {
      this.switchServerByOffset(-1);
      return;
    }
    if (action === 'open_app_settings') {
      this.openCompanionSettings();
    }
  }

  private currentDashboardBrowserUrl(): string {
    try {
      const liveUrl = this.webCtrl.getUrl();
      if (UrlService.isHttpLikeUrl(liveUrl)) {
        return liveUrl;
      }
    } catch (_) {
    }
    if (UrlService.isHttpLikeUrl(this.dashboardCurrentUrl)) {
      return this.dashboardCurrentUrl;
    }
    if (UrlService.isHttpLikeUrl(this.dashboardUrl)) {
      return this.dashboardUrl;
    }
    return UrlService.normalizeBaseUrl(this.haBaseUrl);
  }

  private loadServerOptionsForGesture(
    onLoaded: (options: ServerOption[], activeId: string) => void,
    onFallback?: () => void
  ): void {
    const context = this.context();
    ServerManager.listServers(context)
      .then((servers: ManagedServer[]): Promise<void> => {
        return ServerManager.getActiveServer(context)
          .then((active: ManagedServer | undefined): void => {
            const activeId = active ? active.id : '';
            const options = this.serverOptionsFromServers(servers, activeId);
            this.serverOptions = options;
            onLoaded(options, activeId);
          });
      })
      .catch((): void => {
        if (onFallback) {
          onFallback();
        }
      });
  }

  private openServerSwitcherDialog(): void {
    this.loadServerOptionsForGesture(
      (options: ServerOption[]): void => {
        if (options.length > 0) {
          this.showServerSwitcherDialog = true;
        }
      },
      (): void => {
        if (this.serverOptions.length > 0) {
          this.showServerSwitcherDialog = true;
        }
      }
    );
  }

  private switchServerByOffset(offset: number): void {
    this.loadServerOptionsForGesture((options: ServerOption[], activeId: string): void => {
      const nextId = DashboardGestureService.nextServerId(options, activeId, offset);
      if (nextId.length > 0 && nextId !== activeId) {
        this.switchServer(nextId);
      }
    });
  }

  selectServerFromSwitcher(serverId: string): void {
    this.showServerSwitcherDialog = false;
    const activeId = ServerManager.getActiveServerIdSync(this.context());
    if (serverId.length > 0 && serverId !== activeId) {
      this.switchServer(serverId);
    }
  }

  closeServerSwitcher(): void {
    this.showServerSwitcherDialog = false;
  }

  openExternalUrl(url: string): void {
    const target = url.trim();
    if (target.length === 0) {
      return;
    }
    (this.context() as common.UIAbilityContext).startAbility({
      action: 'ohos.want.action.viewData',
      uri: target
    }).catch((): void => {
      this.message = target;
    });
  }

  handleSettingsAction(actionId: string): void {
    if (actionId === 'report_issue') {
      const url = 'https://github.com/duanyudan86/ha-companion-harmonyos/issues';
      this.openExternalUrl(url);
      return;
    }
    if (actionId.startsWith('open_server_detail:')) {
      this.openServerSettingsFor(actionId.substring('open_server_detail:'.length));
      return;
    }
    if (actionId === 'activate_server') {
      this.activateSelectedServerOrRefresh();
      return;
    }
    if (actionId === 'server_name') {
      if (this.selectedServerSettingsId.length > 0) {
        this.refreshServerNameFromServer(this.selectedServerSettingsId, this.selectedServerSettingsInfo);
      } else {
        this.fetchHaConfig().catch((): void => {});
      }
      return;
    }
    if (actionId.startsWith('switch_server:')) {
      this.switchServer(actionId.substring('switch_server:'.length));
      return;
    }
    if (actionId === 'open_sensor_settings' || actionId === 'open_sensor_update_frequency') {
      this.refreshSensorStates();
    }
    SettingsInteractionRuntimeService.handleSettingsAction(actionId, this, AppRuntimeCallbackFactory.settingsInteraction(this));
  }

  private isCompanionSettingsFlowVisible(): boolean {
    return SettingsRouteService.isCompanionSettingsFlowVisible(
      this.step,
      this.settingsDetailKey,
      this.nativeFeatureBackTarget
    );
  }

  build() {
    AppRuntimeShellHost({
      appLocked: this.appLocked,
      wearableProfile: this.isWearableProfile(),
      route: this.step,
      companionSettingsFlowVisible: this.isCompanionSettingsFlowVisible(),
      dark: this.appResolvedDark,
      appUnlocking: this.appUnlocking,
      wearSignedIn: this.isSignedIn(),
      wearServerName: SettingsSummaryService.serverDisplayName('', this.configSummary),
      wearServerUrl: this.haBaseUrl,
      onboardingSnapshot: AppOnboardingRuntimeService.snapshot(this),
      onboardingActions: AppOnboardingRuntimeService.actions(this),
      settingsSnapshot: AppSettingsRuntimeService.snapshot(this),
      settingsActions: this.settingsActions(),
      overlaySnapshot: this.overlaySnapshot(),
      overlayActions: this.overlayActions(),
      webSnapshot: AppWebRuntimeService.snapshot(this),
      webActions: AppWebRuntimeService.actions(this),
      webController: this.webCtrl,
      externalAppProxy: this.externalAppProxy,
      onViewportAreaChange: (width: Length, height: Length): void => this.updateViewportSize(width, height),
      onBackGesture: (): void => {
        if (!this.handleBackNavigation()) {
          this.moveAbilityToBackground();
        }
      },
      onUnlock: (): void => this.unlockApp(),
      onWearMessage: (message: string): void => {
        this.message = message;
      },
      onWearSwipeBack: (): void => {
        this.handleBackNavigation();
      },
      isNativeOnboardingStep: (): boolean => AppRoutePolicy.isNativeOnboardingStep(this.step),
    })
  }

}


