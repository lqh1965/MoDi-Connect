/*
 * MoDi Connect 鸿蒙版 —— 广播探测
 * Copyright (C) 2026 Silvite
 * Licensed under GPL-3.0-or-later.
 */

import { connection, socket } from '@kit.NetworkKit';
import { wifiManager } from '@kit.ConnectivityKit';
import { Logger } from '../util/Logger';
import { HANDSHAKE_PORT, LinkType, Packet, PacketType, encodePacket, tryDecodePacket } from '../protocol/Protocol';
import { encodeHelloPayload, matchesHelloAck, newSessionId } from '../protocol/Messages';

/**
 * 换网之后 mDNS 经常静默失效（旧 socket 还绑在已经消失的网卡上，或热点关闭了组播）。
 * 这里改用最粗暴但最可靠的办法：往 255.255.255.255:12347 广播一个 HELLO，
 * 电脑端如果是我们在找的那个对端，就会回一个 HELLO_ACK —— 回复的源地址就是它的 IP。
 *
 * 一次探测约 1.2 秒，失败返回 null，调用方可以每几秒重试一次。
 */
export class BroadcastProbe {
  private static readonly BROADCAST_ADDRESS: string = '255.255.255.255';
  private static readonly SEND_ROUNDS: number = 3;
  private static readonly SEND_INTERVAL_MS: number = 300;
  private static readonly GUESS_TARGETS: string[] = ['192.168.43.255', '192.168.137.255', '192.168.42.255', '172.20.10.255', '192.168.1.255', '192.168.0.255', '10.0.0.255'];

  static async findComputer(route: number, timeoutMs: number): Promise<string | null> {
    const sessionId: Uint8Array = newSessionId();
    const payload: Uint8Array = encodeHelloPayload(route, sessionId, null);
    const packet: Packet = new Packet(PacketType.HELLO, LinkType.WIFI_LAN, 0, payload);
    const bytes: Uint8Array = encodePacket(packet);

    const udp: socket.UDPSocket = socket.constructUDPSocketInstance();
    let settled: boolean = false;
    let timer: number = -1;

    const discovered: Promise<string | null> = new Promise<string | null>((resolve: (value: string | null) => void) => {
      const finish = (host: string | null): void => {
        if (settled) {
          return;
        }
        settled = true;
        resolve(host);
      };
      udp.on('message', (info: socket.SocketMessageInfo) => {
        if (settled) {
          return;
        }
        const reply: Packet | null = tryDecodePacket(new Uint8Array(info.message));
        if (reply === null || reply.type !== PacketType.HELLO_ACK) {
          return;
        }
        if (!matchesHelloAck(reply.payload, sessionId)) {
          return;
        }
        const host: string = info.remoteInfo.address;
        Logger.info('broadcast probe found peer ' + host);
        finish(host);
      });
      timer = setTimeout(() => finish(null), timeoutMs);
    });

    try {
      await udp.bind({ address: '0.0.0.0', port: 0, family: 1 });
      const extra: socket.UDPExtraOptions = { broadcast: true };
      await udp.setExtraOptions(extra);
      const targets: string[] = await BroadcastProbe.collectTargets();
      if (!BroadcastProbe.loggedTargets) {
        BroadcastProbe.loggedTargets = true;
        Logger.info('broadcast probe targets: ' + targets.join(', '));
      }
      const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      for (let round = 0; round < BroadcastProbe.SEND_ROUNDS; round++) {
        if (settled) {
          break;
        }
        for (let t = 0; t < targets.length; t++) {
          const target: socket.NetAddress = { address: targets[t], port: HANDSHAKE_PORT, family: 1 };
          try {
            await udp.send({ data: data, address: target });
          } catch (err) {
            Logger.warn('broadcast probe send failed (' + targets[t] + '): ' + JSON.stringify(err));
          }
        }
        await BroadcastProbe.delay(BroadcastProbe.SEND_INTERVAL_MS);
      }
    } catch (err) {
      Logger.warn('broadcast probe setup failed: ' + JSON.stringify(err));
    }

    const host: string | null = await discovered;
    if (timer !== -1) {
      clearTimeout(timer);
    }
    try {
      udp.off('message');
    } catch (err) {
      Logger.warn('broadcast probe off failed: ' + JSON.stringify(err));
    }
    try {
      await udp.close();
    } catch (err) {
      Logger.warn('broadcast probe close failed: ' + JSON.stringify(err));
    }
    return host;
  }

  private static loggedTargets: boolean = false;

  /**
   * 手机同时连着蜂窝网时，255.255.255.255 会从默认网卡发出去，局域网里根本收不到。
   * 所以要从各个网络接口的 IP + 掩码算出「子网定向广播地址」，逐个发一遍。
   */
  private static async collectTargets(): Promise<string[]> {
    const targets: string[] = [BroadcastProbe.BROADCAST_ADDRESS];
    // 开热点时手机处于 AP 模式，STA 的 IP 是 0，枚举接口也拿不到地址；
    // 这里补上常见热点网段的定向广播地址，路由器会自己丢掉不属于本网的包。
    for (let g = 0; g < BroadcastProbe.GUESS_TARGETS.length; g++) {
      if (targets.indexOf(BroadcastProbe.GUESS_TARGETS[g]) < 0) {
        targets.push(BroadcastProbe.GUESS_TARGETS[g]);
      }
    }
    const wifiCast: string | null = BroadcastProbe.wifiBroadcast();
    if (wifiCast !== null) {
      targets.push(wifiCast);
      Logger.info('broadcast probe wifi subnet: ' + wifiCast);
    }
    try {
      const nets: connection.NetHandle[] = await connection.getAllNets();
      for (let i = 0; i < nets.length; i++) {
        try {
          const props: connection.ConnectionProperties = await connection.getConnectionProperties(nets[i]);
          const links: connection.LinkAddress[] = props.linkAddresses;
          for (let k = 0; k < links.length; k++) {
            const address: string = links[k].address.address;
            if (address.indexOf('.') < 0) {
              continue;
            }
            const cast: string | null = BroadcastProbe.broadcastOf(address, links[k].prefixLength);
            if (cast !== null && targets.indexOf(cast) < 0) {
              targets.push(cast);
            }
          }
        } catch (err) {
          Logger.warn('broadcast probe net props failed: ' + JSON.stringify(err));
        }
      }
    } catch (err) {
      Logger.warn('broadcast probe getAllNets failed: ' + JSON.stringify(err));
    }
    return targets;
  }

  /** 直接用 Wi-Fi 的 IP 与掩码算出子网广播地址，不依赖 netmanager 的接口枚举。 */
  private static wifiBroadcast(): string | null {
    try {
      const info: wifiManager.IpInfo = wifiManager.getIpInfo();
      const ip: number = info.ipAddress >>> 0;
      const mask: number = info.netmask >>> 0;
      if (ip === 0 || mask === 0) {
        return null;
      }
      const cast: number = (ip | ((~mask) >>> 0)) >>> 0;
      return ((cast >>> 24) & 255) + '.' + ((cast >>> 16) & 255) + '.' + ((cast >>> 8) & 255) + '.' + (cast & 255);
    } catch (err) {
      Logger.warn('wifi ip info failed: ' + JSON.stringify(err));
      return null;
    }
  }

  private static broadcastOf(ip: string, prefix: number): string | null {
    if (prefix < 8 || prefix > 30) {
      return null;
    }
    const parts: string[] = ip.split('.');
    if (parts.length !== 4) {
      return null;
    }
    let value: number = 0;
    for (let i = 0; i < 4; i++) {
      const octet: number = Number.parseInt(parts[i], 10);
      if (Number.isNaN(octet)) {
        return null;
      }
      value = value * 256 + octet;
    }
    const mask: number = (0xFFFFFFFF << (32 - prefix)) >>> 0;
    const cast: number = (value | ((~mask) >>> 0)) >>> 0;
    return ((cast >>> 24) & 255) + '.' + ((cast >>> 16) & 255) + '.' + ((cast >>> 8) & 255) + '.' + (cast & 255);
  }

  private static delay(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, ms);
    });
  }
}