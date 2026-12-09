<#
.SYNOPSIS
    FontResizer のスクリプトを AviUtl2 の Script フォルダへ配置する。

.DESCRIPTION
    既定では script\*.anm2 と src\*.lua を <ScriptDir>\FontResizer\ にコピーする。
    -Probe を指定すると実機検証用スクリプト (probe\) を配置する。
    -Remove を指定すると配置したファイルを削除する。
    ※ 新しいスクリプトの追加や設定項目の変更を反映するには AviUtl2 の再起動が必要。

.EXAMPLE
    .\tools\deploy.ps1 -Probe
    .\tools\deploy.ps1 -Probe -Remove
#>
param(
    [switch]$Probe,
    [switch]$Remove,
    [string]$ScriptDir = (Join-Path $env:ProgramData 'aviutl2\Script')
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$subDir = Join-Path $ScriptDir 'FontResizer'

if (-not (Test-Path $ScriptDir)) {
    throw "Script フォルダが見つかりません: $ScriptDir"
}

# 配置するファイルの一覧 (コピー元, 配置先フォルダ)
$items = @()
if ($Probe) {
    $items += @{ Src = 'probe\FontResizer_probe.anm2'; Dst = $subDir }
} else {
    foreach ($pattern in 'script\*.anm2', 'src\*.lua') {
        Get-ChildItem (Join-Path $repo $pattern) -ErrorAction SilentlyContinue | ForEach-Object {
            $items += @{ Src = $_.FullName.Substring($repo.Length + 1); Dst = $subDir }
        }
    }
}

if ($items.Count -eq 0) {
    Write-Host '配置するファイルがありません。'
    return
}

foreach ($item in $items) {
    $src = Join-Path $repo $item.Src
    $dst = Join-Path $item.Dst (Split-Path -Leaf $item.Src)
    if ($Remove) {
        if (Test-Path $dst) {
            Remove-Item $dst
            Write-Host "削除: $dst"
        }
    } else {
        New-Item -ItemType Directory -Force $item.Dst | Out-Null
        Copy-Item $src $dst -Force
        Write-Host "配置: $dst"
    }
}

$probeLog = Join-Path $subDir 'FontResizer_probe.log'
if ($Remove -and $Probe -and (Test-Path $probeLog)) {
    Remove-Item $probeLog
    Write-Host "削除: $probeLog"
}

if ($Remove -and (Test-Path $subDir) -and -not (Get-ChildItem $subDir)) {
    Remove-Item $subDir
    Write-Host "削除: $subDir"
}
