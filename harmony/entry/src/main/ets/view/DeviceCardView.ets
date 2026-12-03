import { Palette, Metrics, Typography } from './Theme';

/** 设备卡：显示已连接/搜索到的电脑，右侧「换一台」。 */
@Component
export struct DeviceCardView {
  @Prop deviceName: string = '';
  @Prop deviceHost: string = '';
  @Prop detail: string = '';
  @Prop stateText: string = '';
  @Prop state: number = 0;
  @Prop discoverCount: number = 0;
  /** SessionState.DISCOVERING，避免组件反向依赖状态机枚举 */
  @Prop discovering: boolean = false;
  onPick: () => void = () => {
  };

  private caption(): string {
    if (this.deviceHost.length > 0) {
      return this.deviceHost + ' · ' + this.stateText;
    }
    if (this.discoverCount > 0) {
      return '发现 ' + this.discoverCount + ' 台电脑，点「换一台」选择';
    }
    return this.detail;
  }

  build() {
    Row() {
      Column() {
        Row() {
          Text(this.deviceName.length > 0 ? this.deviceName : '还没有配对电脑')
            .fontSize(Typography.BODY_SIZE + 2)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.INK)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.discovering) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color(Palette.CINNABAR)
          }
        }
        .width('100%')

        Text(this.caption())
          .fontSize(Typography.CAPTION_SIZE)
          .fontColor(Palette.INK_MUTED)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .lineHeight(16)
          .margin({ top: 5 })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('换一台')
        .fontSize(Typography.CAPTION_SIZE)
        .fontColor(Palette.CINNABAR)
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .borderRadius(14)
        .backgroundColor(Palette.CINNABAR_WASH)
        .margin({ left: 12 })
        .accessibilityText('换一台电脑')
        .onClick(() => {
          this.onPick();
        })
    }
    .width('100%')
    .padding(14)
    .borderRadius(Metrics.CARD_RADIUS)
    .backgroundColor(Palette.CARD)
    .border({ width: 1, color: Palette.HAIRLINE_SOFT })
    .alignItems(VerticalAlign.Center)
    .margin({ bottom: 20 })
  }
}