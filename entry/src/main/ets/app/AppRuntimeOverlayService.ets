import { DeviceProfileInfo } from '../shared/device/DeviceProfile';
import { Localization } from '../shared/i18n/Localization';
import { normalizeSensorUpdateFrequency, SensorGroup } from '../features/sensors/SensorModels';
import { ImprovErrorCode, ImprovPhase } from '../features/improv/ImprovModels';
import { AppRuntimeOverlayActions, AppRuntimeOverlaySnapshot } from './AppRuntimeOverlayModels';

export interface AppRuntimeOverlayState {
  step: number;
  haBaseUrl: string;
  haAccessToken: string;
  haRefreshToken: string;
  assistOverlayVisible: boolean;
  assistStartListeningSignal: number;
  assistStartListeningRequested: boolean;
  nfcOverlayVisible: boolean;
  nfcCompleted: boolean;
  nfcError: string;
  nfcTick: number;
  improvOverlayVisible: boolean;
  improvPhase: ImprovPhase;
  improvDeviceName: string;
  improvSsid: string;
  improvWifiIs5Ghz: boolean;
  improvError: ImprovErrorCode;
  sensorUpdateFrequency: string;
}

export interface AppRuntimeOverlayTarget extends AppRuntimeOverlayState {
  nativeFeatureBackTarget: number;
  message: string;
  currentDeviceProfile(): DeviceProfileInfo;
  settingsContentMaxWidth(): number;
  overlaySensorGroups(): SensorGroup[];
  overlayDirectSensorIds(): string[];
  handleBackNavigation(): boolean;
  closeAssistConversation(): void;
  closeNfcOverlay(): void;
  closeImprovOverlay(): void;
  submitImprovCredentials(ssid: string, password: string): void;
  retryImprov(): void;
  continueImprov(): void;
  stopAssistWakeWordRuntime(): Promise<void>;
  prepareAssistAudioCapture(): Promise<void>;
  markAssistOverlayActivity(): void;
  markAssistOverlayBusy(): void;
  armAssistOverlayDismiss(): void;
  refreshAssistWakeWordRuntime(): void;
  toggleSensor(sensorId: string, enabled?: boolean): void;
}

export class AppRuntimeOverlayService {
  static snapshot(target: AppRuntimeOverlayTarget): AppRuntimeOverlaySnapshot {
    const profile = target.currentDeviceProfile();
    return {
      route: target.step,
      baseUrl: target.haBaseUrl,
      accessToken: target.haAccessToken,
      refreshToken: target.haRefreshToken,
      assistOverlayVisible: target.assistOverlayVisible,
      assistStartListeningSignal: target.assistStartListeningSignal,
      assistStartListeningRequested: target.assistStartListeningRequested,
      nfcOverlayVisible: target.nfcOverlayVisible,
      nfcCompleted: target.nfcCompleted,
      nfcError: target.nfcError,
      nfcTick: target.nfcTick,
      improvOverlayVisible: target.improvOverlayVisible,
      improvPhase: target.improvPhase,
      improvDeviceName: target.improvDeviceName,
      improvSsid: target.improvSsid,
      improvWifiIs5Ghz: target.improvWifiIs5Ghz,
      improvError: target.improvError,
      profile: profile,
      sensorGroups: target.overlaySensorGroups(),
      directSensorIds: target.overlayDirectSensorIds(),
      sensorUpdateFrequency: target.sensorUpdateFrequency,
      contentMaxWidth: target.settingsContentMaxWidth()
    };
  }

  static actions(target: AppRuntimeOverlayTarget): AppRuntimeOverlayActions {
    return {
      onRoute: (route: number): void => {
        target.step = route;
      },
      onBackToNativeTarget: (): void => {
        target.step = target.nativeFeatureBackTarget;
      },
      onSwipeBack: (): void => {
        target.handleBackNavigation();
      },
      onCloseAssist: (): void => {
        target.closeAssistConversation();
      },
      onCloseNfc: (): void => {
        target.closeNfcOverlay();
      },
      onCloseImprov: (): void => {
        target.closeImprovOverlay();
      },
      onSubmitImprov: (ssid: string, password: string): void => {
        target.submitImprovCredentials(ssid, password);
      },
      onRetryImprov: (): void => {
        target.retryImprov();
      },
      onContinueImprov: (): void => {
        target.continueImprov();
      },
      onAssistAudioCaptureStart: (): Promise<void> => {
        return target.prepareAssistAudioCapture();
      },
      onAssistSpeechComplete: (): void => {
        target.armAssistOverlayDismiss();
        target.refreshAssistWakeWordRuntime();
      },
      onAssistActivity: (): void => {
        target.markAssistOverlayActivity();
      },
      onAssistBusy: (): void => {
        target.markAssistOverlayBusy();
      },
      onSensorHelp: (): void => {
        target.message = 'https://companion.home-assistant.io/docs/core/sensors';
      },
      onSensorSearch: (): void => {
        target.message = Localization.t('sensor_search');
      },
      onSensorFilter: (): void => {
        target.message = Localization.t('sensor_filter');
      },
      onToggleSensor: (id: string, enabled: boolean): void => target.toggleSensor(id, enabled),
      onSelectSensorFrequency: (value: string): void => {
        target.sensorUpdateFrequency = normalizeSensorUpdateFrequency(value);
      }
    };
  }
}
