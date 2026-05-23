#Requires -Version 3.0
<#
.SYNOPSIS
    Lanzador optimizado de TERA con High Priority + High Performance power plan.
    Coloca este script en la carpeta de TERA o crea un acceso directo a el.
#>

$teraDir  = Split-Path -Parent $MyInvocation.MyCommand.Definition
$teraExe  = Join-Path $teraDir 'Binaries\TERA.exe'

if (-not (Test-Path $teraExe)) {
    Write-Host "ERROR: No se encontro TERA.exe en $teraExe" -ForegroundColor Red
    Write-Host "Coloca este script en la carpeta raiz de TERA (donde esta la carpeta Binaries\)"
    Read-Host "Presiona Enter para salir"
    exit 1
}

# ---- 1. Activar High Performance power plan --------------------------------
$hpGuid = (powercfg /list | Select-String 'High performance' | ForEach-Object {
    if ($_ -match '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})') { $Matches[1] }
}) | Select-Object -First 1

$prevGuid = (powercfg /getactivescheme) -replace '.*?([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}).*','$1'

if ($hpGuid) {
    powercfg /setactive $hpGuid | Out-Null
    Write-Host "[OK] Power plan: High Performance activado" -ForegroundColor Green
} else {
    Write-Host "[--] No se encontro plan High Performance, usando el actual" -ForegroundColor Yellow
}

# ---- 2. Lanzar TERA con HIGH priority --------------------------------------
Write-Host "[..] Iniciando TERA.exe..." -ForegroundColor Cyan
$proc = Start-Process -FilePath $teraExe -PassThru

# Esperar a que el proceso arranque
$waited = 0
while ($waited -lt 15000) {
    Start-Sleep -Milliseconds 500
    $waited += 500
    $running = Get-Process -Name 'TERA' -ErrorAction SilentlyContinue
    if ($running) { break }
}

if ($running) {
    try {
        $running | ForEach-Object { $_.PriorityClass = [Diagnostics.ProcessPriorityClass]::High }
        Write-Host "[OK] Prioridad HIGH aplicada al proceso TERA (PID: $($running.Id -join ', '))" -ForegroundColor Green
    } catch {
        Write-Host "[!!] No se pudo cambiar prioridad: $_" -ForegroundColor Yellow
    }

    # Ryzen 7 5700G: 8 cores / 16 threads - dejar core 0 (threads 0-1) libre para el OS
    # TERA usa el game thread de forma intensiva, darle los cores 1-7 (threads 2-15)
    $affinityMask = 0xFFFC  # binario: 1111 1111 1111 1100 (threads 2-15, excluye 0 y 1)
    try {
        $running | ForEach-Object { $_.ProcessorAffinity = $affinityMask }
        Write-Host "[OK] CPU affinity: cores 1-7 (OS se queda con core 0)" -ForegroundColor Green
    } catch {
        Write-Host "[!!] Affinity no aplicada: $_" -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "TERA corriendo con configuracion optima:" -ForegroundColor White
    Write-Host "  - Power Plan : High Performance"
    Write-Host "  - Prioridad  : HIGH"
    Write-Host "  - CPU Cores  : 1-7 (14 threads, core 0 reservado para OS)"
    Write-Host ""
    Write-Host "Esperando a que TERA cierre..." -ForegroundColor DarkGray
    $running | Wait-Process -ErrorAction SilentlyContinue
} else {
    Write-Host "[!!] TERA.exe no aparecio en la lista de procesos dentro de 15 segundos" -ForegroundColor Red
}

# ---- 3. Restaurar power plan anterior -------------------------------------
if ($prevGuid -and $prevGuid -ne $hpGuid) {
    powercfg /setactive $prevGuid | Out-Null
    Write-Host "[OK] Power plan restaurado al anterior" -ForegroundColor DarkGray
}

Write-Host "Sesion de TERA finalizada." -ForegroundColor Cyan
