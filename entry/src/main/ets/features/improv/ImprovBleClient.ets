import { BusinessError } from '@kit.BasicServicesKit';
import { ble, constant } from '@kit.ConnectivityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import bluetoothAccess from '@ohos.bluetooth.access';
import { ImprovBleProtocol } from './ImprovBleProtocol';
import { ImprovDeviceInfo, ImprovErrorCode, ImprovRpcResult } from './ImprovModels';

const DOMAIN = 0x0000;
const TAG = 'ImprovBLE';
const IMPROV_ERROR_PREFIX = '[improv:';

export interface ImprovBleClientCallbacks {
  onDevice: (device: ImprovDeviceInfo) => void;
  onState: (state: number) => void;
  onErrorState: (error: number) => void;
  onRpcResult: (result: ImprovRpcResult) => void;
  onDisconnected: () => void;
}

export class ImprovBleClient {
  private readonly callbacks: ImprovBleClientCallbacks;
  private readonly scanner: ble.BleScanner;
  private readonly devices: Map<string, ImprovDeviceInfo> = new Map<string, ImprovDeviceInfo>();

  private scanOpChain: Promise<void> = Promise.resolve();
  private scanGeneration: number = 0;
  private scannerRunning: boolean = false;
  private activeScanCallback: ((report: ble.ScanReport) => void) | undefined = undefined;

  private gattSessionId: number = 0;
  private gattQueue: Promise<void> = Promise.resolve();
  private gatt: ble.GattClientDevice | undefined = undefined;
  private connected: boolean = false;
  private effectiveMtu: number = 23;
  private mtuTimer: number = -1;
  private mtuResolver: ((mtu: number) => void) | undefined = undefined;
  private mtuRejecter: ((error: Error) => void) | undefined = undefined;
  private connectionResolver: (() => void) | undefined = undefined;
  private connectionRejecter: ((error: Error) => void) | undefined = undefined;
  private activeConnectionStateCallback: ((state: ble.BLEConnectionChangeState) => void) | undefined = undefined;
  private activeMtuCallback: ((mtu: number) => void) | undefined = undefined;
  private activeCharacteristicChangeCallback: ((characteristic: ble.BLECharacteristic) => void) | undefined = undefined;
  private currentCharacteristic: ble.BLECharacteristic | undefined = undefined;
  private errorCharacteristic: ble.BLECharacteristic | undefined = undefined;
  private rpcCharacteristic: ble.BLECharacteristic | undefined = undefined;
  private rpcResultCharacteristic: ble.BLECharacteristic | undefined = undefined;
  private rpcResultReadInFlightSession: number = -1;

  constructor(callbacks: ImprovBleClientCallbacks) {
    this.callbacks = callbacks;
    this.scanner = ble.createBleScanner();
  }

  static isBluetoothOn(): boolean {
    try {
      const state = bluetoothAccess.getState();
      return state === bluetoothAccess.BluetoothState.STATE_ON ||
        state === bluetoothAccess.BluetoothState.STATE_BLE_ON;
    } catch (_) {
      return false;
    }
  }

  devicesSnapshot(): ImprovDeviceInfo[] {
    const result: ImprovDeviceInfo[] = [];
    this.devices.forEach((device: ImprovDeviceInfo): void => {
      result.push(device);
    });
    return result;
  }

  clearDevices(): void {
    this.devices.clear();
  }

  startScan(): Promise<void> {
    const run = async (): Promise<void> => {
      if (this.scannerRunning) {
        return;
      }
      if (!ImprovBleClient.isBluetoothOn()) {
        throw ImprovBleClient.makeError('bluetooth_off', 'Bluetooth is turned off');
      }
      const scanGen = ++this.scanGeneration;
      const listener = (report: ble.ScanReport): void => {
        if (scanGen !== this.scanGeneration || !this.scannerRunning) {
          return;
        }
        this.handleScanReport(report);
      };
      try {
        this.activeScanCallback = listener;
        this.scanner.on('BLEDeviceFind', listener);
        this.scannerRunning = true;
        await this.scanner.startScan([
          { serviceUuid: ImprovBleProtocol.SERVICE_UUID }
        ], {
          interval: 0,
          dutyMode: ble.ScanDuty.SCAN_MODE_LOW_LATENCY,
          matchMode: ble.MatchMode.MATCH_MODE_AGGRESSIVE,
          reportMode: ble.ScanReportMode.NORMAL
        });
      } catch (error) {
        await this.stopScanImmediate();
        const bleError = ImprovBleClient.toBleError(error, 'scan_failed');
        const platformCode = ImprovBleClient.extractPlatformCode(bleError);
        const reason = ImprovBleClient.extractErrorCode(bleError, 'scan_failed');
        hilog.warn(DOMAIN, TAG, 'scan start failed: platformCode=%{public}d code=%{public}s',
          platformCode, reason);
        throw bleError;
      }
    };
    const next = this.scanOpChain.then(run, run);
    this.scanOpChain = next.catch((): void => {});
    return next;
  }

  stopScan(): Promise<void> {
    const run = async (): Promise<void> => {
      await this.stopScanImmediate();
    };
    const next = this.scanOpChain.then(run, run);
    this.scanOpChain = next.catch((): void => {});
    return next;
  }

  async connect(address: string): Promise<void> {
    await this.stopScan();
    await this.disconnectGatt();

    const sessionId = ++this.gattSessionId;
    try {
      const device = ble.createGattClientDevice(address);
      this.gatt = device;

      const connCallback = (state: ble.BLEConnectionChangeState): void => {
        if (sessionId !== this.gattSessionId || this.gatt !== device) {
          return;
        }
        this.handleConnectionStateChange(state);
      };
      const mtuCallback = (mtu: number): void => {
        if (sessionId !== this.gattSessionId || this.gatt !== device) {
          return;
        }
        this.clearMtuTimer();
        this.effectiveMtu = Math.max(23, mtu);
        const resolver = this.mtuResolver;
        this.mtuResolver = undefined;
        this.mtuRejecter = undefined;
        resolver?.(this.effectiveMtu);
      };
      const charCallback = (characteristic: ble.BLECharacteristic): void => {
        if (sessionId !== this.gattSessionId || this.gatt !== device) {
          return;
        }
        this.handleCharacteristicChange(characteristic);
      };

      this.activeConnectionStateCallback = connCallback;
      this.activeMtuCallback = mtuCallback;
      this.activeCharacteristicChangeCallback = charCallback;
      device.on('BLEConnectionStateChange', connCallback);
      device.on('BLEMtuChange', mtuCallback);
      device.on('BLECharacteristicChange', charCallback);

      const connected = new Promise<void>((resolve: () => void, reject: (error: Error) => void) => {
        this.connectionResolver = resolve;
        this.connectionRejecter = reject;
      });
      device.connect();
      await this.withTimeout(connected, 20000, 'connection_timeout', 'BLE connection timed out');
      await this.enqueueGatt<void>(sessionId, async (): Promise<void> => {
        await this.negotiateMtu(device, sessionId);
        const services = await this.withTimeout(
          device.getServices(),
          10000,
          'service_discovery_failed',
          'GATT service discovery timed out'
        );
        if (sessionId !== this.gattSessionId || this.gatt !== device) {
          throw ImprovBleClient.makeError('disconnected', 'BLE session closed during service discovery');
        }
        this.resolveCharacteristics(services);
        await this.enableNotifications(device);
        await this.readInitialState(device, sessionId);
      });
    } catch (error) {
      const bleError = ImprovBleClient.toBleError(error, 'connection_failed');
      if (sessionId === this.gattSessionId) {
        const platformCode = ImprovBleClient.extractPlatformCode(bleError);
        const reason = ImprovBleClient.extractErrorCode(bleError, 'connection_failed');
        hilog.warn(DOMAIN, TAG, 'gatt connect failed: platformCode=%{public}d code=%{public}s',
          platformCode, reason);
        await this.disconnectGatt();
      }
      throw bleError;
    }
  }

  sendWifi(ssid: string, password: string): Promise<void> {
    const sessionId = this.gattSessionId;
    const frame = ImprovBleProtocol.encodeWifiSettings(ssid, password);
    return this.enqueueGatt<void>(sessionId, async (): Promise<void> => {
      const device = this.gatt;
      const characteristic = this.rpcCharacteristic;
      if (sessionId !== this.gattSessionId || !device || !characteristic || !this.connected) {
        throw ImprovBleClient.makeError('disconnected', 'BLE device is not ready for provisioning');
      }
      const maxWriteLength = Math.max(20, this.effectiveMtu - 3);
      let offset = 0;
      while (offset < frame.length) {
        if (sessionId !== this.gattSessionId || this.gatt !== device || !this.connected) {
          throw ImprovBleClient.makeError('disconnected', 'BLE session closed during write');
        }
        const end = Math.min(offset + maxWriteLength, frame.length);
        const chunk = frame.slice(offset, end);
        const chunkBuffer = new ArrayBuffer(chunk.length);
        new Uint8Array(chunkBuffer).set(chunk);
        characteristic.characteristicValue = chunkBuffer;
        try {
          await this.withTimeout(
            device.writeCharacteristicValue(characteristic, ble.GattWriteType.WRITE),
            5000,
            'write_timeout',
            'BLE characteristic write timed out'
          );
        } catch (error) {
          throw ImprovBleClient.toBleError(error, 'send_failed');
        }
        offset = end;
      }
    });
  }

  readRpcResult(): Promise<ImprovRpcResult | undefined> {
    const sessionId = this.gattSessionId;
    if (this.rpcResultReadInFlightSession === sessionId) {
      return Promise.resolve(undefined);
    }
    this.rpcResultReadInFlightSession = sessionId;
    return this.enqueueGatt<ImprovRpcResult | undefined>(sessionId, async (): Promise<ImprovRpcResult | undefined> => {
      try {
        const device = this.gatt;
        const characteristic = this.rpcResultCharacteristic;
        if (sessionId !== this.gattSessionId || !device || !characteristic || !this.connected) {
          return undefined;
        }
        const result = await this.withTimeout(
          device.readCharacteristicValue(characteristic),
          3000,
          'timeout',
          'RPC result read timed out'
        );
        if (sessionId !== this.gattSessionId || this.gatt !== device) {
          return undefined;
        }
        const parsed = ImprovBleProtocol.parseRpcResult(result.characteristicValue);
        if (parsed) {
          this.callbacks.onRpcResult(parsed);
        } else {
          hilog.warn(DOMAIN, TAG, 'rpc result read failed: invalid frame');
        }
        return parsed;
      } catch (_) {
        hilog.warn(DOMAIN, TAG, 'rpc result read failed');
        return undefined;
      } finally {
        if (this.rpcResultReadInFlightSession === sessionId) {
          this.rpcResultReadInFlightSession = -1;
        }
      }
    }).catch((): undefined => {
      if (this.rpcResultReadInFlightSession === sessionId) {
        this.rpcResultReadInFlightSession = -1;
      }
      return undefined;
    });
  }

  async disconnect(): Promise<void> {
    await this.stopScan();
    await this.disconnectGatt();
  }

  private async stopScanImmediate(): Promise<void> {
    this.scanGeneration += 1;
    const callback = this.activeScanCallback;
    this.activeScanCallback = undefined;
    if (callback) {
      try {
        this.scanner.off('BLEDeviceFind', callback);
      } catch (_) {
      }
    }
    if (!this.scannerRunning) {
      return;
    }
    this.scannerRunning = false;
    try {
      await this.scanner.stopScan();
    } catch (_) {
    }
  }

  private enqueueGatt<T>(sessionId: number, op: () => Promise<T>): Promise<T> {
    const run = (): Promise<T> => {
      if (sessionId !== this.gattSessionId || !this.gatt) {
        return Promise.reject(ImprovBleClient.makeError('disconnected', 'BLE session was closed'));
      }
      return op();
    };
    const next = this.gattQueue.then(run, run);
    this.gattQueue = next.then((): void => {}, (): void => {});
    return next;
  }

  private handleScanReport(report: ble.ScanReport): void {
    const results = report.scanResult;
    for (let i = 0; i < results.length; i++) {
      const result = results[i];
      const serviceData = ImprovBleProtocol.improvServiceDataFromAdvertisement(result.data);
      const state = serviceData ? ImprovBleProtocol.advertisedState(serviceData) : undefined;
      if (state === ImprovBleProtocol.STATE_STOPPED || state === ImprovBleProtocol.STATE_PROVISIONED) {
        continue;
      }
      const address = result.deviceId.trim();
      if (address.length === 0) {
        continue;
      }
      const advertisedName = result.deviceName.trim().length > 0
        ? result.deviceName.trim()
        : ImprovBleProtocol.advertisedName(result.data);
      const previous = this.devices.get(address);
      const nameKnown = advertisedName.length > 0 || (previous !== undefined && previous.nameKnown);
      const fallbackName = previous && previous.name.length > 0
        ? previous.name
        : `Improv ${address.slice(Math.max(0, address.length - 5))}`;
      const device: ImprovDeviceInfo = {
        address,
        name: advertisedName.length > 0 ? advertisedName : fallbackName,
        nameKnown,
        rssi: result.rssi
      };
      this.devices.set(address, device);
      this.callbacks.onDevice(device);
    }
  }

  private handleConnectionStateChange(state: ble.BLEConnectionChangeState): void {
    if (state.state === constant.ProfileConnectionState.STATE_CONNECTED) {
      this.connected = true;
      const resolver = this.connectionResolver;
      this.connectionResolver = undefined;
      this.connectionRejecter = undefined;
      resolver?.();
      return;
    }
    if (state.state === constant.ProfileConnectionState.STATE_DISCONNECTED) {
      this.connected = false;
      const rejecter = this.connectionRejecter;
      this.connectionResolver = undefined;
      this.connectionRejecter = undefined;
      rejecter?.(ImprovBleClient.makeError('disconnected', 'BLE connection was disconnected'));
      this.callbacks.onDisconnected();
    }
  }

  private handleCharacteristicChange(characteristic: ble.BLECharacteristic): void {
    const uuid = characteristic.characteristicUuid.toLowerCase();
    const value = new Uint8Array(characteristic.characteristicValue);
    if (uuid === ImprovBleProtocol.CURRENT_STATE_UUID) {
      if (value.length > 0) {
        this.callbacks.onState(value[0]);
      }
      return;
    }
    if (uuid === ImprovBleProtocol.ERROR_STATE_UUID) {
      if (value.length > 0) {
        this.callbacks.onErrorState(value[0]);
      }
      return;
    }
    if (uuid === ImprovBleProtocol.RPC_RESULT_UUID) {
      const result = ImprovBleProtocol.parseRpcResult(characteristic.characteristicValue);
      if (result) {
        this.callbacks.onRpcResult(result);
      } else if (ImprovBleProtocol.isTruncatedRpcResult(characteristic.characteristicValue)) {
        this.readRpcResult().catch((): void => {});
      }
    }
  }

  private async negotiateMtu(device: ble.GattClientDevice, sessionId: number): Promise<void> {
    this.effectiveMtu = 23;
    const result = new Promise<number>((resolve: (mtu: number) => void, reject: (error: Error) => void) => {
      this.mtuResolver = resolve;
      this.mtuRejecter = reject;
      this.clearMtuTimer();
      this.mtuTimer = setTimeout((): void => {
        this.mtuTimer = -1;
        if (this.mtuResolver) {
          this.mtuResolver = undefined;
          this.mtuRejecter = undefined;
          resolve(23);
        }
      }, 1500);
    });
    try {
      device.setBLEMtuSize(517);
    } catch (_) {
      this.clearMtuTimer();
      const resolver = this.mtuResolver;
      this.mtuResolver = undefined;
      this.mtuRejecter = undefined;
      resolver?.(23);
    }
    const mtu = await result;
    if (sessionId !== this.gattSessionId || this.gatt !== device) {
      throw ImprovBleClient.makeError('disconnected', 'BLE session closed during MTU negotiation');
    }
    this.effectiveMtu = mtu;
  }

  private clearMtuTimer(): void {
    if (this.mtuTimer >= 0) {
      clearTimeout(this.mtuTimer);
      this.mtuTimer = -1;
    }
  }

  private resolveCharacteristics(services: ble.GattService[]): void {
    const serviceUuid = ImprovBleProtocol.SERVICE_UUID.toLowerCase();
    const characteristics = new Map<string, ble.BLECharacteristic>();
    for (let i = 0; i < services.length; i++) {
      if (services[i].serviceUuid.toLowerCase() !== serviceUuid) {
        continue;
      }
      const serviceCharacteristics = services[i].characteristics;
      for (let j = 0; j < serviceCharacteristics.length; j++) {
        const characteristic = serviceCharacteristics[j];
        characteristics.set(characteristic.characteristicUuid.toLowerCase(), characteristic);
      }
    }
    this.currentCharacteristic = characteristics.get(ImprovBleProtocol.CURRENT_STATE_UUID);
    this.errorCharacteristic = characteristics.get(ImprovBleProtocol.ERROR_STATE_UUID);
    this.rpcCharacteristic = characteristics.get(ImprovBleProtocol.RPC_COMMAND_UUID);
    const rpcResult = characteristics.get(ImprovBleProtocol.RPC_RESULT_UUID);
    if (!this.currentCharacteristic || !this.errorCharacteristic || !this.rpcCharacteristic || !rpcResult) {
      hilog.warn(DOMAIN, TAG, 'gatt characteristics incomplete');
      throw ImprovBleClient.makeError('service_discovery_failed', 'Improv GATT characteristics are incomplete');
    }
    this.rpcResultCharacteristic = rpcResult;
  }

  private async enableNotifications(device: ble.GattClientDevice): Promise<void> {
    const current = this.currentCharacteristic;
    const error = this.errorCharacteristic;
    const rpcResult = this.rpcResultCharacteristic;
    if (!current || !error || !rpcResult) {
      throw ImprovBleClient.makeError('notification_failed', 'Improv notification characteristics are unavailable');
    }
    try {
      await this.withTimeout(
        device.setCharacteristicChangeNotification(current, true),
        5000,
        'notification_failed',
        'State notification failed'
      );
      await this.withTimeout(
        device.setCharacteristicChangeNotification(error, true),
        5000,
        'notification_failed',
        'Error notification failed'
      );
      await this.withTimeout(
        device.setCharacteristicChangeNotification(rpcResult, true),
        5000,
        'notification_failed',
        'RPC notification failed'
      );
    } catch (err) {
      throw ImprovBleClient.toBleError(err, 'notification_failed');
    }
  }

  private async readInitialState(device: ble.GattClientDevice, sessionId: number): Promise<void> {
    const current = this.currentCharacteristic;
    if (!current) {
      return;
    }
    let currentValue: ble.BLECharacteristic;
    try {
      currentValue = await this.withTimeout(
        device.readCharacteristicValue(current),
        3000,
        'connection_failed',
        'State read timed out'
      );
    } catch (error) {
      throw ImprovBleClient.toBleError(error, 'connection_failed');
    }
    if (sessionId !== this.gattSessionId || this.gatt !== device) {
      return;
    }
    const currentBytes = new Uint8Array(currentValue.characteristicValue);
    if (currentBytes.length > 0) {
      this.callbacks.onState(currentBytes[0]);
    }
  }

  private async disconnectGatt(): Promise<void> {
    this.gattSessionId += 1;
    this.rpcResultReadInFlightSession = -1;
    this.clearMtuTimer();

    const pendingConnRejecter = this.connectionRejecter;
    this.connectionResolver = undefined;
    this.connectionRejecter = undefined;
    pendingConnRejecter?.(ImprovBleClient.makeError('disconnected', 'BLE connection cancelled'));

    const pendingMtuRejecter = this.mtuRejecter;
    this.mtuResolver = undefined;
    this.mtuRejecter = undefined;
    pendingMtuRejecter?.(ImprovBleClient.makeError('disconnected', 'BLE MTU negotiation cancelled'));

    this.gattQueue = Promise.resolve();

    const device = this.gatt;
    this.gatt = undefined;
    this.connected = false;
    this.currentCharacteristic = undefined;
    this.errorCharacteristic = undefined;
    this.rpcCharacteristic = undefined;
    this.rpcResultCharacteristic = undefined;

    const connCallback = this.activeConnectionStateCallback;
    const mtuCallback = this.activeMtuCallback;
    const charCallback = this.activeCharacteristicChangeCallback;
    this.activeConnectionStateCallback = undefined;
    this.activeMtuCallback = undefined;
    this.activeCharacteristicChangeCallback = undefined;

    if (!device) {
      return;
    }
    if (charCallback) {
      try { device.off('BLECharacteristicChange', charCallback); } catch (_) {}
    }
    if (connCallback) {
      try { device.off('BLEConnectionStateChange', connCallback); } catch (_) {}
    }
    if (mtuCallback) {
      try { device.off('BLEMtuChange', mtuCallback); } catch (_) {}
    }
    try { device.disconnect(); } catch (_) {}
    try { device.close(); } catch (_) {}
  }

  private async withTimeout<T>(
    promise: Promise<T>,
    timeoutMs: number,
    errorCode: ImprovErrorCode,
    message: string
  ): Promise<T> {
    return new Promise<T>((resolve: (value: T) => void, reject: (error: Error) => void) => {
      const timer = setTimeout((): void => reject(ImprovBleClient.makeError(errorCode, message)), timeoutMs);
      promise.then((value: T): void => {
        clearTimeout(timer);
        resolve(value);
      }).catch((error: Error | BusinessError | Object): void => {
        clearTimeout(timer);
        reject(ImprovBleClient.toBleError(error, errorCode));
      });
    });
  }

  static makeError(code: ImprovErrorCode, message: string, platformCode: number = 0): Error {
    return new Error(`${IMPROV_ERROR_PREFIX}${code}:${platformCode}] ${message}`);
  }

  static extractErrorCode(error: Error | Object, fallbackCode: ImprovErrorCode): ImprovErrorCode {
    if (!(error instanceof Error)) {
      return fallbackCode;
    }
    const msg = error.message;
    if (!msg.startsWith(IMPROV_ERROR_PREFIX)) {
      return fallbackCode;
    }
    const endIdx = msg.indexOf(']');
    if (endIdx < IMPROV_ERROR_PREFIX.length) {
      return fallbackCode;
    }
    const payload = msg.slice(IMPROV_ERROR_PREFIX.length, endIdx);
    const sepIdx = payload.indexOf(':');
    const rawCode = sepIdx >= 0 ? payload.slice(0, sepIdx) : payload;
    switch (rawCode) {
      case 'permission_denied':
      case 'bluetooth_off':
      case 'invalid_credentials':
      case 'device_name_missing':
      case 'scan_failed':
      case 'connection_failed':
      case 'connection_timeout':
      case 'service_discovery_failed':
      case 'notification_failed':
      case 'write_timeout':
      case 'send_failed':
      case 'unable_to_connect':
      case 'not_authorized':
      case 'invalid_rpc':
      case 'unknown_rpc':
      case 'bad_hostname':
      case 'disconnected':
      case 'timeout':
      case 'unknown':
        return rawCode as ImprovErrorCode;
      default:
        return fallbackCode;
    }
  }

  static extractPlatformCode(error: Error | Object): number {
    if (!(error instanceof Error)) {
      return 0;
    }
    const msg = error.message;
    if (!msg.startsWith(IMPROV_ERROR_PREFIX)) {
      return 0;
    }
    const endIdx = msg.indexOf(']');
    if (endIdx < IMPROV_ERROR_PREFIX.length) {
      return 0;
    }
    const payload = msg.slice(IMPROV_ERROR_PREFIX.length, endIdx);
    const sepIdx = payload.indexOf(':');
    if (sepIdx < 0) {
      return 0;
    }
    const parsed = Number(payload.slice(sepIdx + 1));
    return Number.isFinite(parsed) ? parsed : 0;
  }

  private static platformErrorCode(error: Error | BusinessError | Object): number {
    const err = error as BusinessError;
    if (err && typeof err.code === 'number') {
      return err.code;
    }
    return 0;
  }

  private static toBleError(error: Error | BusinessError | Object, fallbackCode: ImprovErrorCode): Error {
    if (error instanceof Error && error.message.startsWith(IMPROV_ERROR_PREFIX)) {
      return error;
    }
    const platformCode = ImprovBleClient.platformErrorCode(error);
    let mappedCode: ImprovErrorCode = fallbackCode;
    if (platformCode === 201) {
      mappedCode = 'permission_denied';
    } else if (platformCode === 2900003) {
      mappedCode = 'bluetooth_off';
    }
    const err = error as BusinessError;
    const message = error instanceof Error
      ? error.message
      : (err && typeof err.message === 'string' && err.message.length > 0 ? err.message : 'BLE operation failed');
    return ImprovBleClient.makeError(mappedCode, message, platformCode);
  }
}
