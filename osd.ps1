Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -Namespace Nat -Name Win32 -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);'

$KeyPath     = 'HKCU:\SOFTWARE\Apple Inc.\Apple Keyboard Support'
$MaxLevel    = 16
$ShowSeconds = 2
$OsdW        = 236
$OsdH        = 58

$colBg     = [System.Drawing.Color]::FromArgb(32, 32, 35)
$colTrack  = [System.Drawing.Color]::FromArgb(64, 64, 70)
$colFill   = [System.Drawing.Color]::FromArgb(246, 247, 250)
$colText   = [System.Drawing.Color]::FromArgb(226, 228, 233)
$colIcon   = [System.Drawing.Color]::FromArgb(200, 204, 212)

function Get-LightValue {
    try { return [int](Get-ItemProperty -Path $KeyPath -Name 'Light Value' -ErrorAction Stop).'Light Value' } catch { return -1 }
}

$script:Val    = Get-LightValue
$script:HideAt = [DateTime]::MinValue

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition   = 'Manual'
$form.TopMost         = $true
$form.ShowInTaskbar   = $false
$form.BackColor       = $colBg
$form.Size            = New-Object System.Drawing.Size($OsdW, $OsdH)
$form.DoubleBuffered  = $true
$form.Opacity         = 0

$radius = 14
$rp = New-Object System.Drawing.Drawing2D.GraphicsPath
$rp.AddArc(0, 0, $radius, $radius, 180, 90)
$rp.AddArc($OsdW - $radius, 0, $radius, $radius, 270, 90)
$rp.AddArc($OsdW - $radius, $OsdH - $radius, $radius, $radius, 0, 90)
$rp.AddArc(0, $OsdH - $radius, $radius, $radius, 90, 90)
$rp.CloseAllFigures()
$form.Region = New-Object System.Drawing.Region($rp)

function New-RoundRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    if ($w -lt ($r * 2)) { $r = $w / 2 }
    if ($h -lt ($r * 2)) { $r = $h / 2 }
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc($x, $y, ($r * 2), ($r * 2), 180, 90)
    $p.AddArc(($x + $w - $r * 2), $y, ($r * 2), ($r * 2), 270, 90)
    $p.AddArc(($x + $w - $r * 2), ($y + $h - $r * 2), ($r * 2), ($r * 2), 0, 90)
    $p.AddArc($x, ($y + $h - $r * 2), ($r * 2), ($r * 2), 90, 90)
    $p.CloseAllFigures()
    return $p
}

$form.Add_Paint({
    param($s, $e)
    $g = $e.Graphics
    $g.SmoothingMode     = 'AntiAlias'
    $g.TextRenderingHint = 'ClearTypeGridFit'

    $bg = New-Object System.Drawing.SolidBrush($colBg)
    $g.FillRectangle($bg, 0, 0, $OsdW, $OsdH)
    $bg.Dispose()

    $val = $script:Val
    if ($val -lt 0) { $val = 0 }
    $max = [Math]::Max($MaxLevel, 1)
    $pct = [int][Math]::Round(100.0 * $val / $max)

    $fIcon  = New-Object System.Drawing.Font('Segoe MDL2 Assets', 12, [System.Drawing.FontStyle]::Regular)
    $fSmall = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Regular)
    $bIcon  = New-Object System.Drawing.SolidBrush($colIcon)
    $bText  = New-Object System.Drawing.SolidBrush($colText)

    $g.DrawString(([char]0xE765).ToString(), $fIcon, $bIcon, 16, 19)

    $tx = 44
    $tw = $OsdW - $tx - 56
    $ty = 26
    $th = 6

    $track = New-RoundRect $tx $ty $tw $th 3
    $bt = New-Object System.Drawing.SolidBrush($colTrack)
    $g.FillPath($bt, $track)
    $bt.Dispose(); $track.Dispose()

    if ($val -gt 0) {
        $fw = [Math]::Max(6, [single]($tw * $val / $max))
        $fill = New-RoundRect $tx $ty $fw $th 3
        $bf = New-Object System.Drawing.SolidBrush($colFill)
        $g.FillPath($bf, $fill)
        $bf.Dispose(); $fill.Dispose()
    }

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = 'Far'
    $rect = New-Object System.Drawing.RectangleF(($OsdW - 52), 18, 38, 20)
    $g.DrawString("$pct%", $fSmall, $bText, $rect, $sf)
    $sf.Dispose()

    $fIcon.Dispose(); $fSmall.Dispose(); $bIcon.Dispose(); $bText.Dispose()
})

function Show-Osd([int]$value, [int]$seconds) {
    $script:Val = $value
    $script:HideAt = (Get-Date).AddSeconds($seconds)
    $w2 = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $cx = $w2.X + [int](($w2.Width - $OsdW) / 2)
    $cy = $w2.Bottom - $OsdH - 56
    $form.SetBounds($cx, $cy, $OsdW, $OsdH)
    $form.Opacity = 0
    if (-not $form.Visible) { $form.Show() }
    [Nat.Win32]::SetWindowPos($form.Handle, [IntPtr](-1), 0, 0, 0, 0, 0x0003) | Out-Null
    $form.Invalidate()
}

function Hide-Osd {
    $form.SetBounds(-4000, -4000, $OsdW, $OsdH)
    $form.Opacity = 0
}

$fadeTimer = New-Object System.Windows.Forms.Timer
$fadeTimer.Interval = 16
$fadeTimer.Add_Tick({
    if ($form.Visible -and $form.Opacity -lt 0.94) {
        $form.Opacity = [Math]::Min(0.94, $form.Opacity + 0.14)
    }
})
$fadeTimer.Start()

$form.Add_Shown({ Hide-Osd })

$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Application
$tray.Text = 'Индикатор подсветки клавиатуры'
$tray.Visible = $true
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miShow = $menu.Items.Add('Показать сейчас')
$miShow.Add_Click({ Show-Osd (Get-LightValue) 3 })
$miExit = $menu.Items.Add('Закрыть')
$miExit.Add_Click({ $tray.Visible = $false; $form.Close() })
$tray.ContextMenuStrip = $menu

$script:Last = Get-LightValue

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 200
$timer.Add_Tick({
    $k = Get-LightValue
    if ($k -ne $script:Last -and $k -ge 0) {
        $script:Last = $k
        Show-Osd $k $ShowSeconds
    }
    if ($script:HideAt -ne [DateTime]::MinValue -and (Get-Date) -gt $script:HideAt) {
        Hide-Osd
        $script:HideAt = [DateTime]::MinValue
    }
})
$timer.Start()

[System.Windows.Forms.Application]::Run($form)

