import { Palette, Typography } from './Theme';
import { PipelineCard } from './PipelineCard';

interface RouteSpec {
  index: number;
  title: string;
  subtitle: string;
  badge: string;
  enabled: boolean;
}

const ROUTE_SPECS: RouteSpec[] = [
  { index: 0, title: '电脑扬声器', subtitle: '手机声音走电脑音箱', badge: '', enabled: true },
  { index: 1, title: '混音监听', subtitle: '麦克风 + 系统声音', badge: '', enabled: true },
  { index: 2, title: '虚拟麦克风', subtitle: '手机麦克风变电脑麦克风', badge: '常用', enabled: true },
  { index: 3, title: '整活通道', subtitle: '手机系统声音进虚拟声卡', badge: '', enabled: true }
];

/** 四条路线：2×2 管线卡。 */
@Component
export struct RouteSectionView {
  @Prop route: number = 2;
  @Prop level: number = 0;
  onPick: (index: number) => void = () => {
  };

  build() {
    Column() {
      Row() {
        Text('声 之 路')
          .fontSize(Typography.CAPTION_SIZE + 1)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(3)
          .fontColor(Palette.INK_SECOND)
        Divider()
          .color(Palette.HAIRLINE_SOFT)
          .strokeWidth(1)
          .layoutWeight(1)
          .margin({ left: 12, right: 12 })
        Text('选择声音去哪里')
          .fontSize(Typography.CAPTION_SIZE)
          .fontColor(Palette.INK_MUTED)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ bottom: 12 })

      Row() {
        PipelineCard({
          index: 0,
          title: ROUTE_SPECS[0].title,
          subtitle: ROUTE_SPECS[0].subtitle,
          badge: ROUTE_SPECS[0].badge,
          active: this.route === 0,
          level: this.level,
          available: ROUTE_SPECS[0].enabled,
          onPick: (index: number) => {
            this.onPick(index);
          }
        })
          .layoutWeight(1)
          .margin({ right: 6 })

        PipelineCard({
          index: 1,
          title: ROUTE_SPECS[1].title,
          subtitle: ROUTE_SPECS[1].subtitle,
          badge: ROUTE_SPECS[1].badge,
          active: this.route === 1,
          level: this.level,
          available: ROUTE_SPECS[1].enabled,
          onPick: (index: number) => {
            this.onPick(index);
          }
        })
          .layoutWeight(1)
          .margin({ left: 6 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .margin({ bottom: 12 })

      Row() {
        PipelineCard({
          index: 2,
          title: ROUTE_SPECS[2].title,
          subtitle: ROUTE_SPECS[2].subtitle,
          badge: ROUTE_SPECS[2].badge,
          active: this.route === 2,
          level: this.level,
          available: ROUTE_SPECS[2].enabled,
          onPick: (index: number) => {
            this.onPick(index);
          }
        })
          .layoutWeight(1)
          .margin({ right: 6 })

        PipelineCard({
          index: 3,
          title: ROUTE_SPECS[3].title,
          subtitle: ROUTE_SPECS[3].subtitle,
          badge: ROUTE_SPECS[3].badge,
          active: this.route === 3,
          level: this.level,
          available: ROUTE_SPECS[3].enabled,
          onPick: (index: number) => {
            this.onPick(index);
          }
        })
          .layoutWeight(1)
          .margin({ left: 6 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .margin({ bottom: 20 })
    }
    .width('100%')
  }
}