import abilityAccessCtrl from '@ohos.abilityAccessCtrl';
import common from '@ohos.app.ability.common';
import { hilog } from '@kit.PerformanceAnalysisKit';
import type { Permissions } from '@ohos.abilityAccessCtrl';
import { ExternalBusCommandPayload, ExternalBusService } from '../../services/ExternalBusService';
import { HomeNetworkService, WirelessSnapshot } from '../../services/HomeNetworkService';
import { NativeWirelessProvider } from '../../services/NativeWirelessProvider';
import { UrlService } from '../../services/UrlService';
import { Localization } from '../../shared/i18n/Localization';
import { ImprovBleClient, ImprovBleClientCallbacks } from './ImprovBleClient';
import { ImprovBleProtocol } from './ImprovBleProtocol';
import { ImprovDeviceInfo, ImprovErrorCode, ImprovPhase, ImprovRpcResult, ImprovRuntimeSnapshot } from './ImprovModels';

const DOMAIN = 0x0000;
const TAG = 'ImprovBLE';

export interface ImprovRuntimeCallbacks {
  context: () => common.Context;
  isTrustedOrigin: () => boolean;
  refresh: () => void;
  setMessage: (message: string) => void;
  sendCommand: (command: string, payload?: ExternalBusCommandPayload) => void;
  navigateToConfigFlow: (domain: string) => void;
}

export class ImprovRuntimeService {
  private client: ImprovBleClient | undefined = undefined;
  private callbacks: ImprovRuntimeCallbacks | undefined = undefined;
  private devicesByAddress: Map<string, ImprovDeviceInfo> = new Map<string, ImprovDeviceInfo>();
  private reportedNameByAddress: Map<string, string> = new Map<string, string>();
  private addressByReportedName: Map<string, string> = new Map<string, string>();
  private reportedDeviceAddresses: Set<string> = new Set<string>();
  private unnamedReportTimers: Map<string, number> = new Map<string, number>();

  private phase: ImprovPhase = 'idle';
  private deviceName: string = '';
  private requestedDeviceName: string = '';
  private selectedDevice: ImprovDeviceInfo | undefined = undefined;
  private ssid: string = '';
  private wifiIs5Ghz: boolean = false;
  private password: string = '';
  private hasPendingCredentials: boolean = false;
  private error: ImprovErrorCode = '';
  private lastState: number | undefined = undefined;
  private lastRpcResult: ImprovRpcResult | undefined = undefined;
  private credentialsSent: boolean = false;
  private releasing: boolean = false;
  private permissionDenied: boolean = false;
  private rescanSuppressedUntil: number = 0;
  private rpcResultReadPending: boolean = false;
  private successContinuationPending: boolean = false;
  private sessionGeneration: number = 0;
  private connectionReady: boolean = false;
  private phaseTimer: number = -1;
  private scanTimer: number = -1;
  private prefillTimer: number = -1;

  snapshot(): ImprovRuntimeSnapshot {
    return {
      visible: this.isOverlayVisible(),
      phase: this.phase,
      deviceName: this.deviceName,
      ssid: this.ssid,
      wifiIs5Ghz: this.wifiIs5Ghz,
      error: this.error
    };
  }

  isActive(): boolean {
    return this.phase !== 'idle';
  }

  isOverlayVisible(): boolean {
    return this.phase !== 'idle' && this.phase !== 'scanning';
  }

  handleExternalBus(payload: Object | string, callbacks: ImprovRuntimeCallbacks): boolean {
    const type = ExternalBusService.type(payload);
    if (type !== 'improv/scan' && type !== 'improv/configure_device') {
      return false;
    }
    this.callbacks = callbacks;
    if (!callbacks.isTrustedOrigin()) {
      callbacks.setMessage(Localization.t('external_server_untrusted'));
      return true;
    }
    if (type === 'improv/scan') {
      this.startScan(callbacks, false);
      return true;
    }
    const name = ExternalBusService.stringPayload(payload, 'name', '').trim();
    if (name.length === 0) {
      this.fail('device_name_missing');
      return true;
    }
    this.configureDevice(name, callbacks);
    return true;
  }

  submitCredentials(ssid: string, password: string, callbacks: ImprovRuntimeCallbacks): void {
    this.callbacks = callbacks;
    if (this.phase !== 'configuring' || !this.selectedDevice) {
      return;
    }
    if (ssid.trim().length === 0) {
      this.fail('invalid_credentials');
      return;
    }
    try {
      ImprovBleProtocol.encodeWifiSettings(ssid, password);
    } catch (_) {
      this.fail('invalid_credentials');
      return;
    }
    if (!ImprovBleClient.isBluetoothOn()) {
      this.fail('bluetooth_off');
      return;
    }
    this.clearPrefillTimeout();
    this.ssid = ssid;
    this.password = password;
    this.hasPendingCredentials = true;
    this.credentialsSent = false;
    this.connectionReady = false;
    this.lastState = undefined;
    this.lastRpcResult = undefined;
    this.error = '';
    this.phase = 'connecting';
    this.refresh();

    const address = this.selectedDevice.address;
    const generation = this.sessionGeneration;
    this.ensureClient().connect(address)
      .then((): void => {
        if (generation !== this.sessionGeneration || this.phase === 'idle' || this.phase === 'error') {
          return;
        }
        this.connectionReady = true;
        if (this.lastState === ImprovBleProtocol.STATE_AUTHORIZED) {
          this.sendCredentialsOnce();
        } else if (this.lastState === ImprovBleProtocol.STATE_AUTHORIZATION_REQUIRED) {
          this.phase = 'authorization_required';
          this.setPhaseTimeout(60000);
          this.refresh();
        } else if (this.lastState === ImprovBleProtocol.STATE_PROVISIONING) {
          this.phase = 'provisioning';
          this.setPhaseTimeout(45000);
          this.refresh();
        } else if (this.lastState === ImprovBleProtocol.STATE_PROVISIONED) {
          this.completeProvisioning();
        } else {
          this.setPhaseTimeout(10000);
        }
      })
      .catch((error: Error): void => {
        if (generation === this.sessionGeneration &&
          this.phase !== 'provisioned' &&
          this.phase !== 'idle' &&
          this.phase !== 'error') {
          this.fail(ImprovRuntimeService.errorCodeFrom(error, 'connection_failed'));
        }
      });
  }

  retry(callbacks: ImprovRuntimeCallbacks): void {
    this.callbacks = callbacks;
    this.sessionGeneration += 1;
    this.connectionReady = false;
    this.clearPhaseTimeout();
    this.clearScanTimeout();
    this.clearPrefillTimeout();
    this.releaseGatt();
    this.error = '';
    this.password = '';
    this.hasPendingCredentials = false;
    this.credentialsSent = false;
    this.lastState = undefined;
    this.lastRpcResult = undefined;
    if (this.selectedDevice) {
      this.phase = 'configuring';
      if (this.ssid.length === 0) {
        this.loadWirelessPrefill();
      } else {
        this.refresh();
      }
    } else if (this.requestedDeviceName.length > 0) {
      this.configureDevice(this.requestedDeviceName, callbacks);
    } else {
      this.phase = 'idle';
      this.refresh();
      this.startScan(callbacks, true);
    }
  }

  continueAfterSuccess(callbacks: ImprovRuntimeCallbacks): void {
    this.callbacks = callbacks;
    if (this.phase !== 'provisioned') {
      return;
    }
    if (this.rpcResultReadPending) {
      this.successContinuationPending = true;
      return;
    }
    this.finishSuccess(callbacks);
  }

  private finishSuccess(callbacks: ImprovRuntimeCallbacks): void {
    if (this.phase !== 'provisioned') {
      return;
    }
    const domain = ImprovBleProtocol.extractDomain(this.lastRpcResult);
    if (domain.length > 0) {
      callbacks.navigateToConfigFlow(domain);
    }
    this.cancelAndReset(callbacks);
  }

  cancelAndReset(callbacks: ImprovRuntimeCallbacks): void {
    this.callbacks = callbacks;
    this.sessionGeneration += 1;
    this.connectionReady = false;
    this.clearPhaseTimeout();
    this.clearScanTimeout();
    this.clearPrefillTimeout();
    this.clearDiscoveryState();
    this.phase = 'idle';
    this.deviceName = '';
    this.requestedDeviceName = '';
    this.selectedDevice = undefined;
    this.ssid = '';
    this.wifiIs5Ghz = false;
    this.password = '';
    this.hasPendingCredentials = false;
    this.error = '';
    this.lastState = undefined;
    this.lastRpcResult = undefined;
    this.credentialsSent = false;
    this.rpcResultReadPending = false;
    this.successContinuationPending = false;
    this.ensureClient().stopScan().catch((): void => {});
    this.releaseGatt();
    this.refresh();
  }

  private startScan(callbacks: ImprovRuntimeCallbacks, interactive: boolean): void {
    if (!interactive && this.rescanSuppressedUntil > Date.now()) {
      return;
    }
    if (this.phase !== 'idle' && this.phase !== 'scanning') {
      return;
    }
    const generation = ++this.sessionGeneration;
    this.connectionReady = false;
    this.callbacks = callbacks;
    this.ensureClient().clearDevices();
    this.clearDiscoveryState();
    this.clearPhaseTimeout();
    this.phase = 'scanning';
    this.error = '';
    this.setScanTimeout(45000);
    this.refresh();
    this.beginScanner(generation, callbacks.context(), interactive);
  }

  private clearDiscoveryState(): void {
    this.devicesByAddress.clear();
    this.reportedNameByAddress.clear();
    this.addressByReportedName.clear();
    this.reportedDeviceAddresses.clear();
    this.clearUnnamedReportTimers();
  }

  private beginScanner(generation: number, context: common.Context, interactive: boolean): void {
    this.ensurePermissions(context, interactive)
      .then((granted: boolean): void => {
        if (generation !== this.sessionGeneration ||
          (this.phase !== 'scanning' && this.phase !== 'searching_device')) {
          return;
        }
        if (!granted) {
          hilog.warn(DOMAIN, TAG, 'bluetooth permission denied');
          this.permissionDenied = true;
          if (interactive || this.phase === 'searching_device') {
            this.fail('permission_denied');
          } else {
            this.stopScanningSilently();
          }
          return;
        }
        if (!ImprovBleClient.isBluetoothOn()) {
          hilog.warn(DOMAIN, TAG, 'bluetooth is off');
          if (interactive || this.phase === 'searching_device') {
            this.fail('bluetooth_off');
          } else {
            this.stopScanningSilently();
          }
          return;
        }
        this.ensureClient().startScan().catch((error: Error): void => {
          if (generation !== this.sessionGeneration) {
            return;
          }
          const code = ImprovRuntimeService.errorCodeFrom(error, 'scan_failed');
          if (interactive || this.phase === 'searching_device') {
            this.fail(code);
          } else {
            this.stopScanningSilently();
          }
        });
      })
      .catch((): void => {
        if (generation !== this.sessionGeneration) {
          return;
        }
        hilog.warn(DOMAIN, TAG, 'bluetooth permission denied');
        if (interactive || this.phase === 'searching_device') {
          this.fail('permission_denied');
        } else {
          this.stopScanningSilently();
        }
      });
  }

  private stopScanningSilently(): void {
    this.clearScanTimeout();
    this.clearUnnamedReportTimers();
    this.ensureClient().stopScan().catch((): void => {});
    if (this.phase === 'scanning') {
      this.phase = 'idle';
      this.error = '';
      this.refresh();
    }
  }

  private configureDevice(name: string, callbacks: ImprovRuntimeCallbacks): void {
    this.callbacks = callbacks;
    if (this.phase !== 'idle' && this.phase !== 'scanning') {
      this.sessionGeneration += 1;
      this.connectionReady = false;
      this.clearPhaseTimeout();
      this.clearScanTimeout();
      this.clearPrefillTimeout();
      this.password = '';
      this.hasPendingCredentials = false;
      this.credentialsSent = false;
      this.lastState = undefined;
      this.lastRpcResult = undefined;
      this.rpcResultReadPending = false;
      this.successContinuationPending = false;
      this.releaseGatt();
    }
    this.selectedDevice = undefined;
    this.ssid = '';
    this.wifiIs5Ghz = false;
    this.requestedDeviceName = name;
    this.deviceName = name;
    const mappedAddress = this.addressByReportedName.get(name);
    const match = (mappedAddress !== undefined ? this.devicesByAddress.get(mappedAddress) : undefined) ??
      this.ensureClient().devicesSnapshot().find((device: ImprovDeviceInfo): boolean => device.name === name);
    if (match) {
      this.selectDevice(match, name);
      return;
    }
    const generation = ++this.sessionGeneration;
    this.clearScanTimeout();
    this.phase = 'searching_device';
    this.error = '';
    this.setPhaseTimeout(15000);
    this.refresh();
    this.beginScanner(generation, callbacks.context(), true);
  }

  private selectDevice(device: ImprovDeviceInfo, displayName: string): void {
    this.sessionGeneration += 1;
    this.connectionReady = false;
    this.clearPhaseTimeout();
    this.clearScanTimeout();
    this.clearPrefillTimeout();
    this.clearUnnamedReportTimers();
    this.selectedDevice = device;
    this.deviceName = displayName;
    this.ensureClient().stopScan().catch((): void => {});
    this.phase = 'configuring';
    this.error = '';
    this.ssid = '';
    this.wifiIs5Ghz = false;
    hilog.info(DOMAIN, TAG, 'provisioning started');
    this.loadWirelessPrefill();
  }

  private loadWirelessPrefill(): void {
    this.clearPrefillTimeout();
    const generation = this.sessionGeneration;
    const expectedName = this.requestedDeviceName;
    const syncSnapshot = NativeWirelessProvider.currentSnapshotSync();
    const synced = this.applyWirelessSnapshot(syncSnapshot, 'sync');
    this.refresh();
    if (synced) {
      return;
    }
    NativeWirelessProvider.currentSnapshot()
      .then((snapshot: WirelessSnapshot): void => {
        if (generation !== this.sessionGeneration ||
          this.phase !== 'configuring' ||
          this.requestedDeviceName !== expectedName) {
          return;
        }
        const resolved = this.applyWirelessSnapshot(snapshot, 'async');
        this.refresh();
        if (!resolved) {
          this.prefillTimer = setTimeout((): void => {
            this.prefillTimer = -1;
            if (generation !== this.sessionGeneration ||
              this.phase !== 'configuring' ||
              this.requestedDeviceName !== expectedName) {
              return;
            }
            NativeWirelessProvider.currentSnapshot()
              .then((retrySnapshot: WirelessSnapshot): void => {
                if (generation !== this.sessionGeneration ||
                  this.phase !== 'configuring' ||
                  this.requestedDeviceName !== expectedName) {
                  return;
                }
                this.applyWirelessSnapshot(retrySnapshot, 'retry');
                this.refresh();
              })
              .catch((): void => {});
          }, 300);
        }
      })
      .catch((): void => {});
  }

  private applyWirelessSnapshot(snapshot: WirelessSnapshot, source: string): boolean {
    const normalized = HomeNetworkService.normalizeSsid(snapshot.ssid);
    const cleanSsid = normalized.toLowerCase() === '<unknown ssid>' ? '' : normalized;
    this.wifiIs5Ghz = snapshot.connected && snapshot.frequency >= 5000;
    if (cleanSsid.length > 0 && this.ssid.length === 0) {
      this.ssid = cleanSsid;
      return true;
    }
    if (source === 'retry' && snapshot.connected && cleanSsid.length === 0 && this.ssid.length === 0) {
      hilog.warn(DOMAIN, TAG, 'wifi prefill empty while connected');
    }
    return this.ssid.length > 0;
  }

  private uniqueReportName(baseName: string, address: string): string {
    const existingOwner = this.addressByReportedName.get(baseName);
    if (existingOwner === undefined || existingOwner === address) {
      return baseName;
    }
    const suffix = address.slice(Math.max(0, address.length - 5)).replace(/:/g, '');
    const disambiguated = `${baseName} (${suffix})`;
    const secondOwner = this.addressByReportedName.get(disambiguated);
    if (secondOwner === undefined || secondOwner === address) {
      return disambiguated;
    }
    return `${baseName} (${address})`;
  }

  private reportDiscoveredDevice(device: ImprovDeviceInfo): void {
    if (this.phase !== 'scanning' || this.reportedDeviceAddresses.has(device.address)) {
      return;
    }
    const reportName = this.uniqueReportName(device.name, device.address);
    this.reportedDeviceAddresses.add(device.address);
    this.reportedNameByAddress.set(device.address, reportName);
    this.addressByReportedName.set(reportName, device.address);
    this.callbacks?.sendCommand('improv/discovered_device', { name: reportName });
  }

  private onDevice(device: ImprovDeviceInfo): void {
    if (this.phase !== 'scanning' && this.phase !== 'searching_device') {
      return;
    }
    this.devicesByAddress.set(device.address, device);

    if (this.phase === 'searching_device') {
      const mapped = this.reportedNameByAddress.get(device.address);
      if (mapped === this.requestedDeviceName || device.name === this.requestedDeviceName) {
        this.selectDevice(device, this.requestedDeviceName);
      }
      return;
    }

    if (this.phase === 'scanning' && !this.reportedDeviceAddresses.has(device.address)) {
      if (!device.nameKnown) {
        if (!this.unnamedReportTimers.has(device.address)) {
          const timer = setTimeout((): void => {
            this.unnamedReportTimers.delete(device.address);
            const latest = this.devicesByAddress.get(device.address) ?? device;
            this.reportDiscoveredDevice(latest);
          }, 1500);
          this.unnamedReportTimers.set(device.address, timer);
        }
      } else {
        const timer = this.unnamedReportTimers.get(device.address);
        if (timer !== undefined) {
          clearTimeout(timer);
          this.unnamedReportTimers.delete(device.address);
        }
        this.reportDiscoveredDevice(device);
      }
    }
  }

  private onState(state: number): void {
    if (this.phase === 'idle' || this.phase === 'error' || this.phase === 'provisioned') {
      return;
    }
    this.lastState = state;
    switch (state) {
      case ImprovBleProtocol.STATE_AUTHORIZATION_REQUIRED:
        this.phase = 'authorization_required';
        this.setPhaseTimeout(60000);
        this.refresh();
        break;
      case ImprovBleProtocol.STATE_AUTHORIZED:
        this.phase = 'authorized';
        this.clearPhaseTimeout();
        this.refresh();
        if (this.connectionReady) {
          this.sendCredentialsOnce();
        }
        break;
      case ImprovBleProtocol.STATE_PROVISIONING:
        this.phase = 'provisioning';
        this.setPhaseTimeout(45000);
        this.refresh();
        break;
      case ImprovBleProtocol.STATE_PROVISIONED:
        this.clearPhaseTimeout();
        this.completeProvisioning();
        break;
      default:
        break;
    }
  }

  private onErrorState(error: number): void {
    if (error === ImprovBleProtocol.ERROR_NONE ||
      this.phase === 'idle' ||
      this.phase === 'error' ||
      this.phase === 'provisioned') {
      return;
    }
    this.fail(ImprovBleProtocol.errorText(error));
  }

  private onRpcResult(result: ImprovRpcResult): void {
    if (this.phase === 'idle' || this.phase === 'error') {
      return;
    }
    this.lastRpcResult = result;
    this.refresh();
  }

  private completeProvisioning(): void {
    if (this.phase === 'provisioned' || this.phase === 'error' || this.phase === 'idle') {
      return;
    }
    const generation = this.sessionGeneration;
    this.clearPhaseTimeout();
    this.clearScanTimeout();
    this.clearPrefillTimeout();
    hilog.info(DOMAIN, TAG, 'provisioning completed');
    this.phase = 'provisioned';
    this.password = '';
    this.hasPendingCredentials = false;
    this.ensureClient().stopScan().catch((): void => {});
    this.rescanSuppressedUntil = Date.now() + 3000;
    this.callbacks?.sendCommand('improv/device_setup_done');
    if (this.lastRpcResult !== undefined) {
      this.releaseGatt();
      this.refresh();
      return;
    }
    this.rpcResultReadPending = true;
    this.ensureClient().readRpcResult()
      .then((): void => {
        if (generation === this.sessionGeneration) {
          this.releaseGatt();
          this.finishPendingSuccess(generation);
        }
      })
      .catch((): void => {
        if (generation === this.sessionGeneration) {
          this.releaseGatt();
          this.finishPendingSuccess(generation);
        }
      });
    this.refresh();
  }

  private finishPendingSuccess(generation: number): void {
    if (generation !== this.sessionGeneration) {
      return;
    }
    this.rpcResultReadPending = false;
    if (!this.successContinuationPending || this.phase !== 'provisioned') {
      if (this.phase === 'provisioned') {
        this.refresh();
      }
      return;
    }
    this.successContinuationPending = false;
    const callbacks = this.callbacks;
    if (callbacks) {
      this.finishSuccess(callbacks);
    }
  }

  private sendCredentialsOnce(): void {
    if (!this.connectionReady || this.credentialsSent || !this.hasPendingCredentials || !this.selectedDevice) {
      return;
    }
    this.credentialsSent = true;
    const generation = this.sessionGeneration;
    const password = this.password;
    this.ensureClient().sendWifi(this.ssid, password)
      .then((): void => {
        if (generation !== this.sessionGeneration) {
          return;
        }
        this.password = '';
        this.hasPendingCredentials = false;
        if (this.phase === 'authorized') {
          this.phase = 'provisioning';
          this.setPhaseTimeout(45000);
          this.refresh();
        }
      })
      .catch((error: Error): void => {
        if (generation === this.sessionGeneration &&
          this.phase !== 'provisioned' &&
          this.phase !== 'idle' &&
          this.phase !== 'error') {
          this.fail(ImprovRuntimeService.errorCodeFrom(error, 'send_failed'));
        }
      });
  }

  private fail(error: ImprovErrorCode): void {
    hilog.warn(DOMAIN, TAG, 'session failed: error=%{public}s phase=%{public}s',
      error, this.phase);
    this.sessionGeneration += 1;
    this.connectionReady = false;
    this.clearPhaseTimeout();
    this.clearScanTimeout();
    this.clearPrefillTimeout();
    this.clearUnnamedReportTimers();
    this.error = error;
    this.password = '';
    this.hasPendingCredentials = false;
    this.phase = 'error';
    this.ensureClient().stopScan().catch((): void => {});
    this.releaseGatt();
    this.refresh();
  }

  private ensureClient(): ImprovBleClient {
    if (this.client) {
      return this.client;
    }
    const callbacks: ImprovBleClientCallbacks = {
      onDevice: (device: ImprovDeviceInfo): void => this.onDevice(device),
      onState: (state: number): void => this.onState(state),
      onErrorState: (error: number): void => this.onErrorState(error),
      onRpcResult: (result: ImprovRpcResult): void => this.onRpcResult(result),
      onDisconnected: (): void => {
        if (!this.releasing &&
          this.phase !== 'idle' &&
          this.phase !== 'configuring' &&
          this.phase !== 'provisioned' &&
          this.phase !== 'error') {
          this.fail('disconnected');
        }
      }
    };
    this.client = new ImprovBleClient(callbacks);
    return this.client;
  }

  private releaseGatt(): void {
    const client = this.client;
    if (!client) {
      return;
    }
    this.releasing = true;
    client.disconnect()
      .catch((): void => {})
      .finally((): void => {
        this.releasing = false;
      });
  }

  private async ensurePermissions(context: common.Context, allowReprompt: boolean): Promise<boolean> {
    const permissions: Permissions[] = [
      'ohos.permission.ACCESS_BLUETOOTH' as Permissions
    ];
    const missing: Permissions[] = [];
    const manager = abilityAccessCtrl.createAtManager();
    for (let i = 0; i < permissions.length; i++) {
      try {
        if (manager.getSelfPermissionStatus(permissions[i]) !== abilityAccessCtrl.PermissionStatus.GRANTED) {
          missing.push(permissions[i]);
        }
      } catch (_) {
        missing.push(permissions[i]);
      }
    }
    if (missing.length === 0) {
      this.permissionDenied = false;
      return true;
    }
    if (this.permissionDenied && !allowReprompt) {
      return false;
    }
    try {
      const result = await manager.requestPermissionsFromUser(context, missing);
      if (result.authResults.length < missing.length) {
        return false;
      }
      for (let i = 0; i < missing.length; i++) {
        if (result.authResults[i] !== 0) {
          return false;
        }
      }
      this.permissionDenied = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  private refresh(): void {
    this.callbacks?.refresh();
  }

  private setPhaseTimeout(timeoutMs: number): void {
    this.clearPhaseTimeout();
    const generation = this.sessionGeneration;
    this.phaseTimer = setTimeout((): void => {
      this.phaseTimer = -1;
      if (generation === this.sessionGeneration) {
        this.fail('timeout');
      }
    }, timeoutMs);
  }

  private clearPhaseTimeout(): void {
    if (this.phaseTimer >= 0) {
      clearTimeout(this.phaseTimer);
      this.phaseTimer = -1;
    }
  }

  private setScanTimeout(timeoutMs: number): void {
    this.clearScanTimeout();
    const generation = this.sessionGeneration;
    this.scanTimer = setTimeout((): void => {
      this.scanTimer = -1;
      if (generation === this.sessionGeneration && this.phase === 'scanning') {
        this.stopScanningSilently();
      }
    }, timeoutMs);
  }

  private clearScanTimeout(): void {
    if (this.scanTimer >= 0) {
      clearTimeout(this.scanTimer);
      this.scanTimer = -1;
    }
  }

  private clearPrefillTimeout(): void {
    if (this.prefillTimer >= 0) {
      clearTimeout(this.prefillTimer);
      this.prefillTimer = -1;
    }
  }

  private clearUnnamedReportTimers(): void {
    this.unnamedReportTimers.forEach((timer: number): void => clearTimeout(timer));
    this.unnamedReportTimers.clear();
  }

  private static errorCodeFrom(error: Error | Object, fallback: ImprovErrorCode): ImprovErrorCode {
    return ImprovBleClient.extractErrorCode(error, fallback);
  }

  handleDashboardUrlChanged(url: string): void {
    if (!this.isActive()) {
      return;
    }
    const path = UrlService.urlPathOnly(url).toLowerCase();
    if (path === '/config/integrations' || path.startsWith('/config/integrations/')) {
      return;
    }
    if (this.phase === 'scanning') {
      this.stopScanningSilently();
      return;
    }
    if (this.callbacks) {
      this.cancelAndReset(this.callbacks);
    }
  }
}
