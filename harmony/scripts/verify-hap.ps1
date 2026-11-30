<#
  verify-hap.ps1 — 上传应用市场之前的体检

  检查项：
  1. 有没有签名（看 HAP 里是否带签名块里的 profile 原文）
  2. Profile 是 debug 还是 release（debug 只能装到登记过 UDID 的机器，传上去必被拒）
  3. bundleName / 版本号 / minAPIVersion / targetAPIVersion
  4. 申请了哪些权限，有没有用到会装不上的系统级权限
  5. 文件大小与 SHA256

  用法：
    .\scripts\verify-hap.ps1 -HapFile .\entry-default-signed.hap

  说明：
  - 这里不调用 hap-sign-tool 的 verify-app（它需要 outproof 之类未公开的参数，
    不同 SDK 版本行为不一致），改为直接读 HAP 字节里的 profile 明文，稳定可靠。
  - 想确认签名是否真的有效，装一次机器即可（能装就说明签名链没问题）。
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$HapFile
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $HapFile)) { throw "hap not found: $HapFile" }
$HapFile = (Resolve-Path $HapFile).Path

$result = [ordered]@{
    hap          = $HapFile
    size_bytes   = (Get-Item $HapFile).Length
    sha256       = (Get-FileHash $HapFile -Algorithm SHA256).Hash
    signed       = $false
    profile_type = 'none'
    bundle       = ''
    version      = ''
    min_api      = ''
    target_api   = ''
    permissions  = @()
    warnings     = @()
}

# ── 1. 从签名字节里取 profile 明文 ─────────────────────────
$bytes = [IO.File]::ReadAllBytes($HapFile)
$latin = [Text.Encoding]::GetEncoding(28591).GetString($bytes)   # 1 字节 = 1 字符，避免多字节误判
$typeMatch = [regex]::Match($latin, '"type"\s*:\s*"(debug|release)"')
if ($typeMatch.Success) {
    $result.signed = $true
    $result.profile_type = $typeMatch.Groups[1].Value
} else {
    $result.warnings += '没有在文件里找到签名 profile —— 这是未签名包，应用市场不会接受。'
}

$bundleMatch = [regex]::Match($latin, '"bundle-name"\s*:\s*"([^"]+)"')
if ($bundleMatch.Success) { $result.bundle = $bundleMatch.Groups[1].Value }

if ($result.profile_type -eq 'debug') {
    $result.warnings += 'Profile 是 debug 类型：它把设备 UDID 写死了，只能装到开发者自己的机器，上传必被拒。需要在 AGC 里创建「发布证书 + 发布 Profile」重新签名。'
}

# ── 2. 读 module.json ──────────────────────────────────────
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($HapFile)
try {
    $entry = $zip.Entries | Where-Object { $_.FullName -eq 'module.json' } | Select-Object -First 1
    if ($entry) {
        $reader = New-Object IO.StreamReader($entry.Open())
        $module = $reader.ReadToEnd() | ConvertFrom-Json
        $reader.Close()
        $result.version = "$($module.app.versionName) ($($module.app.versionCode))"
        $result.min_api = $module.app.minAPIVersion
        $result.target_api = $module.app.targetAPIVersion
        if (-not $result.bundle) { $result.bundle = $module.app.bundleName }
        $result.permissions = @($module.module.requestPermissions | ForEach-Object { $_.name })
    } else {
        $result.warnings += 'HAP 里没有 module.json，文件可能不完整。'
    }
} finally {
    $zip.Dispose()
}

# ── 3. 权限风险 ────────────────────────────────────────────
foreach ($p in $result.permissions) {
    if ($p -eq 'ohos.permission.CAPTURE_SCREEN' -or $p -eq 'ohos.permission.CAPTURE_SCREEN_ALL') {
        $result.warnings += "声明了系统级权限 $p：普通应用装不上（安装会失败）。录屏/内录应走 AVScreenCapture 的用户授权弹窗，不要申请这个权限。"
    }
}

# ── 4. 输出 ────────────────────────────────────────────────
Write-Host ''
Write-Host '===== HAP 体检 =====' -ForegroundColor Cyan
Write-Host ("文件      : {0}" -f $result.hap)
Write-Host ("大小      : {0:N0} bytes ({1:N2} MB)" -f $result.size_bytes, ($result.size_bytes / 1MB))
Write-Host ("SHA256    : {0}" -f $result.sha256)
Write-Host ("签名      : {0}" -f $(if ($result.signed) { '有签名' } else { '未签名' })) -ForegroundColor $(if ($result.signed) { 'Green' } else { 'Red' })
Write-Host ("Profile   : {0}" -f $result.profile_type) -ForegroundColor $(if ($result.profile_type -eq 'release') { 'Green' } else { 'Yellow' })
Write-Host ("包名      : {0}" -f $result.bundle)
Write-Host ("版本      : {0}" -f $result.version)
Write-Host ("API       : min {0} / target {1}" -f $result.min_api, $result.target_api)
Write-Host ("权限      : {0}" -f $(if ($result.permissions.Count) { $result.permissions -join ', ' } else { '(none)' }))

if ($result.warnings.Count) {
    Write-Host ''
    Write-Host '需要注意：' -ForegroundColor Yellow
    foreach ($w in $result.warnings) { Write-Host ("  - {0}" -f $w) -ForegroundColor Yellow }
}

Write-Host ''
if ($result.signed -and $result.profile_type -eq 'release') {
    Write-Host '结论：这一份可以传到应用市场。' -ForegroundColor Green
} else {
    Write-Host '结论：这一份还不能传应用市场（见上面的注意事项）。' -ForegroundColor Red
}