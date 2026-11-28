import { DeviceProfileInfo } from '../shared/device/DeviceProfile';
import { SensorGroup } from '../features/sensors/SensorModels';
import { ImprovErrorCode, ImprovPhase } from '../features/improv/ImprovModels';

export interface AppRuntimeOverlaySnapshot {
  route: number;
  baseUrl: string;
  accessToken: string;
  refreshToken: string;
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
  profile: DeviceProfileInfo;
  sensorGroups: SensorGroup[];
  directSensorIds: string[];
  sensorUpdateFrequency: string;
  contentMaxWidth: number;
}

export interface AppRuntimeOverlayActions {
  onRoute: (route: number) => void;
  onBackToNativeTarget: () => void;
  onSwipeBack: () => void;
  onCloseAssist: () => void;
  onCloseNfc: () => void;
  onCloseImprov: () => void;
  onSubmitImprov: (ssid: string, password: string) => void;
  onRetryImprov: () => void;
  onContinueImprov: () => void;
  onAssistAudioCaptureStart: () => Promise<void>;
  onAssistSpeechComplete: () => void;
  onAssistActivity: () => void;
  onAssistBusy: () => void;
  onSensorHelp: () => void;
  onSensorSearch: () => void;
  onSensorFilter: () => void;
  onToggleSensor: (id: string, enabled: boolean) => void;
  onSelectSensorFrequency: (value: string) => void;
}
