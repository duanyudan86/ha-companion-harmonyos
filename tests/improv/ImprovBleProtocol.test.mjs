import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const repoRoot = path.resolve(import.meta.dirname, '..', '..');
const protocolPath = path.join(repoRoot, 'entry', 'src', 'main', 'ets', 'features', 'improv', 'ImprovBleProtocol.ets');
const source = fs.readFileSync(protocolPath, 'utf8');
const jsCode = stripTypeScriptTypes(source, { mode: 'strip' })
  .replace(/^\s*import\s+[^;]+;\s*$/gm, '')
  .replace(/\bexport\s+class\b/g, 'class');

const sandbox = {
  Uint8Array,
  ArrayBuffer,
  Error,
  String,
  TextEncoder,
  TextDecoder,
  decodeURIComponent,
  exports: {}
};
vm.runInNewContext(`${jsCode}\nexports.ImprovBleProtocol = ImprovBleProtocol;`, sandbox);
const { ImprovBleProtocol } = sandbox.exports;

function bufferFromBytes(bytes) {
  const arr = new Uint8Array(bytes);
  return arr.buffer;
}

function buildRpcResultFrame(strings, { command = 0x01, checksumOverride = undefined } = {}) {
  const encoder = new TextEncoder();
  const payload = [];
  for (const s of strings) {
    const encoded = encoder.encode(s);
    payload.push(encoded.length, ...encoded);
  }
  const frame = [command, payload.length, ...payload];
  let sum = 0;
  for (const b of frame) {
    sum = (sum + b) & 0xff;
  }
  frame.push(checksumOverride === undefined ? sum : checksumOverride);
  return bufferFromBytes(frame);
}

test('encodeWifiSettings encodes ASCII, Chinese, emoji, and open Wi-Fi', () => {
  const frame = ImprovBleProtocol.encodeWifiSettings('家里WiFi', '');
  assert.equal(frame[0], 0x01);
  // '家里' = 6 bytes, 'WiFi' = 4 bytes -> ssidLen = 10, passLen = 0, dataLen = 12
  assert.equal(frame[1], 12);
  assert.equal(frame[2], 10);
  assert.equal(frame[13], 0);
  assert.equal(frame.length, 15);
  let sum = 0;
  for (let i = 0; i < frame.length - 1; i++) {
    sum = (sum + frame[i]) & 0xff;
  }
  assert.equal(frame[frame.length - 1], sum);

  const emojiFrame = ImprovBleProtocol.encodeWifiSettings('🏠Home', 'p@ss!123');
  assert.equal(emojiFrame[2], 8); // 4-byte emoji + 4 ASCII
});

test('encodeWifiSettings enforces UTF-8 byte-length bounds', () => {
  assert.throws(() => ImprovBleProtocol.encodeWifiSettings('', 'secret'));
  // 11 Chinese chars = 33 UTF-8 bytes (> 32)
  assert.throws(() => ImprovBleProtocol.encodeWifiSettings('一二三四五六七八九十甲', 'secret'));
  // 255 byte password + 10 byte SSID exceeds 255 data_length
  assert.throws(() => ImprovBleProtocol.encodeWifiSettings('1234567890', 'a'.repeat(244)));
});

test('parseRpcResult handles valid frames, checksum === 0x00, and rejects malformed frames', () => {
  const defaultUrl = 'https://my.home-assistant.io/redirect/config_flow_start?domain=esphome';
  const valid = buildRpcResultFrame([defaultUrl, 'http://192.168.1.50/']);
  const parsed = ImprovBleProtocol.parseRpcResult(valid);
  assert.equal(parsed?.command, 0x01);
  assert.equal(JSON.stringify(parsed?.strings), JSON.stringify([defaultUrl, 'http://192.168.1.50/']));

  // Construct frame whose sum & 0xff === 0x00
  const validZeroChecksum = bufferFromBytes([0x01, 0x04, 0x03, 0x78, 0x78, 0x08, 0x00]);
  const parsedZero = ImprovBleProtocol.parseRpcResult(validZeroChecksum);
  assert.equal(parsedZero?.strings.length, 1);

  // Bad checksum
  const badChecksum = buildRpcResultFrame([defaultUrl], { checksumOverride: 0x12 });
  assert.equal(ImprovBleProtocol.parseRpcResult(badChecksum), undefined);

  // Truncated 20-byte ATT payload
  const fullBytes = new Uint8Array(valid);
  const truncated = fullBytes.slice(0, 20).buffer;
  assert.equal(ImprovBleProtocol.parseRpcResult(truncated), undefined);
  assert.equal(ImprovBleProtocol.isTruncatedRpcResult(truncated), true);
});

test('extractDomain validates URLs, strips fragments, and enforces domain format', () => {
  assert.equal(
    ImprovBleProtocol.extractDomain({
      command: 0x01,
      strings: [
        'ftp://evil.example/?domain=esphome',
        'https://my.home-assistant.io/redirect/config_flow_start?domain=esphome#section'
      ]
    }),
    'esphome'
  );

  assert.equal(
    ImprovBleProtocol.extractDomain({
      command: 0x01,
      strings: ['https://my.home-assistant.io/redirect/config_flow_start?domain=esphome&extra=1/../../admin']
    }),
    'esphome'
  );

  assert.equal(
    ImprovBleProtocol.extractDomain({
      command: 0x01,
      strings: ['https://my.home-assistant.io/redirect/config_flow_start?domain=esp-home']
    }),
    ''
  );
});

test('advertisement parser skips Flags AD and extracts 0x4677 service data and local name', () => {
  const nameBytes = new TextEncoder().encode('home-assistant-vpe');
  const adv = bufferFromBytes([
    0x02, 0x01, 0x06, // Flags AD (length = 2 < 3)
    0x09, 0x16, 0x77, 0x46, 0x04, 0x01, 0x00, 0x00, 0x00, 0x00, // Service Data 0x4677 state=PROVISIONED(0x04)
    nameBytes.length + 1, 0x09, ...nameBytes // Complete Local Name
  ]);

  const serviceData = ImprovBleProtocol.improvServiceDataFromAdvertisement(adv);
  assert.ok(serviceData !== undefined);
  assert.equal(ImprovBleProtocol.advertisedState(serviceData), ImprovBleProtocol.STATE_PROVISIONED);
  assert.equal(ImprovBleProtocol.advertisedName(adv), 'home-assistant-vpe');
});
