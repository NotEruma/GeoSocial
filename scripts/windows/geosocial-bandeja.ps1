#requires -Version 5.1
# Controlador de GeoSocial en la bandeja del sistema de Windows.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$TrayLogDirectory = Join-Path $env:LOCALAPPDATA 'GeoSocial\logs'
$TrayLogFile = Join-Path $TrayLogDirectory 'bandeja.log'
New-Item -ItemType Directory -Path $TrayLogDirectory -Force | Out-Null
function Write-TrayLog([string]$Message) {
    Add-Content -LiteralPath $TrayLogFile -Value ("{0} {1}" -f (Get-Date -Format o), $Message) -Encoding UTF8
}
trap {
    try { Write-TrayLog ("ERROR: " + ($_ | Out-String)) } catch { }
    try {
        [System.Windows.Forms.MessageBox]::Show(
            "No se pudo iniciar el controlador de GeoSocial. Revisa el registro: $TrayLogFile",
            'GeoSocial', 'OK', 'Error'
        ) | Out-Null
    } catch { }
    exit 1
}
Write-TrayLog 'Iniciando controlador de bandeja.'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Write-TrayLog 'Bibliotecas de Windows Forms cargadas.'

$StartTaskName = 'GeoSocial-Iniciar'
$StopTaskName = 'GeoSocial-Detener'
$AppUrl = 'http://127.0.0.1:8000'
$ApiPort = 8000

function Get-GeoSocialLanAddresses {
    $addresses = @(
        Get-NetIPConfiguration -ErrorAction SilentlyContinue |
            Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4DefaultGateway } |
            ForEach-Object { $_.IPv4Address.IPAddress } |
            Where-Object {
                $_ -and $_ -ne '127.0.0.1' -and
                ($_ -match '^10\.' -or $_ -match '^192\.168\.' -or
                 $_ -match '^172\.(1[6-9]|2[0-9]|3[01])\.')
            } | Sort-Object -Unique
    )
    return ,$addresses
}

function Test-GeoSocialRunning {
    return [bool](Get-NetTCPConnection -LocalPort $ApiPort -State Listen -ErrorAction SilentlyContinue |
        Where-Object { $_.LocalAddress -eq '0.0.0.0' -or $_.LocalAddress -eq '::' -or $_.LocalAddress -eq '::1' -or $_.LocalAddress -eq '127.0.0.1' })
}

function Invoke-GeoSocialTask([string]$TaskName) {
    try {
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
        if ($task.State -eq 'Running') { return }
        Start-ScheduledTask -TaskName $TaskName -ErrorAction Stop
    }
    catch {
        [System.Windows.Forms.MessageBox]::Show(
            "No se pudo ejecutar la tarea '$TaskName'.`r`n$($_.Exception.Message)",
            'GeoSocial', 'OK', 'Error'
        ) | Out-Null
    }
}

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$statusItem = New-Object System.Windows.Forms.ToolStripMenuItem('Estado: comprobando...')
$statusItem.Enabled = $false
[void]$menu.Items.Add($statusItem)
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

$startItem = New-Object System.Windows.Forms.ToolStripMenuItem('Iniciar GeoSocial')
$startItem.add_Click({ Invoke-GeoSocialTask $StartTaskName })
[void]$menu.Items.Add($startItem)

$stopItem = New-Object System.Windows.Forms.ToolStripMenuItem('Detener GeoSocial')
$stopItem.add_Click({ Invoke-GeoSocialTask $StopTaskName })
[void]$menu.Items.Add($stopItem)

[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$openItem = New-Object System.Windows.Forms.ToolStripMenuItem('Abrir GeoSocial')
$openItem.add_Click({ Start-Process $AppUrl })
[void]$menu.Items.Add($openItem)

$ipHeader = New-Object System.Windows.Forms.ToolStripMenuItem('Direcciones de acceso')
$ipHeader.Enabled = $false
[void]$menu.Items.Add($ipHeader)
$ipItem = New-Object System.Windows.Forms.ToolStripMenuItem('Detectando IP de red...')
$ipItem.Enabled = $false
[void]$menu.Items.Add($ipItem)
$copyItem = New-Object System.Windows.Forms.ToolStripMenuItem('Copiar dirección de red')
$copyItem.add_Click({
    $ips = @(Get-GeoSocialLanAddresses)
    if ($ips.Count -gt 0) {
        [System.Windows.Forms.Clipboard]::SetText("http://$($ips[0]):$ApiPort")
    }
    else {
        [System.Windows.Forms.MessageBox]::Show('No se detectó una dirección IPv4 privada activa.', 'GeoSocial') | Out-Null
    }
})
[void]$menu.Items.Add($copyItem)

[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$exitItem = New-Object System.Windows.Forms.ToolStripMenuItem('Cerrar controlador de bandeja')
[void]$menu.Items.Add($exitItem)

$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Icon = [System.Drawing.SystemIcons]::Application
$notify.Text = 'GeoSocial'
$notify.ContextMenuStrip = $menu
$notify.Visible = $true
Write-TrayLog 'Icono NotifyIcon marcado como visible.'
$notify.add_DoubleClick({ Start-Process $AppUrl })

$refresh = New-Object System.Windows.Forms.Timer
$refresh.Interval = 5000
$refresh.add_Tick({
    $running = Test-GeoSocialRunning
    $ips = @(Get-GeoSocialLanAddresses)
    if ($running) {
        $statusItem.Text = 'Estado: en ejecución'
        $notify.Text = 'GeoSocial - En ejecución'
        $startItem.Enabled = $false
        $stopItem.Enabled = $true
        $openItem.Enabled = $true
    }
    else {
        $statusItem.Text = 'Estado: detenido'
        $notify.Text = 'GeoSocial - Detenido'
        $startItem.Enabled = $true
        $stopItem.Enabled = $false
        $openItem.Enabled = $false
    }
    if ($ips.Count -gt 0) {
        $ipItem.Text = ($ips | ForEach-Object { "http://${_}:$ApiPort" }) -join ' | '
        $ipItem.Enabled = $false
        $copyItem.Enabled = $true
    }
    else {
        $ipItem.Text = 'No hay IP privada activa detectada'
        $copyItem.Enabled = $false
    }
})
$exitItem.add_Click({ $refresh.Stop(); $notify.Visible = $false; $notify.Dispose(); $menu.Dispose(); $refresh.Dispose(); [System.Windows.Forms.Application]::Exit() })

$refresh.Start()
$refresh_Tick = [System.EventArgs]::Empty
$refresh.GetType() | Out-Null
# Actualizar inmediatamente y mantener la interfaz en el hilo STA.
$running = Test-GeoSocialRunning
$ips = @(Get-GeoSocialLanAddresses)
$statusItem.Text = if ($running) { 'Estado: en ejecución' } else { 'Estado: detenido' }
$startItem.Enabled = -not $running
$stopItem.Enabled = $running
$openItem.Enabled = $running
$ipItem.Text = if ($ips.Count) { ($ips | ForEach-Object { "http://${_}:$ApiPort" }) -join ' | ' } else { 'No hay IP privada activa detectada' }
$copyItem.Enabled = [bool]$ips.Count

Write-TrayLog 'Iniciando bucle de mensajes de Windows Forms.'
[System.Windows.Forms.Application]::Run()
Write-TrayLog 'El bucle de mensajes terminó.'
