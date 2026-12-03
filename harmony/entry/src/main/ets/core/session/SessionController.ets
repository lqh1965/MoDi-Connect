/*
 * MoDi Connect for HarmonyOS — GPL-3.0
 * 会话状态机：发现 → 握手 → 推流 → 断开
 *
 * 界面不直接持有 transport / capture 对象，只读快照，避免 ArkUI 状态同步问题。
 * 链路有三种进入方式：
 *   LAN  —— mDNS 发现或手填 IP（UDP）
 *   BT   —— 已配对电脑的 RFCOMM（SPP）
 *   USB  —— 线缆 + 系统「USB 共享网络」，底层仍是 LAN（UDP）
 */

import { common, wantAgent, Want } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { wifiManager } from '@kit.ConnectivityKit';
import { Logger } from '../util/Logger';
import { AppSettings } from '../settings/AppSettings';
import { FormRegistry } from '../settings/FormRegistry';
import { Discovery, DiscoveredDevice } from '../net/Discovery';
import { BroadcastProbe } from '../net/BroadcastProbe';
import { AUDIO_PORT } from '../protocol/Protocol';
import { LanTransport, TransportStats } from '../net/LanTransport';
import { LinkSink, LinkStats } from '../net/LinkSink';
import { BtDevice, BtLink } from '../bluetooth/BtLink';
import { AudioPipeline, PipelineStats, sourceForRoute } from '../audio/AudioPipeline';
import { SessionControlMessage, DisconnectReason, newSessionId, RouteMode } from '../protocol/Messages';
import { formBindingData, formProvider } from '@kit.FormKit';
import { LiveViewBridge } from '../live/LiveViewBridge';

export class SessionState {
  static readonly IDLE: number = 0;
  static readonly DISCOVERING: number = 1;
  static readonly HANDSHAKING: number = 2;
  static readonly STREAMING: number = 3;
  static readonly ERROR: number = 4;
  static readonly STOPPING: number = 5;
}

/** 链路类别（界面高亮与文案用） */
export class LinkKind {
  static readonly LAN: string = 'lan';
  static readonly BLUETOOTH: string = 'bt';
  static readonly USB: string = 'usb';
}

export class SessionSnapshot {
  state: number = SessionState.IDLE;
  stateText: string = '未连接';
  detail: string = '打开电脑端墨堤互联，手机与电脑连接同一 Wi-Fi';
  deviceName: string = '';
  deviceHost: string = '';
  devices: DiscoveredDevice[] = [];
  btDevices: BtDevice[] = [];
  linkKind: string = LinkKind.LAN;
  level: number = 0;
  kbps: number = 0;
  packets: number = 0;
  dropped: number = 0;
  seconds: number = 0;
  route: number = RouteMode.VIRTUAL_MIC;
  gain: number = 1;
}

const TICK_MS: number = 500;
/** 搜索态连续这么久没有任何设备（30 × 500ms = 15s）就重建 mDNS，换网后旧 socket 会失效 */
const DISCOVERY_RESTART_TICKS: number = 30;

export class SessionController {
  private context: common.Context;
  private discovery: Discovery;
  private lan: LanTransport;
  private bt: BtLink | null = null;
  private link: LinkSink | null = null;
  private audio: AudioPipeline;
  private snap: SessionSnapshot = new SessionSnapshot();
  private listener: () => void = () => {};
  private tickTimer: number = -1;
  private discoverHint: number = -1;
  private failCount: number = 0;
  private liveLevel: number = 0;
  /** 上一次看到的网络指纹（Wi-Fi 地址 + 网卡数量），用来发现换网 */
  private netSignature: string = '';
  /** 上一次通知界面时的快照签名，用来避免空转重绘 */
  private lastNotifySignature: string = '';
  /** 界面是否在前台：退后台时不再刷新 UI，省掉无意义的重绘 */
  private foreground: boolean = true;
  /** 连续多少个 tick 没有发出新包，用来发现"推流中但声音不动" */
  private stallTicks: number = 0;
  private netCheckTick: number = 0;
  private discoverIdle: number = 0;
  private probing: boolean = false;
  private lastProbeAt: number = 0;
  private liveView: LiveViewBridge = new LiveViewBridge();
  private formPushedAt: number = 0;
  private connecting: boolean = false;
  private lastBytes: number = 0;
  private lastPackets: number = 0;
  private backgroundRunning: boolean = false;
  private disposed: boolean = false;

  constructor(context: common.Context) {
    this.context = context;
    this.snap.route = AppSettings.getRoute();
    this.snap.gain = AppSettings.getGain();
    this.discovery = new Discovery(context, (devices: DiscoveredDevice[]) => {
      this.snap.devices = devices;
      // 电脑换网（USB 共享 → 热点）后 IP 会变：发现到同名设备就顺手更新记住的地址
      if (devices.length > 0) {
        const rememberedName: string = AppSettings.getLastDevice();
        const rememberedHost: string = AppSettings.getLastHost();
        if (rememberedName.length > 0) {
          for (let i = 0; i < devices.length; i++) {
            if (devices[i].name === rememberedName && devices[i].host !== rememberedHost) {
              Logger.info('peer host changed: ' + rememberedHost + ' -> ' + devices[i].host);
              AppSettings.setLastPeer(devices[i].name, devices[i].host);
            }
          }
        }
      }
      if (this.snap.state === SessionState.DISCOVERING && devices.length > 0 &&
        this.snap.linkKind !== LinkKind.BLUETOOTH) {
        this.pickDevice(devices);
      }
      this.notify();
    });
    this.lan = new LanTransport((message: SessionControlMessage) => {
      this.handleControl(message);
    });
    this.audio = new AudioPipeline(
      (packet: Uint8Array) => {
        if (this.link !== null) {
          this.link.sendAudio(packet);
        }
      },
      (level: number) => {
        // 50 次/秒的高频回调只写普通字段，界面电平交给 tick（2 Hz）统一刷新，
        // 否则每次回调都改 @State，会触发整页重绘，是滑动手感变差的主因。
        this.liveLevel = level;
      }
    );
    this.snap.route = AppSettings.getRoute();
  }

  bind(listener: () => void): void {
    this.listener = listener;
    this.lastNotifySignature = '';
  }

  /** 页面隐藏时解绑，避免往已销毁的页面上推状态 */
  unbind(): void {
    this.listener = () => {};
  }

  snapshot(): SessionSnapshot {
    // 每次返回新对象，ArkUI 的 @State 才能感知到变化
    const copy: SessionSnapshot = new SessionSnapshot();
    copy.state = this.snap.state;
    copy.stateText = this.snap.stateText;
    copy.detail = this.snap.detail;
    copy.deviceName = this.snap.deviceName;
    copy.deviceHost = this.snap.deviceHost;
    copy.devices = this.snap.devices.slice(0);
    copy.btDevices = this.snap.btDevices.slice(0);
    copy.linkKind = this.snap.linkKind;
    copy.level = this.snap.level;
    copy.kbps = this.snap.kbps;
    copy.packets = this.snap.packets;
    copy.dropped = this.snap.dropped;
    copy.seconds = this.snap.seconds;
    copy.route = this.snap.route;
    copy.gain = this.snap.gain;
    return copy;
  }

  // ── 局域网 / USB 共享网络 ──────────────────────────────

  async start(): Promise<void> {
    if (this.snap.state !== SessionState.IDLE && this.snap.state !== SessionState.ERROR) {
      return;
    }
    await this.prepare();
    this.snap.linkKind = LinkKind.LAN;
    this.setState(SessionState.DISCOVERING, '正在搜索局域网内的电脑…');
    await this.beginDiscovering();

    const lastHost: string = AppSettings.getLastHost();
    if (lastHost.length > 0 && AppSettings.isIpAddress(lastHost)) {
      const remembered: DiscoveredDevice = new DiscoveredDevice(
        AppSettings.getLastDevice(), lastHost, 0);
      const ok: boolean = await this.connectLan(remembered);
      if (ok) {
        return;
      }
    }
    // 没有历史地址或直连失败：退回搜索态，等 mDNS 发现后自动接管
    if (this.snap.devices.length > 0) {
      this.pickDevice(this.snap.devices);
      return;
    }
    this.setState(SessionState.DISCOVERING, '没找到上次的电脑，正在重新搜索…');
  }

  /** 用户在设备列表里手动选了一台：先起发现/后台，再直连这台 */
  async startWith(device: DiscoveredDevice): Promise<void> {
    if (this.snap.state !== SessionState.IDLE && this.snap.state !== SessionState.ERROR) {
      return;
    }
    await this.prepare();
    this.snap.linkKind = LinkKind.LAN;
    this.setState(SessionState.DISCOVERING, '正在准备与 ' + device.name + ' 的连接…');
    await this.beginDiscovering();
    await this.connectLan(device);
  }

  // ── 蓝牙 ──────────────────────────────────────────────

  /** 已配对的设备，电脑类排在前面 */
  listBluetoothDevices(): BtDevice[] {
    const devices: BtDevice[] = BtLink.listPairedDevices();
    this.snap.btDevices = devices;
    this.notify();
    return devices;
  }

  /**
   * 走蓝牙链路。需要先在系统设置里把手机与电脑配对。
   * Windows 端蓝牙链路是常驻监听的，手机主动连即可。
   */
  async startBluetooth(device: BtDevice): Promise<void> {
    if (this.snap.state !== SessionState.IDLE && this.snap.state !== SessionState.ERROR) {
      return;
    }
    if (this.connecting) {
      return;
    }
    this.connecting = true;
    await this.prepare();
    this.snap.linkKind = LinkKind.BLUETOOTH;
    this.snap.deviceName = device.name;
    this.snap.deviceHost = device.address;
    this.setState(SessionState.HANDSHAKING, '正在与「' + device.name + '」建立蓝牙连接…');
    await this.requestBackground();
    this.startTicker();

    let ok: boolean = false;
    try {
      const bt: BtLink = new BtLink();
      bt.onControl((message: SessionControlMessage) => {
        this.handleControl(message);
      });
      this.bt = bt;
      const sessionId: Uint8Array = newSessionId();
      ok = await bt.connect(device.address, this.snap.route, sessionId);
    } catch (err) {
      Logger.error('bluetooth connect threw: ' + JSON.stringify(err));
      ok = false;
    }

    if (!ok) {
      this.closeBluetooth();
      this.connecting = false;
      this.setState(SessionState.ERROR,
        '蓝牙连接失败。确认电脑端墨堤互联在运行、手机已与这台电脑配对，并且电脑蓝牙可见');
      return;
    }

    this.link = this.bt;
    const started: boolean = await this.audio.start(this.snap.gain, sourceForRoute(this.snap.route));
    this.connecting = false;
    if (!started) {
      this.closeBluetooth();
      this.setState(SessionState.ERROR, this.captureFailureText());
      return;
    }
    AppSettings.setLastBluetooth(device.name, device.address);
    this.resetCounters();
    this.setState(SessionState.STREAMING, '正在通过蓝牙推流到 ' + device.name);
  }

  private closeBluetooth(): void {
    const bt: BtLink | null = this.bt;
    this.bt = null;
    if (this.link === bt) {
      this.link = null;
    }
    if (bt !== null) {
      bt.close();
    }
  }

  // ── 公共控制 ──────────────────────────────────────────

  async stop(): Promise<void> {
    if (this.snap.state === SessionState.IDLE || this.snap.state === SessionState.STOPPING) {
      return;
    }
    this.setState(SessionState.STOPPING, '正在断开…');
    this.discovery.stop();
    const link: LinkSink | null = this.link;
    if (link !== null) {
      try {
        await link.disconnect(DisconnectReason.USER_STOP);
      } catch (err) {
        Logger.warn('disconnect failed: ' + JSON.stringify(err));
      }
    }
    this.closeBluetooth();
    this.link = null;
    await this.audio.stop();
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
    if (this.discoverHint >= 0) {
      clearTimeout(this.discoverHint);
      this.discoverHint = -1;
    }
    await this.releaseBackground();
    this.snap.level = 0;
    this.snap.kbps = 0;
    this.setState(SessionState.IDLE, '已断开');
  }

  async setRoute(route: number): Promise<void> {
    if (route === this.snap.route) {
      return;
    }
    const previousSource: number = this.audio.getSource();
    this.snap.route = route;
    AppSettings.setRoute(route);
    if (this.snap.state === SessionState.STREAMING && this.link !== null) {
      this.link.sendRoute(route);
      const nextSource: number = sourceForRoute(route);
      if (this.audio.isRunning() && nextSource !== previousSource) {
        const ok: boolean = await this.audio.restart(this.snap.gain, nextSource);
        if (!ok) {
          this.setState(SessionState.ERROR, this.captureFailureText());
          return;
        }
      }
    }
    this.notify();
  }

  /** 采集失败时给出能指导用户的一句话 */
  private captureFailureText(): string {
    const why: string = this.audio.getLastError();
    if (why === 'inner-permission') {
      return '没有拿到系统内录授权。这条路线需要「录屏」权限，请重新开始并在弹窗里点允许';
    }
    if (why.indexOf('inner') === 0) {
      return '系统内录启动失败（' + why + '），可以先用「虚拟麦克风」路线';
    }
    return '麦克风打开失败，请检查录音权限';
  }

  setGain(gain: number): void {
    this.snap.gain = gain;
    AppSettings.setGain(gain);
    this.audio.setGain(gain);
    this.notify();
  }

  async dispose(): Promise<void> {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    await this.stop();
    this.discovery.stop();
  }

  // ── 内部 ──────────────────────────────────────────────

  private async prepare(): Promise<void> {
    await AppSettings.init(this.context);
    this.snap.route = AppSettings.getRoute();
    this.snap.gain = AppSettings.getGain();
    this.audio.setGain(this.snap.gain);
    // 蓝牙链路不会走 beginDiscovering，这里也探一次，避免实况窗被静默跳过。
    this.liveView.probe();
  }

  private async beginDiscovering(): Promise<void> {
    await this.requestBackground();
    this.liveView.probe();
    this.pushForms();
    this.discovery.start();
    this.startTicker();
    // 8 秒还没发现电脑：换成一句能指导操作的话，避免一直停在"正在搜索"
    if (this.discoverHint >= 0) {
      clearTimeout(this.discoverHint);
    }
    this.discoverHint = setTimeout(() => {
      this.discoverHint = -1;
      if (this.snap.state === SessionState.DISCOVERING && this.snap.devices.length === 0) {
        this.setState(SessionState.DISCOVERING,
          '还没找到电脑 · 请先在这台电脑上打开墨堤互联，并确认手机与电脑在同一网络（或已蓝牙配对）');
      }
    }, 8000);
  }

  private startTicker(): void {
    if (this.tickTimer >= 0) {
      return;
    }
    this.tickTimer = setInterval(() => {
      this.tick();
    }, TICK_MS);
  }

  private resetCounters(): void {
    this.lastBytes = 0;
    this.lastPackets = 0;
    this.snap.seconds = 0;
  }

  private pickDevice(devices: DiscoveredDevice[]): void {
    let target: DiscoveredDevice = devices[0];
    const lastHost: string = AppSettings.getLastHost();
    for (let i = 0; i < devices.length; i++) {
      if (devices[i].host === lastHost) {
        target = devices[i];
        break;
      }
    }
    this.connectLan(target);
  }

  /**
   * 连接断了（换网、电脑重启、路由变了）时自动重新找电脑。
   * 不停在错误页干等：清掉记住的地址和残留设备，立刻重新搜索 + 广播探测。
   */
  private autoRecover(reason: string): void {
    Logger.info('auto recover: ' + reason);
    this.failCount++;
    if (AppSettings.getLastHost().length > 0) {
      // 记住的地址已经不在了，先忘掉，免得下次启动又白等 6 秒
      AppSettings.setLastPeer(AppSettings.getLastDevice(), '');
    }
    this.snap.devices = [];
    this.snap.deviceHost = '';
    this.snap.deviceName = '';
    this.discoverIdle = 0;
    this.lastProbeAt = 0;
    this.discovery.restart();
    if (this.failCount >= 3) {
      this.failCount = 0;
      this.setState(SessionState.ERROR,
        '试了 3 次都没连上。确认电脑端墨堤互联在运行、手机和电脑在同一网络，然后点「开始推流」重试');
      return;
    }
    this.setState(SessionState.DISCOVERING, '连接断了，正在重新搜索电脑…');
    this.probeByBroadcast();
  }

  private async connectLan(device: DiscoveredDevice): Promise<boolean> {
    if (this.connecting) {
      return false;
    }
    this.connecting = true;
    this.snap.linkKind = LinkKind.LAN;
    this.setState(SessionState.HANDSHAKING, '正在与 ' + device.name + ' 握手…');
    this.snap.deviceName = device.name;
    this.snap.deviceHost = device.host;
    this.notify();

    let ok: boolean = false;
    try {
      const sessionId: Uint8Array = newSessionId();
      ok = await this.lan.connect(device.host, this.snap.route, sessionId);
    } catch (err) {
      Logger.error('connect threw: ' + JSON.stringify(err));
      ok = false;
    }

    if (!ok) {
      this.connecting = false;
      this.autoRecover('handshake failed: ' + device.host);
      return false;
    }

    this.link = this.lan;
    const started: boolean = await this.audio.start(this.snap.gain, sourceForRoute(this.snap.route));
    this.connecting = false;
    if (!started) {
      this.link = null;
      this.lan.close();
      this.setState(SessionState.ERROR, this.captureFailureText());
      return false;
    }
    AppSettings.setLastPeer(device.name, device.host);
    this.failCount = 0;
    this.resetCounters();
    this.setState(SessionState.STREAMING, '正在推流到 ' + device.name);
    return true;
  }

  private handleControl(message: SessionControlMessage): void {
    Logger.info('control message: action=' + message.action + ' reason=' + message.reason);
    if (message.action === 1) {
      this.stop();
    }
  }

  /**
   * mDNS 在热点下可能完全不通（组播被 AP 拦截），此时用广播 HELLO 兜底：
   * 电脑端收到会回 HELLO_ACK，回复的源地址就是它的 IP。
   */
  private probeByBroadcast(): void {
    this.probing = true;
    BroadcastProbe.findComputer(this.snap.route, 1500).then((host: string | null) => {
      this.probing = false;
      if (host === null) {
        return;
      }
      if (this.snap.state !== SessionState.DISCOVERING || this.snap.devices.length > 0) {
        return;
      }
      const remembered: string = AppSettings.getLastDevice();
      const name: string = remembered.length > 0 ? remembered : host;
      Logger.info('connect via broadcast probe: ' + name + ' ' + host);
      this.connectLan(new DiscoveredDevice(name, host, AUDIO_PORT));
    }).catch((err: Error) => {
      this.probing = false;
      Logger.warn('broadcast probe rejected: ' + err.message);
    });
  }
  /** 换网检测：Wi-Fi 地址或网卡数量变了说明网络换了，旧连接不可能再通 */
  private checkNetworkChange(): void {
    let ip: string = '';
    try {
      const info = wifiManager.getIpInfo();
      ip = info.ipAddress > 0 ? SessionController.ipText(info.ipAddress) : '0';
    } catch (err) {
      ip = 'na';
    }
    const signature: string = ip;
    if (this.netSignature.length === 0) {
      this.netSignature = signature;
      return;
    }
    if (signature !== this.netSignature) {
      Logger.info('network changed: ' + this.netSignature + ' -> ' + signature);
      this.netSignature = signature;
      // 换了网就是新的机会：失败计数清零，别让上一次的死路挡住这次
      this.failCount = 0;
      if (this.snap.state === SessionState.STREAMING || this.snap.state === SessionState.HANDSHAKING) {
        this.audio.stop();
        if (this.link === this.lan) {
          this.lan.close();
        }
        this.link = null;
        this.autoRecover('network switched to ' + signature);
      }
    }
  }

  private tick(): void {
    this.netCheckTick++;
    if (this.netCheckTick >= 10) {
      this.netCheckTick = 0;
      this.checkNetworkChange();
    }
    const link: LinkSink | null = this.link;
    const audioStats: PipelineStats = this.audio.getStats();
    if (link === null) {
      this.snap.level = audioStats.level * 0.9;
      // 搜索中长时间没有任何设备：多半是换了网络（USB 共享 → 热点），旧 mDNS socket 已失效，重建一次
      if (this.snap.state === SessionState.DISCOVERING && this.snap.devices.length === 0) {
        this.discoverIdle++;
        if (this.discoverIdle >= DISCOVERY_RESTART_TICKS) {
          this.discoverIdle = 0;
          Logger.info('discovery idle too long, restarting mDNS');
          this.discovery.restart();
        }
        // mDNS 在热点下可能根本不通（组播被拦），每 4 秒再补一次广播探测
        if (!this.probing && Date.now() - this.lastProbeAt > 4000) {
          this.lastProbeAt = Date.now();
          this.probeByBroadcast();
        }
      } else {
        this.discoverIdle = 0;
      }
      this.notify();
      return;
    }
    const linkStats: LinkStats = link.getStats();
    const bytesDelta: number = linkStats.bytesSent - this.lastBytes;
    const packetDelta: number = linkStats.packetsSent - this.lastPackets;
    this.lastBytes = linkStats.bytesSent;
    this.lastPackets = linkStats.packetsSent;

    const windowSeconds: number = TICK_MS / 1000;
    this.snap.kbps = Math.round((bytesDelta * 8) / 1000 / windowSeconds);
    this.snap.packets = linkStats.packetsSent;
    this.snap.dropped = linkStats.packetsDropped + audioStats.framesDropped;
    this.snap.level = Math.max(audioStats.level * 0.9, 0);
    if (packetDelta === 0 && this.snap.state === SessionState.STREAMING) {
      this.snap.level = 0;
    }
    if (this.snap.state === SessionState.STREAMING) {
      if (packetDelta === 0) {
        this.stallTicks++;
      } else {
        this.stallTicks = 0;
        if (this.snap.detail.indexOf('声音没在动') >= 0) {
          this.snap.detail = '';
        }
      }
      // 刚开推的前几秒采集还没出帧，别误报
      if (this.stallTicks === 6 && this.snap.seconds >= 3) {
        Logger.warn('stream stalled: no packet for 3s, peer may be gone');
        this.snap.detail = '声音没在动 · 检查电脑端是否还在接收';
      }
      this.snap.seconds += windowSeconds;
      this.liveView.update(this.snap.seconds, this.snap.kbps, RouteMode.label(this.snap.route));
      if (Date.now() - this.formPushedAt > 5000) {
        this.pushForms();
      }
      if (!link.isOpen()) {
        this.audio.stop();
        if (this.link === this.lan) {
          this.lan.close();
          this.link = null;
          this.autoRecover('link closed at ' + this.snap.deviceHost);
        } else {
          this.closeBluetooth();
          this.setState(SessionState.ERROR, '蓝牙连接断了，请重新连接');
        }
      }
    }
    this.notify();
  }

  /** 页面可见性：退后台只停界面刷新，推流本身照常。 */
  setForeground(active: boolean): void {
    if (this.foreground === active) {
      return;
    }
    this.foreground = active;
    if (active) {
      this.lastNotifySignature = '';
      this.notify();
    }
  }

  private setState(state: number, detail: string): void {
    const previous: number = this.snap.state;
    this.snap.state = state;
    this.snap.stateText = SessionController.stateText(state);
    this.snap.detail = detail;
    this.notify();
    this.onStateChanged(previous, state);
  }

  /** 状态真的变了才动实况窗与桌面卡片，避免每 500ms 一次 IPC。 */
  private onStateChanged(previous: number, next: number): void {
    if (previous === next) {
      return;
    }
    if (next === SessionState.STREAMING) {
      this.liveView.start(RouteMode.label(this.snap.route));
    } else if (previous === SessionState.STREAMING) {
      this.liveView.stop();
    }
    this.pushForms();
  }

  /** 把状态推给桌面卡片（没加过卡片就直接返回）。 */
  private pushForms(): void {
    const ids: string[] = FormRegistry.list(this.context);
    if (ids.length === 0) {
      return;
    }
    Logger.info('push form x' + ids.length + ' ' + this.snap.stateText);
    const live: boolean = this.snap.state === SessionState.STREAMING;
    const data: Record<string, Object> = {
      'status': live ? '推流中' : this.snap.stateText,
      'route': RouteMode.label(this.snap.route),
      'time': live ? SessionController.clockText(this.snap.seconds) : '',
      'live': live ? '1' : '0'
    };
    const binding = formBindingData.createFormBindingData(data);
    for (let i = 0; i < ids.length; i++) {
      formProvider.updateForm(ids[i], binding).catch(() => {
        Logger.warn('form push failed: ' + ids[i]);
      });
    }
    this.formPushedAt = Date.now();
  }

  /** 把 32 位整数地址转成点分字符串，只用于网络指纹比较 */
  private static ipText(raw: number): string {
    const a: number = (raw >>> 24) & 0xff;
    const b: number = (raw >>> 16) & 0xff;
    const c: number = (raw >>> 8) & 0xff;
    const d: number = raw & 0xff;
    return a + '.' + b + '.' + c + '.' + d;
  }

  private static clockText(seconds: number): string {
    const total: number = Math.max(0, Math.floor(seconds));
    const mm: number = Math.floor(total / 60);
    const ss: number = total % 60;
    const mmText: string = mm < 10 ? '0' + mm.toString() : mm.toString();
    const ssText: string = ss < 10 ? '0' + ss.toString() : ss.toString();
    return mmText + ':' + ssText;
  }

  private static stateText(state: number): string {
    if (state === SessionState.DISCOVERING) {
      return '搜索中';
    }
    if (state === SessionState.HANDSHAKING) {
      return '握手中';
    }
    if (state === SessionState.STREAMING) {
      return '推流中';
    }
    if (state === SessionState.ERROR) {
      return '连接失败';
    }
    if (state === SessionState.STOPPING) {
      return '正在停止';
    }
    return '未连接';
  }

  private async requestBackground(): Promise<void> {
    if (this.backgroundRunning) {
      return;
    }
    try {
      const target: Want = {
        bundleName: 'com.modi.connect.client',
        abilityName: 'EntryAbility'
      };
      const info: wantAgent.WantAgentInfo = {
        wants: [target],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_RECORDING, agent);
      this.backgroundRunning = true;
      Logger.info('background task started');
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('background task unavailable: ' + error.code);
    }
  }

  private async releaseBackground(): Promise<void> {
    if (!this.backgroundRunning) {
      return;
    }
    this.backgroundRunning = false;
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
      Logger.info('background task stopped');
    } catch (err) {
      Logger.warn('background task stop failed: ' + JSON.stringify(err));
    }
  }

  /**
   * 只在界面真的会变时叫醒页面。
   * 空闲（未连接）时每 500ms 无条件刷新会让整页反复重建，
   * 应用市场那条「滑动响应时延」就是这么被测出来的。
   */
  private notify(): void {
    if (!this.foreground) {
      return;
    }
    const signature: string = this.snap.state + '|' + this.snap.stateText + '|' + this.snap.detail +
      '|' + this.snap.devices.length + '|' + this.snap.deviceName + '|' + this.snap.deviceHost +
      '|' + this.snap.kbps + '|' + this.snap.packets + '|' + this.snap.level.toFixed(3) +
      '|' + this.snap.seconds + '|' + this.snap.dropped + '|' + this.snap.route + '|' + this.snap.gain +
      '|' + this.snap.linkKind + '|' + this.snap.btDevices.length;
    if (signature === this.lastNotifySignature) {
      return;
    }
    this.lastNotifySignature = signature;
    this.listener();
  }
}