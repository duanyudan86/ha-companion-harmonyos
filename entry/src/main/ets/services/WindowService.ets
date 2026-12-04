import common from '@ohos.app.ability.common';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export interface WindowPreferenceOptions {
  context: common.Context;
  screenOrientation: string;
  keepScreenOnEnabled: boolean;
  dark: boolean;
}

export class WindowService {
  static preferredOrientation(screenOrientation: string): window.Orientation {
    if (screenOrientation === 'portrait') {
      return window.Orientation.PORTRAIT;
    }
    if (screenOrientation === 'landscape') {
      return window.Orientation.LANDSCAPE;
    }
    return window.Orientation.UNSPECIFIED;
  }

  static requestedColorMode(appTheme: string): ConfigurationConstant.ColorMode {
    if (appTheme === 'dark') {
      return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    if (appTheme === 'light') {
      return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  }

  static setApplicationColorMode(context: common.Context, appTheme: string): void {
    try {
      context.getApplicationContext().setColorMode(WindowService.requestedColorMode(appTheme));
    } catch (_) {
    }
  }

  static applyPreferences(options: WindowPreferenceOptions): void {
    window.getLastWindow(options.context)
      .then((mainWindow: window.Window): void => {
        mainWindow.setPreferredOrientation(WindowService.preferredOrientation(options.screenOrientation))
          .catch((): void => {});
        mainWindow.setWindowKeepScreenOn(options.keepScreenOnEnabled).catch((): void => {});
        const iconColor = options.dark ? '#F5F7F8' : '#172126';
        mainWindow.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          navigationBarColor: '#00000000',
          statusBarContentColor: iconColor,
          navigationBarContentColor: iconColor,
          isStatusBarLightIcon: options.dark,
          isNavigationBarLightIcon: options.dark
        }).catch((): void => {});
      })
      .catch((): void => {});
  }
}
