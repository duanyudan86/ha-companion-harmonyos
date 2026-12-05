// Runtime actions for the embedded Home Assistant dashboard WebView.
// Navigation, reload, external auth, and dashboard lifecycle behavior should flow through this layer.
import web_webview from '@ohos.web.webview';
import { AppRoute } from '../../app/AppRoute';
import { AppNavigator } from '../../app/AppNavigator';
import { UrlService } from '../../services/UrlService';
import { DashboardWebControllerTools } from './DashboardWebControllerTools';

export interface DashboardRuntimeState {
  showLoginWeb: boolean;
  authUrl: string;
  dashboardUrl: string;
  dashboardCurrentUrl: string;
  dashboardClearHistoryPending: boolean;
  dashboardAuthProvided: boolean;
  pageZoomLevel: string;
  alwaysShowFirstViewOnAppStartEnabled: boolean;
  haBaseUrl: string;
  addingServerFromSettings: boolean;
  onboardingBackTarget: number;
  dashboardBridgeReady: boolean;
  step: AppRoute;
  message: string;
}

export interface DashboardRuntimeCallbacks {
  applyActiveTheme: () => void;
  applyWindowPreferences: () => void;
}

export class DashboardRuntimeService {
  private static readonly FRONTEND_DIALOG_SELECTOR: string =
    'ha-dialog,ha-wa-dialog,ha-adaptive-dialog,ha-bottom-sheet,mwc-dialog,wa-dialog,dialog';
  private static readonly IGNORED_OVERLAY_TAG_CHECK: string =
    `tag==='home-assistant-main'||tag==='notification-manager'||tag==='style'||tag==='link'||tag==='ha-snowflakes'`;

  static openDashboard(state: DashboardRuntimeState, callbacks: DashboardRuntimeCallbacks): void {
    const baseUrl = UrlService.normalizeBaseUrl(state.haBaseUrl);
    state.dashboardUrl = UrlService.buildDashboardUrl(baseUrl);
    state.dashboardCurrentUrl = state.dashboardUrl;
    state.dashboardClearHistoryPending = true;
    state.addingServerFromSettings = false;
    state.onboardingBackTarget = AppRoute.WELCOME;
    state.step = AppRoute.DASHBOARD;
    state.authUrl = '';
    state.showLoginWeb = false;
    state.dashboardBridgeReady = false;
    state.dashboardAuthProvided = false;
    callbacks.applyActiveTheme();
    callbacks.applyWindowPreferences();
    state.message = '';
  }

  static isWebControllerMounted(state: DashboardRuntimeState): boolean {
    if (state.showLoginWeb && state.authUrl.trim().length > 0) {
      return true;
    }
    return DashboardRuntimeService.isDashboardWebMounted(state);
  }

  static isDashboardWebMounted(state: DashboardRuntimeState): boolean {
    if (state.dashboardUrl.trim().length === 0) {
      return false;
    }
    return state.step === AppRoute.DASHBOARD || AppNavigator.isNativeOverlay(state.step);
  }

  static runScript(
    controller: web_webview.WebviewController,
    script: string,
    onResolve?: (raw: Object | string | number | ArrayBuffer) => void
  ): void {
    DashboardWebControllerTools.runScript(controller, script, onResolve);
  }

  static refresh(controller: web_webview.WebviewController): void {
    DashboardWebControllerTools.refresh(controller);
  }

  static loadUrl(controller: web_webview.WebviewController, url: string): void {
    DashboardWebControllerTools.loadUrl(controller, url);
  }

  static navigateDashboardView(controller: web_webview.WebviewController, direction: number): void {
    const step = direction < 0 ? -1 : 1;
    DashboardRuntimeService.runScript(controller, `(function(){` +
      `var ha=document.querySelector('home-assistant');` +
      `if(!ha){return;}` +
      `var hass=ha&&ha.hass;` +
      `var panelUrl=hass&&hass.panelUrl||'';` +
      `var panelInfo=panelUrl&&hass.panels?hass.panels[panelUrl]:null;` +
      `var panelName=panelInfo&&panelInfo.component_name==='home'?'ha-panel-home':'ha-panel-lovelace';` +
      `var main=ha&&ha.shadowRoot?ha.shadowRoot.querySelector('home-assistant-main'):null;` +
      `var resolver=main&&main.shadowRoot?main.shadowRoot.querySelector('partial-panel-resolver'):null;` +
      `var panel=resolver?resolver.querySelector(panelName):null;` +
      `var root=panel&&panel.shadowRoot?panel.shadowRoot.querySelector('hui-root'):null;` +
      `var tabGroup=root&&root.shadowRoot?root.shadowRoot.querySelector('ha-tab-group'):null;` +
      `if(!tabGroup){return;}` +
      `var tabs=Array.prototype.slice.call(tabGroup.querySelectorAll('ha-tab-group-tab')).filter(function(tab){` +
      `return !tab.disabled&&!tab.hasAttribute('disabled')&&!tab.classList.contains('hide-tab');` +
      `});` +
      `var active=tabs.findIndex(function(tab){return tab.active===true||tab.hasAttribute('active');});` +
      `var target=active+(${step});` +
      `if(active<0||target<0||target>=tabs.length){return;}` +
      `tabs[target].click();` +
      `})();`);
  }

  static refreshDashboardTheme(controller: web_webview.WebviewController, state: DashboardRuntimeState): void {
    if (!DashboardRuntimeService.isDashboardWebMounted(state)) {
      return;
    }
    DashboardRuntimeService.refresh(controller);
  }

  static installFrontendUrlObserver(controller: web_webview.WebviewController, state: DashboardRuntimeState): void {
    if (!DashboardRuntimeService.isDashboardWebMounted(state)) {
      return;
    }
    DashboardRuntimeService.runScript(controller, DashboardRuntimeService.frontendUrlObserverScript());
  }

  private static frontendUrlObserverScript(): string {
    return `(function(){` +
      `if(window.__haHarmonyUrlObserverInstalled){` +
      `if(typeof window.__haHarmonyNotifyOverlayState==='function'){window.__haHarmonyNotifyOverlayState();}` +
      `return;` +
      `}` +
      `window.__haHarmonyUrlObserverInstalled=true;` +
      `window.__haHarmonyLastStateKey='';` +
      `function hasHistoryDialog(){` +
      `try{var st=history.state;return !!(st&&(st.dialog||st.open));}catch(e){return false;}` +
      `}` +
      `function isDialogElementOpen(el){` +
      `if(!el){return false;}` +
      `if(el.open===true||el.hasAttribute('open')||el._open===true||el._opened===true){return true;}` +
      `if(el.shadowRoot){` +
      `var inner=el.shadowRoot.querySelectorAll('${DashboardRuntimeService.FRONTEND_DIALOG_SELECTOR}');` +
      `for(var j=0;j<inner.length;j++){` +
      `if(inner[j].open===true||inner[j].hasAttribute('open')){return true;}` +
      `}` +
      `}` +
      `return false;` +
      `}` +
      `function hasFrontendOverlay(){` +
      `try{` +
      `var ha=document.querySelector('home-assistant');` +
      `var main=ha&&ha.shadowRoot?ha.shadowRoot.querySelector('home-assistant-main'):null;` +
      `var drawer=main&&main.shadowRoot?main.shadowRoot.querySelector('ha-drawer'):null;` +
      `if(drawer&&drawer.type==='modal'&&(drawer.open===true||drawer.hasAttribute('open'))){return true;}` +
      `if(ha&&ha.shadowRoot){` +
      `var children=ha.shadowRoot.children;` +
      `for(var i=0;i<children.length;i++){` +
      `var el=children[i];` +
      `var tag=String(el.tagName||'').toLowerCase();` +
      `if(${DashboardRuntimeService.IGNORED_OVERLAY_TAG_CHECK}){continue;}` +
      `if(isDialogElementOpen(el)){return true;}` +
      `}` +
      `}` +
      `if(document.body&&document.body.querySelector('dialog[open]')){return true;}` +
      `return false;` +
      `}catch(e){return false;}` +
      `}` +
      `function isDashboardView(historyDialog,frontendOverlay){` +
      `try{` +
      `if(historyDialog||frontendOverlay){return false;}` +
      `var ha=document.querySelector('home-assistant');` +
      `var hass=ha&&ha.hass;` +
      `var panelUrl=hass&&hass.panelUrl||'';` +
      `var panel=panelUrl&&hass.panels?hass.panels[panelUrl]:null;` +
      `if(!panel||(panel.component_name!=='lovelace'&&panel.component_name!=='home')){return false;}` +
      `var path=String(location.pathname||'');` +
      `while(path.indexOf('/')===0){path=path.substring(1);}` +
      `while(path.length>0&&path.charAt(path.length-1)==='/'){path=path.substring(0,path.length-1);}` +
      `var segmentCount=path.length===0?0:path.split('/').length;` +
      `return segmentCount<=2;` +
      `}catch(e){return false;}` +
      `}` +
      `function scheduleNotify(){setTimeout(notify,0);setTimeout(notify,80);}` +
      `function ensureDomObservers(){` +
      `try{` +
      `var ha=document.querySelector('home-assistant');` +
      `if(ha&&!ha.__haHarmonyEventObserved){` +
      `ha.__haHarmonyEventObserved=true;` +
      `ha.addEventListener('show-dialog',scheduleNotify,true);` +
      `ha.addEventListener('dialog-closed',scheduleNotify,true);` +
      `ha.addEventListener('closed',scheduleNotify,true);` +
      `ha.addEventListener('opened-changed',scheduleNotify,true);` +
      `ha.addEventListener('hass-toggle-menu',scheduleNotify,true);` +
      `ha.addEventListener('hass-drawer-closed',scheduleNotify,true);` +
      `}` +
      `if(ha&&ha.shadowRoot&&!ha.shadowRoot.__haHarmonyMutObserved){` +
      `ha.shadowRoot.__haHarmonyMutObserved=true;` +
      `new MutationObserver(scheduleNotify).observe(ha.shadowRoot,{childList:true,subtree:true,attributes:true,attributeFilter:['open']});` +
      `}` +
      `var main=ha&&ha.shadowRoot?ha.shadowRoot.querySelector('home-assistant-main'):null;` +
      `var drawer=main&&main.shadowRoot?main.shadowRoot.querySelector('ha-drawer'):null;` +
      `if(drawer&&!drawer.__haHarmonyDrawerObserved){` +
      `drawer.__haHarmonyDrawerObserved=true;` +
      `new MutationObserver(scheduleNotify).observe(drawer,{attributes:true,attributeFilter:['open','type']});` +
      `}` +
      `}catch(e){}` +
      `}` +
      `function notify(){` +
      `ensureDomObservers();` +
      `var url=String(location.href||'');` +
      `var historyDialog=hasHistoryDialog();` +
      `var frontendOverlay=hasFrontendOverlay();` +
      `var dashboardView=isDashboardView(historyDialog,frontendOverlay);` +
      `var stateKey=url+'|'+(dashboardView?'1':'0')+'|'+(historyDialog?'1':'0')+'|'+(frontendOverlay?'1':'0');` +
      `if(!url||stateKey===window.__haHarmonyLastStateKey){return;}` +
      `window.__haHarmonyLastStateKey=stateKey;` +
      `try{externalApp.externalBus(JSON.stringify({type:'harmony_url_changed',payload:{url:url,isDashboardView:dashboardView,hasHistoryDialog:historyDialog,hasFrontendOverlay:frontendOverlay}}));}catch(e){}` +
      `}` +
      `window.__haHarmonyNotifyOverlayState=notify;` +
      `function wrap(name){` +
      `var original=history[name];` +
      `if(typeof original!=='function'||original.__haHarmonyWrapped){return;}` +
      `history[name]=function(){var result=original.apply(this,arguments);scheduleNotify();return result;};` +
      `history[name].__haHarmonyWrapped=true;` +
      `}` +
      `wrap('pushState');wrap('replaceState');` +
      `window.addEventListener('popstate',scheduleNotify,true);` +
      `window.addEventListener('hashchange',scheduleNotify,true);` +
      `setInterval(notify,300);` +
      `notify();` +
      `})();`;
  }

  static dismissFrontendOverlayScript(): string {
    return `(function(){` +
      `try{` +
      `var st=history.state;` +
      `if(st&&(st.dialog||st.open)){` +
      `history.back();` +
      `setTimeout(function(){if(typeof window.__haHarmonyNotifyOverlayState==='function'){window.__haHarmonyNotifyOverlayState();}},80);` +
      `return;` +
      `}` +
      `var ha=document.querySelector('home-assistant');` +
      `if(ha&&ha.shadowRoot){` +
      `var children=ha.shadowRoot.children;` +
      `for(var i=children.length-1;i>=0;i--){` +
      `var el=children[i];` +
      `var tag=String(el.tagName||'').toLowerCase();` +
      `if(${DashboardRuntimeService.IGNORED_OVERLAY_TAG_CHECK}){continue;}` +
      `var openInner=null;` +
      `if(el.shadowRoot){` +
      `var inner=el.shadowRoot.querySelectorAll('${DashboardRuntimeService.FRONTEND_DIALOG_SELECTOR}');` +
      `for(var j=inner.length-1;j>=0;j--){` +
      `if(inner[j].open===true||inner[j].hasAttribute('open')){openInner=inner[j];break;}` +
      `}` +
      `}` +
      `if(openInner||el.open===true||el.hasAttribute('open')||el._open===true||el._opened===true){` +
      `if(typeof el.closeDialog==='function'){el.closeDialog();}` +
      `else if(openInner&&typeof openInner.closeDialog==='function'){openInner.closeDialog();}` +
      `else if(openInner&&typeof openInner.close==='function'){openInner.close();}` +
      `else if(openInner){openInner.open=false;}` +
      `else if(typeof el.close==='function'){el.close();}` +
      `else{el.open=false;}` +
      `var esc=new KeyboardEvent('keydown',{key:'Escape',code:'Escape',keyCode:27,which:27,bubbles:true,cancelable:true});` +
      `(document.activeElement||el||document).dispatchEvent(esc);` +
      `setTimeout(function(){if(typeof window.__haHarmonyNotifyOverlayState==='function'){window.__haHarmonyNotifyOverlayState();}},80);` +
      `return;` +
      `}` +
      `}` +
      `}` +
      `var main=ha&&ha.shadowRoot?ha.shadowRoot.querySelector('home-assistant-main'):null;` +
      `var drawer=main&&main.shadowRoot?main.shadowRoot.querySelector('ha-drawer'):null;` +
      `if(drawer&&drawer.type==='modal'&&(drawer.open===true||drawer.hasAttribute('open'))){` +
      `main.dispatchEvent(new CustomEvent('hass-toggle-menu',{detail:{open:false},bubbles:true,composed:true}));` +
      `drawer.open=false;` +
      `setTimeout(function(){if(typeof window.__haHarmonyNotifyOverlayState==='function'){window.__haHarmonyNotifyOverlayState();}},80);` +
      `return;` +
      `}` +
      `var nativeDialog=document.body?document.body.querySelector('dialog[open]'):null;` +
      `if(nativeDialog&&typeof nativeDialog.close==='function'){nativeDialog.close();}` +
      `setTimeout(function(){if(typeof window.__haHarmonyNotifyOverlayState==='function'){window.__haHarmonyNotifyOverlayState();}},80);` +
      `}catch(e){}` +
      `})();`;
  }

  static shouldKeepCurrentDashboardPage(currentUrl: string): boolean {
    const path = UrlService.urlPathOnly(currentUrl);
    if (path.startsWith('/config/') && !path.startsWith('/config/dashboard')) {
      return true;
    }
    return path.startsWith('/hassio');
  }

  static maybeResetDashboardToFirstView(
    controller: web_webview.WebviewController,
    state: DashboardRuntimeState
  ): void {
    if (!state.alwaysShowFirstViewOnAppStartEnabled || state.haBaseUrl.trim().length === 0) {
      return;
    }
    if (DashboardRuntimeService.shouldKeepCurrentDashboardPage(state.dashboardCurrentUrl)) {
      return;
    }
    const url = UrlService.buildDashboardUrl(UrlService.normalizeBaseUrl(state.haBaseUrl));
    state.dashboardUrl = url;
    state.dashboardCurrentUrl = url;
    state.dashboardClearHistoryPending = true;
    DashboardRuntimeService.loadUrl(controller, url);
  }
}
