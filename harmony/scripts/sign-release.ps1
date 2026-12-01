<#
  sign-release.ps1 — 用 AGC 下发的发布证书签名 release HAP

  用途：把 hvigor 产出的「未签名 release HAP」变成可以上传到应用市场的 HAP。
  前提：你已经在 AppGallery Connect 里创建了「发布证书」并下载了对应的
        .cer / .p7b / .p12 三件套（和创建证书时填的别名、两个口令）。

  示例：
    .\scripts\sign-release.ps1 `
        -CertFile  D:\keys\release.cer `
        -ProfileFile D:\keys\release.p7b `
        -Keystore  D:\keys\release.p12 `
        -KeyAlias  release `
        -KeystorePwd '***' -KeyPwd '***'

  说明：
  - AGC 下载的 .cer 里通常是「根 CA → 中间 CA → 叶子证书」的顺序，
    而 hap-sign-tool 要求「叶子证书在最前」。本脚本会先按原顺序签一次，
    失败就自动把证书块倒序后再签一次，两种顺序都不用手工改文件。
  - 如果 .cer 里只有一张证书，hap-sign-tool 会报
    「-appCertFile 需要证书链」，请改用 DevEco 的
    File → Project Structure → Signing Configs（type 选 Release）生成签名配置，
    或把「叶子证书 + 中间 CA」拼成一张 .cer。
  - 签名完成后会自动调用 verify-hap.ps1 做一次体检。
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$CertFile,
    [Parameter(Mandatory = $true)][string]$ProfileFile,
    [Parameter(Mandatory = $true)][string]$Keystore,
    [Parameter(Mandatory = $true)][string]$KeyAlias,
    [Parameter(Mandatory = $true)][string]$KeystorePwd,
    [Parameter(Mandatory = $true)][string]$KeyPwd,
    [string]$InputHap = 'D:\工作1\dist\release\modi-harmony-1.0.0-release-unsigned.hap',
    [string]$OutHap = '',
    [string]$JavaPath = 'C:\Program Files\Huawei\DevEco Studio\jbr\bin\java.exe',
    [string]$SignTool = 'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar'
)

$ErrorActionPreference = 'Stop'

function Assert-File([string]$path, [string]$label) {
    if (-not (Test-Path $path)) { throw "$label not found: $path" }
}

Assert-File $JavaPath 'java'
Assert-File $SignTool 'hap-sign-tool.jar'
Assert-File $InputHap 'unsigned hap'
Assert-File $CertFile 'certificate'
Assert-File $ProfileFile 'profile'
Assert-File $Keystore 'keystore'

if ([string]::IsNullOrWhiteSpace($OutHap)) {
    $OutHap = [IO.Path]::ChangeExtension($InputHap, $null).TrimEnd('.') + '-signed.hap'
}

# ── 证书链：拆块、统计 ──
$pem = [IO.File]::ReadAllText($CertFile)
$matches = [regex]::Matches($pem, '(?s)-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----')
$certCount = $matches.Count
if ($certCount -lt 1) {
    throw "cert file does not look like a PEM certificate bundle: $CertFile"
}
if ($certCount -eq 1) {
    Write-Warning 'cert file contains a single certificate; hap-sign-tool usually needs a 3-cert chain.'
    Write-Warning 'If signing fails with "-appCertFile should input a cert chain", use DevEco Signing Configs (Release) instead.'
} else {
    Write-Host "cert chain entries: $certCount"
}

function Invoke-SignApp([string]$chainFile, [string]$targetHap) {
    & $JavaPath -jar $SignTool sign-app `
        -mode localSign `
        -keyAlias $KeyAlias `
        -keyPwd $KeyPwd `
        -appCertFile $chainFile `
        -profileFile $ProfileFile `
        -inFile $InputHap `
        -keystoreFile $Keystore `
        -keystorePwd $KeystorePwd `
        -outFile $targetHap `
        -signAlg SHA256withECDSA `
        -signCode 1 | Out-Host
    return $LASTEXITCODE
}

Write-Host "input : $InputHap ($([math]::Round((Get-Item $InputHap).Length / 1MB, 2)) MB)"
Write-Host "output: $OutHap"

if (Test-Path $OutHap) { Remove-Item $OutHap -Force }
$exitCode = Invoke-SignApp $CertFile $OutHap

# AGC 下发的 .cer 常是「根 → 中间 → 叶子」，hap-sign-tool 要「叶子在最前」：
# 原顺序失败时，把证书块倒序写到临时文件再签一次。
if ($exitCode -ne 0 -and $certCount -gt 1) {
    Write-Host ''
    Write-Host 'first attempt failed; retrying with the certificate chain reversed (leaf first)...'
    $blocks = @()
    foreach ($m in $matches) { $blocks += $m.Value }
    [array]::Reverse($blocks)
    $reversed = Join-Path $env:TEMP 'modi-app-chain-reversed.pem'
    [IO.File]::WriteAllText($reversed, ($blocks -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding $false))
    Write-Host "reversed chain: $reversed"
    if (Test-Path $OutHap) { Remove-Item $OutHap -Force }
    $exitCode = Invoke-SignApp $reversed $OutHap
}

if ($exitCode -ne 0) { throw "sign-app failed with exit code $exitCode" }
Assert-File $OutHap 'signed hap'

$item = Get-Item $OutHap
$hash = (Get-FileHash $OutHap -Algorithm SHA256).Hash
Write-Host ''
Write-Host "sign ok: $($item.FullName)"
Write-Host "size    : $($item.Length) bytes ($([math]::Round($item.Length / 1MB, 2)) MB)"
Write-Host "sha256  : $hash"

$verify = Join-Path $PSScriptRoot 'verify-hap.ps1'
if (Test-Path $verify) {
    Write-Host ''
    & $verify -HapFile $OutHap
} else {
    Write-Warning "verify-hap.ps1 not found next to this script; skipping verification."
}