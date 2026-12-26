param(
  [string]$Dist = (Join-Path $PSScriptRoot '../dist'),
  [string]$Output = (Join-Path $PSScriptRoot '../dist/windows-ui')
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class InstallerUI {
  public struct RECT { public int Left, Top, Right, Bottom; }
  public class Control {
    public long Handle;
    public int Id, X, Y, Width, Height;
    public string Class, Text;
    public bool Enabled;
  }
  private delegate bool EnumProc(IntPtr window, IntPtr parameter);
  [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc callback, IntPtr parameter);
  [DllImport("user32.dll")] private static extern bool EnumChildWindows(IntPtr parent, EnumProc callback, IntPtr parameter);
  [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
  [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr window);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out RECT rect);
  [DllImport("user32.dll")] private static extern int GetDlgCtrlID(IntPtr window);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetWindowText(IntPtr window, StringBuilder text, int capacity);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr window, StringBuilder text, int capacity);
  [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr window, int id);
  [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll")] private static extern bool PrintWindow(IntPtr window, IntPtr dc, uint flags);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr window);
  [DllImport("kernel32.dll")] public static extern ushort GetUserDefaultUILanguage();
  [DllImport("user32.dll")] private static extern bool SetProcessDpiAwarenessContext(IntPtr context);
  [DllImport("user32.dll")] private static extern bool RedrawWindow(IntPtr window, IntPtr rect, IntPtr region, uint flags);
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] public static extern int GetPrivateProfileInt(string section, string key, int fallback, string path);
  public static void SetDpi() { SetProcessDpiAwarenessContext(new IntPtr(-4)); }
  public static string Text(IntPtr window) {
    var text = new StringBuilder(8192); GetWindowText(window, text, text.Capacity); return text.ToString();
  }
  public static IntPtr FindWindow(int process) {
    IntPtr result = IntPtr.Zero;
    EnumWindows((window, p) => {
      uint owner; GetWindowThreadProcessId(window, out owner);
      if (owner == process && IsWindowVisible(window)) { result = window; return false; }
      return true;
    }, IntPtr.Zero);
    return result;
  }
  public static Control[] Controls(IntPtr parent) {
    RECT frame; GetWindowRect(parent, out frame);
    var controls = new List<Control>();
    EnumChildWindows(parent, (window, p) => {
      if (!IsWindowVisible(window)) return true;
      RECT rect; GetWindowRect(window, out rect);
      var name = new StringBuilder(128); GetClassName(window, name, name.Capacity);
      var control = new Control { Handle=window.ToInt64(), Id=GetDlgCtrlID(window),
        X=rect.Left-frame.Left, Y=rect.Top-frame.Top, Width=rect.Right-rect.Left,
        Height=rect.Bottom-rect.Top, Class=name.ToString(), Text=Text(window), Enabled=IsWindowEnabled(window) };
      controls.Add(control);
      return true;
    }, IntPtr.Zero);
    return controls.ToArray();
  }
  public static void Navigate(IntPtr window, int id) {
    var button = GetDlgItem(window, id);
    if (button == IntPtr.Zero || !IsWindowVisible(button) || !IsWindowEnabled(button)) throw new Exception("Navigation button unavailable: " + id);
    if (!PostMessage(window, 0x111, new IntPtr(id), button)) throw new Exception("Navigation failed");
  }
  public static int CheckState(IntPtr control) { return (int)SendMessage(control, 0xF0, IntPtr.Zero, IntPtr.Zero); }
  public static void Toggle(IntPtr control) { SendMessage(control, 0xF5, IntPtr.Zero, IntPtr.Zero); }
  public static void Render(IntPtr window, IntPtr dc) {
    RedrawWindow(window, IntPtr.Zero, IntPtr.Zero, 0x185);
    if (!PrintWindow(window, dc, 2)) throw new Exception("PrintWindow failed");
  }
}
'@
[InstallerUI]::SetDpi()
$Dist = (Resolve-Path $Dist).Path
$null = New-Item -ItemType Directory -Force -Path $Output
$Output = (Resolve-Path $Output).Path
$messages = Get-Content (Join-Path $PSScriptRoot '../locales/messages.json') -Raw | ConvertFrom-Json -AsHashtable
$languages = Get-Content (Join-Path $PSScriptRoot '../src/languages.json') -Raw | ConvertFrom-Json -AsHashtable
$results = [System.Collections.Generic.List[object]]::new()
$fonts = [System.Drawing.Text.InstalledFontCollection]::new()
try {
  @{ os=[Environment]::OSVersion.VersionString; powerShell=$PSVersionTable.PSVersion.ToString();
     source=$env:GITHUB_SHA; run=$env:GITHUB_RUN_ID; culture=(Get-Culture).Name;
     uiFonts=@($fonts.Families.Name | Where-Object { $_ -in @('Segoe UI', 'Microsoft YaHei UI', 'Microsoft JhengHei UI', 'Yu Gothic UI', 'Malgun Gothic') })
  } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Output 'environment.json') -Encoding utf8
} finally { $fonts.Dispose() }

function Wait-Window($Process) {
  $until = [DateTime]::UtcNow.AddSeconds(20)
  do {
    $window = [InstallerUI]::FindWindow($Process.Id)
    if ($window -ne [IntPtr]::Zero) { return $window }
    if ($Process.HasExited) { throw "Preview exited early: $($Process.ExitCode)" }
    Start-Sleep -Milliseconds 100
  } while ([DateTime]::UtcNow -lt $until)
  throw 'Native window did not appear'
}
function Wait-Text([IntPtr]$Window, [string]$Text) {
  $until = [DateTime]::UtcNow.AddSeconds(15)
  do {
    $controls = [InstallerUI]::Controls($Window)
    if (@($controls | Where-Object Text -eq $Text).Count -gt 0) { return }
    Start-Sleep -Milliseconds 100
  } while ([DateTime]::UtcNow -lt $until)
  throw "Expected native text not found: $Text; visible: $($controls.Text -join ' | ')"
}
function Test-PaintedLabel($Bitmap, $Control) {
  # GetWindowText can succeed before Windows has painted the glyphs.
  # Sample the label itself, away from the illustration and the border.
  $pixels = 0
  for ($y = $Control.Y; $y -lt $Control.Y + $Control.Height; $y += 2) {
    for ($x = $Control.X; $x -lt $Control.X + $Control.Width; $x += 2) {
      $color = $Bitmap.GetPixel($x, $y)
      if ($color.R -lt 200 -and $color.G -lt 200 -and $color.B -lt 200) {
        $pixels++
        if ($pixels -ge 8) { return $true }
      }
    }
  }
  return $false
}
function Save-Page([IntPtr]$Window, [string]$Name, [string]$BitmapReport = '') {
  Start-Sleep -Milliseconds 150
  $controls = [InstallerUI]::Controls($Window)
  $rect = [InstallerUI+RECT]::new()
  if (![InstallerUI]::GetWindowRect($Window, [ref]$rect)) { throw 'Window bounds unavailable' }
  $width = $rect.Right - $rect.Left
  $height = $rect.Bottom - $rect.Top
  if ($width -lt 300 -or $height -lt 200 -or $width -gt 4000 -or $height -gt 3000) { throw 'Invalid window size' }
  # Keep Drawing calls in PowerShell: .NET 10 moved implementation interfaces into
  # private Windows assemblies which must not become C# compilation dependencies.
  $bitmap = [System.Drawing.Bitmap]::new($width, $height)
  try {
    $labels = @()
    if ($Name -match '-(welcome|finish)$') {
      $labels = @($controls | Where-Object { $_.Id -in 1201,1202 -and $_.Class -eq 'Static' -and $_.Text })
      if ($labels.Count -ne 2) { throw 'Title or body label missing' }
    }
    for ($attempt = 1; $attempt -le 4; $attempt++) {
      $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
      try {
        $graphics.Clear([System.Drawing.Color]::Magenta)
        $dc = $graphics.GetHdc()
        try { [InstallerUI]::Render($Window, $dc) } finally { $graphics.ReleaseHdc($dc) }
      } finally { $graphics.Dispose() }
      $blank = @($labels | Where-Object { !(Test-PaintedLabel $bitmap $_) })
      if ($blank.Count -eq 0) { break }
      if ($attempt -eq 4) { throw "Unpainted native text: $($blank.Text -join ' | ')" }
      Write-Host "$Name waiting for native text paint (attempt $attempt)"
      Start-Sleep -Milliseconds 250
    }
    $colors = [System.Collections.Generic.HashSet[int]]::new()
    for ($y = 5; $y -lt $height; $y += 5) {
      for ($x = 5; $x -lt $width; $x += 5) { $null = $colors.Add($bitmap.GetPixel($x, $y).ToArgb()) }
    }
    $bitmap.Save((Join-Path $Output "$Name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    # Directory pages have no portrait and CJK bitmap fonts can be nearly
    # monochrome. Only character pages need the high-color rendering assertion.
    $minimumColors = if ($Name -match '-(welcome|finish)$') { 100 } else { 8 }
    if ($colors.Count -lt $minimumColors) { throw "Blank or incomplete native capture: $($colors.Count) colors" }
  } finally { $bitmap.Dispose() }
  $controls | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $Output "$Name.controls.json") -Encoding utf8
  if ($Name -match '-(welcome|finish)$' -and $BitmapReport) {
    $page = $Matches[1]
    $portrait = @($controls | Where-Object Id -eq 1200)
    $content = @($controls | Where-Object { $_.Class -eq '#32770' -and $_.Id -eq 0 })
    if ($portrait.Count -ne 1 -or $content.Count -ne 1) { throw 'Native page controls missing' }
    if ($Name -match '-ar-' -and $portrait[0].X -lt $content[0].X + $content[0].Width / 2) {
      throw 'Arabic layout did not move the portrait to the right'
    }
    foreach ($control in @($controls | Where-Object { $_.Id -ge 1201 -and $_.Text })) {
      $overlap = $control.X -lt ($portrait[0].X + $portrait[0].Width) -and ($control.X + $control.Width) -gt $portrait[0].X
      if ($overlap -or $control.X -lt $content[0].X -or
          $control.X + $control.Width -gt $content[0].X + $content[0].Width -or
          $control.Y + $control.Height -gt $content[0].Y + $content[0].Height) {
        throw "Text control overlaps the portrait or leaves the page: $($control.Text)"
      }
    }
    $metrics = @{}
    foreach ($key in @('width','height','bits','controlWidth','controlHeight')) {
      $metrics[$key] = [InstallerUI]::GetPrivateProfileInt($page, $key, -1, $BitmapReport)
    }
    if ($metrics.width -lt 1 -or $metrics.width -ne $metrics.controlWidth -or $metrics.height -ne $metrics.controlHeight -or $metrics.bits -lt 24) {
      throw "Portrait was not rendered at native control size: $($metrics | ConvertTo-Json -Compress)"
    }
  }
  return $controls
}

foreach ($profile in Get-ChildItem (Join-Path $PSScriptRoot '../products') -Filter '*.json' | Sort-Object Name) {
  $product = Get-Content $profile.FullName -Raw | ConvertFrom-Json
  foreach ($locale in $languages.Keys) {
    $langId = $languages[$locale][1]
    $name = "$($product.id)-$locale"
    $process = $null
    $window = [IntPtr]::Zero
    try {
      $exe = Join-Path $Dist "$($product.id)/preview.exe"
      # Exercise normal language detection for the runner's own UI language.
      $automatic = $langId -eq [InstallerUI]::GetUserDefaultUILanguage()
      $options = @('/UIREPORT')
      if (!$automatic) { $options += "/LANGID=$langId" }
      $process = Start-Process -FilePath $exe -ArgumentList $options -PassThru
      $bitmapReport = Join-Path (Split-Path $exe) "preview-$($process.Id).ini"
      $window = Wait-Window $process
      $welcome = $messages[$locale].welcomeTitle.Replace('{app}', $product.name)
      Wait-Text $window $welcome
      Wait-Text $window $product.description.$locale
      $null = Save-Page $window "$name-welcome" $bitmapReport
      [InstallerUI]::Navigate($window, 1)
      # The Directory page owns a native path edit; it must be reachable and Back must work.
      $until = [DateTime]::UtcNow.AddSeconds(10)
      do {
        $edits = @([InstallerUI]::Controls($window) | Where-Object Class -eq 'Edit')
        if ($edits.Count -gt 0) { break }
        Start-Sleep -Milliseconds 100
      } while ([DateTime]::UtcNow -lt $until)
      if ($edits.Count -eq 0) { throw 'Directory page not reached' }
      Wait-Text $window ($messages[$locale].directoryText)
      $directory = Save-Page $window "$name-directory"
      $edit = @($directory | Where-Object Id -eq 1019)
      $browse = @($directory | Where-Object Id -eq 1001)
      if ($edit.Count -ne 1 -or $browse.Count -ne 1 -or $edit[0].Width -lt 80 -or
          ($edit[0].X -lt $browse[0].X + $browse[0].Width -and $edit[0].X + $edit[0].Width -gt $browse[0].X)) {
        throw 'Missing or overlapping path and Browse controls'
      }
      [InstallerUI]::Navigate($window, 3)
      Wait-Text $window $welcome
      [InstallerUI]::Navigate($window, 1)
      Wait-Text $window ($messages[$locale].directoryText)
      [InstallerUI]::Navigate($window, 1)
      # Match Tauri's MUI_FINISHPAGE_NOAUTOCLOSE. Wait for the progress
      # control and a re-enabled Next button before leaving this page.
      $until = [DateTime]::UtcNow.AddSeconds(15)
      do {
        Start-Sleep -Milliseconds 100
        $progress = [InstallerUI]::Controls($window)
        $ready = @($progress | Where-Object Class -eq 'msctls_progress32').Count -gt 0 -and
          @($progress | Where-Object { $_.Id -eq 1 -and $_.Enabled -and $_.Class -eq 'Button' }).Count -eq 1
      } while (!$ready -and [DateTime]::UtcNow -lt $until)
      if (!$ready) { throw 'The progress page did not enable Next' }
      [InstallerUI]::Navigate($window, 1)
      $finish = $messages[$locale].finishTitle.Replace('{app}', $product.name)
      Wait-Text $window $finish
      Wait-Text $window $product.tip.$locale
      $controls = Save-Page $window "$name-finish" $bitmapReport
      $runText = $messages[$locale].runText.Replace('{app}', $product.name)
      $starText = $messages[$locale].starLink.Replace('{app}', $product.name)
      $run = @($controls | Where-Object Text -eq $runText)
      $link = @($controls | Where-Object Text -eq $starText)
      if ($run.Count -ne 1 -or $link.Count -ne 1) { throw 'Missing or duplicated localized Finish controls' }
      $langFile = Join-Path (Split-Path $exe) "$($languages[$locale][0]).nsh"
      $translation = Select-String -LiteralPath $langFile -Pattern '^LangString createDesktop \S+ "(.+)"$'
      $shortcutText = $translation.Matches[0].Groups[1].Value
      $shortcut = @($controls | Where-Object { $_.Class -eq 'Button' -and $_.Text -eq $shortcutText })
      if ($shortcut.Count -ne 1) { throw 'Desktop shortcut checkbox missing' }
      foreach ($check in @($run[0], $shortcut[0])) {
        $handle = [IntPtr]$check.Handle
        $original = [InstallerUI]::CheckState($handle)
        [InstallerUI]::Toggle($handle)
        if ([InstallerUI]::CheckState($handle) -eq $original) { throw 'Finish checkbox does not toggle' }
        [InstallerUI]::Toggle($handle)
        if ([InstallerUI]::CheckState($handle) -ne $original) { throw 'Finish checkbox state was not restored' }
      }
      $dpi = [InstallerUI]::GetDpiForWindow($window)
      [InstallerUI]::Navigate($window, 1)
      if (!$process.WaitForExit(10000)) { throw 'Finish did not close the preview' }
      if ($process.ExitCode -ne 0) { throw "Preview exit code $($process.ExitCode)" }
      Move-Item -LiteralPath $bitmapReport -Destination (Join-Path $Output "$name.bitmap.ini") -Force
      $results.Add(@{ product=$product.id; locale=$locale; automaticLanguage=$automatic; dpi=$dpi; status='passed'; pages=@('welcome','directory','progress','finish'); interactions=@('next','back','finish','toggle-run','toggle-shortcut'); executableSha256=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLowerInvariant() })
      Write-Host "$name native pages and interactions passed (DPI $dpi)"
    } catch {
      if ($window -ne [IntPtr]::Zero) {
        try { $null = Save-Page $window "$name-failure" } catch { Write-Warning $_ }
      }
      $results.Add(@{ product=$product.id; locale=$locale; status='failed'; error="$($_.Exception.Message)" })
      Write-Warning "$name failed: $_"
    } finally {
      if ($null -ne $process -and !$process.HasExited) { Stop-Process -Id $process.Id -Force }
    }
  }
}
$results | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Output 'results.json') -Encoding utf8
if (@($results | Where-Object status -eq 'failed').Count -gt 0) { throw 'Native UI verification failed; inspect screenshots and results.json' }
