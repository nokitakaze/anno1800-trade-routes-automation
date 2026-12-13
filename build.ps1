$ErrorActionPreference = 'Stop'

$template = Join-Path $PSScriptRoot 'mods\dev'
$source = Join-Path $PSScriptRoot 'trade_route_automation'
$output = Join-Path $PSScriptRoot 'build-output'
$outputData = Join-Path $output 'data'

New-Item -ItemType Directory -Path $outputData -Force | Out-Null

Get-ChildItem -LiteralPath $template -Force |
    Where-Object { $_.Name -ne 'data' } |
    Copy-Item -Destination $output -Recurse -Force

# Пропускаем копию Lua, которую мог оставить предыдущий make install.
Get-ChildItem -LiteralPath (Join-Path $template 'data') -Force |
    Where-Object { $_.Name -ne 'trade_route_automation' } |
    Copy-Item -Destination $outputData -Recurse -Force

Copy-Item -LiteralPath $source -Destination $outputData -Recurse -Force

Write-Host "Мод собран: $output"


$docs = [Environment]::GetFolderPath('MyDocuments')
$mod = Join-Path $docs 'Anno 1800\mods\TradeRoutesAutomation_DEV'
Write-Host "Папка установки: $mod"
