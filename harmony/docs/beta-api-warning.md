# 应用市场的「使用了 HarmonyOS beta 版本的 API」告警

## 现象

上传 `.app` 时弹出：

> 经检测发现，您的应用使用了 HarmonyOS beta 版本的 API。
> 修改建议：为提升消费者使用体验，请使用 HarmonyOS release 版本的 API 开发应用，申请上架。

## 根因

告警不是看你写了什么代码，而是看**打包用的 SDK**。HAP 里的 `module.json` 有两个字段直接抄自 SDK：

```json
"app": { "apiReleaseType": "Beta1", "compileSdkVersion": "26.0.1.120", ... }
```

只要 SDK 目录里的 `sdk-pkg.json` 写着 `"releaseType": "Beta1"`，打出来的包就是 `apiReleaseType: Beta1`，应用市场一律拦下。

本机原来只有一个 SDK：

| IDE | SDK 路径 | 版本 | releaseType |
| --- | --- | --- | --- |
| `C:\Program Files\Huawei\DevEco Studio` | `sdk\default` | 26.0.1.120 | **Beta1** |
| `D:\DevEco Studio` | `sdk\default` | 26.0.1.130 | **Release** |

两个 IDE 都能打开工程，所以「用哪个 IDE 出包」决定了包能不能上架。

## 正确做法

用 **Release 版 IDE**（本机 `D:\DevEco Studio`）打开工程再打包，或直接用脚本：

```powershell
# 出调试包
powershell -ExecutionPolicy Bypass -File .\scripts\build-cli.ps1 -DevEcoHome 'D:\DevEco Studio'

# 出上架包
powershell -ExecutionPolicy Bypass -File .\scripts\build-app-pack.ps1 `
  -DevEcoHome 'D:\DevEco Studio' `
  -CertFile 'D:\keys\app-chain.pem' -ProfileFile 'D:\keys\modi2Release.p7b' `
  -Keystore 'D:\keys\release.p12' -KeyAlias 'release' `
  -KeystorePwd 'MoDiaaLSVNzYHLZkQB' -KeyPwd 'MoDiaaLSVNzYHLZkQB'
```

两个脚本的 `-DevEcoHome` 默认值已改成 `D:\DevEco Studio`。

## 自查方法（出包后 10 秒确认）

```powershell
# 解出 .app 里的 hap，读 module.json
$tmp = "$env:TEMP\hapchk"; New-Item -ItemType Directory -Force $tmp | Out-Null
Copy-Item .\dist\release\modi-harmony-1.0.0-release-signed.app "$tmp\a.app"
Push-Location $tmp
jar xf a.app; jar xf entry-default.hap module.json
(Get-Content module.json -Raw | ConvertFrom-Json).app | Select-Object apiReleaseType, compileSdkVersion
Pop-Location
```

期望输出：

```
apiReleaseType    compileSdkVersion
Release           26.0.1.130
```

若还是 `Beta1`，说明用的还是 C 盘那个 IDE / SDK。

## 注意

- **不要**手改包里的 `module.json` 去骗过检查：签名会失效，而且 beta SDK 编出的代码有没有用到 beta 接口你并不清楚，真机 crash 会变成线上事故。
- 换 SDK 后 API 版本号没变（`minAPIVersion` 仍是 `260000026`），设备兼容性不受影响；本机 `SGT-AL10 / OpenHarmony-7.0.0.111 / API26` 上已用 Release SDK 的包跑通推流。
- 若将来 C 盘 IDE 升级到 Release 版，两个 IDE 就没有区别了；判断方法始终是看 `sdk\default\sdk-pkg.json` 的 `releaseType`。
