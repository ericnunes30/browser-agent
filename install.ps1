#Requires -Version 5.1
<#
  BrowserAgent auto-installer (Windows, no admin required).
  Usage:
    irm https://github.com/ericnunes30/browser-agent/releases/latest/download/install.ps1 | iex
  Or with params:
    .\install.ps1 -Client opencode -Version v0.1.0
#>
param(
  [string]$Client = "opencode",
  [string]$Version = "latest",
  [string]$Repo = "ericnunes30/browser-agent"
)

$ErrorActionPreference = "Stop"

$InstallDir = Join-Path $env:LOCALAPPDATA "BrowserAgent"
$ExtDir = Join-Path $InstallDir "extension"
$Exe = Join-Path $InstallDir "browseragent-bridge.exe"
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null

function Get-AssetUrl([string]$tag, [string]$name) {
  if ($tag -eq "latest") {
    $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest"
  } else {
    $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/tags/$tag"
  }
  $asset = $rel.assets | Where-Object { $_.name -eq $name } | Select-Object -First 1
  if (-not $asset) { throw "Asset $name not found in release $($rel.tag_name)" }
  return @{ Url = $asset.browser_download_url; Tag = $rel.tag_name }
}

Write-Host "BrowserAgent installer ($Repo)" -ForegroundColor Cyan

$exeInfo = Get-AssetUrl $Version "browseragent-bridge-windows-amd64.exe"
$zipInfo = Get-AssetUrl $Version "browser-agent.zip"
Write-Host "Release: $($exeInfo.Tag)"

$tmpExe = Join-Path $env:TEMP "browseragent-bridge-dl.exe"
$tmpZip = Join-Path $env:TEMP "browser-agent-dl.zip"
Invoke-WebRequest -Uri $exeInfo.Url -OutFile $tmpExe
Invoke-WebRequest -Uri $zipInfo.Url -OutFile $tmpZip

# The daemon's `setup` does the copy + MCP config; run it from the download
# so an existing install gets replaced atomically by copyFile (truncate).
& $tmpExe setup --client $Client --quiet
if ($LASTEXITCODE -ne 0) { throw "setup failed (exit $LASTEXITCODE)" }

if (Test-Path $ExtDir) { Remove-Item -Recurse -Force $ExtDir }
Expand-Archive -Path $tmpZip -DestinationPath $ExtDir -Force
Remove-Item -Force $tmpExe, $tmpZip

Write-Host ""
Write-Host "Done. Extension files: $ExtDir" -ForegroundColor Green
Write-Host "Remaining manual step (Chrome requires it):" -ForegroundColor Yellow
Write-Host "  1. Open chrome://extensions, enable Developer mode, Load unpacked -> $ExtDir"
Write-Host "  2. Open the side panel once and click Connect."
Start-Process "chrome://extensions"
