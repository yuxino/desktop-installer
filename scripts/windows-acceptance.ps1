# Only use disposable GitHub-hosted Windows workers. No release credentials.
param([switch]$PublishedControl)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or $env:GITHUB_ACTIONS -ne 'true' -or $env:INSTALLER_RUNNER -ne 'github-hosted' -or
    $env:GITHUB_REPOSITORY -ne 'yuxino/desktop-installer') { throw 'Requires a disposable Windows CI worker' }
$app = Get-Content consumer/src-tauri/tauri.conf.json -Raw | ConvertFrom-Json
$name = $app.productName
if ($env:EXPECTED_APP -notin @('Mimi','Kiri','Tick','Viva') -or $name -ne $env:EXPECTED_APP -or
    $app.identifier -notmatch '^[a-z]+\.[a-z]+\.[a-z]+$' -or $app.plugins.updater.windows.installMode -ne 'passive') {
  throw 'Unexpected application or updater settings'
}
$version = $app.version
if ([version]$version -le [version]$env:PREVIOUS_VERSION) { throw 'This must be an upgrade' }
$work = Join-Path $env:RUNNER_TEMP ("installer-check-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$install = Join-Path $work 'App under test'
$old = Join-Path $work 'previous-setup.exe'
$uninstall = Join-Path $install 'uninstall.exe'
$key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$name"
$link = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) "$name.lnk"
$data = Join-Path $env:APPDATA $app.identifier
$marker = Join-Path $data 'installer-retention-test.txt'
if ((Test-Path $key) -or (Test-Path $link) -or (Test-Path $data) -or (Test-Path $install)) {
  throw 'Unexpected pre-existing installation or data. Refusing to change it.'
}
if (!$env:PREVIOUS_URL.StartsWith("https://github.com/yuxino/$($env:EXPECTED_APP)/releases/download/v$($env:PREVIOUS_VERSION)/") -or
    $env:PREVIOUS_SHA256 -notmatch '^[a-f0-9]{64}$') { throw 'Invalid release source' }
curl.exe --fail --show-error --silent --location --proto '=https' --retry 3 --max-time 150 --output $old $env:PREVIOUS_URL
if ($LASTEXITCODE -ne 0 -or (Get-FileHash $old -Algorithm SHA256).Hash -ne $env:PREVIOUS_SHA256) {
  throw 'Release digest mismatch'
}
if ($PublishedControl) {
  if ($name -ne 'Mimi' -or $version -ne '1.8.10' -or $env:EXPECTED_ARCH -ne 'x64') { throw 'Wrong control version' }
  $candidate = Join-Path $work 'mimi_1.8.10_x64-setup.exe'
  curl.exe --fail --show-error --silent --location --proto '=https' --retry 3 --max-time 150 --output $candidate 'https://github.com/yuxino/Mimi/releases/download/v1.8.10/mimi_1.8.10_x64-setup.exe'
  if ($LASTEXITCODE -ne 0 -or (Get-FileHash $candidate).Hash -ne '116cdf82b2947057ee8121dfdfe7d5023034f923d60b8cc2c5dd3aa61982f266') {
    throw 'Control digest mismatch'
  }
} else {
  $bundle = 'consumer/src-tauri/target/release/bundle'
  $setups = @(Get-ChildItem "$bundle/nsis" -File -Filter '*-setup.exe')
  if ($setups.Count -ne 1 -or $setups[0].Name -ne "$($name)_$($version)_$($env:EXPECTED_ARCH)-setup.exe") {
    throw "Unexpected NSIS outputs $($setups -join ', ')"
  }
  if ($name -eq 'Mimi' -and @(Get-ChildItem "$bundle/msi" -File -Filter '*.msi').Count -ne 1) {
    throw 'The separate WiX package is missing or duplicated'
  }
  $candidate = $setups[0].FullName
}
function Show-SetupStatus($Process) {
  # Read only the installer's own visible controls in the disposable worker.
  # Never dismiss prompts or click through a failure.
  Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class SetupWindows {
  private delegate bool Visitor(IntPtr window, IntPtr unused);
  [DllImport("user32.dll")] static extern bool EnumWindows(Visitor visit, IntPtr unused);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr window, Visitor visit, IntPtr unused);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint owner);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)]
  static extern IntPtr SendMessageTimeout(IntPtr window, uint msg, IntPtr capacity, StringBuilder text, uint flags, uint timeout, out IntPtr count);
  public static string[] Captions(uint pid) {
    var labels = new List<string>();
    Visitor collect = (w, unused) => {
      GetWindowThreadProcessId(w, out uint owner);
      if (owner == pid && IsWindowVisible(w)) {
        var text = new StringBuilder(384);
        SendMessageTimeout(w, 13, (IntPtr)text.Capacity, text, 2, 300, out IntPtr length);
        if (length.ToInt64() > 0) labels.Add(text.ToString());
      }
      return labels.Count < 24;
    };
    EnumWindows((w, unused) => {
      GetWindowThreadProcessId(w, out uint owner);
      if (owner == pid && IsWindowVisible(w)) {
        collect(w, unused);
        EnumChildWindows(w, collect, unused);
      }
      return true;
    }, IntPtr.Zero);
    return labels.ToArray();
  }
}
'@
  Write-Host "Visible installer controls: $([SetupWindows]::Captions($Process.Id) -join ' | ')"
  Write-Host "Registered version: $(Get-ItemPropertyValue $key DisplayVersion -ErrorAction SilentlyContinue)"
}
function Invoke-Setup([string]$File, [string]$Options) {
  # NSIS requires an unquoted /D path as the final argument.
  Write-Host "Run $([IO.Path]::GetFileName($File)) $Options"
  $process = Start-Process -FilePath $File -ArgumentList $Options -WorkingDirectory $work -PassThru
  if (!$process.WaitForExit(90000)) {
    Show-SetupStatus $process
    throw 'NSIS did not exit within 90 seconds'
  }
  if ($process.ExitCode -ne 0) { throw "NSIS exit code $($process.ExitCode)" }
}
function Assert-Installed([string]$ExpectedVersion, [bool]$Shortcut) {
  $state = Get-ItemProperty -LiteralPath $key
  if ($state.DisplayVersion -ne $ExpectedVersion -or $state.InstallLocation.Trim('"') -ne $install -or
      $state.UninstallString.Trim('"') -ne $uninstall -or !(Test-Path -LiteralPath $uninstall)) {
    throw 'Unexpected installation location, version or uninstaller'
  }
  if ($state.MainBinaryName -notmatch '^[\w.-]+\.exe$') { throw 'Missing application filename' }
  $program = Join-Path $install $state.MainBinaryName
  $bytes = [IO.File]::ReadAllBytes($program)
  $machine = [BitConverter]::ToUInt16($bytes, [BitConverter]::ToInt32($bytes, 60) + 4)
  $expected = if ($env:EXPECTED_ARCH -eq 'arm64') { 0xAA64 } else { 0x8664 }
  if ($machine -ne $expected) { throw 'Wrong installed architecture' }
  if ((Test-Path -LiteralPath $link) -ne $Shortcut) { throw 'Unexpected desktop shortcut state' }
  if ($Shortcut) {
    $target = (New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath
    if ($target -ne $program) { throw 'Desktop shortcut does not open the installed app' }
  }
  Write-Host "$name $ExpectedVersion installed for $env:EXPECTED_ARCH, shortcut=$Shortcut"
  return (Get-FileHash $program -Algorithm SHA256).Hash
}
function Assert-Data {
  if ((Get-Content -LiteralPath $marker -Raw).Trim() -ne $nonce) { throw 'Application data changed' }
}
function Test-Uninstall {
  Invoke-Setup $uninstall '/S'
  $until = [DateTime]::UtcNow.AddSeconds(30)
  do {
    Start-Sleep -Milliseconds 250
    $pending = (Test-Path $key) -or (Test-Path $link) -or (Test-Path $uninstall) -or
      @(Get-ChildItem -LiteralPath $install -File -Filter '*.exe' -ErrorAction SilentlyContinue).Count -gt 0
  } while ($pending -and [DateTime]::UtcNow -lt $until)
  if ($pending) { throw 'Uninstall left program files, shortcut or uninstall registration' }
  Assert-Data
  Write-Host 'Uninstall removed the program and preserved test data'
}
Invoke-Setup $old "/S /D=$install"
$before = Assert-Installed $env:PREVIOUS_VERSION $true
$nonce = [guid]::NewGuid().ToString('N')
$null = New-Item -ItemType Directory -Path $data -Force
Set-Content -LiteralPath $marker -Value $nonce
Invoke-Setup $candidate '/P /UPDATE'
$after = Assert-Installed $version $true
if ($before -eq $after) { throw 'The main binary was not updated' }
Assert-Data
Test-Uninstall
Invoke-Setup $candidate "/S /NS /D=$install"
$clean = Assert-Installed $version $false
if ($after -ne $clean) { throw 'Upgrade and clean installation differ' }
Assert-Data
Invoke-Setup $candidate '/P /UPDATE'
if ((Assert-Installed $version $false) -ne $clean) { throw 'Repair changed the application' }
Test-Uninstall
Write-Host "PASS $env:EXPECTED_APP $env:EXPECTED_ARCH $env:PREVIOUS_VERSION -> $version. Setup SHA-256 $((Get-FileHash $candidate).Hash)"
