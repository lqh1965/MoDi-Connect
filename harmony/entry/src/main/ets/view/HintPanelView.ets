import { Palette, Metrics, Typography } from './Theme';

/** 未推流时的提示卡：先说当前状态，再说这条路线会用哪种声音。 */
@Component
export struct HintPanelView {
  @Prop detail: string = '';
  @Prop route: number = 2;

  private hint(): string {
    if (this.route === 0 || this.route === 3) {
      return '这条路线会把手机里正在播放的声音送去电脑；第一次开始时，系统会问你愿不愿意「共享屏幕」，点允许即可。';
    }
    if (this.route === 1) {
      return '混音监听会把麦克风和手机里的声音一起送去电脑，同样需要在开始推流时允许「共享屏幕」。';
    }
    return '虚拟麦克风只用麦克风，不需要共享屏幕的授权。';
  }

  build() {
    Column() {
      Text(this.detail)
        .fontSize(Typography.CAPTION_SIZE + 1)
        .fontColor(Palette.INK_SECOND)
        .lineHeight(19)
        .width('100%')
      Text(this.hint())
        .fontSize(Typography.CAPTION_SIZE)
        .fontColor(Palette.INK_MUTED)
        .lineHeight(17)
        .width('100%')
        .margin({ top: 8 })
    }
    .width('100%')
    .padding(14)
    .borderRadius(Metrics.CARD_RADIUS)
    .backgroundColor(Palette.CARD)
    .border({ width: 1, color: Palette.HAIRLINE_SOFT })
  }
}