import common from '@ohos.app.ability.common';
import { curves, window } from '@kit.ArkUI';
import { Localization } from '../i18n/Localization';
import { HaTheme } from '../theme/HaTheme';

// Matches Android's LoadingScreen.kt geometry, timing, and branding while
// reusing the exact startWindow PNG asset & pixel size for seamless handoff.
const DEFAULT_ICON_SIZE_VP = 112;
const MIN_ICON_SIZE_VP = 48;
const MAX_INTRINSIC_ICON_SIZE_VP = 240;
const LOGO_VIEWPORT = 120;
const LOGO_DOT_RADIUS = 10.25;
// Vertical centering offset applied when rasterizing ha_start_window_icon.png
// so the house bounding box is centered at (60, 60) inside the 120x120 canvas.
const LOGO_CENTER_OFFSET_Y = -1.43875;
const LOGO_DOT_COLOR = '#F2F4F9';

const DOT0_CENTER_X = 30;
const DOT0_CENTER_Y = 89.88 + LOGO_CENTER_OFFSET_Y;
const DOT1_CENTER_X = 90;
const DOT1_CENTER_Y = 72.88 + LOGO_CENTER_OFFSET_Y;
const DOT2_CENTER_X = 60;
const DOT2_CENTER_Y = 41.89 + LOGO_CENTER_OFFSET_Y;

const CONTENT_FADE_IN_MS = 350;
const OVERLAY_FADE_OUT_MS = 350;
const PULSE_GROW_MS = 200;
const PULSE_SHRINK_MS = 300;
const PULSE_REST_MS = 800;
const PULSE_STAGGER_MS = 200;
const PULSE_MAX_SCALE = 1.3;

const OHF_LOGO_MAX_HEIGHT_VP = 24;
const OHF_LOGO_RATIO = 2960 / 290;
const OHF_LOCKUP_COLOR_LIGHT = '#09202E';
const OHF_LOCKUP_COLOR_DARK = '#F2F4F9';
const MIN_ICON_SPACING_VP = 24;
const BRAND_HORIZONTAL_PADDING_VP = 16;
const BRAND_TEXT_SPACING_VP = 4;
const BRAND_BOTTOM_SPACE_VP = 40;

@Component
export struct LoadingView {
  @Prop @Watch('onVisibleChanged')
  visible: boolean = true;
  @Prop
  dark: boolean = false;
  @Prop
  showBrand: boolean = true;

  @State private mounted: boolean = false;
  @State private overlayOpacity: number = 1;
  @State private brandOpacity: number = 0;
  @State private iconOffsetY: number = 0;
  @State private dotScale0: number = 1;
  @State private dotScale1: number = 1;
  @State private dotScale2: number = 1;
  @State private containerWidth: number = 360;
  @State private containerHeight: number = 780;
  @State private brandBlockHeight: number = 0;
  @State private bottomSafeAreaPadding: number = 0;
  @State private intrinsicIconSizeVp: number = DEFAULT_ICON_SIZE_VP;

  private transitionToken: number = 0;
  private pulseStarted: boolean = false;
  private isAlive: boolean = false;
  private hostWindow: window.Window | undefined = undefined;
  private avoidAreaChangeCallback: ((data: window.AvoidAreaOptions) => void) | undefined = undefined;

  aboutToAppear(): void {
    this.isAlive = true;
    this.intrinsicIconSizeVp = this.resolveStartWindowIconSizeVp();
    this.attachBottomAvoidAreaListener();
    if (this.visible) {
      this.mounted = true;
      this.overlayOpacity = 1;
      this.brandOpacity = 0;
      this.iconOffsetY = 0;
      this.dotScale0 = 1;
      this.dotScale1 = 1;
      this.dotScale2 = 1;
      this.pulseStarted = false;
    } else {
      this.mounted = false;
      this.overlayOpacity = 0;
    }
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.transitionToken += 1;
    if (this.hostWindow && this.avoidAreaChangeCallback) {
      try {
        this.hostWindow.off('avoidAreaChange', this.avoidAreaChangeCallback);
      } catch (_) {
      }
    }
    this.hostWindow = undefined;
    this.avoidAreaChangeCallback = undefined;
  }

  private onVisibleChanged(): void {
    this.transitionToken += 1;
    const token = this.transitionToken;
    if (this.visible) {
      if (!this.mounted) {
        this.brandOpacity = 0;
        this.iconOffsetY = 0;
        this.dotScale0 = 1;
        this.dotScale1 = 1;
        this.dotScale2 = 1;
        this.pulseStarted = false;
        this.overlayOpacity = 1;
        this.mounted = true;
      } else {
        try {
          this.getUIContext().animateTo({ duration: 0 }, (): void => {
            this.overlayOpacity = 1;
          });
        } catch (_) {
          this.overlayOpacity = 1;
        }
        if (this.brandOpacity < 1) {
          this.startBrandFadeIn(token);
        }
        this.startDotPulsesIfNeeded();
      }
      return;
    }

    if (!this.mounted) {
      return;
    }

    try {
      this.getUIContext().animateTo(
        { duration: OVERLAY_FADE_OUT_MS, curve: Curve.EaseOut },
        (): void => {
          this.overlayOpacity = 0;
        }
      );
    } catch (_) {
      this.overlayOpacity = 0;
    }

    setTimeout((): void => {
      if (!this.isAlive || this.transitionToken !== token || this.visible) {
        return;
      }
      this.mounted = false;
      this.pulseStarted = false;
      this.dotScale0 = 1;
      this.dotScale1 = 1;
      this.dotScale2 = 1;
    }, OVERLAY_FADE_OUT_MS + 20);
  }

  private attachBottomAvoidAreaListener(): void {
    try {
      const appContext = this.getUIContext().getHostContext() as common.Context;
      window.getLastWindow(appContext)
        .then((mainWindow: window.Window): void => {
          if (!this.isAlive) {
            return;
          }
          this.hostWindow = mainWindow;
          this.refreshBottomAvoidArea(mainWindow);
          if (this.avoidAreaChangeCallback) {
            return;
          }
          this.avoidAreaChangeCallback = (data: window.AvoidAreaOptions): void => {
            if (!this.isAlive) {
              return;
            }
            if (
              data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR ||
              data.type === window.AvoidAreaType.TYPE_SYSTEM
            ) {
              this.refreshBottomAvoidArea(mainWindow);
            }
          };
          mainWindow.on('avoidAreaChange', this.avoidAreaChangeCallback);
        })
        .catch((): void => {});
    } catch (_) {
    }
  }

  private refreshBottomAvoidArea(mainWindow: window.Window): void {
    let navBottomPx = 0;
    let sysBottomPx = 0;
    try {
      navBottomPx = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height;
    } catch (_) {
      navBottomPx = 0;
    }
    try {
      sysBottomPx = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).bottomRect.height;
    } catch (_) {
      sysBottomPx = 0;
    }
    const maxPx = Math.max(navBottomPx, sysBottomPx);
    try {
      const bottomVp = this.getUIContext().px2vp(maxPx);
      this.bottomSafeAreaPadding = Number.isFinite(bottomVp) && bottomVp > 0 ? bottomVp : 0;
    } catch (_) {
      this.bottomSafeAreaPadding = 0;
    }
    this.updateIconOffsetAnimated();
  }

  private startMountedAnimations(): void {
    const token = this.transitionToken;
    this.startBrandFadeIn(token);
    this.startDotPulsesIfNeeded();
    this.updateIconOffsetAnimated();
  }

  private startBrandFadeIn(token: number): void {
    if (!this.showBrand) {
      return;
    }
    setTimeout((): void => {
      if (!this.isAlive || this.transitionToken !== token || !this.visible) {
        return;
      }
      try {
        this.getUIContext().animateTo(
          { duration: CONTENT_FADE_IN_MS, curve: Curve.EaseOut },
          (): void => {
            this.brandOpacity = 1;
          }
        );
      } catch (_) {
        this.brandOpacity = 1;
      }
    }, 0);
  }

  private startDotPulsesIfNeeded(): void {
    if (this.pulseStarted) {
      return;
    }
    this.pulseStarted = true;
    try {
      const uiContext = this.getUIContext();
      const pulseCurve = curves.cubicBezierCurve(0.39, 0.575, 0.565, 1.0);
      uiContext.keyframeAnimateTo(
        { delay: 0, iterations: -1 },
        [
          {
            duration: PULSE_GROW_MS,
            curve: pulseCurve,
            event: (): void => {
              this.dotScale0 = PULSE_MAX_SCALE;
            }
          },
          {
            duration: PULSE_SHRINK_MS,
            curve: pulseCurve,
            event: (): void => {
              this.dotScale0 = 1;
            }
          },
          {
            duration: PULSE_REST_MS,
            curve: Curve.Linear,
            event: (): void => {
              this.dotScale0 = 1;
            }
          }
        ]
      );
      uiContext.keyframeAnimateTo(
        { delay: PULSE_STAGGER_MS, iterations: -1 },
        [
          {
            duration: PULSE_GROW_MS,
            curve: pulseCurve,
            event: (): void => {
              this.dotScale1 = PULSE_MAX_SCALE;
            }
          },
          {
            duration: PULSE_SHRINK_MS,
            curve: pulseCurve,
            event: (): void => {
              this.dotScale1 = 1;
            }
          },
          {
            duration: PULSE_REST_MS,
            curve: Curve.Linear,
            event: (): void => {
              this.dotScale1 = 1;
            }
          }
        ]
      );
      uiContext.keyframeAnimateTo(
        { delay: PULSE_STAGGER_MS * 2, iterations: -1 },
        [
          {
            duration: PULSE_GROW_MS,
            curve: pulseCurve,
            event: (): void => {
              this.dotScale2 = PULSE_MAX_SCALE;
            }
          },
          {
            duration: PULSE_SHRINK_MS,
            curve: pulseCurve,
            event: (): void => {
              this.dotScale2 = 1;
            }
          },
          {
            duration: PULSE_REST_MS,
            curve: Curve.Linear,
            event: (): void => {
              this.dotScale2 = 1;
            }
          }
        ]
      );
    } catch (_) {
    }
  }

  private resolveStartWindowIconSizeVp(): number {
    try {
      const hostContext = this.getUIContext().getHostContext() as common.Context;
      const raw: Uint8Array = hostContext.resourceManager.getMediaContentSync($r('app.media.ha_start_window_icon').id);
      if (raw.byteLength >= 24 &&
        raw[0] === 0x89 && raw[1] === 0x50 && raw[2] === 0x4E && raw[3] === 0x47) {
        const widthPx = ((raw[16] << 24) | (raw[17] << 16) | (raw[18] << 8) | raw[19]) >>> 0;
        if (widthPx > 0) {
          const widthVp = this.getUIContext().px2vp(widthPx);
          if (Number.isFinite(widthVp) && widthVp >= MIN_ICON_SIZE_VP && widthVp <= MAX_INTRINSIC_ICON_SIZE_VP) {
            return widthVp;
          }
        }
      }
    } catch (_) {
    }
    return DEFAULT_ICON_SIZE_VP;
  }

  private effectiveIconSizeVp(): number {
    const minSide = Math.min(this.containerWidth, this.containerHeight);
    if (minSide > 0) {
      const maxFitting = Math.max(MIN_ICON_SIZE_VP, minSide * 0.6);
      return Math.min(this.intrinsicIconSizeVp, maxFitting);
    }
    return this.intrinsicIconSizeVp;
  }

  private iconScale(): number {
    return this.effectiveIconSizeVp() / LOGO_VIEWPORT;
  }

  private dotDiameterVp(): number {
    return LOGO_DOT_RADIUS * 2 * this.iconScale();
  }

  private dotOffsetVp(centerCoord: number): number {
    return (centerCoord - LOGO_DOT_RADIUS) * this.iconScale();
  }

  private brandBottomPadding(): number {
    return this.bottomSafeAreaPadding + BRAND_BOTTOM_SPACE_VP;
  }

  private ohfLogoHeight(): number {
    const availableWidth = Math.max(0, this.containerWidth - BRAND_HORIZONTAL_PADDING_VP * 2);
    const maxFittingHeight = availableWidth / OHF_LOGO_RATIO;
    return Math.max(0, Math.min(OHF_LOGO_MAX_HEIGHT_VP, maxFittingHeight));
  }

  private ohfLogoWidth(): number {
    return this.ohfLogoHeight() * OHF_LOGO_RATIO;
  }

  private brandLabelText(): string {
    return Localization.t('loading_screen_project_from').toUpperCase();
  }

  private computeTargetIconOffset(): number {
    if (!this.showBrand || this.containerHeight <= 0 || this.brandBlockHeight <= 0) {
      return 0;
    }
    const iconSize = this.effectiveIconSizeVp();
    const iconBottom = this.containerHeight / 2 + iconSize / 2;
    const brandTop = this.containerHeight - this.brandBlockHeight;
    const spaceAboveIcon = Math.max(0, this.containerHeight / 2 - iconSize / 2);
    const rawOffset = iconBottom + MIN_ICON_SPACING_VP - brandTop;
    return Math.max(0, Math.min(spaceAboveIcon, rawOffset));
  }

  private updateIconOffsetAnimated(): void {
    const targetOffset = this.computeTargetIconOffset();
    if (Math.abs(targetOffset - this.iconOffsetY) < 0.5) {
      return;
    }
    try {
      this.getUIContext().animateTo(
        { duration: CONTENT_FADE_IN_MS, curve: Curve.EaseOut },
        (): void => {
          this.iconOffsetY = targetOffset;
        }
      );
    } catch (_) {
      this.iconOffsetY = targetOffset;
    }
  }

  private areaLengthToVp(value: Length): number {
    return typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : 0;
  }

  build() {
    if (this.mounted) {
      Stack({ alignContent: Alignment.Bottom }) {
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.TopStart }) {
            Image($r('app.media.ha_start_window_icon'))
              .width(this.effectiveIconSizeVp())
              .height(this.effectiveIconSizeVp())
              .objectFit(ImageFit.Contain)
              .syncLoad(true)

            Column()
              .width(this.dotDiameterVp())
              .height(this.dotDiameterVp())
              .borderRadius(this.dotDiameterVp() / 2)
              .backgroundColor(LOGO_DOT_COLOR)
              .position({ x: this.dotOffsetVp(DOT0_CENTER_X), y: this.dotOffsetVp(DOT0_CENTER_Y) })
              .scale({ x: this.dotScale0, y: this.dotScale0 })

            Column()
              .width(this.dotDiameterVp())
              .height(this.dotDiameterVp())
              .borderRadius(this.dotDiameterVp() / 2)
              .backgroundColor(LOGO_DOT_COLOR)
              .position({ x: this.dotOffsetVp(DOT1_CENTER_X), y: this.dotOffsetVp(DOT1_CENTER_Y) })
              .scale({ x: this.dotScale1, y: this.dotScale1 })

            Column()
              .width(this.dotDiameterVp())
              .height(this.dotDiameterVp())
              .borderRadius(this.dotDiameterVp() / 2)
              .backgroundColor(LOGO_DOT_COLOR)
              .position({ x: this.dotOffsetVp(DOT2_CENTER_X), y: this.dotOffsetVp(DOT2_CENTER_Y) })
              .scale({ x: this.dotScale2, y: this.dotScale2 })
          }
          .width(this.effectiveIconSizeVp())
          .height(this.effectiveIconSizeVp())
          .translate({ y: -this.iconOffsetY })
        }
        .width('100%')
        .height('100%')

        if (this.showBrand) {
          Column() {
            Text(this.brandLabelText())
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Normal)
              .fontColor(HaTheme.TEXT_DISABLED)
              .textAlign(TextAlign.Center)
              .margin({ bottom: BRAND_TEXT_SPACING_VP })

            Image($r('app.media.ha_ohf_lockup'))
              .width(this.ohfLogoWidth())
              .height(this.ohfLogoHeight())
              .objectFit(ImageFit.Contain)
              .fillColor(this.dark ? OHF_LOCKUP_COLOR_DARK : OHF_LOCKUP_COLOR_LIGHT)
              .syncLoad(true)
              .margin({ bottom: this.brandBottomPadding() })
          }
          .width('100%')
          .padding({ left: BRAND_HORIZONTAL_PADDING_VP, right: BRAND_HORIZONTAL_PADDING_VP })
          .alignItems(HorizontalAlign.Center)
          .opacity(this.brandOpacity)
          .onAreaChange((_oldArea: Area, newArea: Area): void => {
            const measuredHeight = this.areaLengthToVp(newArea.height);
            if (measuredHeight > 0 && Math.abs(measuredHeight - this.brandBlockHeight) >= 0.5) {
              this.brandBlockHeight = measuredHeight;
              this.updateIconOffsetAnimated();
            }
          })
        }
      }
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .backgroundColor(HaTheme.launchBackground(this.dark))
      .opacity(this.overlayOpacity)
      .hitTestBehavior(this.visible ? HitTestMode.Block : HitTestMode.None)
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        const nextWidth = this.areaLengthToVp(newArea.width);
        const nextHeight = this.areaLengthToVp(newArea.height);
        let changed = false;
        if (nextWidth > 0 && Math.abs(nextWidth - this.containerWidth) >= 0.5) {
          this.containerWidth = nextWidth;
          changed = true;
        }
        if (nextHeight > 0 && Math.abs(nextHeight - this.containerHeight) >= 0.5) {
          this.containerHeight = nextHeight;
          changed = true;
        }
        if (changed) {
          this.updateIconOffsetAnimated();
        }
      })
      .onAppear((): void => {
        this.startMountedAnimations();
      })
    }
  }
}
