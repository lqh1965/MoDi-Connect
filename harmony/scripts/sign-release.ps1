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

# 证书链预检：BEGIN CERTIFICATE 出现次数
$pem = [IO.File]::ReadAllText($CertFile)
$certCount = ([regex]::Matches($pem, 'BEGIN CERTIFICATE')).Count
if ($certCount -lt 1) {
    throw "cert file does not look like a PEM certificate bundle: $CertFile"
}
if ($certCount -eq 1) {
    Write-Warning 'cert file contains a single certificate; hap-sign-tool usually needs a 3-cert chain.'
    Write-Warning 'If signing fails with "-appCertFile should input a cert chain", use DevEco Signing Configs (Release) instead.'
} else {
    Write-Host "cert chain entries: $certCount"
}

Write-Host "input : $InputHap ($([math]::Round((Get-Item $InputHap).Length / 1MB, 2)) MB)"
Write-Host "output: $OutHap"

& $JavaPath -jar $SignTool sign-app `
    -mode localSign `
    -keyAlias $KeyAlias `
    -keyPwd $KeyPwd `
    -appCertFile $CertFile `
    -profileFile $ProfileFile `
    -inFile $InputHap `
    -keystoreFile $Keystore `
    -keystorePwd $KeystorePwd `
    -outFile $OutHap `
    -signAlg SHA256withECDSA `
    -signCode 1

if ($LASTEXITCODE -ne 0) { throw "sign-app failed with exit code $LASTEXITCODE" }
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