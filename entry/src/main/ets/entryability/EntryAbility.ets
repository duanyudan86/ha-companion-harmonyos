// Main HarmonyOS ability entry for the phone application.
// It prepares the window and loads the ArkUI app shell.
import web_webview from '@ohos.web.webview';
import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { HaBackgroundConnectionService } from '../features/background/HaBackgroundConnectionService';
import { LongRunningTaskService } from '../features/background/LongRunningTaskService';
import { HaLocationRuntimeService } from '../features/location/HaLocationRuntimeService';
import { AppStorageDefaults } from '../app/AppStorageDefaults';
import { AppWindowRuntimeService } from '../app/AppWindowRuntimeService';
import { AppSettingsStore } from '../services/AppSettingsStore';
import { DiscoveryCacheService } from '../services/DiscoveryCacheService';
import {
  FrontendUrlResolution,
  HomeNetworkService,
  HomeNetworkSettings,
  WirelessSnapshot
} from '../services/HomeNetworkService';
import { NativeWirelessProvider } from '../services/NativeWirelessProvider';
import { NetworkService } from '../services/NetworkService';
import { ServerManager } from '../services/ServerManager';
import { UrlService } from '../services/UrlService';
import { AppLockRuntimeService } from '../features/security/AppLockRuntimeService';
import { CardEntityDetailLaunchService } from '../features/cards/CardEntityDetailLaunchService';
import { PushKitPersistentMessageStore } from '../features/pushkit/PushKitPersistentMessageStore';
import { AssistLaunchService } from '../features/assist/AssistLaunchService';
import { NfcTagReaderService } from '../features/nfc/NfcTagReaderService';
import { ShortcutLaunchService } from '../services/ShortcutLaunchService';
import { NotificationActionService } from '../features/notifications/NotificationActionService';
import { Localization } from '../shared/i18n/Localization';

const DOMAIN = 0x0000;
const TAG = 'HACompanion';
const STARTUP_WIRELESS_SNAPSHOT_TIMEOUT_MS = 150;
const COLD_START_BACKGROUND_SERVICE_DELAY_MS = 1500;

export default class EntryAbility extends UIAbility {
  private static webEngineInitialized: boolean = false;
  private appStorageRestored: boolean = false;
  private hasEnteredBackground: boolean = false;
  private deferredBackgroundServiceTimer: number = -1;

  private static initializeWebEngineOnce(): void {
    if (EntryAbility.webEngineInitialized) {
      return;
    }
    EntryAbility.webEngineInitialized = true;
    try {
      web_webview.WebviewController.initializeWebEngine();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to initialize ArkWeb engine. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    EntryAbility.initializeWebEngineOnce();
    AppStorageDefaults.register();
    NotificationActionService.start(this.context);
    NotificationActionService.requestFromWant(want);
    AppStorage.setOrCreate<boolean>('nfcReaderPending', false);
    this.handleNfcTagWant(want);
    this.handleEntityDetailWant(want);
    this.handleAssistWant(want);
    this.handleShortcutWant(want);
    LongRunningTaskService.setRecoveryHandler((context): void => {
      if ((AppStorage.get<string>('websocketMode') ?? 'system') !== 'always') {
        return;
      }
      HaBackgroundConnectionService.ensureRunning(context, true).catch((err: Error): void => {
        hilog.warn(DOMAIN, TAG, 'Failed to recover background websocket. Cause: %{public}s', err.message);
      });
    });
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    NotificationActionService.requestFromWant(want);
    this.handleNfcTagWant(want);
    this.handleEntityDetailWant(want);
    this.handleAssistWant(want);
    this.handleShortcutWant(want);
  }

  onDestroy(): void {
    this.clearDeferredBackgroundServiceTimer();
    this.saveCurrentAppStorageIfRestored();
    if (!this.shouldKeepAnyLongRunningTask()) {
      HaBackgroundConnectionService.stop();
      HaLocationRuntimeService.stop();
      LongRunningTaskService.stop(this.context).catch((): void => {});
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    const initialDark = AppWindowRuntimeService.resolvePreferredThemeDark(this.context, 'system');
    this.enableLayoutImmersive(windowStage, initialDark);
    this.prepareStartupState(windowStage)
      .catch((err: Error): void => {
        hilog.warn(DOMAIN, TAG, 'Failed to restore app state. Cause: %{public}s', err.message);
      })
      .finally((): void => {
        windowStage.loadContent('pages/Index', (err) => {
          if (err.code) {
            hilog.error(DOMAIN, TAG, 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
            return;
          }
          if (!this.hasStoredLogin()) {
            DiscoveryCacheService.warm(this.context);
          }
          this.scheduleColdStartBackgroundServices();
        });
      });
  }

  onWindowStageDestroy(): void {
  }

  private async prepareStartupState(windowStage: window.WindowStage): Promise<void> {
    const colorSpacePromise: Promise<void> = this.alignWindowColorSpace(windowStage);
    if (!ServerManager.restoreActiveToAppStorageSync(this.context)) {
      await ServerManager.restoreActiveToAppStorage(this.context);
    }
    const hasLogin = this.hasStoredLogin();
    let homeNetwork: HomeNetworkSettings = { wifiSsids: [], prioritizeInternal: false };
    try {
      AppSettingsStore.restoreToAppStorageSync(this.context);
      homeNetwork = AppSettingsStore.loadHomeNetworkSync(this.context);
    } catch (_) {
      await AppSettingsStore.restoreToAppStorage(this.context);
      homeNetwork = await AppSettingsStore.loadHomeNetwork(this.context)
        .catch((): HomeNetworkSettings => ({ wifiSsids: [], prioritizeInternal: false }));
    }
    this.appStorageRestored = true;

    const appLanguage = AppStorage.get<string>('appLanguage') ?? 'default';
    Localization.setAppLanguage(appLanguage);

    const appTheme = AppStorage.get<string>('appTheme') ?? 'system';
    AppWindowRuntimeService.setApplicationColorMode(this.context, appTheme);
    const resolvedDark = AppWindowRuntimeService.resolvePreferredThemeDark(this.context, appTheme);
    this.setAppStorageValue<boolean>('appResolvedDark', resolvedDark);
    this.enableLayoutImmersive(windowStage, resolvedDark);

    this.setAppStorageValue<string>('startupHomeWifiSsidsJson', JSON.stringify(homeNetwork.wifiSsids));
    this.setAppStorageValue<boolean>('startupPrioritizeInternal', homeNetwork.prioritizeInternal);

    const appLockEnabled = AppStorage.get<boolean>('appLockEnabled') ?? false;
    const shouldLock = AppLockRuntimeService.shouldLock(appLockEnabled, hasLogin);
    this.setAppStorageValue<boolean>('startupAppLocked', shouldLock);

    if (!hasLogin) {
      this.setAppStorageValue<string>('startupDashboardUrl', '');
      this.setAppStorageValue<boolean>('startupDashboardInsecureBlocked', false);
      this.setAppStorageValue<boolean>('startupDashboardMissingHomeSetup', false);
      this.setAppStorageValue<string>('startupDashboardBlockedReason', '');
      this.setAppStorageValue<boolean>('startupSettingsRestored', true);
      await colorSpacePromise;
      return;
    }

    const baseUrl = AppStorage.get<string>('haBaseUrl') ?? '';
    const externalUrl = AppStorage.get<string>('serverExternalUrl') ?? '';
    const internalUrl = AppStorage.get<string>('serverInternalUrl') ?? '';
    const secureConnectionChoice = AppStorage.get<string>('secureConnectionChoice') ?? '';
    const needsWirelessSnapshot = internalUrl.trim().length > 0 || secureConnectionChoice.trim() === 'most';
    let wireless: WirelessSnapshot = HomeNetworkService.emptyWirelessSnapshot();
    if (needsWirelessSnapshot) {
      wireless = NativeWirelessProvider.currentSnapshotSync();
      if (wireless.connected && wireless.ssid.length === 0) {
        wireless = await this.loadStartupWirelessSnapshot();
      }
    }
    const resolution: FrontendUrlResolution = HomeNetworkService.resolveFrontendUrl({
      externalUrl: externalUrl.trim().length > 0 ? externalUrl : baseUrl,
      internalUrl: internalUrl,
      secureConnectionChoice: secureConnectionChoice,
      currentUrl: '',
      settings: homeNetwork,
      snapshot: wireless
    });

    if (resolution.kind === 'insecure_blocked') {
      this.setAppStorageValue<string>('startupDashboardUrl', '');
      this.setAppStorageValue<boolean>('startupDashboardInsecureBlocked', true);
      this.setAppStorageValue<boolean>('startupDashboardMissingHomeSetup', resolution.missingHomeSetup);
      this.setAppStorageValue<string>('startupDashboardBlockedReason', resolution.reason);
    } else {
      const resolvedUrl = resolution.kind === 'success' && resolution.url.length > 0
        ? resolution.url
        : UrlService.buildDashboardUrl(UrlService.normalizeBaseUrl(baseUrl));
      this.setAppStorageValue<string>('startupDashboardUrl', resolvedUrl);
      this.setAppStorageValue<boolean>('startupDashboardInsecureBlocked', false);
      this.setAppStorageValue<boolean>('startupDashboardMissingHomeSetup', false);
      this.setAppStorageValue<string>('startupDashboardBlockedReason', '');
      if (resolvedUrl.length > 0 && !shouldLock) {
        try {
          web_webview.WebviewController.prepareForPageLoad(resolvedUrl, true, 2);
        } catch (_) {
        }
      }
    }
    this.setAppStorageValue<boolean>('startupSettingsRestored', true);
    await colorSpacePromise;
  }

  private loadStartupWirelessSnapshot(): Promise<WirelessSnapshot> {
    return new Promise<WirelessSnapshot>((resolve): void => {
      let settled = false;
      const timer = setTimeout((): void => {
        if (settled) {
          return;
        }
        settled = true;
        resolve(HomeNetworkService.emptyWirelessSnapshot());
      }, STARTUP_WIRELESS_SNAPSHOT_TIMEOUT_MS);
      NetworkService.wirelessSnapshot()
        .then((snapshot: WirelessSnapshot): void => {
          if (settled) {
            return;
          }
          settled = true;
          clearTimeout(timer);
          resolve(snapshot);
        })
        .catch((): void => {
          if (settled) {
            return;
          }
          settled = true;
          clearTimeout(timer);
          resolve(HomeNetworkService.emptyWirelessSnapshot());
        });
    });
  }

  private setAppStorageValue<T>(key: string, value: T): void {
    if (!AppStorage.set<T>(key, value)) {
      AppStorage.setOrCreate<T>(key, value);
    }
  }

  private async alignWindowColorSpace(windowStage: window.WindowStage): Promise<void> {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      const supported = await mainWindow.isWindowSupportWideGamut();
      if (supported) {
        await mainWindow.setWindowColorSpace(window.ColorSpace.WIDE_GAMUT);
      }
    } catch (_) {
    }
  }

  private enableLayoutImmersive(windowStage: window.WindowStage, dark: boolean): void {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true).catch((): void => {});
      const iconColor = dark ? '#F5F7F8' : '#172126';
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: iconColor,
        navigationBarContentColor: iconColor,
        isStatusBarLightIcon: dark,
        isNavigationBarLightIcon: dark
      }).catch((): void => {});
    } catch (_) {
    }
  }

  private scheduleColdStartBackgroundServices(): void {
    this.clearDeferredBackgroundServiceTimer();
    this.deferredBackgroundServiceTimer = setTimeout((): void => {
      this.deferredBackgroundServiceTimer = -1;
      if (this.hasEnteredBackground) {
        return;
      }
      this.migratePushKitPersistence();
      this.applyLongRunningTaskPreference(true);
    }, COLD_START_BACKGROUND_SERVICE_DELAY_MS);
  }

  private clearDeferredBackgroundServiceTimer(): void {
    if (this.deferredBackgroundServiceTimer >= 0) {
      clearTimeout(this.deferredBackgroundServiceTimer);
      this.deferredBackgroundServiceTimer = -1;
    }
  }

  onForeground(): void {
    AppStorage.setOrCreate<number>('appForegroundTick', Date.now());
    if (!this.hasEnteredBackground) {
      return;
    }
    this.migratePushKitPersistence();
    this.applyLongRunningTaskPreference(true);
  }

  onConfigurationUpdate(_newConfig: Configuration): void {
    AppStorage.setOrCreate<number>('appConfigTick', Date.now());
  }

  onBackground(): void {
    this.hasEnteredBackground = true;
    this.clearDeferredBackgroundServiceTimer();
    this.saveCurrentAppStorageIfRestored();
    AppStorage.setOrCreate<number>('appBackgroundTick', Date.now());
    this.applyLongRunningTaskPreference(false);
  }

  private applyLongRunningTaskPreference(isForeground: boolean): void {
    if (!this.hasStoredLogin()) {
      HaBackgroundConnectionService.stop();
      HaLocationRuntimeService.stop();
      LongRunningTaskService.stop(this.context).catch((): void => {});
      return;
    }
    const websocketAlways = (AppStorage.get<string>('websocketMode') ?? 'system') === 'always';
    if (websocketAlways) {
      LongRunningTaskService.ensureActive(this.context)
        .then((): void => {
          HaBackgroundConnectionService.ensureRunning(this.context, true).catch((): void => {});
        })
        .catch((err: Error): void => {
          hilog.warn(DOMAIN, TAG, 'Failed to start long running task. Cause: %{public}s', err.message);
        });
      return;
    }
    LongRunningTaskService.stopDataTransfer(this.context).catch((): void => {});
    if (isForeground) {
      HaBackgroundConnectionService.ensureRunning(this.context, false).catch((err: Error): void => {
        hilog.warn(DOMAIN, TAG, 'Failed to start foreground websocket. Cause: %{public}s', err.message);
      });
      return;
    }
    HaBackgroundConnectionService.stop();
  }

  private shouldKeepAnyLongRunningTask(): boolean {
    if (!this.hasStoredLogin()) {
      return false;
    }
    return (AppStorage.get<string>('websocketMode') ?? 'system') === 'always' ||
      (AppStorage.get<boolean>('assistWakeDetectionEnabled') ?? false) ||
      ((AppStorage.get<boolean>('sensorLocationEnabled') ?? false) &&
        (AppStorage.get<boolean>('sensorAccurateLocationEnabled') ?? false));
  }

  private hasStoredLogin(): boolean {
    const baseUrl = AppStorage.get<string>('haBaseUrl') ?? '';
    const token = AppStorage.get<string>('haAccessToken') ?? '';
    return baseUrl.trim().length > 0 && token.trim().length > 0;
  }

  private handleEntityDetailWant(want: Want): void {
    const request = CardEntityDetailLaunchService.requestFromWant(want);
    if (!request) {
      return;
    }
    CardEntityDetailLaunchService.publishPending(request);
    AppStorage.setOrCreate<number>('appForegroundTick', Date.now());
  }

  private migratePushKitPersistence(): void {
    PushKitPersistentMessageStore.migrateToNotificationHistory(this.context).catch((err: Error): void => {
      hilog.warn(DOMAIN, TAG, 'Failed to migrate Push Kit persistence. Cause: %{public}s', err.message);
    });
  }

  private handleAssistWant(want: Want): void {
    const startListening = AssistLaunchService.requestFromWant(want);
    if (startListening === undefined) {
      return;
    }
    AssistLaunchService.publishPending(startListening);
    AppStorage.setOrCreate<number>('appForegroundTick', Date.now());
  }

  private handleShortcutWant(want: Want): void {
    if (!ShortcutLaunchService.handleWant(want)) {
      return;
    }
    AppStorage.setOrCreate<number>('appForegroundTick', Date.now());
  }

  private handleNfcTagWant(want: Want): void {
    NfcTagReaderService.handleWant(want, this.context);
  }

  private saveCurrentAppStorageIfRestored(): void {
    if (!this.appStorageRestored) {
      return;
    }
    AppSettingsStore.saveCurrentAppStorage(this.context).catch((): void => {});
  }
}
