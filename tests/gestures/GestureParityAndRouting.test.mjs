import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const repoRoot = path.resolve(import.meta.dirname, '..', '..');

function loadEtsExports(relativePath, exportNames, injected = {}) {
  const fullPath = path.join(repoRoot, relativePath);
  const source = fs.readFileSync(fullPath, 'utf8');
  const jsCode = stripTypeScriptTypes(source, { mode: 'strip' })
    .replace(/^\s*import\s+[\s\S]*?from\s+['"][^'"]+['"];\s*$/gm, '')
    .replace(/\bexport\s+(class|const|function)\b/g, '$1');
  const exportLines = exportNames.map((name) => `exports.${name} = ${name};`).join('\n');
  const sandbox = {
    Math,
    JSON,
    Number,
    String,
    Array,
    Object,
    Error,
    exports: {},
    ...injected
  };
  vm.runInNewContext(`${jsCode}\n${exportLines}`, sandbox);
  return sandbox.exports;
}

const { GestureActionPresenter } = loadEtsExports(
  'entry/src/main/ets/features/settings/GestureActionPresenter.ets',
  ['GestureActionPresenter']
);

const { AppSettingsKeys, AppSettingsScopedKeys } = loadEtsExports(
  'entry/src/main/ets/services/AppSettingsKeys.ets',
  ['AppSettingsKeys', 'AppSettingsScopedKeys']
);

const { ExternalBusService } = loadEtsExports(
  'entry/src/main/ets/services/ExternalBusService.ets',
  ['ExternalBusService'],
  {
    AppVersionService: { versionNameJson: () => '"1.0.0"' },
    canIUse: () => false
  }
);

const { DashboardGestureService } = loadEtsExports(
  'entry/src/main/ets/features/dashboard/DashboardGestureService.ets',
  ['DashboardGestureService'],
  { ExternalBusService }
);

const { DashboardRuntimeService } = loadEtsExports(
  'entry/src/main/ets/features/dashboard/DashboardRuntimeService.ets',
  ['DashboardRuntimeService'],
  {
    AppRoute: { DASHBOARD: 4 },
    AppNavigator: { isNativeOverlay: () => false },
    UrlService: { normalizeBaseUrl: (u) => u, buildDashboardUrl: (u) => u, urlPathOnly: (u) => u },
    DashboardWebControllerTools: { runScript: () => {}, refresh: () => {}, loadUrl: () => {} }
  }
);

test('GestureActionPresenter defaults match Android Companion defaults', () => {
  assert.equal(GestureActionPresenter.defaultAction('swipe_up_three'), 'server_list');
  assert.equal(GestureActionPresenter.defaultAction('swipe_down_three'), 'quickbar_default');
  assert.equal(GestureActionPresenter.defaultAction('swipe_left_three'), 'server_previous');
  assert.equal(GestureActionPresenter.defaultAction('swipe_right_three'), 'server_next');
  assert.equal(GestureActionPresenter.defaultAction('swipe_left_two'), 'none');
  assert.equal(GestureActionPresenter.defaultAction('swipe_right_two'), 'none');
  assert.equal(GestureActionPresenter.defaultAction('swipe_up_two'), 'none');
  assert.equal(GestureActionPresenter.defaultAction('swipe_down_two'), 'none');
});

test('GestureActionPresenter normalizes supported and unsupported/legacy actions', () => {
  const validActions = [
    'none',
    'quickbar_default',
    'quickbar_entities',
    'quickbar_devices',
    'quickbar_commands',
    'show_sidebar',
    'open_assist',
    'navigate_forward',
    'navigate_dashboard',
    'navigate_reload',
    'navigate_open_in_browser',
    'server_list',
    'server_next',
    'server_previous',
    'open_app_settings'
  ];
  for (const action of validActions) {
    assert.equal(GestureActionPresenter.normalizeAction(action), action);
  }
  assert.equal(GestureActionPresenter.normalizeAction('open_app_developer'), 'none');
  assert.equal(GestureActionPresenter.normalizeAction('unknown_action'), 'none');
  assert.equal(GestureActionPresenter.normalizeAction(''), 'none');
});

test('Gesture preference keys are app-global and not in AppSettingsScopedKeys', () => {
  const gestureKeys = [
    AppSettingsKeys.GESTURE_SWIPE_LEFT_TWO,
    AppSettingsKeys.GESTURE_SWIPE_LEFT_THREE,
    AppSettingsKeys.GESTURE_SWIPE_RIGHT_TWO,
    AppSettingsKeys.GESTURE_SWIPE_RIGHT_THREE,
    AppSettingsKeys.GESTURE_SWIPE_UP_TWO,
    AppSettingsKeys.GESTURE_SWIPE_UP_THREE,
    AppSettingsKeys.GESTURE_SWIPE_DOWN_TWO,
    AppSettingsKeys.GESTURE_SWIPE_DOWN_THREE
  ];
  for (const key of gestureKeys) {
    assert.equal(AppSettingsScopedKeys.includes(key), false, `${key} should be global, not server-scoped`);
  }
});

test('DashboardGestureService detects cardinal swipes and rejects noise/diagonals', () => {
  assert.equal(DashboardGestureService.detectSwipeDirection(-70, 10, -220, 15), 'left');
  assert.equal(DashboardGestureService.detectSwipeDirection(70, -12, 240, -10), 'right');
  assert.equal(DashboardGestureService.detectSwipeDirection(8, -80, 10, -260), 'up');
  assert.equal(DashboardGestureService.detectSwipeDirection(-10, 80, -10, 260), 'down');
  // Deliberate slow drag beyond 96vp still succeeds
  assert.equal(DashboardGestureService.detectSwipeDirection(110, 5, 40, 2), 'right');
  // Short or slow micro-drag is ignored
  assert.equal(DashboardGestureService.detectSwipeDirection(40, 0, 300, 0), '');
  assert.equal(DashboardGestureService.detectSwipeDirection(65, 0, 30, 0), '');
  // Diagonal movement is rejected
  assert.equal(DashboardGestureService.detectSwipeDirection(75, 65, 250, 220), '');
});

test('DashboardGestureService maps 2- and 3-finger gestures accurately', () => {
  assert.equal(DashboardGestureService.resolveGestureKey('left', 2), 'swipe_left_two');
  assert.equal(DashboardGestureService.resolveGestureKey('right', 2), 'swipe_right_two');
  assert.equal(DashboardGestureService.resolveGestureKey('up', 2), 'swipe_up_two');
  assert.equal(DashboardGestureService.resolveGestureKey('down', 2), 'swipe_down_two');
  assert.equal(DashboardGestureService.resolveGestureKey('left', 3), 'swipe_left_three');
  assert.equal(DashboardGestureService.resolveGestureKey('right', 3), 'swipe_right_three');
  assert.equal(DashboardGestureService.resolveGestureKey('up', 3), 'swipe_up_three');
  assert.equal(DashboardGestureService.resolveGestureKey('down', 3), 'swipe_down_three');
  assert.equal(DashboardGestureService.resolveGestureKey('left', 1), '');
  assert.equal(DashboardGestureService.resolveGestureKey('left', 4), '');
});

test('DashboardGestureService generates Android-compatible quickbar and sidebar scripts', () => {
  const modernDefault = DashboardGestureService.buildQuickbarScript('quickbar_default', true);
  assert.match(modernDefault, /key:'k'/);
  assert.match(modernDefault, /ctrlKey:true/);

  const legacyDefault = DashboardGestureService.buildQuickbarScript('quickbar_default', false);
  assert.match(legacyDefault, /key:'e'/);
  assert.match(legacyDefault, /ctrlKey:false/);

  assert.match(DashboardGestureService.buildQuickbarScript('quickbar_devices', true), /key:'d'/);
  assert.match(DashboardGestureService.buildQuickbarScript('quickbar_commands', true), /key:'c'/);

  const sidebarScript = DashboardGestureService.buildShowSidebarScript(42);
  assert.match(sidebarScript, /"type":"command"/);
  assert.match(sidebarScript, /"command":"sidebar\/show"/);
  assert.match(sidebarScript, /"id":42/);
});

test('DashboardGestureService cycles servers with wrap-around and ignores single server', () => {
  const oneServer = [{ id: 's1', name: 'Home', summary: 'url', active: true }];
  assert.equal(DashboardGestureService.nextServerId(oneServer, 's1', 1), '');
  assert.equal(DashboardGestureService.nextServerId(oneServer, 's1', -1), '');

  const servers = [
    { id: 's1', name: 'Home', summary: 'u1', active: true },
    { id: 's2', name: 'Office', summary: 'u2', active: false },
    { id: 's3', name: 'Cabin', summary: 'u3', active: false }
  ];
  assert.equal(DashboardGestureService.nextServerId(servers, 's1', 1), 's2');
  assert.equal(DashboardGestureService.nextServerId(servers, 's3', 1), 's1');
  assert.equal(DashboardGestureService.nextServerId(servers, 's1', -1), 's3');
  assert.equal(DashboardGestureService.nextServerId(servers, 's2', -1), 's1');
});

test('DashboardRuntimeService detects HA quick-bar history dialogs and modal sidebar overlays', () => {
  const events = [];
  let currentHistoryState = null;
  const drawer = {
    type: 'modal',
    open: false,
    hasAttribute: (attr) => attr === 'open' && drawer.open
  };
  const mainEl = {
    tagName: 'HOME-ASSISTANT-MAIN',
    hasAttribute: () => false,
    shadowRoot: {
      querySelector: (sel) => (sel === 'ha-drawer' ? drawer : null)
    },
    dispatched: [],
    dispatchEvent(ev) {
      this.dispatched.push(ev);
    }
  };
  const quickBarEl = {
    tagName: 'HA-QUICK-BAR',
    _open: false,
    _opened: false,
    open: false,
    closedCount: 0,
    hasAttribute: () => false,
    closeDialog() {
      this.closedCount += 1;
      this._open = false;
      this._opened = false;
    }
  };
  const haEl = {
    hass: { panelUrl: 'lovelace', panels: { lovelace: { component_name: 'lovelace' } } },
    addEventListener: () => {},
    shadowRoot: {
      children: [mainEl, quickBarEl],
      querySelector: (sel) => (sel === 'home-assistant-main' ? mainEl : null)
    }
  };
  let backCalls = 0;
  const sandbox = {
    window: {
      addEventListener: () => {}
    },
    document: {
      querySelector: (sel) => (sel === 'home-assistant' ? haEl : null),
      body: { querySelector: () => null },
      activeElement: null
    },
    location: { href: 'https://ha.local/lovelace/0', pathname: '/lovelace/0' },
    history: {
      get state() {
        return currentHistoryState;
      },
      pushState(state) {
        currentHistoryState = state;
      },
      replaceState(state) {
        currentHistoryState = state;
      },
      back() {
        backCalls += 1;
        currentHistoryState = null;
      }
    },
    externalApp: {
      externalBus(raw) {
        events.push(JSON.parse(raw));
      }
    },
    MutationObserver: class {
      observe() {}
    },
    CustomEvent: class {
      constructor(type, init) {
        this.type = type;
        this.detail = init?.detail;
      }
    },
    KeyboardEvent: class {
      constructor(type, init) {
        this.type = type;
        this.key = init?.key;
      }
    },
    setTimeout: () => 0,
    setInterval: () => 0
  };

  const observerScript = DashboardRuntimeService.frontendUrlObserverScript();
  vm.runInNewContext(observerScript, sandbox);

  assert.equal(events.length, 1);
  assert.equal(events[0].payload.isDashboardView, true);
  assert.equal(events[0].payload.hasHistoryDialog, false);
  assert.equal(events[0].payload.hasFrontendOverlay, false);

  // 1. Open quick-bar via history.pushState
  sandbox.history.pushState({ dialog: 'ha-quick-bar' }, '');
  quickBarEl._open = true;
  sandbox.window.__haHarmonyNotifyOverlayState();
  assert.equal(events[events.length - 1].payload.isDashboardView, false);
  assert.equal(events[events.length - 1].payload.hasHistoryDialog, true);
  assert.equal(events[events.length - 1].payload.hasFrontendOverlay, true);

  // Dismiss via dismissFrontendOverlayScript uses history.back() first
  const dismissScript = DashboardRuntimeService.dismissFrontendOverlayScript();
  vm.runInNewContext(dismissScript, sandbox);
  assert.equal(backCalls, 1);

  // 2. Non-history DOM quick-bar dialog closes via closeDialog()
  currentHistoryState = null;
  quickBarEl._open = true;
  sandbox.window.__haHarmonyNotifyOverlayState();
  assert.equal(events[events.length - 1].payload.hasHistoryDialog, false);
  assert.equal(events[events.length - 1].payload.hasFrontendOverlay, true);
  vm.runInNewContext(dismissScript, sandbox);
  assert.equal(quickBarEl.closedCount, 1);

  // 3. Modal sidebar drawer detected and dismissed without touching desktop docked sidebar
  drawer.open = true;
  sandbox.window.__haHarmonyNotifyOverlayState();
  assert.equal(events[events.length - 1].payload.isDashboardView, false);
  assert.equal(events[events.length - 1].payload.hasFrontendOverlay, true);
  vm.runInNewContext(dismissScript, sandbox);
  assert.equal(drawer.open, false);
  assert.equal(mainEl.dispatched.length, 1);
  assert.equal(mainEl.dispatched[0].type, 'hass-toggle-menu');
  assert.equal(mainEl.dispatched[0].detail.open, false);

  // Docked desktop sidebar (type !== 'modal') is NOT treated as an overlay
  drawer.type = '';
  drawer.open = true;
  sandbox.window.__haHarmonyNotifyOverlayState();
  assert.equal(events[events.length - 1].payload.isDashboardView, true);
  assert.equal(events[events.length - 1].payload.hasFrontendOverlay, false);
});

test('AppSettingsStore migrates legacy auto-saved none to Android 3-finger defaults once, then honors explicit none', () => {
  const { AppSettingsValueCodec } = loadEtsExports(
    'entry/src/main/ets/services/AppSettingsValueCodec.ets',
    ['AppSettingsValueCodec']
  );
  const { AppSettingsStore } = loadEtsExports(
    'entry/src/main/ets/services/AppSettingsStore.ets',
    ['AppSettingsStore'],
    {
      AppSettingsKeys,
      AppSettingsScopedKeys,
      AppSettingsValueCodec,
      GestureActionPresenter,
      SensorUpdateFrequency: { NORMAL: 'normal' },
      normalizeSensorUpdateFrequency: (v) => v,
      HomeNetworkService: { settingsFromStored: () => ({ wifiSsids: [], prioritizeInternal: false }) },
      HarmonySensorService: { directSensorIdsToJson: () => '[]', directSensorIdsFromJson: () => [] },
      ServerInstanceStore: { loadRuntimeSync: () => ({ activeServerId: 'srv1' }) },
      AppStorage: { get: () => undefined, set: () => false, setOrCreate: () => {} }
    }
  );

  const map = new Map([
    ['gesture_swipe_left_three', 'none'],
    ['gesture_swipe_right_three', 'none'],
    ['gesture_swipe_up_three', 'show_sidebar'],
    ['server_srv1_gesture_swipe_down_three', 'none'],
    ['gesture_swipe_left_two', 'open_assist']
  ]);
  const pref = {
    hasSync: (k) => map.has(k),
    getSync: (k, def) => (map.has(k) ? map.get(k) : def)
  };

  // Before migration (version 0): auto-saved 'none' on 3-finger slots migrates to Android defaults; custom values preserved
  assert.equal(AppSettingsStore.needsGestureDefaultMigrationSync(pref), true);
  assert.equal(AppSettingsStore.getGlobalGestureValueSync(pref, 'srv1', AppSettingsKeys.GESTURE_SWIPE_LEFT_THREE, 'swipe_left_three', true), 'server_previous');
  assert.equal(AppSettingsStore.getGlobalGestureValueSync(pref, 'srv1', AppSettingsKeys.GESTURE_SWIPE_RIGHT_THREE, 'swipe_right_three', true), 'server_next');
  assert.equal(AppSettingsStore.getGlobalGestureValueSync(pref, 'srv1', AppSettingsKeys.GESTURE_SWIPE_UP_THREE, 'swipe_up_three', true), 'show_sidebar');
  assert.equal(AppSettingsStore.getGlobalGestureValueSync(pref, 'srv1', AppSettingsKeys.GESTURE_SWIPE_DOWN_THREE, 'swipe_down_three', true), 'quickbar_default');
  assert.equal(AppSettingsStore.getGlobalGestureValueSync(pref, 'srv1', AppSettingsKeys.GESTURE_SWIPE_LEFT_TWO, 'swipe_left_two', true), 'open_assist');

  // After migration (version 1): user explicitly choosing 'none' on a 3-finger slot is preserved
  map.set(AppSettingsKeys.GESTURE_DEFAULT_MIGRATION_VERSION, 1);
  map.set(AppSettingsKeys.GESTURE_SWIPE_DOWN_THREE, 'none');
  assert.equal(AppSettingsStore.needsGestureDefaultMigrationSync(pref), false);
  assert.equal(AppSettingsStore.getGlobalGestureValueSync(pref, 'srv1', AppSettingsKeys.GESTURE_SWIPE_DOWN_THREE, 'swipe_down_three', false), 'none');
});
