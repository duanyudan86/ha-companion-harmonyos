export type ImprovPhase =
  'idle' |
  'scanning' |
  'searching_device' |
  'configuring' |
  'connecting' |
  'authorization_required' |
  'authorized' |
  'provisioning' |
  'provisioned' |
  'error';

export type ImprovErrorCode =
  '' |
  'permission_denied' |
  'bluetooth_off' |
  'invalid_credentials' |
  'device_name_missing' |
  'scan_failed' |
  'connection_failed' |
  'connection_timeout' |
  'service_discovery_failed' |
  'notification_failed' |
  'write_timeout' |
  'send_failed' |
  'unable_to_connect' |
  'not_authorized' |
  'invalid_rpc' |
  'unknown_rpc' |
  'bad_hostname' |
  'disconnected' |
  'timeout' |
  'unknown';

export interface ImprovDeviceInfo {
  address: string;
  name: string;
  nameKnown: boolean;
  rssi: number;
}

export interface ImprovRpcResult {
  command: number;
  strings: string[];
}

export interface ImprovRuntimeSnapshot {
  visible: boolean;
  phase: ImprovPhase;
  deviceName: string;
  ssid: string;
  wifiIs5Ghz: boolean;
  error: ImprovErrorCode;
}
