import { ImprovErrorCode, ImprovRpcResult } from './ImprovModels';

export class ImprovBleProtocol {
  static readonly SERVICE_UUID: string = '00467768-6228-2272-4663-277478268000';
  static readonly CURRENT_STATE_UUID: string = '00467768-6228-2272-4663-277478268001';
  static readonly ERROR_STATE_UUID: string = '00467768-6228-2272-4663-277478268002';
  static readonly RPC_COMMAND_UUID: string = '00467768-6228-2272-4663-277478268003';
  static readonly RPC_RESULT_UUID: string = '00467768-6228-2272-4663-277478268004';

  static readonly STATE_STOPPED: number = 0x00;
  static readonly STATE_AUTHORIZATION_REQUIRED: number = 0x01;
  static readonly STATE_AUTHORIZED: number = 0x02;
  static readonly STATE_PROVISIONING: number = 0x03;
  static readonly STATE_PROVISIONED: number = 0x04;

  static readonly ERROR_NONE: number = 0x00;
  static readonly ERROR_INVALID_RPC: number = 0x01;
  static readonly ERROR_UNKNOWN_RPC: number = 0x02;
  static readonly ERROR_UNABLE_TO_CONNECT: number = 0x03;
  static readonly ERROR_NOT_AUTHORIZED: number = 0x04;
  static readonly ERROR_BAD_HOSTNAME: number = 0x05;

  static readonly RPC_SEND_WIFI: number = 0x01;

  static encodeWifiSettings(ssid: string, password: string): Uint8Array {
    const ssidBytes = ImprovBleProtocol.encodeUtf8(ssid);
    const passwordBytes = ImprovBleProtocol.encodeUtf8(password);
    if (ssidBytes.length === 0 || ssidBytes.length > 32) {
      throw new Error('SSID must contain between 1 and 32 UTF-8 bytes');
    }
    if (passwordBytes.length > 255) {
      throw new Error('Wi-Fi password exceeds 255 UTF-8 bytes');
    }
    const dataLength = 2 + ssidBytes.length + passwordBytes.length;
    if (dataLength > 255) {
      throw new Error('Improv Wi-Fi RPC payload exceeds 255 bytes');
    }

    const frame = new Uint8Array(dataLength + 3);
    frame[0] = ImprovBleProtocol.RPC_SEND_WIFI;
    frame[1] = dataLength;
    frame[2] = ssidBytes.length;
    frame.set(ssidBytes, 3);
    const passwordLengthIndex = 3 + ssidBytes.length;
    frame[passwordLengthIndex] = passwordBytes.length;
    frame.set(passwordBytes, passwordLengthIndex + 1);
    frame[frame.length - 1] = ImprovBleProtocol.checksum(frame, frame.length - 1);
    return frame;
  }

  static isTruncatedRpcResult(value: ArrayBuffer): boolean {
    const bytes = new Uint8Array(value);
    if (bytes.length < 2) {
      return false;
    }
    if (bytes[0] !== ImprovBleProtocol.RPC_SEND_WIFI) {
      return false;
    }
    return bytes[1] + 3 > bytes.length;
  }

  static parseRpcResult(value: ArrayBuffer): ImprovRpcResult | undefined {
    const bytes = new Uint8Array(value);
    if (bytes.length < 3) {
      return undefined;
    }
    if (bytes[0] !== ImprovBleProtocol.RPC_SEND_WIFI) {
      return undefined;
    }
    const dataLength = bytes[1];
    const dataEnd = 2 + dataLength;
    if (dataEnd + 1 !== bytes.length) {
      return undefined;
    }
    if (bytes[bytes.length - 1] !== ImprovBleProtocol.checksum(bytes, bytes.length - 1)) {
      return undefined;
    }

    const strings: string[] = [];
    let index = 2;
    while (index < dataEnd) {
      const stringLength = bytes[index];
      index += 1;
      if (index + stringLength > dataEnd) {
        return undefined;
      }
      const valueBytes = bytes.slice(index, index + stringLength);
      const decoded = ImprovBleProtocol.decodeUtf8(valueBytes);
      if (decoded === undefined) {
        return undefined;
      }
      strings.push(decoded);
      index += stringLength;
    }
    if (index !== dataEnd) {
      return undefined;
    }
    return {
      command: bytes[0],
      strings
    };
  }

  static extractDomain(result: ImprovRpcResult | undefined): string {
    if (!result) {
      return '';
    }
    for (let i = 0; i < result.strings.length; i++) {
      const rawUrl = result.strings[i].trim();
      const lower = rawUrl.toLowerCase();
      if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
        continue;
      }
      const candidate = ImprovBleProtocol.extractQueryParam(rawUrl, 'domain').trim();
      if (ImprovBleProtocol.isSafeDomain(candidate)) {
        return candidate;
      }
    }
    return '';
  }

  static advertisedState(serviceData: Uint8Array): number | undefined {
    let offset = 0;
    if (serviceData.length >= 2 && serviceData[0] === 0x77 && serviceData[1] === 0x46) {
      offset = 2;
    }
    return serviceData.length > offset ? serviceData[offset] : undefined;
  }

  static advertisedName(data: ArrayBuffer): string {
    const field = ImprovBleProtocol.findAdField(data, (fieldType: number, payload: Uint8Array): boolean => {
      if (fieldType !== 0x08 && fieldType !== 0x09) {
        return false;
      }
      const decoded = ImprovBleProtocol.decodeUtf8(payload);
      return decoded !== undefined && decoded.trim().length > 0;
    });
    if (!field) {
      return '';
    }
    const name = ImprovBleProtocol.decodeUtf8(field);
    return name !== undefined ? name.trim() : '';
  }

  static improvServiceDataFromAdvertisement(data: ArrayBuffer): Uint8Array | undefined {
    const field = ImprovBleProtocol.findAdField(data, (fieldType: number, payload: Uint8Array): boolean =>
      fieldType === 0x16 && payload.length >= 2 && payload[0] === 0x77 && payload[1] === 0x46
    );
    return field ? field.slice(2) : undefined;
  }

  private static findAdField(
    data: ArrayBuffer,
    matcher: (fieldType: number, payload: Uint8Array) => boolean
  ): Uint8Array | undefined {
    const bytes = new Uint8Array(data);
    let index = 0;
    while (index < bytes.length) {
      const fieldLength = bytes[index];
      if (fieldLength === 0) {
        break;
      }
      const fieldEnd = index + fieldLength + 1;
      if (fieldLength < 1 || fieldEnd > bytes.length) {
        break;
      }
      const fieldType = bytes[index + 1];
      const payload = bytes.slice(index + 2, fieldEnd);
      if (matcher(fieldType, payload)) {
        return payload;
      }
      index = fieldEnd;
    }
    return undefined;
  }

  static stateText(state: number | undefined): string {
    switch (state) {
      case ImprovBleProtocol.STATE_STOPPED:
        return 'stopped';
      case ImprovBleProtocol.STATE_AUTHORIZATION_REQUIRED:
        return 'authorization_required';
      case ImprovBleProtocol.STATE_AUTHORIZED:
        return 'authorized';
      case ImprovBleProtocol.STATE_PROVISIONING:
        return 'provisioning';
      case ImprovBleProtocol.STATE_PROVISIONED:
        return 'provisioned';
      default:
        return 'unknown';
    }
  }

  static errorText(error: number | undefined): ImprovErrorCode {
    switch (error) {
      case ImprovBleProtocol.ERROR_INVALID_RPC:
        return 'invalid_rpc';
      case ImprovBleProtocol.ERROR_UNKNOWN_RPC:
        return 'unknown_rpc';
      case ImprovBleProtocol.ERROR_UNABLE_TO_CONNECT:
        return 'unable_to_connect';
      case ImprovBleProtocol.ERROR_NOT_AUTHORIZED:
        return 'not_authorized';
      case ImprovBleProtocol.ERROR_BAD_HOSTNAME:
        return 'bad_hostname';
      case ImprovBleProtocol.ERROR_NONE:
        return '';
      default:
        return 'unknown';
    }
  }

  private static checksum(bytes: Uint8Array, endExclusive: number): number {
    let sum = 0;
    for (let i = 0; i < endExclusive; i++) {
      sum = (sum + bytes[i]) & 0xff;
    }
    return sum;
  }

  private static encodeUtf8(text: string): Uint8Array {
    const out: number[] = [];
    let i = 0;
    while (i < text.length) {
      const code = text.charCodeAt(i);
      if (code < 0x80) {
        out.push(code);
        i += 1;
      } else if (code < 0x800) {
        out.push(0xc0 | (code >> 6), 0x80 | (code & 0x3f));
        i += 1;
      } else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
        const next = text.charCodeAt(i + 1);
        if (next >= 0xdc00 && next <= 0xdfff) {
          const cp = 0x10000 + ((code - 0xd800) << 10) + (next - 0xdc00);
          out.push(
            0xf0 | (cp >> 18),
            0x80 | ((cp >> 12) & 0x3f),
            0x80 | ((cp >> 6) & 0x3f),
            0x80 | (cp & 0x3f)
          );
          i += 2;
        } else {
          out.push(0xef, 0xbf, 0xbd);
          i += 1;
        }
      } else if (code >= 0xd800 && code <= 0xdfff) {
        out.push(0xef, 0xbf, 0xbd);
        i += 1;
      } else {
        out.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
        i += 1;
      }
    }
    return new Uint8Array(out);
  }

  private static decodeUtf8(bytes: Uint8Array): string | undefined {
    let result = '';
    let i = 0;
    while (i < bytes.length) {
      const b0 = bytes[i];
      if (b0 < 0x80) {
        result += String.fromCharCode(b0);
        i += 1;
      } else if ((b0 & 0xe0) === 0xc0) {
        if (i + 1 >= bytes.length) {
          return undefined;
        }
        const b1 = bytes[i + 1];
        if ((b1 & 0xc0) !== 0x80) {
          return undefined;
        }
        const cp = ((b0 & 0x1f) << 6) | (b1 & 0x3f);
        if (cp < 0x80) {
          return undefined;
        }
        result += String.fromCharCode(cp);
        i += 2;
      } else if ((b0 & 0xf0) === 0xe0) {
        if (i + 2 >= bytes.length) {
          return undefined;
        }
        const b1 = bytes[i + 1];
        const b2 = bytes[i + 2];
        if ((b1 & 0xc0) !== 0x80 || (b2 & 0xc0) !== 0x80) {
          return undefined;
        }
        const cp = ((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f);
        if (cp < 0x800 || (cp >= 0xd800 && cp <= 0xdfff)) {
          return undefined;
        }
        result += String.fromCharCode(cp);
        i += 3;
      } else if ((b0 & 0xf8) === 0xf0) {
        if (i + 3 >= bytes.length) {
          return undefined;
        }
        const b1 = bytes[i + 1];
        const b2 = bytes[i + 2];
        const b3 = bytes[i + 3];
        if ((b1 & 0xc0) !== 0x80 || (b2 & 0xc0) !== 0x80 || (b3 & 0xc0) !== 0x80) {
          return undefined;
        }
        const cp = ((b0 & 0x07) << 18) | ((b1 & 0x3f) << 12) | ((b2 & 0x3f) << 6) | (b3 & 0x3f);
        if (cp < 0x10000 || cp > 0x10ffff) {
          return undefined;
        }
        const shifted = cp - 0x10000;
        result += String.fromCharCode(0xd800 + (shifted >> 10), 0xdc00 + (shifted & 0x3ff));
        i += 4;
      } else {
        return undefined;
      }
    }
    return result;
  }

  private static extractQueryParam(url: string, key: string): string {
    const q = url.indexOf('?');
    if (q < 0 || q >= url.length - 1) {
      return '';
    }
    let query = url.slice(q + 1);
    const hashIdx = query.indexOf('#');
    if (hashIdx >= 0) {
      query = query.slice(0, hashIdx);
    }
    if (query.length === 0) {
      return '';
    }
    const pairs = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const item = pairs[i];
      const eq = item.indexOf('=');
      const k = eq >= 0 ? item.slice(0, eq) : item;
      const v = eq >= 0 ? item.slice(eq + 1) : '';
      if (k === key) {
        try {
          return decodeURIComponent(v);
        } catch (_) {
          return v;
        }
      }
    }
    return '';
  }

  private static isSafeDomain(value: string): boolean {
    return value.length > 0 && value.length <= 64 && /^[a-z0-9_]+$/.test(value);
  }
}
