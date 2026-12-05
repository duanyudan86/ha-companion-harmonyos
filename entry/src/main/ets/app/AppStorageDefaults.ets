import { SensorUpdateFrequency } from '../features/sensors/SensorModels';
import { GestureActionPresenter } from '../features/settings/GestureActionPresenter';

export class AppStorageDefaults {
  private static registered: boolean = false;

  static register(): void {
    if (AppStorageDefaults.registered) {
      return;
    }
    AppStorageDefaults.registered = true;
    AppStorage.setOrCreate<string>('haBaseUrl', AppStorage.get<string>('haBaseUrl') ?? '');
    AppStorage.setOrCreate<string>('haAccessToken', AppStorage.get<string>('haAccessToken') ?? '');
    AppStorage.setOrCreate<string>('haRefreshToken', AppStorage.get<string>('haRefreshToken') ?? '');
    AppStorage.setOrCreate<string>('haWebhookId', AppStorage.get<string>('haWebhookId') ?? '');
    AppStorage.setOrCreate<string>('haWebhookSecret', AppStorage.get<string>('haWebhookSecret') ?? '');
    AppStorage.setOrCreate<string>('haCloudhookUrl', AppStorage.get<string>('haCloudhookUrl') ?? '');
    AppStorage.setOrCreate<string>('haRemoteUiUrl', AppStorage.get<string>('haRemoteUiUrl') ?? '');
    AppStorage.setOrCreate<string>('haMobileAppDeviceId', AppStorage.get<string>('haMobileAppDeviceId') ?? '');
    AppStorage.setOrCreate<string>('serverNameOverride', AppStorage.get<string>('serverNameOverride') ?? '');
    AppStorage.setOrCreate<string>('haServerVersion', AppStorage.get<string>('haServerVersion') ?? '');
    AppStorage.setOrCreate<boolean>('startupSettingsRestored', AppStorage.get<boolean>('startupSettingsRestored') ?? false);
    AppStorage.setOrCreate<string>('startupHomeWifiSsidsJson', AppStorage.get<string>('startupHomeWifiSsidsJson') ?? '[]');
    AppStorage.setOrCreate<boolean>('startupPrioritizeInternal', AppStorage.get<boolean>('startupPrioritizeInternal') ?? false);
    AppStorage.setOrCreate<string>('startupDashboardUrl', AppStorage.get<string>('startupDashboardUrl') ?? '');
    AppStorage.setOrCreate<boolean>('startupDashboardInsecureBlocked', AppStorage.get<boolean>('startupDashboardInsecureBlocked') ?? false);
    AppStorage.setOrCreate<boolean>('startupDashboardMissingHomeSetup', AppStorage.get<boolean>('startupDashboardMissingHomeSetup') ?? false);
    AppStorage.setOrCreate<string>('startupDashboardBlockedReason', AppStorage.get<string>('startupDashboardBlockedReason') ?? '');
    AppStorage.setOrCreate<boolean>('startupAppLocked', AppStorage.get<boolean>('startupAppLocked') ?? false);
    AppStorage.setOrCreate<string>('serverExternalUrl', AppStorage.get<string>('serverExternalUrl') ?? '');
    AppStorage.setOrCreate<string>('serverInternalUrl', AppStorage.get<string>('serverInternalUrl') ?? '');
    AppStorage.setOrCreate<string>('secureConnectionChoice', AppStorage.get<string>('secureConnectionChoice') ?? '');
    AppStorage.setOrCreate<string>('homeNetworkName', AppStorage.get<string>('homeNetworkName') ?? '');
    AppStorage.setOrCreate<boolean>('trustServer', AppStorage.get<boolean>('trustServer') ?? false);
    AppStorage.setOrCreate<boolean>('appLockEnabled', AppStorage.get<boolean>('appLockEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('appLockHomeBypass', AppStorage.get<boolean>('appLockHomeBypass') ?? false);
    AppStorage.setOrCreate<string>('sessionTimeout', AppStorage.get<string>('sessionTimeout') ?? '0');
    AppStorage.setOrCreate<string>('websocketMode', AppStorage.get<string>('websocketMode') ?? 'system');
    AppStorage.setOrCreate<boolean>('sensorBatterySOCEnabled', AppStorage.get<boolean>('sensorBatterySOCEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorChargingStatusEnabled', AppStorage.get<boolean>('sensorChargingStatusEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorPluggedTypeEnabled', AppStorage.get<boolean>('sensorPluggedTypeEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorBearerTypesEnabled', AppStorage.get<boolean>('sensorBearerTypesEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorLastUpdateTriggerEnabled', AppStorage.get<boolean>('sensorLastUpdateTriggerEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorLocationEnabled', AppStorage.get<boolean>('sensorLocationEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorZoneBackgroundEnabled', AppStorage.get<boolean>('sensorZoneBackgroundEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('sensorAccurateLocationEnabled', AppStorage.get<boolean>('sensorAccurateLocationEnabled') ?? false);
    AppStorage.setOrCreate<string>('sensorDirectEnabledJson', AppStorage.get<string>('sensorDirectEnabledJson') ?? '[]');
    AppStorage.setOrCreate<string>('locationHistoryJson', AppStorage.get<string>('locationHistoryJson') ?? '[]');
    AppStorage.setOrCreate<string>('locationSentMode', AppStorage.get<string>('locationSentMode') ?? 'never');
    AppStorage.setOrCreate<string>('locationDiagnosticsJson', AppStorage.get<string>('locationDiagnosticsJson') ?? '');
    AppStorage.setOrCreate<string>('locationGeofenceStatus', AppStorage.get<string>('locationGeofenceStatus') ?? 'not_started');
    AppStorage.setOrCreate<string>('lastUpdateTrigger', AppStorage.get<string>('lastUpdateTrigger') ?? 'unknown');
    AppStorage.setOrCreate<boolean>('appActive', AppStorage.get<boolean>('appActive') ?? false);
    AppStorage.setOrCreate<number>('sensorDefaultMigrationVersion', AppStorage.get<number>('sensorDefaultMigrationVersion') ?? 0);
    AppStorage.setOrCreate<string>('sensorUpdateFrequency', AppStorage.get<string>('sensorUpdateFrequency') ?? SensorUpdateFrequency.NORMAL);
    AppStorage.setOrCreate<boolean>('fullScreenEnabled', AppStorage.get<boolean>('fullScreenEnabled') ?? false);
    AppStorage.setOrCreate<string>('screenOrientation', AppStorage.get<string>('screenOrientation') ?? 'system');
    AppStorage.setOrCreate<boolean>('keepScreenOnEnabled', AppStorage.get<boolean>('keepScreenOnEnabled') ?? false);
    AppStorage.setOrCreate<string>('pageZoomLevel', AppStorage.get<string>('pageZoomLevel') ?? '100');
    AppStorage.setOrCreate<boolean>('pinchToZoomEnabled', AppStorage.get<boolean>('pinchToZoomEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('autoPlayVideoEnabled', AppStorage.get<boolean>('autoPlayVideoEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('alwaysShowFirstViewOnAppStartEnabled', AppStorage.get<boolean>('alwaysShowFirstViewOnAppStartEnabled') ?? false);
    AppStorage.setOrCreate<string>('appLanguage', AppStorage.get<string>('appLanguage') ?? 'default');
    AppStorage.setOrCreate<string>('appTheme', AppStorage.get<string>('appTheme') ?? 'system');
    AppStorage.setOrCreate<string>('serviceCardUpdateFrequency', AppStorage.get<string>('serviceCardUpdateFrequency') ?? 'default');
    AppStorage.setOrCreate<boolean>('assistWakeDetectionEnabled', AppStorage.get<boolean>('assistWakeDetectionEnabled') ?? false);
    AppStorage.setOrCreate<boolean>('assistWakeDetectionUserSet', AppStorage.get<boolean>('assistWakeDetectionUserSet') ?? false);
    AppStorage.setOrCreate<string>('assistWakeWord', AppStorage.get<string>('assistWakeWord') ?? 'wake_word_1');
    AppStorage.setOrCreate<string>('assistProbabilityCutoff', AppStorage.get<string>('assistProbabilityCutoff') ?? '');
    AppStorage.setOrCreate<string>('assistWakeWordModelsJson', AppStorage.get<string>('assistWakeWordModelsJson') ?? '[]');
    AppStorage.setOrCreate<string>('assistWakeWordStatus', AppStorage.get<string>('assistWakeWordStatus') ?? 'disabled');
    AppStorage.setOrCreate<string>('assistWakeWordStatusText', AppStorage.get<string>('assistWakeWordStatusText') ?? '');
    AppStorage.setOrCreate<string>('assistProbabilityCutoffStatusText', AppStorage.get<string>('assistProbabilityCutoffStatusText') ?? '');
    AppStorage.setOrCreate<boolean>('assistPendingStartListening', AppStorage.get<boolean>('assistPendingStartListening') ?? true);
    AppStorage.setOrCreate<number>('assistPendingLaunchTick', AppStorage.get<number>('assistPendingLaunchTick') ?? 0);
    AppStorage.setOrCreate<boolean>('nfcReaderCompleted', AppStorage.get<boolean>('nfcReaderCompleted') ?? false);
    AppStorage.setOrCreate<string>('nfcReaderError', AppStorage.get<string>('nfcReaderError') ?? '');
    AppStorage.setOrCreate<number>('nfcReaderTick', AppStorage.get<number>('nfcReaderTick') ?? 0);
    AppStorage.setOrCreate<boolean>('nfcReaderPending', AppStorage.get<boolean>('nfcReaderPending') ?? false);
    AppStorage.setOrCreate<boolean>('appResolvedDark', AppStorage.get<boolean>('appResolvedDark') ?? false);
    AppStorage.setOrCreate<number>('appConfigTick', AppStorage.get<number>('appConfigTick') ?? 0);
    AppStorage.setOrCreate<number>('notificationUnreadCount', AppStorage.get<number>('notificationUnreadCount') ?? 0);
    AppStorage.setOrCreate<number>('notificationHistoryRevision', AppStorage.get<number>('notificationHistoryRevision') ?? 0);
    AppStorage.setOrCreate<string>('notificationPendingUri', AppStorage.get<string>('notificationPendingUri') ?? '');
    AppStorage.setOrCreate<string>('notificationPendingServerInstanceId', AppStorage.get<string>('notificationPendingServerInstanceId') ?? '');
    AppStorage.setOrCreate<number>('notificationPendingUriTick', AppStorage.get<number>('notificationPendingUriTick') ?? 0);
    AppStorage.setOrCreate<string>(
      'gestureSwipeLeftTwoAction',
      AppStorage.get<string>('gestureSwipeLeftTwoAction') ?? GestureActionPresenter.defaultAction('swipe_left_two')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeLeftThreeAction',
      AppStorage.get<string>('gestureSwipeLeftThreeAction') ?? GestureActionPresenter.defaultAction('swipe_left_three')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeRightTwoAction',
      AppStorage.get<string>('gestureSwipeRightTwoAction') ?? GestureActionPresenter.defaultAction('swipe_right_two')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeRightThreeAction',
      AppStorage.get<string>('gestureSwipeRightThreeAction') ?? GestureActionPresenter.defaultAction('swipe_right_three')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeUpTwoAction',
      AppStorage.get<string>('gestureSwipeUpTwoAction') ?? GestureActionPresenter.defaultAction('swipe_up_two')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeUpThreeAction',
      AppStorage.get<string>('gestureSwipeUpThreeAction') ?? GestureActionPresenter.defaultAction('swipe_up_three')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeDownTwoAction',
      AppStorage.get<string>('gestureSwipeDownTwoAction') ?? GestureActionPresenter.defaultAction('swipe_down_two')
    );
    AppStorage.setOrCreate<string>(
      'gestureSwipeDownThreeAction',
      AppStorage.get<string>('gestureSwipeDownThreeAction') ?? GestureActionPresenter.defaultAction('swipe_down_three')
    );
    AppStorage.setOrCreate<string>('assistAgentId', AppStorage.get<string>('assistAgentId') ?? '');
    AppStorage.setOrCreate<string>('cardEditCardType', AppStorage.get<string>('cardEditCardType') ?? '');
    AppStorage.setOrCreate<string>('cardPendingEntityDetailEntityId', AppStorage.get<string>('cardPendingEntityDetailEntityId') ?? '');
    AppStorage.setOrCreate<string>('cardPendingEntityDetailServerInstanceId', AppStorage.get<string>('cardPendingEntityDetailServerInstanceId') ?? '');
    AppStorage.setOrCreate<number>('cardPendingEntityDetailTick', AppStorage.get<number>('cardPendingEntityDetailTick') ?? 0);
    AppStorage.setOrCreate<boolean>('shortcutSettingsPending', AppStorage.get<boolean>('shortcutSettingsPending') ?? false);
  }
}
