import { Palette, Metrics, Typography, formatBitrate, formatClock, formatCount } from './Theme';

/** 推流中的实时面板：码率、已发送、丢弃、输出，加一条电平。 */
@Component
export struct LivePanelView {
  @Prop seconds: number = 0;
  @Prop kbps: number = 0;
  @Prop packets: number = 0;
  @Prop dropped: number = 0;
  @Prop level: number = 0;
  @Prop route: number = 2;
  @Prop detail: string = '';

  build() {
    Column() {
      Row() {
        Text('实时')
          .fontSize(Typography.CAPTION_SIZE)
          .fontColor(Palette.LIVE)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(4)
          .backgroundColor('#E4EDE5')
        Blank()
        Text(formatClock(this.seconds))
          .fontSize(Typography.CAPTION_SIZE)
          .fontColor(Palette.INK_MUTED)
          .accessibilityText('已推流 ' + formatClock(this.seconds))
      }
      .width('100%')

      Row() {
        LiveStat({ value: formatBitrate(this.kbps), label: '码率' })
        LiveStat({ value: formatCount(this.packets), label: '已发送' })
        LiveStat({ value: '' + this.dropped, label: '丢弃' })
        LiveStat({ value: this.route === 2 ? '麦克风' : '扬声器', label: '输出' })
      }
      .width('100%')
      .margin({ top: 10 })

      Row() {
        Row()
          .width(Math.max(2, Math.min(100, Math.pow(this.level, 0.35) * 110)) + '%')
          .height(4)
          .borderRadius(2)
          .backgroundColor(Palette.CINNABAR_SOFT)
          .animation({ duration: 120, curve: Curve.EaseOut })
      }
      .width('100%')
      .height(4)
      .borderRadius(2)
      .backgroundColor(Palette.HAIRLINE_SOFT)
      .margin({ top: 14 })

      if (this.detail.length > 0) {
        Text(this.detail)
          .fontSize(Typography.CAPTION_SIZE)
          .fontColor(this.detail.indexOf('没在动') >= 0 ? Palette.WARN : Palette.INK_MUTED)
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(Metrics.CARD_RADIUS)
    .backgroundColor(Palette.CARD)
    .border({ width: 1, color: Palette.HAIRLINE_SOFT })
  }
}

/** 一格指标：必须用 @Component + @Prop，参数变化才会真的重绘。 */
@Component
struct LiveStat {
  @Prop value: string = '';
  @Prop label: string = '';

  build() {
    Column() {
      Text(this.value)
        .fontSize(Typography.TITLE_SIZE)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.INK)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.label)
        .fontSize(Typography.CAPTION_SIZE - 1)
        .fontColor(Palette.INK_MUTED)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}