<#
  build-app-pack.ps1 —— 打应用市场用的 .app（App Pack）

  为什么需要这个脚本：
    AGC 上传的是 .app（App Pack），不是 .hap。hvigor 想直接产出「发布证书签名的 .app」时，
    要求 build-profile.json5 里的口令是 DevEco 的加密串（长度 ≥32），明文口令会被
    00303116 拒绝。所以这里走一条等价路径：
      1) 用 hvigor 正常构建（debug 签名配置）→ 得到 release 的 entry-default-unsigned.hap
         和 modi-harmony-default-unsigned.app（一个普通 zip，里面装 hap + pack.info）
      2) 用发布证书签 hap（sign-release.ps1）
      3) 把签好的 hap 换进 .app 再签整个包（hap-sign-tool sign-app 支持 .app）

  用法：
    powershell -ExecutionPolicy Bypass -NoProfile -File scripts\build-app-pack.ps1 `
      -CertFile D:\keys\app-chain.pem -ProfileFile D:\keys\modi2Release.p7b `
      -Keystore D:\keys\release.p12 -KeyAlias release `
      -KeystorePwd "你的口令" -KeyPwd "你的口令"

  产出：dist\release\modi-harmony-<版本>-release-signed.app
#>
param(
  [Parameter(Mandatory = $true)][string]$CertFile,
  [Parameter(Mandatory = $true)][string]$ProfileFile,
  [Parameter(Mandatory = $true)][string]$Keystore,
  [string]$KeyAlias = 'release',
  [Parameter(Mandatory = $true)][string]$KeystorePwd,
  [Parameter(Mandatory = $true)][string]$KeyPwd,
  [string]$DevEcoHome = 'D:\DevEco Studio',   # Release 版 IDE + Release SDK
  [string]$Project = 'D:\modi-harmony',
  [string]$OutDir = 'D:\工作1\dist\release'
)

$ErrorActionPreference = 'Stop'
$node    = Join-Path $DevEcoHome 'tools\node\node.exe'
$hvigorw = Join-Path $DevEcoHome 'tools\hvigor\bin\hvigorw.js'
$java    = Join-Path $DevEcoHome 'jbr\bin\java.exe'
$signJar = Join-Path $DevEcoHome 'sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar'
$python  = 'C:\Users\huan\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe'

foreach ($p in @($node, $hvigorw, $java, $signJar, $python)) {
  if (-not (Test-Path $p)) { throw "找不到：$p" }
}
foreach ($p in @($CertFile, $ProfileFile, $Keystore)) {
  if (-not (Test-Path $p)) { throw "找不到签名材料：$p" }
}

New-Item -ItemType Directory -Force $OutDir | Out-Null

# 1) 构建（同时产出 unsigned.hap 与 unsigned.app 容器）
$env:DEVECO_SDK_HOME = Join-Path $DevEcoHome 'sdk'
$env:PATH = (Join-Path $DevEcoHome 'tools\node') + ';' +
            (Join-Path $DevEcoHome 'sdk\default\openharmony\toolchains') + ';' + $env:PATH

Push-Location $Project
try {
  & $node $hvigorw --mode project -p product=default -p buildMode=release assembleApp
  if ($LASTEXITCODE -ne 0) { throw "hvigor 构建失败（退出码 $LASTEXITCODE）" }
} finally { Pop-Location }

$hapIn   = Join-Path $Project 'entry\build\default\outputs\default\entry-default-unsigned.hap'
$appTpl  = Join-Path $Project 'build\outputs\default\modi-harmony-default-unsigned.app'
foreach ($p in @($hapIn, $appTpl)) { if (-not (Test-Path $p)) { throw "构建产物缺失：$p" } }

# 2) 用发布证书签 hap
$signedHap = Join-Path $OutDir 'modi-harmony-1.0.0-release-signed.hap'
& $java -jar $signJar sign-app -keyAlias $KeyAlias -signAlg SHA256withECDSA -mode localSign `
  -appCertFile $CertFile -profileFile $ProfileFile `
  -inFile $hapIn -keystoreFile $Keystore -keystorePwd $KeystorePwd -keyPwd $KeyPwd `
  -outFile $signedHap
if ($LASTEXITCODE -ne 0) { throw "签 hap 失败（退出码 $LASTEXITCODE）" }

# 3) 把签好的 hap 换进 .app 容器，再签整个包
$repacked = Join-Path $env:TEMP 'modi-repack.app'
$repackPy = Join-Path $env:TEMP 'modi-repack.py'
$py = @"
import sys, zipfile, os
src, hap, out = sys.argv[1], sys.argv[2], sys.argv[3]
with zipfile.ZipFile(src) as zin, zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        if item.filename.endswith('.hap'):
            zout.write(hap, item.filename)
            print('replaced', item.filename, os.path.getsize(hap), 'bytes')
        else:
            zout.writestr(item, zin.read(item.filename))
print('repacked ->', out)
"@
[IO.File]::WriteAllText($repackPy, $py, (New-Object Text.UTF8Encoding $false))
& $python $repackPy $appTpl $signedHap $repacked
if ($LASTEXITCODE -ne 0) { throw "重打包失败（退出码 $LASTEXITCODE）" }

$appOut = Join-Path $OutDir 'modi-harmony-1.0.0-release-signed.app'
& $java -jar $signJar sign-app -keyAlias $KeyAlias -signAlg SHA256withECDSA -mode localSign `
  -appCertFile $CertFile -profileFile $ProfileFile `
  -inFile $repacked -keystoreFile $Keystore -keystorePwd $KeystorePwd -keyPwd $KeyPwd `
  -outFile $appOut
if ($LASTEXITCODE -ne 0) { throw "签 .app 失败（退出码 $LASTEXITCODE）" }

# 4) 体检（把内层 hap 抽出来跑 verify-hap.ps1）
$innerPy = Join-Path $env:TEMP 'modi-unpack.py'
$py2 = @"
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    for n in z.namelist():
        if n.endswith('.hap'):
            open(sys.argv[2], 'wb').write(z.read(n))
            print('inner hap ->', sys.argv[2])
"@
[IO.File]::WriteAllText($innerPy, $py2, (New-Object Text.UTF8Encoding $false))
$innerHap = Join-Path $env:TEMP 'modi-inner.hap'
& $python $innerPy $appOut $innerHap
& powershell -ExecutionPolicy Bypass -NoProfile -File (Join-Path $PSScriptRoot 'verify-hap.ps1') -HapFile $innerHap

$size = (Get-Item $appOut).Length
$sha  = (Get-FileHash $appOut -Algorithm SHA256).Hash
Write-Host ""
Write-Host "上架包：$appOut" -ForegroundColor Green
Write-Host ("大小  ：{0:N0} 字节 ({1:N2} MB)" -f $size, ($size / 1MB))
Write-Host "SHA256：$sha"