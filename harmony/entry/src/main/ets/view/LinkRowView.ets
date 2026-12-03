import { Palette, Typography } from './Theme';
import { LinkKind } from '../core/session/SessionController';

/** 链路切换：局域网 / 蓝牙两个胶囊。 */
@Component
export struct LinkRowView {
  @Prop linkKind: string = LinkKind.LAN;
  onLan: () => void = () => {
  };
  onBluetooth: () => void = () => {
  };

  build() {
    Row() {
      this.Chip('局域网', LinkKind.LAN)
      this.Chip('蓝牙', LinkKind.BLUETOOTH)
    }
    .width('100%')
    .padding({ bottom: 16 })
  }

  @Builder
  Chip(label: string, kind: string) {
    Text(label)
      .fontSize(Typography.LABEL_SIZE)
      .fontColor(this.linkKind === kind ? Palette.PAPER_LIGHT : Palette.INK_MUTED)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .borderRadius(15)
      .backgroundColor(this.linkKind === kind ? Palette.INK : Palette.CARD)
      .border({ width: 1, color: this.linkKind === kind ? Palette.INK : Palette.HAIRLINE_SOFT })
      .margin({ right: 8 })
      .accessibilityText(label + '链路')
      .onClick(() => {
        if (kind === LinkKind.BLUETOOTH) {
          this.onBluetooth();
        } else {
          this.onLan();
        }
      })
  }
}