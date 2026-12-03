import { Palette, Typography } from './Theme';

/**
 * 顶部标题栏。
 * 抽成组件后，页面每 500ms 刷新时这里只有状态文字变化才会重建，
 * 标题、副标题这些不会跟着重算。
 */
@Component
export struct AppHeader {
  @Prop stateText: string = '';
  @Prop stateColor: string = Palette.INK_MUTED;

  build() {
    Row() {
      Row() {
        Text('墨')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.PAPER_LIGHT)
          .textAlign(TextAlign.Center)
          .width(32)
          .height(32)
          .borderRadius(8)
          .backgroundColor(Palette.CINNABAR)

        Column() {
          Text('墨堤互联')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.INK)
          Text('MoDi Connect · HarmonyOS')
            .fontSize(10)
            .letterSpacing(0.4)
            .fontColor(Palette.INK_MUTED)
            .margin({ top: 1 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 10 })
      }

      Blank()

      Row() {
        Row()
          .width(7)
          .height(7)
          .borderRadius(4)
          .backgroundColor(this.stateColor)
          .margin({ right: 6 })
        Text(this.stateText)
          .fontSize(Typography.CAPTION_SIZE)
          .fontColor(Palette.INK_SECOND)
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(Palette.CARD)
      .border({ width: 1, color: Palette.HAIRLINE_SOFT })
      .accessibilityText('连接状态：' + this.stateText)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 8, bottom: 18 })
  }
}