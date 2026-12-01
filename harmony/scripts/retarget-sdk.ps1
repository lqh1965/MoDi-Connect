# 把工程切到另一个 SDK 版本（例如从 Beta 版 SDK 切到 Release 版），并重新构建。
# 用法示例：
#   powershell -ExecutionPolicy Bypass -File scripts\retarget-sdk.ps1 -Compile "26.0.0" -Compatible "26.0.0" -Target "26.0.0"
#   powershell -ExecutionPolicy Bypass -File scripts\retarget-sdk.ps1 -Compile "6.1.1(24)" -Compatible "6.1.1(24)" -Target "6.1.1(24)"
# API >= 26 用裸版本号（26.0.0）；API < 26 用带括号的写法（6.1.1(24)）。

param(
    [Parameter(Mandatory = $true)][string]$Compile,
    [Parameter(Mandatory = $true)][string]$Compatible,
    [Parameter(Mandatory = $true)][string]$Target,
    [string]$SourceTree = 'D:\工作1\modi-harmony',
    [string]$BuildTree  = 'D:\modi-harmony'
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false

function Update-Profile([string]$path) {
    if (-not (Test-Path $path)) { Write-Host "跳过（不存在）：$path"; return }
    $raw = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    $raw = [regex]::Replace($raw, '"compileSdkVersion"\s*:\s*"[^"]*"', ('"compileSdkVersion": "' + $Compile + '"'))
    $raw = [regex]::Replace($raw, '"compatibleSdkVersion"\s*:\s*"[^"]*"', ('"compatibleSdkVersion": "' + $Compatible + '"'))
    $raw = [regex]::Replace($raw, '"targetSdkVersion"\s*:\s*"[^"]*"', ('"targetSdkVersion": "' + $Target + '"'))
    [IO.File]::WriteAllText($path, $raw, $utf8)
    Write-Host "已改写：$path"
}

Write-Host "== 1/3 改写 build-profile.json5 =="
Update-Profile (Join-Path $SourceTree 'build-profile.json5')
Update-Profile (Join-Path $BuildTree  'build-profile.json5')

Write-Host "`n== 2/3 同步源码到构建树（构建树路径必须是纯英文） =="
& robocopy (Join-Path $SourceTree 'entry\src') (Join-Path $BuildTree 'entry\src') /MIR /NFL /NDL /NJH /NJS | Out-Null
Write-Host "同步完成"

Write-Host "`n== 3/3 release 构建 =="
$env:DEVECO_SDK_HOME = 'C:\Program Files\Huawei\DevEco Studio\sdk'
Push-Location $BuildTree
try {
    $out = & powershell -ExecutionPolicy Bypass -NoProfile -File (Join-Path $BuildTree 'scripts\build-cli.ps1') -BuildMode release 2>&1
    $out | Select-Object -Last 18
    if ($LASTEXITCODE -ne 0) { throw "构建失败，退出码 $LASTEXITCODE" }
} finally {
    Pop-Location
}

$hap = Join-Path $BuildTree 'entry\build\default\outputs\default\entry-default-unsigned.hap'
if (Test-Path $hap) {
    $app = Get-ChildItem (Join-Path $BuildTree 'build\outputs\default') -Filter '*-unsigned.app' -ErrorAction SilentlyContinue | Select-Object -First 1
    Write-Host "`n未签名 HAP：$hap（$([math]::Round((Get-Item $hap).Length/1MB,2)) MB）"
    if ($app) { Write-Host "未签名 APP：$($app.FullName)（$([math]::Round($app.Length/1MB,2)) MB）" }
    Write-Host "`n下一步：用 scripts\build-app-pack.ps1 重新签出上架用的 .app"
} else {
    Write-Host "`n没有找到未签名 HAP，构建可能没有走到打包阶段。" -ForegroundColor Yellow
}
