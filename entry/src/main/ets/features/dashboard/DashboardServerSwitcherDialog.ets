import { HaColors } from '../../shared/constants/HaStyle';
import { HaTheme } from '../../shared/theme/HaTheme';
import { Localization } from '../../shared/i18n/Localization';
import { ServerOption } from '../settings/SettingsSectionService';
import { SettingsBoundary } from '../settings/components/SettingsBoundary';
import { SettingsRadioRow } from '../settings/components/SettingsRadioRow';
import { SettingsUiConfig } from '../settings/components/SettingsUiConfig';

@Component
export struct DashboardServerSwitcherDialog {
  @Prop servers: ServerOption[] = [];
  @Prop dark: boolean = false;
  onSelectServer: (serverId: string) => void = () => {};
  onClose: () => void = () => {};

  private serverRenderKey(server: ServerOption): string {
    return `${server.id}:${server.name}:${server.summary}:${server.active ? '1' : '0'}`;
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(HaColors.SCRIM)
        .onClick(() => {
          this.onClose();
        })

      Column() {
        Text(Localization.t('gesture_server_list'))
          .fontSize(19)
          .fontWeight(FontWeight.Medium)
          .fontColor(HaTheme.textPrimary(this.dark))
          .width('100%')
          .padding({ left: 24, right: 24, top: 22, bottom: 10 })

        Scroll() {
          Column() {
            ForEach(this.servers, (server: ServerOption, index?: number) => {
              SettingsRadioRow({
                title: server.name,
                summary: server.summary,
                selected: server.active,
                minHeight: 60,
                summaryMaxLines: 1,
                onSelect: (): void => {
                  this.onSelectServer(server.id);
                }
              })
              if ((index ?? 0) < this.servers.length - 1) {
                SettingsBoundary({ insetLeft: SettingsUiConfig.dividerInsetRadioLeft })
              }
            }, (server: ServerOption) => this.serverRenderKey(server))
          }
          .width('100%')
          .padding({ left: 8, right: 8 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 340 })
        .scrollBar(BarState.Auto)

        Row() {
          Button(Localization.t('action_cancel'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(HaColors.SETTINGS_ACCENT)
            .backgroundColor(Color.Transparent)
            .height(44)
            .padding({ left: 16, right: 16 })
            .onClick(() => {
              this.onClose();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        .padding({ left: 12, right: 12, top: 4, bottom: 10 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .backgroundColor(HaTheme.surface(this.dark))
      .borderRadius(SettingsUiConfig.groupRadius)
      .clip(true)
      .shadow({
        radius: 18,
        color: '#33000000',
        offsetX: 0,
        offsetY: 8
      })
    }
    .width('100%')
    .height('100%')
  }
}
