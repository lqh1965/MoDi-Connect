import { Palette, Metrics, Typography } from './Theme';
import { SessionState } from '../core/session/SessionController';

/** 底部操作条：音效 / 主按钮 / 我的。 */
@Component
export struct BottomBarView {
  @Prop state: number = SessionState.IDLE;
  onGain: () => void = () => {
  };
  onAbout: () => void = () => {
  };
  onPrimary: () => void = () => {
  };

  private primaryLabel(): string {
    if (this.state === SessionState.STREAMING) {
      return '停 止 推 流';
    }
    if (this.state === SessionState.DISCOVERING || this.state === SessionState.HANDSHAKING) {
      return '取 消';
    }
    return '开 始 推 流';
  }

  private primaryColor(): string {
    if (this.state === SessionState.STREAMING) {
      return Palette.CINNABAR;
    }
    if (this.state === SessionState.DISCOVERING || this.state === SessionState.HANDSHAKING) {
      return Palette.INK_SECOND;
    }
    return Palette.INK;
  }

  build() {
    Column() {
      Divider().color(Palette.HAIRLINE).strokeWidth(1)
      Row() {
        Column() {
          Text('音效')
            .fontSize(Typography.CAPTION_SIZE + 1)
            .fontColor(Palette.INK_SECOND)
        }
        .width(56)
        .height(50)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('调整音效')
        .onClick(() => {
          this.onGain();
        })

        Row() {
          Text(this.primaryLabel())
            .fontSize(Typography.BODY_SIZE + 1)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.PAPER_LIGHT)
            .textAlign(TextAlign.Center)
            .width('100%')
        }
        .height(50)
        .layoutWeight(1.5)
        .borderRadius(25)
        .backgroundColor(this.primaryColor())
        .margin({ left: 14, right: 14 })
        .accessibilityText(this.primaryLabel())
        .onClick(() => {
          this.onPrimary();
        })

        Column() {
          Text('我的')
            .fontSize(Typography.CAPTION_SIZE + 1)
            .fontColor(Palette.INK_SECOND)
        }
        .width(56)
        .height(50)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('我的')
        .onClick(() => {
          this.onAbout();
        })
      }
      .width('100%')
      .padding({ left: Metrics.PAGE_PADDING, right: Metrics.PAGE_PADDING, top: 12, bottom: 12 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(Palette.PAPER_LIGHT)
  }
}