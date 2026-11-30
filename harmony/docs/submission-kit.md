# 上架提交材料包（AppGallery Connect）

这份文件是「照着填、照着传」用的。左边是 AGC 的栏目名，右边是可以直接粘的文案。

- 应用：墨堤互联（MoDi Connect for HarmonyOS）
- 包名：`com.modi.connect.client`
- 版本：1.0.0（versionCode 1000000）
- 生成日期：2026-11-30

---

## 1. 应用基本信息

| AGC 栏目 | 填写内容 |
| --- | --- |
| 应用名称 | 墨堤互联 |
| 应用包名 | `com.modi.connect.client`（不能用含 `harmony` 独立段的包名，AGC 会拒） |
| 软件包类型 | APP（HarmonyOS） |
| 支持设备 | 手机、平板、2in1 |
| 默认语言 | 简体中文 |
| 应用分类 | 工具 → 实用工具 |
| 一句话简介（≤80 字） | 把手机里的声音，用局域网或蓝牙送到你自己的电脑上，变成电脑扬声器或一支虚拟麦克风。 |
| 关键词 | 音频互联 手机麦克风 局域网串流 虚拟麦克风 蓝牙传声 |

### 应用介绍（详细描述，可直接粘贴）

> 墨堤互联（MoDi Connect）是一个纯本地的音频互联工具：它把手机上正在播放的声音、或者你对着手机说的话，实时送进你自己的 Windows 电脑，电脑端可以选择从扬声器放出来，也可以把手机当成一支麦克风。
>
> 【怎么用】
> 1. 电脑上运行墨堤互联的 Windows 接收端（开源项目 MoDi-Connect）；
> 2. 手机与电脑连同一个 Wi-Fi（或直接走蓝牙），在应用里选好「声音去哪儿」；
> 3. 点「开始推流」，手机的声音就过去了。
>
> 【四条声音路线】
> · 电脑扬声器：手机上的音乐、视频，从电脑音箱放出来；
> · 混音监听：电脑和手机同时出声，边放边听；
> · 虚拟麦克风：电脑把手机当成一支麦克风，会议、直播都能用；
> · 整活通道：把手机声音塞进会议或游戏语音。
>
> 【四条连接方式】
> · 局域网：同一 Wi-Fi 下自动发现电脑，也可以直接填电脑 IP；
> · 蓝牙：与已配对的电脑点对点直连，不需要 Wi-Fi；
> · 扫码：扫电脑端二维码直接连；
> · USB：数据线共享网络，走有线更稳。
>
> 【没有服务器】
> 本应用没有账号、没有云服务、不上传任何数据。声音只在你的手机和你的电脑之间走，关掉就彻底结束。
>
> 【技术指标】
> 48 kHz 采样、Opus 编码、20 ms 一帧、约 128 kbps，端到端延迟通常在几十毫秒量级。

---

## 2. 权限使用说明

AGC 的「权限使用说明」要逐条解释，下面这段按权限分段，可直接粘贴：

> **麦克风（ohos.permission.MICROPHONE）**
> 用途：采集用户对着手机说的话，编码后发送给用户自己的电脑。
> 触发时机：仅在用户点击「开始推流」时申请；停止推流即停止采集。
> 拒绝后果：无法推流，应用会提示「没有麦克风权限，无法开始推流」，其他界面仍可浏览。
>
> **蓝牙（ohos.permission.ACCESS_BLUETOOTH）**
> 用途：与用户已配对的电脑建立蓝牙串口音频通道。
> 触发时机：仅在用户点击「蓝牙」链路并选择设备时申请。
> 拒绝后果：蓝牙链路不可用，用户仍可使用局域网链路。
>
> **振动（ohos.permission.VIBRATE）**
> 用途：按钮点击与推流状态切换的触感反馈。
> 触发时机：无弹窗，系统级权限。
> 拒绝后果：无反馈，不影响功能。
>
> **网络（ohos.permission.INTERNET、ohos.permission.GET_NETWORK_INFO）**
> 用途：局域网内通过 mDNS 发现电脑、建立 UDP/蓝牙连接。
> 说明：只在本地网络通信，不访问互联网服务器。
>
> **后台运行（ohos.permission.KEEP_BACKGROUND_RUNNING）**
> 用途：用户切到其他应用时保持推流不中断，状态栏会显示「墨堤互联正在运行」的长时任务提示。
> 拒绝后果：切后台后推流可能被系统回收。
>
> **系统内录（通过系统 AVScreenCapture 授权弹窗，非清单权限）**
> 用途：把手机正在播放的声音送给电脑。
> 触发时机：用户选择「电脑扬声器」「混音监听」「整活通道」路线时，由系统弹窗单独征求同意。
> 说明：不录屏、不保存画面、不上传。

---

## 3. 审核备注（可直接粘贴）

> **一、本应用不涉及互联网信息服务**
> 应用无服务器、无账号体系、无内容分发。所有通信都发生在「用户手机」与「用户自己的电脑」之间：局域网通过 mDNS + UDP 点对点，蓝牙通过 RFCOMM 点对点。应用不向任何第三方服务器发送数据，也不从互联网拉取内容。因此备案信息选择「不涉及互联网信息服务」，请审核老师知悉。
>
> **二、审核测试路径（无需电脑也能走完主要流程）**
> 1. 首次启动出现「隐私与权限」弹窗，点「查看完整《隐私政策》」可进入政策页，返回后点「同意并继续」；
> 2. 主界面点击「开 始 推 流」，此时才弹出麦克风授权，允许后进入「搜索中」（本机没有装电脑端接收端，所以会一直搜索，这是预期行为）；
> 3. 点击顶部「蓝牙」，面板会列出手机已配对的设备（若手机没有配对过电脑，列表为空，属正常）；
> 4. 点击顶部「USB」「扫码」可查看对应引导面板与系统扫码页；
> 5. 底部「我的」→「关于」可看到版本号、隐私政策入口、联系邮箱；「探测协议」页会跑一遍协议自检，13 项全部显示 PASS（不联网、不采集）。
>
> **三、声音采集的可见性**
> 推流开始后状态栏会出现长时任务胶囊，应用内实时显示码率与已发送帧数，点「停 止 推 流」或从最近任务划掉应用即停止采集。
>
> **四、内容合规**
> 应用不含用户生成内容、不含社交功能、不含支付、不含广告。

---

## 4. 隐私政策 URL

**已经部署好了，直接用这个地址：**

> **https://lqh1965.github.io/MoDi-Connect/privacy.html**

（仓库 `docs/` 目录 + GitHub Pages，分支 `main`、目录 `/docs`；首页 <https://lqh1965.github.io/MoDi-Connect/>）

本地对应文件：`docs/privacy.html`（单文件，无外部依赖）、`harmony/docs/privacy-policy.html`、`harmony/docs/privacy-policy.md`（纯文本版）。

如果以后要换域名或自托管，以下方式也可以，任选其一：

1. **GitHub Pages**：在 `lqh1965/MoDi-Connect` 仓库 Settings → Pages 里选分支 `main`、目录 `/docs`，再把 `harmony/docs/privacy-policy.html` 复制成仓库根目录的 `docs/privacy.html`，得到 `https://lqh1965.github.io/MoDi-Connect/privacy.html`；
2. **Gitee Pages / 自己的博客**：把 html 丢上去，拿到 URL；
3. **任意静态托管**（Cloudflare Pages、Vercel）拖一个文件即可。

填到 AGC 的「隐私政策 URL」一栏即可；应用内「关于 → 隐私政策」是本地页面，满足「应用内可查看」的要求。

---

## 5. 截图与素材

`harmony/docs/screenshots/` 下六张，均为真机 1320×2848：

| 文件 | 内容 | 建议用途 |
| --- | --- | --- |
| `01-主界面.jpeg` | 主界面，未连接 | 首图 / 商店首屏 |
| `02-推流中.jpeg` | 蓝牙推流中，实时 54 kbps | 展示核心能力 |
| `03-隐私弹窗.jpeg` | 首启隐私同意 | 合规示意（可不放商店） |
| `04-隐私政策.jpeg` | 隐私政策页 | 合规示意（可不放商店） |
| `05-关于.jpeg` | 关于页、版本与许可 | 补充 |
| `06-桌面卡片.jpeg` | 桌面服务卡片 | 展示鸿蒙特有能力 |

商店首图建议用 `02-推流中.jpeg`；应用图标用 `AppScope/resources/base/media/app_icon.png`（1024×1024，不透明）。

---

## 6. 出正式签名包（Release）

> 完整逐页操作见 [agc-walkthrough.md](./agc-walkthrough.md)；签名与体检已脚本化：
> `scripts/sign-release.ps1`、`scripts/verify-hap.ps1`。


当前工程里的签名是**调试证书**，Profile 里写死了本机 UDID，只能自己装。上架必须换成发布证书：

1. AGC →「证书、APP ID 和 Profile」→ 新建 **发布证书**（.cer）与 **发布 Profile**（.p7b，类型选 Release，绑定上面的 APP ID）；
2. 把 .cer / .p7b / .p12 放到 `harmony/signature/`（已在 `.gitignore` 里，不会误提交）；
3. 编辑 `harmony/build-profile.json5`，在 `signingConfigs` 里填：
   ```json5
   {
     "name": "release",
     "type": "HarmonyOS",
     "material": {
       "certpath": "./signature/modi-release.cer",
       "storePassword": "<加密口令>",
       "keyAlias": "modi",
       "keyPassword": "<加密口令>",
       "profile": "./signature/modi-release.p7b",
       "signAlg": "SHA256withECDSA",
       "storeFile": "./signature/modi.p12"
     }
   }
   ```
   并把 `products[0].signingConfig` 改成 `"release"`；
4. 在 DevEco 里 `Build → Generate Key and CSR` 生成密钥对与 CSR，上传到 AGC 换取发布证书——这一步在 IDE 内完成最稳；
5. 出包：
   ```powershell
   $env:DEVECO_SDK_HOME = "C:\Program Files\Huawei\DevEco Studio\sdk"
   node "$env:DEVECO_SDK_HOME\..\tools\hvigor\bin\hvigorw.js" --mode module -p product=default -p buildMode=release assembleHap
   ```
   产物在 `entry/build/default/outputs/default/entry-default-signed.hap`；
6. 上传到 AGC 时选择「HarmonyOS 应用包」，AGC 会自动校验签名与 Profile 是否匹配。

> 现在仓库里已经能出 **未签名** 的 release 包（本机实测 2,319,691 字节，SHA256 `40BABCF2BB6F3C62B7BD3582922196A6C0B955D069434FD967A7C718EDB4FDB9`），可以先拿它验证 release 编译没有优化相关的崩溃；只是不能直接安装或上传。

---

## 7. 版权材料

AGC 要求提供以下之一：

- 软件著作权登记证书（最稳）；或
- 电子版权认证（如易版权、DCI）；或
- 若有授权关系，提供**授权书**（软著登记人 → 上架主体）。

本项目是 GPL-3.0 开源项目的鸿蒙端适配，已获原作者授权：

- 授权人：墨堤互联原作者（GitHub `LaoYinBai`）
- 被授权人：（填写上架主体，即 AGC 账号实名主体）
- 授权范围：本项目鸿蒙端（`harmony/` 目录）的应用名称、图标、协议实现的使用与分发
- 授权材料形式：签字/盖章的授权书扫描件 + 原作者 GitHub 仓库链接

---

## 8. 提审前自检

- [ ] `AppInfo.CONTACT_EMAIL` 是可收信的真实邮箱（当前 `13066641941@139.com`）
- [ ] 隐私政策 URL 可在无痕窗口打开
- [ ] 应用内「关于」能打开隐私政策页
- [ ] 首次安装启动会弹隐私弹窗；点「不同意」会退出
- [ ] 冷启动不申请任何权限；点「开始推流」才弹出麦克风授权
- [ ] 拒绝麦克风后有明确提示，应用不崩
- [ ] 发布证书 + 发布 Profile 已配好，签名包能装到一台非本机设备上
- [ ] 截图与图标已按 AGC 尺寸要求上传
- [ ] 版权材料（软著 / 电子版权 / 授权书）已备齐
- [ ] 应用分类、内容分级、年龄分级如实填写