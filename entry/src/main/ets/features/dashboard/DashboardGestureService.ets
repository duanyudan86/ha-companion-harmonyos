// Detects multi-finger swipe intent on the dashboard WebView and builds frontend gesture scripts.
// Direction semantics match Android Companion's GestureDirection and FrontendGestureManager.
import { ExternalBusService } from '../../services/ExternalBusService';
import { ServerOption } from '../settings/SettingsSectionService';

export class DashboardGestureService {
  private static readonly MIN_SWIPE_DISTANCE_VP: number = 56;
  private static readonly DELIBERATE_DRAG_DISTANCE_VP: number = 96;
  private static readonly DOMINANT_AXIS_RATIO: number = 1.35;
  private static readonly MIN_SWIPE_VELOCITY_VP: number = 75;

  static detectSwipeDirection(
    offsetX: number,
    offsetY: number,
    velocityX: number,
    velocityY: number
  ): string {
    const absX = Math.abs(offsetX);
    const absY = Math.abs(offsetY);
    if (absX >= absY) {
      if (absX < DashboardGestureService.MIN_SWIPE_DISTANCE_VP) {
        return '';
      }
      if (absX < absY * DashboardGestureService.DOMINANT_AXIS_RATIO) {
        return '';
      }
      if (Math.abs(velocityX) < DashboardGestureService.MIN_SWIPE_VELOCITY_VP &&
        absX < DashboardGestureService.DELIBERATE_DRAG_DISTANCE_VP) {
        return '';
      }
      return offsetX > 0 ? 'right' : 'left';
    }
    if (absY < DashboardGestureService.MIN_SWIPE_DISTANCE_VP) {
      return '';
    }
    if (absY < absX * DashboardGestureService.DOMINANT_AXIS_RATIO) {
      return '';
    }
    if (Math.abs(velocityY) < DashboardGestureService.MIN_SWIPE_VELOCITY_VP &&
      absY < DashboardGestureService.DELIBERATE_DRAG_DISTANCE_VP) {
      return '';
    }
    return offsetY > 0 ? 'down' : 'up';
  }

  static resolveGestureKey(direction: string, fingers: number): string {
    if (fingers === 2) {
      if (direction === 'left') {
        return 'swipe_left_two';
      }
      if (direction === 'right') {
        return 'swipe_right_two';
      }
      if (direction === 'up') {
        return 'swipe_up_two';
      }
      if (direction === 'down') {
        return 'swipe_down_two';
      }
      return '';
    }
    if (fingers === 3) {
      if (direction === 'left') {
        return 'swipe_left_three';
      }
      if (direction === 'right') {
        return 'swipe_right_three';
      }
      if (direction === 'up') {
        return 'swipe_up_three';
      }
      if (direction === 'down') {
        return 'swipe_down_three';
      }
      return '';
    }
    return '';
  }

  static buildShowSidebarScript(commandId: number): string {
    return `${ExternalBusService.buildCommandScript(commandId, 'sidebar/show')}${DashboardGestureService.buildOverlaySyncFollowUpScript()}`;
  }

  static buildQuickbarScript(action: string, isHaAtLeast2026_2: boolean): string {
    if (action === 'quickbar_default') {
      if (isHaAtLeast2026_2) {
        return DashboardGestureService.buildDispatchKeyDownScript('k', 'KeyK', 75, true);
      }
      return DashboardGestureService.buildDispatchKeyDownScript('e', 'KeyE', 69, false);
    }
    if (action === 'quickbar_entities') {
      return DashboardGestureService.buildDispatchKeyDownScript('e', 'KeyE', 69, false);
    }
    if (action === 'quickbar_devices') {
      return DashboardGestureService.buildDispatchKeyDownScript('d', 'KeyD', 68, false);
    }
    if (action === 'quickbar_commands') {
      return DashboardGestureService.buildDispatchKeyDownScript('c', 'KeyC', 67, false);
    }
    return '';
  }

  static nextServerId(servers: ServerOption[], currentServerId: string, offset: number): string {
    if (servers.length < 2) {
      return '';
    }
    let currentIndex = -1;
    if (currentServerId.length > 0) {
      currentIndex = servers.findIndex((server: ServerOption): boolean => server.id === currentServerId);
    }
    if (currentIndex < 0) {
      currentIndex = servers.findIndex((server: ServerOption): boolean => server.active);
    }
    if (currentIndex < 0) {
      return '';
    }
    const nextIndex = ((currentIndex + offset) % servers.length + servers.length) % servers.length;
    return servers[nextIndex].id;
  }

  private static buildDispatchKeyDownScript(
    key: string,
    code: string,
    keyCode: number,
    ctrlKey: boolean
  ): string {
    return `(function(){` +
      `var event=new KeyboardEvent('keydown',{` +
      `key:'${key}',` +
      `code:'${code}',` +
      `keyCode:${keyCode},` +
      `which:${keyCode},` +
      `ctrlKey:${ctrlKey ? 'true' : 'false'},` +
      `bubbles:true,` +
      `cancelable:true` +
      `});` +
      `(document.body||document.documentElement||document).dispatchEvent(event);` +
      `})();${DashboardGestureService.buildOverlaySyncFollowUpScript()}`;
  }

  private static buildOverlaySyncFollowUpScript(): string {
    return `(function(){` +
      `function sync(){if(typeof window.__haHarmonyNotifyOverlayState==='function'){window.__haHarmonyNotifyOverlayState();}}` +
      `setTimeout(sync,60);setTimeout(sync,240);` +
      `})();`;
  }
}
