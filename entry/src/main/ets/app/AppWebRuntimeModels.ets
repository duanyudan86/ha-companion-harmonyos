import { UrlGuardResult } from '../models/UrlGuardResult';
import { ServerOption } from '../features/settings/SettingsSectionService';

export interface AppWebRuntimeSnapshot {
  route: number;
  baseUrl: string;
  showLoginWeb: boolean;
  authUrl: string;
  loading: boolean;
  dashboardUrl: string;
  dashboardLoadedUrl: string;
  dashboardInsecureBlocked: boolean;
  dashboardMissingHomeSetup: boolean;
  dashboardBlockedReason: string;
  dashboardConnectionErrorVisible: boolean;
  dashboardLoadingVisible: boolean;
  dashboardAuthProvided: boolean;
  serverSwitcherVisible: boolean;
  serverOptions: ServerOption[];
  pageZoomLevel: string;
  pinchToZoomEnabled: boolean;
  autoPlayVideoEnabled: boolean;
  appTheme: string;
  dark: boolean;
}

export interface AppWebRuntimeActions {
  onLoadingChange: (loading: boolean) => void;
  onUrlGuard: (url: string) => UrlGuardResult;
  onLoadUrl: (url: string) => void;
  onAuthRedirect: (url: string) => void;
  onSwipeBack: () => void;
  onDashboardBridgeReady: () => void;
  onDashboardPageReady: () => void;
  onRememberDashboardUrl: (url: string) => void;
  onDashboardLoadedUrlChange: (url: string) => void;
  onDashboardConnectionError: () => void;
  onDashboardConnectionLoadStarted: () => void;
  onWaitDashboardConnection: () => void;
  onRetryDashboardConnection: () => void;
  onRetryDashboardSecurity: () => void;
  onOpenDashboardSecuritySettings: () => void;
  onChangeDashboardSecurityLevel: () => void;
  onConfigureDashboardHomeNetwork: () => void;
  onDashboardGesture: (direction: string, fingers: number) => void;
  onSelectServerFromSwitcher: (serverId: string) => void;
  onCloseServerSwitcher: () => void;
  onMessage: (message: string) => void;
}
