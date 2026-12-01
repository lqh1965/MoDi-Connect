# 上架推进手册（AGC 逐页操作）

> 这份文档对应「材料已经准备好、接下来要在 AppGallery Connect 里点完」的阶段。
> 工程侧要改的东西、商店文案、审核备注都已经在 [submission-kit.md](./submission-kit.md) 里，
> 这里只讲**你在浏览器里要做的动作**。

我（AI 助手）能做的到这一步为止：签名脚本、体检脚本、文案、截图、隐私政策页。再往后有三个动作必须有真人：

1. **实名认证**（人脸 + 身份证）
2. **AGC 登录**（账号密码 + 可能的短信验证）
3. **版权材料上传**（软著证书或授权书扫描件，需要法律责任主体）

除此之外的操作，我都可以在命令行里替你执行——包括签名和产物校验。

---

## 0. 先确认三件事

| 事项 | 怎么确认 | 没有会怎样 |
| --- | --- | --- |
| 实名认证 | AGC 右上角头像 → 「开发者中心」→ 若显示「已认证」即可 | 无法创建应用 |
| 上架主体 | 个人 / 企业 | 影响能申请哪些权益（个人没有实况窗等企业权益） |
| 版权材料 | 软著证书，或原作者授权书 | 提审被驳回（这是最常见的驳回原因） |

个人信息与授权书模板见 [authorization-letter.md](./authorization-letter.md)。

---

> **包名坑（实测踩过）**：AGC 禁止把 `harmony`、`harmonyos`、`ohos`、`system` 等保留字作为**独立段**，`com.modi.connect.harmony` 会被直接拒。本项目已改用 `com.modi.connect.client`。
> 包名建议一次定死：`<反向域名>.<产品>.<角色>`，别把平台名写进最后一段。

## 1. 创建应用

1. 打开 <https://developer.huawei.com/consumer/cn/service/josp/agc/index.html>
2. 左侧「我的应用」→ 右上「新建应用」
3. 填写（照抄 submission-kit.md 第 1 节）：

   - 应用名称：`墨堤互联`
   - 应用包名：`com.modi.connect.client`
   - 应用分类：工具 → 实用工具
   - 默认语言：简体中文
   - 是否上架：是

4. 保存后记下 **APP ID**（形如 `11xxxxxxx`），后面生成证书要用。

> 包名必须完全一致。改包名等于改应用身份，之前生成的证书全部作废。

---

## 2. 生成发布证书与 Profile

进入「证书、APP ID 和 Profile」→「证书」→「新建证书」。

### 2.1 先在本地生成密钥与 CSR

```powershell
cd D:\modi-harmony
& 'C:\Program Files\Huawei\DevEco Studio\jbr\bin\java.exe' -jar `
  'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar' `
  generate-keypair -keyAlias release -keyAlg ECC -keySize NIST-P-256 `
  -keystoreFile D:\keys\release.p12 -keystorePwd '你的密钥库口令' -keyPwd '你的密钥口令'
```

```powershell
& 'C:\Program Files\Huawei\DevEco Studio\jbr\bin\java.exe' -jar `
  'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar' `
  generate-csr -keyAlias release -keyPwd '你的密钥口令' `
  -subject "C=CN,O=个人开发者,OU=MoDi Connect,CN=墨堤互联" `
  -signAlg SHA256withECDSA -keystoreFile D:\keys\release.p12 `
  -keystorePwd '你的密钥库口令' -outFile D:\keys\release.csr
```

> `D:\keys\` 目录自己建。**密钥库文件和两个口令要备份好**，丢了就无法再给这个应用发新版，只能重新申请证书（旧版本还能用）。

### 2.2 在 AGC 上传 CSR

「证书」→「新建证书」→ 类型选 **发布证书** → 上传 `D:\keys\release.csr` → 下载 `.cer`（保存为 `D:\keys\release.cer`）。

### 2.3 创建发布 Profile

「Profile」→「新建 Profile」→ 类型 **发布** → 选择刚建的证书 + 应用包名 → 下载 `.p7b`（保存为 `D:\keys\release.p7b`）。

---

## 3. 打包并签名

> **2026-11-30 补充**：AGC 上传的是 **`.app`**（App Pack），不是 `.hap`。
> 一条命令出包：`scripts\build-app-pack.ps1`（构建 → 签 hap → 换包 → 签 .app → 体检），
> 细节见 `submission-kit.md` 第 6 节。


```powershell
# 1) 构建 release 包（产物是未签名的）
cd D:\modi-harmony
.\scripts\build-cli.ps1 -BuildMode release

# 2) 用 AGC 下发的证书签名
.\scripts\sign-release.ps1 `
  -CertFile   D:\keys\release.cer `
  -ProfileFile D:\keys\release.p7b `
  -Keystore   D:\keys\release.p12 `
  -KeyAlias   release `
  -KeystorePwd '密钥库口令' -KeyPwd '密钥口令' `
  -InputHap   D:\modi-harmony\entry\build\default\outputs\default\entry-default-unsigned.hap `
  -OutHap     D:\keys\墨堤互联-1.0.0.hap
```

脚本跑完会自动调用 `verify-hap.ps1` 体检。看到这两行才算合格：

```
签名      : 有签名
Profile   : release
结论：这一份可以传到应用市场。
```

常见错误：

| 报错 | 原因 | 处理 |
| --- | --- | --- |
| `-appCertFile should input a cert chain file` | AGC 下载的 `.cer` 只有叶子证书 | 改用 DevEco「Project Structure → Signing Configs」选 Release 生成配置，再 Build |
| `9568257 fail to verify pkcs7` | 用的是 debug 证书 | 换发布证书 |
| `Profile 是 debug 类型` | 签名时用了 `.sign/` 里自动生成的那份 | 用 AGC 下载的 release.p7b |

---

## 4. 上传 HAP

AGC 左侧「我的应用」→ 选中「墨堤互联」→「版本管理」→「发布前置」→「上传软件包」。

- 上传 `D:\keys\墨堤互联-1.0.0.hap`
- 上传成功后会显示「软件包已解析」，版本号自动识别为 1.0.0 (1000000)
- 如果提示「包名与创建应用时不一致」，说明 `AppScope/app.json5` 里的 `bundleName` 被改过

---

## 5. 填写商店信息

「版本管理」→「准备提交」页里逐项填，内容全部在 [submission-kit.md](./submission-kit.md)：

| 页面 | 填什么 | 文档位置 |
| --- | --- | --- |
| 应用信息 | 应用介绍、一句话简介 | 第 1 节 |
| 应用截图 | `docs/screenshots/` 下 6 张 | 第 5 节 |
| 隐私政策 | `https://lqh1965.github.io/MoDi-Connect/privacy.html` | 第 4 节 |
| 权限使用说明 | 麦克风/蓝牙/振动逐条 | 第 2 节 |
| 审核备注 | 备案理由 + 测试路径 | 第 3 节 |
| 版权信息 | 软著证书 或 授权书 | 第 7 节 |
| 内容分级 | 按实际填（本应用无内容） | — |

> 备案：本应用无服务器、无账号、不做内容分发，通信仅在「你的手机 ↔ 你自己的电脑」之间。
> 在备案信息里选「不涉及互联网信息服务」，并在审核备注里写明理由。

---

## 6. 提交审核

全部填完后「提交审核」，通常 1–3 个工作日。

被驳回时看「审核意见」，常见三类：

| 驳回理由 | 怎么改 |
| --- | --- |
| 缺少隐私政策 / 政策与实际不符 | 检查 policy 里的八节是否覆盖所有权限；确保首启弹窗真的存在（已在 `pages/Index.ets` 的 `PrivacyGate` 里） |
| 相机/麦克风用途说明不清晰 | 权限说明里写清楚「什么时候用、用来做什么、不给会怎样」 |
| 缺乏版权材料 | 补软著或授权书 |

---

## 7. 我能替你做的那部分

| 动作 | 我能不能做 | 怎么触发 |
| --- | --- | --- |
| 构建 release 包 | ✅ | `.\scripts\build-cli.ps1 -BuildMode release` |
| 用证书签名 | ✅ | `.\scripts\sign-release.ps1 ...` |
| 产物体检 | ✅ | `.\scripts\verify-hap.ps1 -HapFile ...` |
| 改文案 / 截图 | ✅ | 告诉我改哪句 |
| 创建 AGC 应用 | ❌ | 需要登录 |
| 生成证书（上传 CSR） | ❌ | 需要登录 |
| 上传软件包 | ❌ | 需要登录 |
| 提交审核 | ❌ | 需要登录 + 法律责任 |

---

## 附：发布签名实战记录（2026-11-30 实测通过）

这一节记录把 release HAP 真正签出来时踩的两个坑，照着做可以少走一次弯路。

### 坑 1：AGC 下载的 `.cer` 是「根 → 中间 → 叶子」，而工具要「叶子在最前」

AGC 证书页点「下载」得到的是一个 **证书链文件**（3 张证书），顺序是：

```
[0] Huawei CBG Root CA G2            ← 根
[1] Huawei CBG Developer Relations CA G2  ← 中间
[2] CN="你的名字(账号ID)\Release"      ← 叶子（这张才和你本地 p12 配对）
```

`hap-sign-tool sign-app` 要求叶子在最前，直接拿原文件会报
`ERROR: 11111002 Certificates error`（提示「check whether the keyAlias is correct」，容易误判成密钥错了）。

**不要手工改文件**：`scripts/sign-release.ps1` 已内置自动重试——先按原顺序签，失败就把证书块倒序再签一次。

### 坑 2：验证证书是否配对时，别拿第一张证书比

`.cer` 里第一张是**根 CA**，它的公钥和你无关。判断证书是否和本地密钥配对，要看**叶子证书**（subject 里带你名字和 `Release` 的那张）：

```powershell
# 列出链里每张证书的 subject 和公钥指纹
java -Dfile.encoding=UTF-8 -cp D:\工作1\.dsh-tmp\pubkey Certs D:\keys\modi2.cer
# 再用 PubKey 比较叶子（第 3 张）和 p12 的公钥
```

### 一次成功的签名

```powershell
powershell -ExecutionPolicy Bypass -NoProfile -File D:\工作1\modi-harmony\scripts\sign-release.ps1 `
  -CertFile   D:\keys\modi2.cer `
  -ProfileFile D:\keys\modi2Release.p7b `
  -Keystore   D:\keys\release.p12 `
  -KeyAlias   release `
  -KeystorePwd '<密钥库口令>' -KeyPwd '<密钥口令>' `
  -InputHap   D:\modi-harmony\entry\build\default\outputs\default\entry-default-unsigned.hap `
  -OutHap     D:\工作1\dist\release\modi-harmony-1.0.0-release-signed.hap
```

产物体检（`scripts/verify-hap.ps1`）：

```
签名      : 有签名
Profile   : release
包名      : com.modi.connect.client
版本      : 1.0.0 (1000000)
API       : min 260000026 / target 260001026
结论：这一份可以传到应用市场。
```

> 注意：release 签名的包 **不能用 hdc 安装**（会报 `9568322 signature verification failed due to not trusted app source`），这是正常的——它只能走应用市场。

---

## 附：换 Release SDK 的正确姿势（避免"beta 版 API"被驳回）

1. 装 DevEco Studio **Release** 版（与 Beta 版并存，装在另一个目录即可）；
2. 构建时把 `-DevEcoHome` 指向 Release 版：
   `powershell -File scripts\build-cli.ps1 -DevEcoHome "D:\DevEco Studio" -BuildMode release`；
3. 用 `scripts\build-app-pack.ps1 -DevEcoHome "D:\DevEco Studio"` 重新签 `.app`；
4. 解包检查 `module.json` 的 `apiReleaseType` 是否为 `Release`（这是 AGC 唯一看的字段）。
