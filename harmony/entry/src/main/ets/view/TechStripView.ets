import { Palette, Metrics, Typography } from './Theme';
import { LinkKind } from '../core/session/SessionController';

/** 一条固定参数的说明：48 kHz / Opus / 20 ms / 当前链路。 */
@Component
export struct TechStripView {
  @Prop linkKind: string = LinkKind.LAN;

  build() {
    Row() {
      TechItem({ label: '采样率', value: '48 kHz' })
      this.TechDivider()
      TechItem({ label: '编码', value: 'Opus' })
      this.TechDivider()
      TechItem({ label: '帧长', value: '20 ms' })
      this.TechDivider()
      TechItem({ label: '链路', value: this.linkKind === LinkKind.BLUETOOTH ? '蓝牙 SPP' : 'UDP 局域网' })
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .borderRadius(Metrics.INNER_RADIUS)
    .backgroundColor(Palette.CARD)
    .border({ width: 1, color: Palette.HAIRLINE_SOFT })
    .margin({ bottom: 16 })
  }

  @Builder
  TechDivider() {
    Divider()
      .vertical(true)
      .height(22)
      .color(Palette.HAIRLINE_SOFT)
      .strokeWidth(1)
  }
}

@Component
struct TechItem {
  @Prop label: string = '';
  @Prop value: string = '';

  build() {
    Column() {
      Text(this.value)
        .fontSize(Typography.CAPTION_SIZE + 1)
        .fontColor(Palette.INK)
        .maxLines(1)
      Text(this.label)
        .fontSize(Typography.CAPTION_SIZE - 1)
        .fontColor(Palette.INK_MUTED)
        .margin({ top: 2 })
        .maxLines(1)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}