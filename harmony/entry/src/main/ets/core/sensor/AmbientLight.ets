/*
 * MoDi Connect for HarmonyOS — GPL-3.0
 * 环境光：让界面跟着房间的亮度走（鸿蒙端独有体验）
 *
 * 只用 sensor.once() 轮询，不做长订阅——应用退到后台必须立刻停下，
 * 这是应用市场自测里「传感器资源占用」一条的硬性要求。
 * 传感器可能不存在（某些平板/PC 形态），失败时静默降级，界面沿用默认纸色。
 */

import { sensor } from '@kit.SensorServiceKit';
import { Logger } from '../util/Logger';

/** 前台轮询间隔：2 秒一次足够跟上开灯关灯，又不会一直占着传感器 */
const POLL_INTERVAL_MS: number = 2000;

export class AmbientLight {
  private timer: number = -1;
  private active: boolean = false;
  private handler: ((lux: number, kelvin: number) => void) | null = null;
  private samples: number = 0;
  private unavailable: boolean = false;

  /** 开始（或继续）前台采样。重复调用只会更新回调。 */
  start(onChange: (lux: number, kelvin: number) => void): void {
    this.handler = onChange;
    if (this.active) {
      return;
    }
    this.active = true;
    this.scheduleNext(0);
    Logger.info('ambient light polling started');
  }

  stop(): void {
    this.active = false;
    this.handler = null;
    this.cancel();
  }

  /** 前台/后台切换：后台必须停，前台恢复 */
  setActive(active: boolean): void {
    if (active === this.active) {
      return;
    }
    if (active) {
      if (this.handler === null || this.unavailable) {
        return;
      }
      this.active = true;
      this.scheduleNext(0);
      Logger.info('ambient light resumed');
    } else {
      this.active = false;
      this.cancel();
      Logger.info('ambient light paused (background)');
    }
  }

  isRunning(): boolean {
    return this.active;
  }

  private cancel(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private scheduleNext(delay: number): void {
    this.cancel();
    this.timer = setTimeout(() => {
      this.poll();
    }, delay);
  }

  private poll(): void {
    if (!this.active || this.unavailable) {
      return;
    }
    try {
      // once()：只取一次，回调结束即释放，不长期占用传感器
      sensor.once(sensor.SensorId.AMBIENT_LIGHT, (data: sensor.LightResponse) => {
        if (!this.active) {
          return;
        }
        // 色温为可选字段，部分机型不报，按 5000K（中性）处理
        const kelvin: number = data.colorTemperature !== undefined ? data.colorTemperature : 5000;
        this.samples = this.samples + 1;
        if (this.samples % 8 === 1) {
          Logger.info('ambient lux=' + Math.round(data.intensity) + ' k=' + Math.round(kelvin));
        }
        const target: ((lux: number, kelvin: number) => void) | null = this.handler;
        if (target !== null) {
          target(data.intensity, kelvin);
        }
        this.scheduleNext(POLL_INTERVAL_MS);
      });
    } catch (error) {
      this.unavailable = true;
      Logger.warn('ambient light unavailable: ' + JSON.stringify(error));
    }
  }
}
