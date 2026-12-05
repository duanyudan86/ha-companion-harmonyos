import { HaTheme } from '../../shared/theme/HaTheme';
import { GestureSettingGroup, GestureSettingItem } from './CompanionSettingsData';
import { SettingsBoundary } from './components/SettingsBoundary';
import { SettingsCategory } from './components/SettingsCategory';
import { SettingsContentRow } from './components/SettingsContentRow';
import { SettingsUiConfig } from './components/SettingsUiConfig';

@Component
export struct GestureSettingsPage {
  @Prop groups: GestureSettingGroup[] = [];
  @Prop description: string = '';
  @Prop contentMaxWidth: number = SettingsUiConfig.contentMaxWidth;
  @StorageLink('appResolvedDark') appResolvedDark: boolean = false;
  private scroller: Scroller = new Scroller();
  onOpenGesture: (key: string) => void = () => {};

  private groupRenderKey(group: GestureSettingGroup): string {
    const parts: string[] = [group.title];
    for (let i = 0; i < group.items.length; i += 1) {
      parts.push(`${group.items[i].key}=${group.items[i].summary}`);
    }
    return parts.join('|');
  }

  private itemRenderKey(item: GestureSettingItem): string {
    return `${item.key}:${item.title}:${item.summary}`;
  }

  @Builder
  private renderGestureItem(item: GestureSettingItem): void {
    SettingsContentRow({
      title: item.title,
      summary: item.summary,
      showArrow: true,
      interactive: true,
      onOpen: (): void => {
        this.onOpenGesture(item.key);
      }
    })
  }

  @Builder
  private renderGestureGroup(group: GestureSettingGroup): void {
    Column() {
      ForEach(group.items, (item: GestureSettingItem, index?: number) => {
        this.renderGestureItem(item)
        if ((index ?? 0) < group.items.length - 1) {
          SettingsBoundary({ insetLeft: SettingsUiConfig.dividerInsetNoIconLeft })
        }
      }, (item: GestureSettingItem) => this.itemRenderKey(item))
    }
    .width('100%')
    .borderRadius(SettingsUiConfig.groupRadius)
    .clip(true)
    .backgroundColor(HaTheme.surface(this.appResolvedDark))
    .shadow(SettingsUiConfig.groupShadow())
    .padding(SettingsUiConfig.groupPadding)
  }

  @Builder
  private renderPageContent(): void {
    List({ scroller: this.scroller, space: SettingsUiConfig.listSpace }) {
      if (this.description.length > 0) {
        ListItem() {
          Column() {
            Text(this.description)
              .fontSize(16)
              .fontColor(HaTheme.textPrimary(this.appResolvedDark))
              .lineHeight(24)
              .width('100%')
              .padding({ left: 16, right: 16, top: 16, bottom: 16 })
          }
          .width('100%')
          .borderRadius(SettingsUiConfig.groupRadius)
          .backgroundColor(HaTheme.surface(this.appResolvedDark))
          .shadow(SettingsUiConfig.groupShadow())
        }
        .width('100%')
      }

      ForEach(this.groups, (group: GestureSettingGroup) => {
        ListItem() {
          SettingsCategory({ title: group.title })
        }
        .width('100%')

        ListItem() {
          this.renderGestureGroup(group)
        }
        .width('100%')
      }, (group: GestureSettingGroup) => this.groupRenderKey(group))
    }
    .padding(SettingsUiConfig.listPadding())
    .layoutWeight(1)
    .width('100%')
    .constraintSize({ maxWidth: this.contentMaxWidth })
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .contentEndOffset(SettingsUiConfig.listContentEndOffset)
    .clip(false)
    .cachedCount(3, true)
    .scrollBar(SettingsUiConfig.scrollBarState())
    .backgroundColor(HaTheme.groupedBackground(this.appResolvedDark))
    .alignListItem(ListItemAlign.Center)
  }

  build() {
    Column() {
      this.renderPageContent()
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(HaTheme.groupedBackground(this.appResolvedDark))
  }
}
