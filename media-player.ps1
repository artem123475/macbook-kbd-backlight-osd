Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Runtime.WindowsRuntime
Add-Type -Namespace Nat -Name Win32 -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);'

[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime] | Out-Null

$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]

function Await($op, $type) {
    $asTask = $asTaskGeneric.MakeGenericMethod($type)
    $task = $asTask.Invoke($null, @($op))
    $task.Wait(-1) | Out-Null
    $task.Result
}

$PlW = 342
$PlH = 62

$colBg    = [System.Drawing.Color]::FromArgb(30, 30, 33)
$colText  = [System.Drawing.Color]::FromArgb(236, 238, 242)
$colMuted = [System.Drawing.Color]::FromArgb(140, 145, 156)
$colHover = [System.Drawing.Color]::FromArgb(52, 54, 60)

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition   = 'Manual'
$form.TopMost         = $true
$form.ShowInTaskbar   = $false
$form.BackColor       = $colBg
$form.Size            = New-Object System.Drawing.Size($PlW, $PlH)

$radius = 14
$rp = New-Object System.Drawing.Drawing2D.GraphicsPath
$rp.AddArc(0, 0, $radius, $radius, 180, 90)
$rp.AddArc($PlW - $radius, 0, $radius, $radius, 270, 90)
$rp.AddArc($PlW - $radius, $PlH - $radius, $radius, $radius, 0, 90)
$rp.AddArc(0, $PlH - $radius, $radius, $radius, 90, 90)
$rp.CloseAllFigures()
$form.Region = New-Object System.Drawing.Region($rp)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'Нет воспроизведения'
$lblTitle.Font = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
$lblTitle.ForeColor = $colText
$lblTitle.AutoEllipsis = $true
$lblTitle.AutoSize = $false
$lblTitle.Size = New-Object System.Drawing.Size(210, 20)
$lblTitle.Location = New-Object System.Drawing.Point(16, 11)
$lblTitle.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($lblTitle)

$lblArtist = New-Object System.Windows.Forms.Label
$lblArtist.Text = ''
$lblArtist.Font = New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Regular)
$lblArtist.ForeColor = $colMuted
$lblArtist.AutoEllipsis = $true
$lblArtist.AutoSize = $false
$lblArtist.Size = New-Object System.Drawing.Size(210, 18)
$lblArtist.Location = New-Object System.Drawing.Point(16, 33)
$lblArtist.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($lblArtist)

function New-PlButton([string]$glyph, [int]$x) {
    $b = New-Object System.Windows.Forms.Label
    $b.Text = $glyph
    $b.Font = New-Object System.Drawing.Font('Segoe MDL2 Assets', 11, [System.Drawing.FontStyle]::Regular)
    $b.ForeColor = $colText
    $b.BackColor = [System.Drawing.Color]::Transparent
    $b.TextAlign = 'MiddleCenter'
    $b.Size = New-Object System.Drawing.Size(30, 30)
    $b.Location = New-Object System.Drawing.Point($x, 16)
    $b.Cursor = 'Hand'
    $b.Add_MouseEnter({ $this.BackColor = $colHover })
    $b.Add_MouseLeave({ $this.BackColor = [System.Drawing.Color]::Transparent })
    $form.Controls.Add($b)
    return $b
}

$btnPrev = New-PlButton ([char]0xE892).ToString() 226
$btnPlay = New-PlButton ([char]0xE768).ToString() 256
$btnNext = New-PlButton ([char]0xE893).ToString() 286

function Get-Session {
    try {
        $mgr = Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
        return $mgr.GetCurrentSession()
    } catch { return $null }
}

function Update-Player {
    $s = Get-Session
    if ($null -eq $s) {
        $lblTitle.Text = 'Нет воспроизведения'
        $lblArtist.Text = ''
        $btnPlay.Text = ([char]0xE768).ToString()
        return
    }
    try {
        $props = Await ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
        if ($props.Title) { $lblTitle.Text = $props.Title } else { $lblTitle.Text = 'Без названия' }
        $lblArtist.Text = "$($props.Artist)"
        $info = $s.GetPlaybackInfo()
        if ($info.PlaybackStatus.ToString() -eq 'Playing') { $btnPlay.Text = ([char]0xE769).ToString() }
        else { $btnPlay.Text = ([char]0xE768).ToString() }
    } catch { }
}

$btnPrev.Add_MouseUp({
    $s = Get-Session
    if ($s) { try { Await ($s.TrySkipPreviousAsync()) ([bool]) | Out-Null } catch { } ; Update-Player }
})

$btnNext.Add_MouseUp({
    $s = Get-Session
    if ($s) { try { Await ($s.TrySkipNextAsync()) ([bool]) | Out-Null } catch { } ; Update-Player }
})

$btnPlay.Add_MouseUp({
    $s = Get-Session
    if ($s) {
        try {
            $info = $s.GetPlaybackInfo()
            if ($info.PlaybackStatus.ToString() -eq 'Playing') { Await ($s.TryPauseAsync()) ([bool]) | Out-Null }
            else { Await ($s.TryPlayAsync()) ([bool]) | Out-Null }
        } catch { }
        Update-Player
    }
})

$form.Add_Shown({
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $form.SetBounds(($wa.Right - $PlW - 16), ($wa.Bottom - $PlH - 10), $PlW, $PlH)
    [Nat.Win32]::SetWindowPos($form.Handle, [IntPtr](-1), 0, 0, 0, 0, 0x0003) | Out-Null
})

$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Application
$tray.Text = 'Мини-плеер'
$tray.Visible = $true
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miExit = $menu.Items.Add('Закрыть плеер')
$miExit.Add_Click({ $tray.Visible = $false; $form.Close() })
$tray.ContextMenuStrip = $menu

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1200
$timer.Add_Tick({ Update-Player })
$timer.Start()

Update-Player
[System.Windows.Forms.Application]::Run($form)

