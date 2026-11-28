import { ImprovErrorCode, ImprovPhase } from './ImprovModels';
import { HaColors } from '../../shared/constants/HaStyle';
import { Localization } from '../../shared/i18n/Localization';
import { HaTheme } from '../../shared/theme/HaTheme';
import { PrimaryButton } from '../../shared/components/PrimaryButton';

@Extend(TextInput)
function improvInputStyle(dark: boolean) {
  .height(50)
  .fontSize(16)
  .fontColor(HaTheme.textPrimary(dark))
  .backgroundColor(HaTheme.surface(dark))
  .borderRadius(4)
  .border({ width: 1, color: HaTheme.outline(dark) })
  .cancelButton({ style: CancelButtonStyle.CONSTANT })
  .padding({ left: 16, right: 16 })
  .width('100%')
}

@Extend(Text)
function improvLabelStyle(dark: boolean) {
  .fontSize(12)
  .fontColor(HaColors.PRIMARY)
  .backgroundColor(HaTheme.surface(dark))
  .padding({ left: 4, right: 4 })
  .margin({ left: 12 })
  .translate({ x: 0, y: -8 })
}

@Component
export struct ImprovProvisioningPage {
  @Prop @Watch('onPhaseChanged') phase: ImprovPhase = 'idle';
  @Prop @Watch('onDeviceNameChanged') deviceName: string = '';
  @Prop @Watch('onSsidChanged') ssid: string = '';
  @Prop wifiIs5Ghz: boolean = false;
  @Prop error: ImprovErrorCode = '';
  @State private ssidInput: string = '';
  @State private passwordInput: string = '';
  @State private sheetOffsetY: number = 760;
  @State private scrimOpacity: number = 0;
  @State private closing: boolean = false;
  private userEditedSsid: boolean = false;
  private enterTimer: number = -1;
  private closeTimer: number = -1;
  @StorageLink('appResolvedDark') appResolvedDark: boolean = false;
  onClose: () => void = () => {};
  onSubmit: (ssid: string, password: string) => void = () => {};
  onRetry: () => void = () => {};
  onContinue: () => void = () => {};

  aboutToAppear(): void {
    this.userEditedSsid = false;
    this.ssidInput = this.ssid;
    this.passwordInput = '';
    this.sheetOffsetY = 760;
    this.scrimOpacity = 0;
    this.closing = false;
    if (this.enterTimer >= 0) {
      clearTimeout(this.enterTimer);
    }
    this.enterTimer = setTimeout((): void => {
      this.enterTimer = -1;
      this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, (): void => {
        this.sheetOffsetY = 0;
        this.scrimOpacity = 1;
      });
    }, 16);
  }

  aboutToDisappear(): void {
    if (this.enterTimer >= 0) {
      clearTimeout(this.enterTimer);
      this.enterTimer = -1;
    }
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
    this.passwordInput = '';
  }

  private syncSsidFromProp(): void {
    if (!this.userEditedSsid && this.ssidInput !== this.ssid) {
      this.ssidInput = this.ssid;
    }
  }

  private onSsidChanged(): void {
    this.syncSsidFromProp();
  }

  private onDeviceNameChanged(): void {
    this.userEditedSsid = false;
    this.ssidInput = this.ssid;
    this.passwordInput = '';
  }

  private onPhaseChanged(): void {
    if (this.phase === 'configuring') {
      this.syncSsidFromProp();
    } else {
      this.passwordInput = '';
    }
  }

  private closeWithAnimation(): void {
    this.passwordInput = '';
    if (this.closing) {
      return;
    }
    this.closing = true;
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseIn }, (): void => {
      this.sheetOffsetY = 760;
      this.scrimOpacity = 0;
    });
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
    }
    this.closeTimer = setTimeout((): void => {
      this.closeTimer = -1;
      this.onClose();
    }, 230);
  }

  private title(): string {
    if (this.phase === 'searching_device' || (this.phase === 'error' && this.deviceName.length === 0)) {
      return Localization.t('improv_title');
    }
    return Localization.t('improv_configure_title');
  }

  private isDingDongMini2(): boolean {
    const normalized = this.deviceName.toLowerCase().replace(/[^a-z0-9]/g, '');
    return normalized.indexOf('dingdongmini2') >= 0;
  }

  private statusText(): string {
    switch (this.phase) {
      case 'searching_device':
        return Localization.t('improv_searching');
      case 'connecting':
        return Localization.t('improv_connecting');
      case 'authorization_required':
        return Localization.t('improv_authorization_required');
      case 'authorized':
        return Localization.t('improv_authorized');
      case 'provisioning':
        return Localization.t('improv_provisioning');
      default:
        return Localization.t('improv_connection_failed');
    }
  }

  private errorText(): string {
    switch (this.error) {
      case 'permission_denied':
        return Localization.t('improv_bluetooth_permission_denied');
      case 'bluetooth_off':
        return Localization.t('improv_bluetooth_off');
      case 'invalid_credentials':
        return Localization.t('improv_invalid_credentials');
      case 'scan_failed':
      case 'connection_failed':
      case 'service_discovery_failed':
      case 'notification_failed':
      case 'send_failed':
      case 'disconnected':
        return Localization.t('improv_connection_failed');
      case 'unable_to_connect':
        return Localization.t('improv_error_unable_to_connect');
      case 'not_authorized':
        return Localization.t('improv_error_not_authorized');
      case 'connection_timeout':
      case 'write_timeout':
      case 'timeout':
        return Localization.t('improv_error_timeout');
      case 'device_name_missing':
      case 'invalid_rpc':
      case 'unknown_rpc':
      case 'bad_hostname':
      case 'unknown':
      default:
        return Localization.t('improv_error_unknown');
    }
  }

  @Builder
  private renderBody(): void {
    if (this.phase === 'configuring') {
      this.renderForm();
    } else if (this.phase === 'provisioned') {
      this.renderSuccess();
    } else if (this.phase === 'error') {
      this.renderError();
    } else {
      this.renderProgress();
    }
  }

  @Builder
  private renderProductImage(): void {
    if (this.isDingDongMini2()) {
      Image($r('app.media.dingdong_mini2'))
        .width(130)
        .height(110)
        .objectFit(ImageFit.Contain)
        .margin({ top: 2, bottom: 0 });
    }
  }

  @Builder
  private renderSsidInput(): void {
    Stack({ alignContent: Alignment.TopStart }) {
      TextInput({ text: this.ssidInput, placeholder: '' })
        .onChange((inputValue: string): void => {
          if (inputValue === this.ssidInput) {
            return;
          }
          this.ssidInput = inputValue;
          this.userEditedSsid = inputValue !== this.ssid;
        })
        .type(InputType.Normal)
        .improvInputStyle(this.appResolvedDark);

      Text(Localization.t('improv_wifi_ssid'))
        .improvLabelStyle(this.appResolvedDark);
    }
    .width('100%')
    .height(58);
  }

  @Builder
  private renderPasswordInput(): void {
    Stack({ alignContent: Alignment.TopStart }) {
      TextInput({ text: this.passwordInput, placeholder: '' })
        .onChange((inputValue: string): void => {
          this.passwordInput = inputValue;
        })
        .type(InputType.Password)
        .improvInputStyle(this.appResolvedDark);

      Text(Localization.t('improv_wifi_password'))
        .improvLabelStyle(this.appResolvedDark);
    }
    .width('100%')
    .height(58);
  }

  @Builder
  private renderForm(): void {
    this.renderProductImage();

    if (this.wifiIs5Ghz) {
      Text(Localization.t('improv_wifi_5ghz_warning'))
        .fontSize(13)
        .fontColor(HaTheme.warningText(this.appResolvedDark))
        .textAlign(TextAlign.Start)
        .width('100%')
        .padding({ left: 4, right: 4 });
    }

    this.renderSsidInput();
    this.renderPasswordInput();

    PrimaryButton({
      text: Localization.t('improv_continue'),
      enabledValue: this.ssidInput.trim().length > 0,
      action: (): void => {
        if (!this.closing && this.ssidInput.trim().length > 0) {
          this.onSubmit(this.ssidInput, this.passwordInput);
        }
      }
    });
  }

  @Builder
  private renderProgress(): void {
    LoadingProgress()
      .width(72)
      .height(72)
      .color(HaColors.PRIMARY)
      .margin({ bottom: 16 });

    Text(this.statusText())
      .fontSize(18)
      .fontColor(HaTheme.textSecondary(this.appResolvedDark))
      .textAlign(TextAlign.Center)
      .width('100%');

    PrimaryButton({
      text: Localization.t('action_cancel'),
      filled: false,
      action: (): void => this.closeWithAnimation(),
      maxWidth: 160
    })
      .margin({ top: 16 });
  }

  @Builder
  private renderSuccess(): void {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph($r('sys.symbol.wifi'))
        .fontSize(58)
        .fontColor([HaColors.PRIMARY]);
      SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
        .fontSize(24)
        .fontColor([HaColors.PRIMARY])
        .position({ x: 34, y: 30 });
    }
    .width(72)
    .height(72)
    .margin({ bottom: 16 });

    Text(Localization.t('improv_success'))
      .fontSize(18)
      .fontColor(HaTheme.textPrimary(this.appResolvedDark))
      .textAlign(TextAlign.Center)
      .width('100%')
      .margin({ bottom: 12 });

    PrimaryButton({
      text: Localization.t('improv_continue'),
      action: (): void => {
        if (!this.closing) {
          this.onContinue();
        }
      }
    });
  }

  @Builder
  private renderError(): void {
    SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
      .fontSize(64)
      .fontColor([HaColors.ERROR])
      .margin({ bottom: 16 });

    Text(this.errorText())
      .fontSize(18)
      .fontColor(HaTheme.warningText(this.appResolvedDark))
      .textAlign(TextAlign.Center)
      .width('100%')
      .margin({ bottom: 12 });

    Row({ space: 12 }) {
      PrimaryButton({
        text: Localization.t('retry'),
        action: (): void => {
          if (!this.closing) {
            this.onRetry();
          }
        },
        maxWidth: 220
      });
      PrimaryButton({
        text: Localization.t('action_cancel'),
        filled: false,
        action: (): void => this.closeWithAnimation(),
        maxWidth: 140
      });
    }
    .width('100%')
    .justifyContent(FlexAlign.Center);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row()
        .width('100%')
        .height('100%')
        .backgroundColor(`rgba(0, 0, 0, ${0.38 * this.scrimOpacity})`)
        .onClick((): void => {
          if (!this.closing && (this.phase === 'configuring' || this.phase === 'error')) {
            this.closeWithAnimation();
          }
        });

      Column() {
        Scroll() {
          Column({ space: 8 }) {
            Text(this.title())
              .fontSize(28)
              .fontWeight(FontWeight.Medium)
              .fontColor(HaTheme.textPrimary(this.appResolvedDark))
              .textAlign(TextAlign.Center)
              .width('100%');

            if (this.deviceName.length > 0) {
              Text(this.deviceName)
                .fontSize(14)
                .fontColor(HaTheme.textSecondary(this.appResolvedDark))
                .textAlign(TextAlign.Center)
                .width('100%');
            }

            this.renderBody();
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 24, right: 24, top: 14, bottom: 24 });
        }
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Auto)
        .width('100%')
        .constraintSize({ maxHeight: '82%' });
      }
      .width('100%')
      .backgroundColor(HaTheme.surface(this.appResolvedDark))
      .borderRadius({ topLeft: 26, topRight: 26 })
      .shadow({ radius: 18, color: HaColors.SCRIM, offsetX: 0, offsetY: -4 })
      .translate({ x: 0, y: this.sheetOffsetY });
    }
    .width('100%')
    .height('100%');
  }
}
