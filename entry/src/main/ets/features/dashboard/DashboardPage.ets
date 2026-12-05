import abilityAccessCtrl from '@ohos.abilityAccessCtrl';
import common from '@ohos.app.ability.common';
import web_webview from '@ohos.web.webview';
import { window } from '@kit.ArkUI';
import { UrlGuardResult } from '../../models/UrlGuardResult';
import { ExternalAppProxy } from './ExternalAppProxy';
import { DashboardWebBridge } from './DashboardWebBridge';
import { DashboardConnectionErrorDialog } from './DashboardConnectionErrorDialog';
import { DashboardGestureService } from './DashboardGestureService';
import { DashboardNoticeService } from './DashboardNoticeService';
import { DashboardRuntimeService } from './DashboardRuntimeService';
import { Localization } from '../../shared/i18n/Localization';
import { NetworkService } from '../../services/NetworkService';
import { UrlService } from '../../services/UrlService';
import { HaTheme } from '../../shared/theme/HaTheme';

@Component
export struct DashboardPage {
  @Prop @Watch('onDashboardUrlChanged')
  dashboardUrl: string = '';
  @Prop
  loadedDashboardUrl: string = '';
  @Prop @Watch('onDashboardActiveChanged')
  isActiveDashboard: boolean = false;
  @Prop @Watch('onDashboardLoadingVisibleChanged')
  dashboardLoadingVisible: boolean = false;
  @Prop
  dashboardAuthProvided: boolean = false;
  @Prop
  pageZoomLevel: string = '100';
  @Prop
  pinchToZoomEnabled: boolean = false;
  @Prop
  autoPlayVideoEnabled: boolean = false;
  @Prop
  appTheme: string = 'system';
  @Prop @Watch('onDashboardChromeChanged')
  isDarkTheme: boolean = false;
  @State private currentDashboardUrl: string = '';
  @State private dashboardTopChromeDark: boolean = false;
  @State private topSafeAreaPadding: number = 0;
  controller: web_webview.WebviewController = new web_webview.WebviewController();
  externalAppProxy: ExternalAppProxy = new ExternalAppProxy(
    () => {},
    () => {},
    () => {}
  );
  private dashboardExternalAppProxy: ExternalAppProxy = new ExternalAppProxy(
    (payload: Object | string): void => {
      this.externalAppProxy.getExternalAuth(payload);
    },
    (payload: Object | string): void => {
      this.externalAppProxy.revokeExternalAuth(payload);
    },
    (payload: Object | string): void => {
      this.handleExternalBus(payload);
    }
  );
  onBridgeReady: () => void = () => {};
  onPageReady: () => void = () => {};
  onRememberUrl: (url: string) => void = () => {};
  onLoadedUrlChange: (url: string) => void = () => {};
  onConnectionError: () => void = () => {};
  onConnectionLoadStarted: () => void = () => {};
  onMessage: (message: string) => void = () => {};
  onSwipeGesture: (direction: string, fingers: number) => void = () => {};
  onUrlGuard: (url: string) => UrlGuardResult = () => {
    return {
      intercept: false,
      rewrittenUrl: ''
    };
  };
  private controllerAttached: boolean = false;
  private initialMountedUrl: string = '';
  private resumeReloadGuardExpiresAt: number = 0;
  private dashboardWindow: window.Window | undefined = undefined;
  private avoidAreaChangeCallback: ((data: window.AvoidAreaOptions) => void) | undefined = undefined;
  private isDashboardVisible: boolean = false;
  private dashboardPageReady: boolean = false;
  private dashboardNoticeToken: number = 0;
  private dashboardNoticeStateLoaded: boolean = false;
  private dashboardNoticeAcknowledged: boolean = false;
  private maxActiveTouchCount: number = 0;
  private lastMultiFingerGestureAt: number = 0;
  private lastMultiFingerDispatchAt: number = 0;
  @State private dashboardNoticeVisible: boolean = false;
  @State private startupPageZoomLevel: string = '100';

  aboutToAppear(): void {
    this.isDashboardVisible = true;
    this.dashboardPageReady = false;
    this.startupPageZoomLevel = this.pageZoomLevel;
    this.dashboardNoticeStateLoaded = false;
    this.dashboardNoticeAcknowledged = false;
    this.dashboardNoticeVisible = false;
    this.loadDashboardNoticeState();
    try {
      this.controller.setCustomUserAgent(NetworkService.ANDROID_COMPATIBLE_USER_AGENT);
    } catch (_) {
    }
    this.currentDashboardUrl = this.dashboardUrl;
    this.initialMountedUrl = this.dashboardUrl.trim();
    this.dashboardTopChromeDark = this.isDarkTheme;
    this.attachSystemAvoidAreaListener();
    this.refreshDashboardSystemBars();
  }

  aboutToDisappear(): void {
    this.isDashboardVisible = false;
    this.cancelDashboardNotice();
    this.dashboardPageReady = false;
    if (this.dashboardWindow && this.avoidAreaChangeCallback) {
      try {
        this.dashboardWindow.off('avoidAreaChange', this.avoidAreaChangeCallback);
      } catch (_) {
      }
    }
    this.dashboardWindow = undefined;
    this.avoidAreaChangeCallback = undefined;
    this.restoreDefaultSystemBars();
  }

  private onDashboardUrlChanged(): void {
    this.loadDashboardUrlIfNeeded();
  }

  private onDashboardChromeChanged(): void {
    if (!this.isDashboardVisible) {
      return;
    }
    this.dashboardTopChromeDark = this.isDarkTheme;
    this.refreshDashboardSystemBars();
  }

  private onDashboardLoadingVisibleChanged(): void {
    if (!this.isDashboardVisible) {
      return;
    }
    this.refreshDashboardSystemBars();
    if (!this.dashboardLoadingVisible) {
      this.scheduleDashboardNotice();
      setTimeout((): void => {
        if (!this.isDashboardVisible || this.dashboardLoadingVisible || !this.controllerAttached) {
          return;
        }
        try {
          this.controller.runJavaScript(
            '(function(){if(typeof window.__haCompanionRemoveLaunchHideStyle==="function"){window.__haCompanionRemoveLaunchHideStyle();}})();'
          ).catch((): void => {});
        } catch (_) {
        }
      }, 450);
    } else {
      this.cancelDashboardNotice();
    }
  }

  private onDashboardActiveChanged(): void {
    if (!this.isDashboardVisible) {
      return;
    }
    if (!this.isActiveDashboard) {
      this.cancelDashboardNotice();
      this.restoreDefaultSystemBars();
      return;
    }
    this.scheduleDashboardNotice();
    this.runDashboardStartupScript();
    this.refreshDashboardSystemBars();
  }

  private loadDashboardNoticeState(): void {
    const context = this.getUIContext().getHostContext() as common.Context;
    DashboardNoticeService.isAcknowledged(context)
      .then((acknowledged: boolean): void => {
        this.dashboardNoticeAcknowledged = acknowledged;
        this.dashboardNoticeStateLoaded = true;
        this.scheduleDashboardNotice();
      })
      .catch((): void => {
        this.dashboardNoticeStateLoaded = true;
        this.scheduleDashboardNotice();
      });
  }

  private scheduleDashboardNotice(): void {
    if (!this.isDashboardVisible || !this.isActiveDashboard || !this.dashboardPageReady ||
      this.dashboardLoadingVisible || !this.dashboardNoticeStateLoaded ||
      this.dashboardNoticeAcknowledged || this.dashboardNoticeVisible) {
      return;
    }
    const token = this.dashboardNoticeToken + 1;
    this.dashboardNoticeToken = token;
    setTimeout((): void => {
      if (this.dashboardNoticeToken !== token || !this.isDashboardVisible ||
        !this.isActiveDashboard || !this.dashboardPageReady) {
        return;
      }
      this.dashboardNoticeVisible = true;
    }, 2000);
  }

  private cancelDashboardNotice(): void {
    this.dashboardNoticeToken += 1;
    this.dashboardNoticeVisible = false;
  }

  private closeDashboardNotice(): void {
    this.cancelDashboardNotice();
    this.dashboardNoticeAcknowledged = true;
    const context = this.getUIContext().getHostContext() as common.Context;
    DashboardNoticeService.acknowledge(context).catch((): void => {});
  }

  private shouldExpandTopSafeArea(): boolean {
    const url = this.currentDashboardUrl.trim().length > 0 ? this.currentDashboardUrl : this.dashboardUrl;
    const path = UrlService.urlPathOnly(url).toLowerCase();
    return path !== '/hacs' && !path.startsWith('/hacs/');
  }

  private topPadding(): number {
    return this.shouldExpandTopSafeArea() ? 0 : this.topSafeAreaPadding;
  }

  private loadDashboardUrlIfNeeded(): void {
    const targetUrl = this.dashboardUrl.trim();
    if (!this.controllerAttached || targetUrl.length === 0) {
      return;
    }
    let currentUrl = '';
    try {
      currentUrl = this.controller.getUrl();
      if (
        UrlService.isHttpLikeUrl(currentUrl) &&
        UrlService.endpointKey(currentUrl) === UrlService.endpointKey(targetUrl)
      ) {
        this.onLoadedUrlChange(targetUrl);
        return;
      }
    } catch (_) {
    }
    if (targetUrl === this.loadedDashboardUrl && currentUrl.trim().length > 0 && currentUrl !== 'about:blank') {
      return;
    }
    try {
      this.controller.loadUrl(targetUrl);
    } catch (_) {
    }
  }

  private rememberLoadedDashboardUrl(url: string): void {
    const targetUrl = this.dashboardUrl.trim();
    if (
      UrlService.isHttpLikeUrl(url) &&
      UrlService.isHttpLikeUrl(targetUrl) &&
      UrlService.endpointKey(url) === UrlService.endpointKey(targetUrl)
    ) {
      this.onLoadedUrlChange(targetUrl);
    }
  }

  private originOf(url: string): string {
    const schemeEnd = url.indexOf('://');
    if (schemeEnd < 0) {
      return '';
    }
    const pathStart = url.indexOf('/', schemeEnd + 3);
    return (pathStart < 0 ? url : url.substring(0, pathStart)).toLowerCase();
  }

  private shouldSuppressResumeReload(url: string, isMainFrame: boolean, method: string, userGesture: boolean): boolean {
    const backgroundTick = AppStorage.get<number>('appBackgroundTick') ?? 0;
    const guardExpiresAt = Math.max(this.resumeReloadGuardExpiresAt, backgroundTick + 30 * 60 * 1000);
    if (!isMainFrame || userGesture || method.toUpperCase() !== 'GET' || Date.now() > guardExpiresAt) {
      return false;
    }
    const loadedUrl = this.loadedDashboardUrl.trim();
    if (
      !UrlService.isHttpLikeUrl(loadedUrl) ||
      UrlService.endpointKey(url) !== UrlService.endpointKey(loadedUrl)
    ) {
      return false;
    }
    if (this.originOf(url) !== this.originOf(this.dashboardUrl)) {
      return false;
    }
    this.resumeReloadGuardExpiresAt = Date.now() + 3000;
    return true;
  }

  private webDarkMode(): WebDarkMode {
    if (this.appTheme === 'system') {
      return WebDarkMode.Auto;
    }
    if (this.isDarkTheme) {
      return WebDarkMode.On;
    }
    return WebDarkMode.Off;
  }

  private initialWebSource(): string {
    const targetUrl = this.dashboardUrl.trim();
    return targetUrl.length > 0 ? targetUrl : 'about:blank';
  }

  private handleWebError(event: OnErrorReceiveEvent): void {
    if (!event) {
      return;
    }
    let requestUrl = '';
    let isMainFrame = true;
    try {
      requestUrl = event.request.getRequestUrl();
    } catch (_) {
      requestUrl = this.dashboardUrl;
    }
    try {
      isMainFrame = event.request.isMainFrame();
    } catch (_) {
      isMainFrame = true;
    }
    if (isMainFrame && (this.dashboardUrl.trim().length > 0 || requestUrl.trim().length > 0)) {
      this.onConnectionError();
    }
  }

  private rememberDashboardUrl(url: string): void {
    if (url.trim().length > 0 && url !== this.currentDashboardUrl) {
      this.currentDashboardUrl = url;
      this.refreshDashboardSystemBars();
    }
    this.onRememberUrl(url);
  }

  private handleExternalBus(payload: Object | string): void {
    const type = DashboardWebBridge.externalBusType(payload);
    if (type === 'harmony_url_changed') {
      const url = DashboardWebBridge.externalBusStringPayload(payload, 'url');
      if (url.length > 0 && url !== this.currentDashboardUrl) {
        this.currentDashboardUrl = url;
        this.refreshDashboardSystemBars();
      }
    } else if (type === 'harmony_dashboard_chrome_changed') {
      const dark = DashboardWebBridge.externalBusBooleanPayload(payload, 'dark', this.dashboardTopChromeDark);
      if (dark !== this.dashboardTopChromeDark) {
        this.dashboardTopChromeDark = dark;
      }
      this.refreshDashboardSystemBars();
    } else if (type === 'theme-update' || type === 'onHomeAssistantSetTheme') {
      this.runDashboardStartupScript();
    }
    this.externalAppProxy.externalBus(payload);
  }

  private dashboardChromeObserverScript(): string {
    return `(function(){` +
      `if(window.__haCompanionDashboardChromeObserverInstalled){` +
      `window.__haCompanionDashboardLastChrome='';` +
      `if(typeof window.__haCompanionDashboardNotifyChrome==='function'){window.__haCompanionDashboardNotifyChrome();}` +
      `return;` +
      `}` +
      `window.__haCompanionDashboardChromeObserverInstalled=true;` +
      `window.__haCompanionDashboardLastChrome='';` +
      `function emit(type,payload){try{externalApp.externalBus(JSON.stringify({type:type,payload:payload}));}catch(e){}}` +
      `function colorDark(color){` +
      `var raw=String(color||'').trim();` +
      `var hex=raw.match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i);` +
      `var r=NaN;var g=NaN;var b=NaN;` +
      `if(hex){` +
      `var h=hex[1];` +
      `if(h.length===3){r=parseInt(h.charAt(0)+h.charAt(0),16);g=parseInt(h.charAt(1)+h.charAt(1),16);b=parseInt(h.charAt(2)+h.charAt(2),16);}` +
      `else{r=parseInt(h.substring(0,2),16);g=parseInt(h.substring(2,4),16);b=parseInt(h.substring(4,6),16);}` +
      `}else{` +
      `var m=raw.match(/rgba?\\(\\s*([0-9.]+)(?:,|\\s+)\\s*([0-9.]+)(?:,|\\s+)\\s*([0-9.]+)(?:\\s*[,/]\\s*([0-9.]+))?\\s*\\)/);` +
      `if(!m){return null;}` +
      `var a=m[4]!==undefined?parseFloat(m[4]):1;` +
      `if(!isNaN(a)&&a<=0.05){return null;}` +
      `r=parseFloat(m[1]);g=parseFloat(m[2]);b=parseFloat(m[3]);` +
      `}` +
      `if(isNaN(r)||isNaN(g)||isNaN(b)){return null;}` +
      `return (r*0.299+g*0.587+b*0.114)<140;` +
      `}` +
      `function tokenDark(name){` +
      `var root=document.documentElement;` +
      `if(!root){return null;}` +
      `var value=getComputedStyle(root).getPropertyValue(name);` +
      `return colorDark(value);` +
      `}` +
      `function chromeDark(){` +
      `var headerDark=tokenDark('--app-header-background-color');` +
      `if(headerDark!==null){return headerDark;}` +
      `var primaryDark=tokenDark('--primary-background-color');` +
      `if(primaryDark!==null){return primaryDark;}` +
      `return !!(window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches);` +
      `}` +
      `function notifyChrome(){` +
      `var dark=chromeDark();` +
      `var key=dark?'dark':'light';` +
      `if(key===window.__haCompanionDashboardLastChrome){return;}` +
      `window.__haCompanionDashboardLastChrome=key;` +
      `emit('harmony_dashboard_chrome_changed',{dark:dark});` +
      `}` +
      `window.__haCompanionDashboardNotifyChrome=notifyChrome;` +
      `notifyChrome();` +
      `})();`;
  }

  private applyTopSafeAreaPadding(topRectHeightPx: number): void {
    const topSafeAreaPadding = this.getUIContext().px2vp(topRectHeightPx);
    this.topSafeAreaPadding = Number.isFinite(topSafeAreaPadding) && topSafeAreaPadding > 0
      ? topSafeAreaPadding
      : 0;
  }

  private attachSystemAvoidAreaListener(): void {
    const appContext = this.getUIContext().getHostContext() as common.Context;
    window.getLastWindow(appContext)
      .then((mainWindow: window.Window): void => {
        if (!this.isDashboardVisible) {
          return;
        }
        this.dashboardWindow = mainWindow;
        try {
          this.applyTopSafeAreaPadding(mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height);
        } catch (_) {
          this.topSafeAreaPadding = 0;
        }
        if (this.avoidAreaChangeCallback) {
          return;
        }
        this.avoidAreaChangeCallback = (data: window.AvoidAreaOptions): void => {
          if (!this.isDashboardVisible) {
            return;
          }
          if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
            this.applyTopSafeAreaPadding(data.area.topRect.height);
          }
        };
        mainWindow.on('avoidAreaChange', this.avoidAreaChangeCallback);
      })
      .catch((): void => {
        if (!this.isDashboardVisible) {
          return;
        }
        this.topSafeAreaPadding = 0;
      });
  }

  private applyDashboardSystemBarsToWindow(mainWindow: window.Window): void {
    if (!this.isDashboardVisible || !this.isActiveDashboard) {
      return;
    }
    const useLightIcon = this.dashboardLoadingVisible
      ? this.isDarkTheme
      : (this.shouldExpandTopSafeArea() ? this.dashboardTopChromeDark : this.isDarkTheme);
    mainWindow.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      navigationBarColor: '#00000000',
      statusBarContentColor: useLightIcon ? '#F5F7F8' : '#172126',
      navigationBarContentColor: this.isDarkTheme ? '#F5F7F8' : '#172126',
      isStatusBarLightIcon: useLightIcon,
      isNavigationBarLightIcon: this.isDarkTheme
    }).catch((): void => {});
  }

  private applyDashboardSystemBars(): void {
    if (this.dashboardWindow) {
      this.applyDashboardSystemBarsToWindow(this.dashboardWindow);
      return;
    }
    const appContext = this.getUIContext().getHostContext() as common.Context;
    window.getLastWindow(appContext)
      .then((mainWindow: window.Window): void => {
        if (!this.isDashboardVisible) {
          return;
        }
        this.dashboardWindow = mainWindow;
        this.applyDashboardSystemBarsToWindow(mainWindow);
      })
      .catch((): void => {});
  }

  private refreshDashboardSystemBars(): void {
    this.applyDashboardSystemBars();
    setTimeout((): void => {
      this.applyDashboardSystemBars();
    }, 120);
  }

  private restoreDefaultSystemBars(): void {
    const appContext = this.getUIContext().getHostContext() as common.Context;
    window.getLastWindow(appContext)
      .then((mainWindow: window.Window): void => {
        const iconColor = this.isDarkTheme ? '#F5F7F8' : '#172126';
        mainWindow.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          navigationBarColor: '#00000000',
          statusBarContentColor: iconColor,
          navigationBarContentColor: iconColor,
          isStatusBarLightIcon: this.isDarkTheme,
          isNavigationBarLightIcon: this.isDarkTheme
        }).catch((): void => {});
      })
      .catch((): void => {});
  }

  private haSafeAreaPatchScript(): string {
    return `(function(){` +
      `if(window.__haCompanionSafeAreaPatchInstalled){return;}` +
      `window.__haCompanionSafeAreaPatchInstalled=true;` +
      `var css=':host{--app-safe-area-inset-left:0px!important;--app-safe-area-inset-right:0px!important;}';` +
      `function styleRoot(root,id){` +
      `if(!root){return;}` +
      `var style=root.getElementById(id);` +
      `if(!style){style=document.createElement('style');style.id=id;root.appendChild(style);}` +
      `style.id=id;` +
      `style.textContent=css;` +
      `}` +
      `function patch(){` +
      `document.documentElement.style.setProperty('--app-safe-area-inset-left','0px');` +
      `document.documentElement.style.setProperty('--app-safe-area-inset-right','0px');` +
      `if(document.body){` +
      `document.body.style.setProperty('--app-safe-area-inset-left','0px');` +
      `document.body.style.setProperty('--app-safe-area-inset-right','0px');` +
      `}` +
      `var ha=document.querySelector('home-assistant');` +
      `if(!ha||!ha.shadowRoot){return;}` +
      `styleRoot(ha.shadowRoot,'ha-companion-safe-area-root');` +
      `var main=ha.shadowRoot.querySelector('home-assistant-main');` +
      `if(main&&main.shadowRoot){styleRoot(main.shadowRoot,'ha-companion-safe-area-main');}` +
      `}` +
      `patch();` +
      `var attempts=0;` +
      `var timer=setInterval(function(){attempts++;patch();if(attempts>=40){clearInterval(timer);}},250);` +
      `new MutationObserver(patch).observe(document.documentElement,{childList:true,subtree:true});` +
      `})();`;
  }

  private dashboardViewportScaleScript(): string {
    const initialScale = (this.startupPageZoomPercent() / 100).toString();
    return `(function(){` +
      `var viewport=document.querySelector('meta[name="viewport"]');` +
      `if(!viewport){return;}` +
      `var elements=viewport.content.split(',').filter(function(item){` +
      `var value=item.trim();` +
      `return value.indexOf('initial-scale')!==0&&value.indexOf('minimum-scale')!==0&&value.indexOf('maximum-scale')!==0;` +
      `});` +
      `elements.push('initial-scale=${initialScale}');` +
      `viewport.content=elements.join(',');` +
      `})();`;
  }

  private dashboardLaunchScreenObserverScript(): string {
    return `(function(){` +
      `var STYLE_ID='ha-companion-launch-screen-hide';` +
      `var CSS='#ha-launch-screen:not(.ha-companion-allow-error){opacity:0!important;visibility:hidden!important;pointer-events:none!important;transition:none!important;}';` +
      `function ensureHideStyle(){` +
      `if(window.__haCompanionLaunchRendered){return;}` +
      `if(document.getElementById(STYLE_ID)){return;}` +
      `var parent=document.head||document.documentElement;` +
      `if(!parent){return;}` +
      `var st=document.createElement('style');` +
      `st.id=STYLE_ID;` +
      `st.textContent=CSS;` +
      `parent.appendChild(st);` +
      `}` +
      `function removeHideStyle(){` +
      `var st=document.getElementById(STYLE_ID);` +
      `if(st&&st.parentNode){st.parentNode.removeChild(st);}` +
      `}` +
      `function hasErrorUi(ls){` +
      `if(!ls){return false;}` +
      `if(ls.classList&&(ls.classList.contains('error')||ls.classList.contains('ha-companion-allow-error'))){return true;}` +
      `if(ls.querySelector('button,ha-button,mwc-button,a[href]')){return true;}` +
      `return false;` +
      `}` +
      `function emitRendered(){` +
      `if(window.__haCompanionLaunchRendered){return;}` +
      `window.__haCompanionLaunchRendered=true;` +
      `if(window.__haCompanionLaunchTimer){clearInterval(window.__haCompanionLaunchTimer);window.__haCompanionLaunchTimer=0;}` +
      `if(window.__haCompanionLaunchObserver){try{window.__haCompanionLaunchObserver.disconnect();}catch(e){}window.__haCompanionLaunchObserver=null;}` +
      `var ls=document.getElementById('ha-launch-screen');` +
      `if(ls&&!hasErrorUi(ls)){ls.style.display='none';}` +
      `var notify=function(){` +
      `try{externalApp.externalBus(JSON.stringify({type:'harmony_frontend_rendered'}));}catch(e){}` +
      `setTimeout(removeHideStyle,800);` +
      `};` +
      `if(typeof requestAnimationFrame==='function'){` +
      `requestAnimationFrame(function(){requestAnimationFrame(notify);});` +
      `}else{` +
      `setTimeout(notify,32);` +
      `}` +
      `}` +
      `function checkReady(){` +
      `if(window.__haCompanionLaunchRendered){return;}` +
      `var ls=document.getElementById('ha-launch-screen');` +
      `if(ls&&hasErrorUi(ls)){` +
      `ls.classList.add('ha-companion-allow-error');` +
      `removeHideStyle();` +
      `return;` +
      `}` +
      `var ha=document.querySelector('home-assistant');` +
      `var main=ha&&ha.shadowRoot?ha.shadowRoot.querySelector('home-assistant-main'):null;` +
      `var mainVisible=false;` +
      `if(main){` +
      `try{var r=main.getBoundingClientRect();mainVisible=r.width>0&&r.height>0;}catch(e){mainVisible=true;}` +
      `}` +
      `var lsGone=!ls||(ls.classList&&(ls.classList.contains('removing')||ls.classList.contains('fade-out')))||` +
      `ls.style.display==='none'||ls.style.opacity==='0';` +
      `if(mainVisible&&lsGone){emitRendered();}` +
      `}` +
      `window.__haCompanionRemoveLaunchHideStyle=removeHideStyle;` +
      `if(window.__haCompanionLaunchObserverInstalled){` +
      `if(!window.__haCompanionLaunchRendered){ensureHideStyle();checkReady();}` +
      `return;` +
      `}` +
      `window.__haCompanionLaunchObserverInstalled=true;` +
      `window.__haCompanionLaunchRendered=false;` +
      `ensureHideStyle();` +
      `checkReady();` +
      `try{` +
      `var obs=new MutationObserver(function(){ensureHideStyle();checkReady();});` +
      `obs.observe(document.documentElement,{childList:true,subtree:true,attributes:true,attributeFilter:['class','style']});` +
      `window.__haCompanionLaunchObserver=obs;` +
      `}catch(e){}` +
      `var attempts=0;` +
      `window.__haCompanionLaunchTimer=setInterval(function(){` +
      `attempts++;` +
      `ensureHideStyle();` +
      `checkReady();` +
      `if(attempts>=250||window.__haCompanionLaunchRendered){` +
      `clearInterval(window.__haCompanionLaunchTimer);` +
      `window.__haCompanionLaunchTimer=0;` +
      `}` +
      `},60);` +
      `})();`;
  }

  private runDashboardStartupScript(): void {
    try {
      this.controller.runJavaScript(
        this.dashboardLaunchScreenObserverScript() +
        this.dashboardChromeObserverScript() +
        this.haSafeAreaPatchScript()
      ).catch((): void => {});
    } catch (_) {
    }
  }

  private navigateDashboardView(direction: number): void {
    DashboardRuntimeService.navigateDashboardView(this.controller, direction);
  }

  private trackTouchPointers(event: TouchEvent): void {
    const count = event.touches.length;
    if (event.type === TouchType.Down) {
      if (count <= 1) {
        this.maxActiveTouchCount = 1;
      } else if (count > this.maxActiveTouchCount) {
        this.maxActiveTouchCount = count;
      }
      return;
    }
    if (event.type === TouchType.Move && count > this.maxActiveTouchCount) {
      this.maxActiveTouchCount = count;
    }
  }

  private handleMultiFingerPanEnd(event: GestureEvent, fingers: number): void {
    if (!this.isActiveDashboard) {
      return;
    }
    if (fingers === 2 && this.maxActiveTouchCount >= 3) {
      return;
    }
    if (fingers === 3 && this.maxActiveTouchCount < 3) {
      return;
    }
    const now = Date.now();
    this.lastMultiFingerGestureAt = now;
    if (now - this.lastMultiFingerDispatchAt < 300) {
      return;
    }
    const direction = DashboardGestureService.detectSwipeDirection(
      event.offsetX,
      event.offsetY,
      event.velocityX,
      event.velocityY
    );
    if (direction.length === 0) {
      return;
    }
    this.lastMultiFingerDispatchAt = now;
    this.onSwipeGesture(direction, fingers);
  }

  private startupPageZoomPercent(): number {
    const zoomLevel = Number(this.startupPageZoomLevel);
    return Number.isFinite(zoomLevel) && zoomLevel > 0 ? zoomLevel : 100;
  }

  private isAudioCaptureRequest(resources: Array<string>): boolean {
    if (resources.length === 0) {
      return false;
    }
    for (let i = 0; i < resources.length; i++) {
      if (resources[i] !== 'TYPE_AUDIO_CAPTURE') {
        return false;
      }
    }
    return true;
  }

  private handleWebPermissionRequest(request: PermissionRequest): void {
    const resources = request.getAccessibleResource();
    if (!this.isAudioCaptureRequest(resources)) {
      request.deny();
      return;
    }

    const appContext = this.getUIContext().getHostContext() as common.Context;
    abilityAccessCtrl.createAtManager()
      .requestPermissionsFromUser(appContext, ['ohos.permission.MICROPHONE'])
      .then((result): void => {
        const granted = result.authResults.length > 0 && result.authResults[0] === 0;
        if (granted) {
          request.grant(resources);
        } else {
          request.deny();
        }
      })
      .catch((): void => {
        request.deny();
      });
  }

  build() {
    Stack() {
      if (this.dashboardUrl) {
        Web({ src: this.initialWebSource(), controller: this.controller })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .databaseAccess(true)
          .mixedMode(MixedMode.All)
          .darkMode(this.webDarkMode())
          .initialScale(this.startupPageZoomPercent())
          .zoomAccess(this.pinchToZoomEnabled)
          .forceEnableZoom(this.pinchToZoomEnabled)
          .pinchSmooth(this.pinchToZoomEnabled)
          .mediaPlayGestureAccess(!this.autoPlayVideoEnabled)
          .forceDarkAccess(this.isDarkTheme)
          .runJavaScriptOnHeadEnd([{ script: this.dashboardLaunchScreenObserverScript() +
            this.dashboardViewportScaleScript() +
            this.dashboardChromeObserverScript() + this.haSafeAreaPatchScript(), scriptRules: ['*'] }])
          .overScrollMode(OverScrollMode.ALWAYS)
          .onPermissionRequest((event) => {
            if (event) {
              this.handleWebPermissionRequest(event.request);
            }
          })
          .onConsole((event) => {
            return false;
          })
          .javaScriptProxy({
            object: this.dashboardExternalAppProxy,
            name: 'externalApp',
            methodList: ['getExternalAuth', 'revokeExternalAuth', 'externalBus'],
            controller: this.controller
          })
          .onControllerAttached(() => {
            this.controllerAttached = true;
            this.onBridgeReady();
            const currentTarget = this.dashboardUrl.trim();
            if (currentTarget.length > 0 && currentTarget !== this.initialMountedUrl) {
              this.loadDashboardUrlIfNeeded();
            }
          })
          .onPageBegin((event) => {
            this.dashboardPageReady = false;
            this.cancelDashboardNotice();
            this.rememberDashboardUrl(event.url);
            this.rememberLoadedDashboardUrl(event.url);
            if (!this.dashboardAuthProvided) {
              this.onConnectionLoadStarted();
            }
          })
          .onPageEnd((event) => {
            this.dashboardPageReady = true;
            this.rememberDashboardUrl(event.url);
            this.rememberLoadedDashboardUrl(event.url);
            this.runDashboardStartupScript();
            this.refreshDashboardSystemBars();
            this.onPageReady();
            this.scheduleDashboardNotice();
          })
          .onErrorReceive((event) => {
            this.handleWebError(event);
          })
          .onLoadIntercept((event) => {
            if (!event) {
              return false;
            }

            const data = event.data;
            let currentUrl = '';
            let isMainFrame = true;
            let requestMethod = 'GET';
            let userGesture = false;
            if (typeof data === 'string') {
              currentUrl = data;
            } else {
              currentUrl = data.getRequestUrl();
              try {
                isMainFrame = data.isMainFrame();
              } catch (_) {
                isMainFrame = true;
              }
              try {
                requestMethod = data.getRequestMethod();
              } catch (_) {
                requestMethod = 'GET';
              }
              try {
                userGesture = data.isRequestGesture();
              } catch (_) {
                userGesture = false;
              }
            }

            if (isMainFrame && requestMethod === 'GET') {
              if (this.shouldSuppressResumeReload(currentUrl, isMainFrame, requestMethod, userGesture)) {
                return true;
              }
              const guard = this.onUrlGuard(currentUrl);
              if (guard.intercept) {
                if (guard.rewrittenUrl.length > 0) {
                  this.rememberDashboardUrl(currentUrl);
                  this.controller.loadUrl(guard.rewrittenUrl);
                }
                return true;
              }
              this.rememberDashboardUrl(currentUrl);
            }

            return false;
          })
          .width('100%')
          .height('100%')
          .layoutWeight(1)
          .backgroundColor(HaTheme.launchBackground(this.isDarkTheme))
      } else {
        Column()
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      if (this.dashboardNoticeVisible) {
        DashboardConnectionErrorDialog({
          noticeMode: true,
          onNoticeClose: (): void => this.closeDashboardNotice()
        })
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea(
      [SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
      this.shouldExpandTopSafeArea() ? [SafeAreaEdge.TOP] : []
    )
    .padding({ top: this.topPadding() })
    .backgroundColor(HaTheme.background(this.isDarkTheme))
    .onTouch((event: TouchEvent) => {
      this.trackTouchPointers(event);
    })
    .parallelGesture(
      GestureGroup(
        GestureMode.Parallel,
        PanGesture({ direction: PanDirection.All, fingers: 3, distance: 24 })
          .onActionStart(() => {
            this.lastMultiFingerGestureAt = Date.now();
          })
          .onActionEnd((event: GestureEvent) => {
            this.handleMultiFingerPanEnd(event, 3);
          }),
        PanGesture({ direction: PanDirection.All, fingers: 2, distance: 24 })
          .onActionStart(() => {
            this.lastMultiFingerGestureAt = Date.now();
          })
          .onActionEnd((event: GestureEvent) => {
            this.handleMultiFingerPanEnd(event, 2);
          }),
        PanGesture({ direction: PanDirection.Horizontal, fingers: 1, distance: 24 })
          .onActionEnd((event: GestureEvent) => {
            if (this.maxActiveTouchCount > 1 || Date.now() - this.lastMultiFingerGestureAt < 350) {
              return;
            }
            if (event.offsetX > 60 || event.offsetX < -60) {
              this.navigateDashboardView(event.offsetX < 0 ? 1 : -1);
            }
          })
      )
    )
  }
}
