# ZeldaOc - Instalador automatico de Longshot Launcher + Zelda OoT
# Uso en PowerShell:
#   irm https://raw.githubusercontent.com/sanjurjogon-crypto/ZeldaOc/main/instalar.ps1 | iex
# Para elegir disco directamente en 1 linea (ejemplo disco D:):
#   $env:ZELDA_DRIVE="D"; irm https://raw.githubusercontent.com/sanjurjogon-crypto/ZeldaOc/main/instalar.ps1 | iex

param(
    [string]$NupPath,
    [string]$Drive,
    [string]$InstallPath,
    [switch]$IncludeNightly,
    [switch]$NoLaunch
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$TargetNupName = "The Legend of Zelda Ocarina of Time [0400486024DEC000][v131072].nup"
$FallbackNupPattern = "*0400486024DEC000*.nup"
$ApiReleasesUrl = "https://git.magicbean.dev/api/v1/repos/MagicBeanDev/LongshotLauncher/releases?limit=25"

function Write-Title($text) {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  $text" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
}

function Write-Ok($text) {
    Write-Host "  [OK] $text" -ForegroundColor Green
}

function Write-Warn($text) {
    Write-Host "  [!]  $text" -ForegroundColor Yellow
}

function Write-Err($text) {
    Write-Host "  [X]  $text" -ForegroundColor Red
}

function Invoke-External([scriptblock]$cmd) {
    $prev = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        & $cmd
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Write-Utf8NoBom([string]$path, [string]$content) {
    $parent = Split-Path -Parent $path
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

function Read-JsonObject([string]$path) {
    if (-not (Test-Path $path)) { return @{} }
    try {
        $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return @{} }
        $obj = $raw | ConvertFrom-Json
        $ht = @{}
        if ($null -ne $obj) {
            foreach ($prop in $obj.PSObject.Properties) {
                $ht[$prop.Name] = $prop.Value
            }
        }
        return $ht
    } catch {
        return @{}
    }
}

function Create-Shortcut([string]$lnkPath, [string]$targetPath, [string]$workDir) {
    try {
        $wsh = New-Object -ComObject WScript.Shell
        $sc = $wsh.CreateShortcut($lnkPath)
        $sc.TargetPath = $targetPath
        $sc.WorkingDirectory = $workDir
        $sc.IconLocation = "$targetPath,0"
        $sc.Save()
    } catch {}
}

function Get-ExeProductVersion([string]$exePath) {
    if (-not (Test-Path $exePath)) { return $null }
    try {
        $info = (Get-Item $exePath).VersionInfo
        if (-not [string]::IsNullOrWhiteSpace($info.ProductVersion)) {
            return $info.ProductVersion.Trim()
        }
        if (-not [string]::IsNullOrWhiteSpace($info.FileVersion)) {
            return $info.FileVersion.Trim()
        }
    } catch {}
    return $null
}

function Resolve-TargetLayout([string]$rawTarget) {
    $trimmed = if ($rawTarget) { $rawTarget.Trim().Trim('"') } else { "" }
    if ([string]::IsNullOrWhiteSpace($trimmed)) {
        return @{
            IsPortable = $false
            InstallDir = (Join-Path $env:LOCALAPPDATA "Programs\LongshotLauncher")
            InstalledExe = (Join-Path $env:LOCALAPPDATA "Programs\LongshotLauncher\LongshotLauncher.exe")
            LauncherHome = (Join-Path $env:LOCALAPPDATA "LongshotLauncher")
            DataProfilesDir = (Join-Path $env:LOCALAPPDATA "Longshot\data\profiles")
            PortableContainer = $null
        }
    }

    # Si solo pasan letra de disco ("D" o "D:" o "D:\"), instalar en D:\ZeldaOc
    if ($trimmed -match '^([A-Za-z]):?\\?$') {
        $letter = $Matches[1].ToUpperInvariant()
        $targetDir = "${letter}:\ZeldaOc"
    } else {
        $targetDir = $trimmed.TrimEnd('\')
        if ($targetDir -match '^[A-Za-z]:$') {
            $targetDir = "$targetDir\ZeldaOc"
        }
    }

    $driveRoot = [System.IO.Path]::GetPathRoot($targetDir)
    if ($driveRoot -and -not (Test-Path $driveRoot)) {
        throw "La unidad o ruta '$driveRoot' no existe o no esta conectada."
    }

    # Evitar carpetas reservadas por el modo portable de LongshotLauncher
    $container = Join-Path $targetDir "Longshot"
    $reserved = @(
        (Join-Path $env:USERPROFILE "Games\Longshot"),
        (Join-Path $env:LOCALAPPDATA "Longshot"),
        (Join-Path $env:APPDATA "Longshot")
    )
    foreach ($r in $reserved) {
        if ($container.Equals($r, [System.StringComparison]::OrdinalIgnoreCase)) {
            $targetDir = Join-Path $targetDir "ZeldaOc"
            $container = Join-Path $targetDir "Longshot"
            break
        }
    }

    return @{
        IsPortable = $true
        InstallDir = $targetDir
        InstalledExe = (Join-Path $targetDir "LongshotLauncher.exe")
        LauncherHome = (Join-Path $container "data")
        DataProfilesDir = (Join-Path $container "data\profiles")
        PortableContainer = $container
        PortableCache = (Join-Path $container "cache")
        PortableMarker = (Join-Path $container ".portable")
    }
}

function Find-ZeldaNup([string]$preferredDir) {
    $shellDownloads = $null
    try {
        $shellDownloads = (New-Object -ComObject Shell.Application).NameSpace("shell:Downloads").Self.Path
    } catch {}

    $priorityRoots = @(
        $preferredDir,
        (Get-Location).Path,
        $shellDownloads,
        (Join-Path $env:USERPROFILE "Downloads"),
        ([Environment]::GetFolderPath("Desktop")),
        (Join-Path $env:USERPROFILE "Desktop"),
        ([Environment]::GetFolderPath("MyDocuments")),
        (Join-Path $env:USERPROFILE "Documents"),
        (Join-Path $env:USERPROFILE "Games"),
        (Join-Path $env:USERPROFILE "Videos"),
        $env:USERPROFILE
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique

    foreach ($root in $priorityRoots) {
        $found = Get-ChildItem -Path $root -Filter $TargetNupName -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.FullName }
    }

    foreach ($root in $priorityRoots) {
        $found = Get-ChildItem -Path $root -Filter $FallbackNupPattern -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.FullName }
    }

    $skipDirs = @("Windows", "Program Files", "Program Files (x86)", "ProgramData", '$Recycle.Bin', "System Volume Information", "Recovery", "AppData")
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -and (Test-Path $_.Root) }
    foreach ($drv in $drives) {
        Write-Host "  Buscando en unidad $($drv.Root)..." -ForegroundColor DarkGray
        $topDirs = Get-ChildItem -Path $drv.Root -Directory -ErrorAction SilentlyContinue | Where-Object { $skipDirs -notcontains $_.Name }
        $topFiles = Get-ChildItem -Path $drv.Root -Filter $TargetNupName -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($topFiles) { return $topFiles.FullName }

        foreach ($d in $topDirs) {
            $found = Get-ChildItem -Path $d.FullName -Filter $TargetNupName -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { return $found.FullName }
        }
        foreach ($d in $topDirs) {
            $found = Get-ChildItem -Path $d.FullName -Filter $FallbackNupPattern -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { return $found.FullName }
        }
    }

    return $null
}

Write-Title "ZeldaOc: Longshot Launcher + Zelda OoT"

# ------------------------------------------------------------------
# 0. Elegir disco / carpeta de instalacion
# ------------------------------------------------------------------
$requestedTarget = $null
if (-not [string]::IsNullOrWhiteSpace($InstallPath)) {
    $requestedTarget = $InstallPath
} elseif (-not [string]::IsNullOrWhiteSpace($Drive)) {
    $requestedTarget = $Drive
} elseif (-not [string]::IsNullOrWhiteSpace($env:ZELDA_INSTALL_DIR)) {
    $requestedTarget = $env:ZELDA_INSTALL_DIR
} elseif (-not [string]::IsNullOrWhiteSpace($env:ZELDA_DRIVE)) {
    $requestedTarget = $env:ZELDA_DRIVE
} else {
    $sysRoot = ($env:SystemDrive.TrimEnd('\') + "\")
    $driveInfos = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -ne [System.IO.DriveType]::CDRom })

    if ($driveInfos.Count -eq 0) {
        throw "No se detectaron discos disponibles para instalar."
    }

    Write-Host "  Elige en que disco quieres instalar TODO (launcher, compilador, cache y ~31 GB del juego):" -ForegroundColor White
    Write-Host ""
    for ($i = 0; $i -lt $driveInfos.Count; $i++) {
        $di = $driveInfos[$i]
        $num = $i + 1
        $freeGb = [Math]::Round($di.AvailableFreeSpace / 1GB, 1)
        $totalGb = [Math]::Round($di.TotalSize / 1GB, 1)
        $lbl = if ([string]::IsNullOrWhiteSpace($di.VolumeLabel)) { "Disco local" } else { $di.VolumeLabel }
        $sysTag = if ($di.Name.Equals($sysRoot, [System.StringComparison]::OrdinalIgnoreCase)) { " [Sistema/Windows]" } else { "" }
        $spaceWarn = if ($freeGb -lt 35) { " [Poco espacio: <35 GB]" } else { "" }
        $color = if ($freeGb -lt 35) { "Yellow" } else { "Cyan" }
        Write-Host ("    [{0}] {1}  [{2}]  {3} GB libres de {4} GB{5}{6}" -f $num, $di.Name, $lbl, $freeGb, $totalGb, $sysTag, $spaceWarn) -ForegroundColor $color
    }
    $optCustom = $driveInfos.Count + 1
    $optAppData = $driveInfos.Count + 2
    Write-Host ("    [{0}] Escribir una carpeta personalizada" -f $optCustom) -ForegroundColor Gray
    Write-Host ("    [{0}] Instalacion estandar en AppData ({1})" -f $optAppData, $sysRoot) -ForegroundColor Gray
    Write-Host ""

    while ($true) {
        $sel = (Read-Host "  Elige una opcion (1-$optAppData)").Trim()
        if ([string]::IsNullOrWhiteSpace($sel)) {
            Write-Warn "Por favor elige un numero de disco de la lista."
            continue
        }

        $chosenDrive = $null
        if ($sel -match '^\d+$') {
            $idx = [int]$sel
            if ($idx -ge 1 -and $idx -le $driveInfos.Count) {
                $chosenDrive = $driveInfos[$idx - 1]
            } elseif ($idx -eq $optCustom) {
                $customPath = (Read-Host "  Escribe la ruta completa (ej: D:\Juegos\ZeldaOc)").Trim()
                if (-not [string]::IsNullOrWhiteSpace($customPath)) {
                    $requestedTarget = $customPath
                    break
                }
                continue
            } elseif ($idx -eq $optAppData) {
                $requestedTarget = $null
                break
            } else {
                Write-Warn "Opcion fuera de rango. Elige entre 1 y $optAppData."
                continue
            }
        } elseif ($sel -match '^([A-Za-z]):?\\?$') {
            $letterRoot = $Matches[1].ToUpperInvariant() + ":\"
            $chosenDrive = $driveInfos | Where-Object { $_.Name.Equals($letterRoot, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if (-not $chosenDrive) {
                Write-Warn "No se encontro el disco $letterRoot."
                continue
            }
        } else {
            Write-Warn "Entrada no valida. Escribe el numero (1-$optAppData) o la letra del disco."
            continue
        }

        if ($chosenDrive) {
            $chosenFreeGb = [Math]::Round($chosenDrive.AvailableFreeSpace / 1GB, 1)
            if ($chosenFreeGb -lt 35) {
                Write-Warn "El disco $($chosenDrive.Name) solo tiene $chosenFreeGb GB libres (el juego compilado necesita ~31 GB)."
                $confirmLow = (Read-Host "  Continuar en $($chosenDrive.Name) de todas formas? [s/N]").Trim().ToLowerInvariant()
                if ($confirmLow -notin @("s", "si", "y", "yes")) {
                    continue
                }
            }
            $requestedTarget = $chosenDrive.Name
            break
        }
    }
}

$layout = Resolve-TargetLayout $requestedTarget
$InstallDir = $layout.InstallDir
$InstalledExe = $layout.InstalledExe
$LauncherHome = $layout.LauncherHome
$DataProfilesDir = $layout.DataProfilesDir

if ($layout.IsPortable) {
    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    New-Item -ItemType Directory -Force -Path $layout.LauncherHome | Out-Null
    New-Item -ItemType Directory -Force -Path $layout.PortableCache | Out-Null
    if (-not (Test-Path $layout.PortableMarker)) {
        [System.IO.File]::WriteAllBytes($layout.PortableMarker, @())
    }
    Write-Ok "Modo portable activado en: $InstallDir (todo se guardara en este disco)"
} else {
    Write-Ok "Instalacion estandar en: $InstallDir"
}

# ------------------------------------------------------------------
# 1. Consultar ultima version oficial de LongshotLauncher
# ------------------------------------------------------------------
Write-Title "1/4 Comprobando ultima version oficial de Longshot"

$release = $null
$targetTag = $null
$exeAsset = $null
$shaAsset = $null

try {
    $headers = @{ "User-Agent" = "ZeldaOc-Installer" }
    $releases = Invoke-RestMethod -Uri $ApiReleasesUrl -Headers $headers
    if ($IncludeNightly) {
        $release = $releases | Select-Object -First 1
    } else {
        $release = $releases | Where-Object { -not $_.prerelease } | Select-Object -First 1
        if (-not $release) {
            $release = $releases | Select-Object -First 1
        }
    }
    if ($release) {
        $targetTag = $release.tag_name
        $exeAsset = $release.assets | Where-Object { $_.name -match '^LongshotLauncher-.*-windows-x64\.exe$' } | Select-Object -First 1
        if (-not $exeAsset) {
            $exeAsset = $release.assets | Where-Object { $_.name -match '^LongshotLauncher-.*-windows-x64-setup\.exe$' } | Select-Object -First 1
        }
        $shaAsset = $release.assets | Where-Object { $_.name -eq "SHA256SUMS" } | Select-Object -First 1
        Write-Ok "Ultima version oficial detectada: $targetTag"
    }
} catch {
    Write-Warn "No se pudo consultar git.magicbean.dev: $($_.Exception.Message)"
}

# Comprobar si ya esta descargada la ultima version
$existingCandidates = @(
    $InstalledExe,
    (Join-Path $env:LOCALAPPDATA "Programs\LongshotLauncher\LongshotLauncher.exe"),
    (Join-Path $env:LOCALAPPDATA "LongshotLauncher\LongshotLauncher.exe")
)
$dlFolder = Join-Path $env:USERPROFILE "Downloads"
if (Test-Path $dlFolder) {
    $dlExes = Get-ChildItem -Path $dlFolder -Filter "LongshotLauncher-*windows-x64*.exe" -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
    foreach ($f in $dlExes) { $existingCandidates += $f.FullName }
}

$needDownload = $true
$alreadyPath = $null

foreach ($cand in ($existingCandidates | Select-Object -Unique)) {
    if (Test-Path $cand) {
        $ver = Get-ExeProductVersion $cand
        if (-not $targetTag -or ($ver -and $ver -eq $targetTag)) {
            $alreadyPath = $cand
            $needDownload = $false
            break
        }
    }
}

if (-not $needDownload -and $alreadyPath) {
    if ($alreadyPath -ne $InstalledExe) {
        New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
        Copy-Item -Path $alreadyPath -Destination $InstalledExe -Force
    }
    $curVer = Get-ExeProductVersion $InstalledExe
    Write-Ok "Longshot Launcher ya estaba descargado ($curVer): $InstalledExe"
} elseif ($exeAsset) {
    $running = Get-Process -Name "LongshotLauncher" -ErrorAction SilentlyContinue
    if ($running) {
        Write-Warn "Cerrando instancia previa de LongshotLauncher para actualizar..."
        $running | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 700
    }

    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    $tmpExe = Join-Path $env:TEMP $exeAsset.name
    Write-Host "  Descargando $($exeAsset.name) ($([Math]::Round($exeAsset.size / 1MB, 1)) MB)..." -ForegroundColor Gray

    $curlExe = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curlExe) {
        Invoke-External { & curl.exe -fL --progress-bar -o $tmpExe $exeAsset.browser_download_url }
        if ($LASTEXITCODE -ne 0) {
            throw "Fallo la descarga de LongshotLauncher (codigo $LASTEXITCODE)."
        }
    } else {
        Invoke-WebRequest -Uri $exeAsset.browser_download_url -OutFile $tmpExe -UseBasicParsing
    }

    if ($shaAsset) {
        try {
            $sumsText = Invoke-RestMethod -Uri $shaAsset.browser_download_url -Headers @{ "User-Agent" = "ZeldaOc-Installer" }
            $expectedLine = ($sumsText -split "`r?`n") | Where-Object { $_ -match "\s+\*?$([regex]::Escape($exeAsset.name))$" } | Select-Object -First 1
            if ($expectedLine) {
                $expectedHash = ($expectedLine.Trim() -split "\s+")[0].ToLowerInvariant()
                $actualHash = (Get-FileHash -Algorithm SHA256 -Path $tmpExe).Hash.ToLowerInvariant()
                if ($actualHash -ne $expectedHash) {
                    Remove-Item $tmpExe -Force -ErrorAction SilentlyContinue
                    throw "SHA256 incorrecto para $($exeAsset.name)."
                }
                Write-Ok "Integridad SHA256 verificada."
            }
        } catch {
            Write-Warn "No se pudo verificar SHA256: $($_.Exception.Message)"
        }
    }

    Move-Item -Path $tmpExe -Destination $InstalledExe -Force
    Write-Ok "Longshot Launcher $targetTag instalado en: $InstalledExe"
} else {
    if (Test-Path $InstalledExe) {
        Write-Warn "Sin conexion con releases; usando el Longshot Launcher ya instalado."
    } else {
        Write-Err "No se pudo descargar Longshot Launcher ni se encontro una copia local."
        Write-Warn "Descargalo manualmente en: https://git.magicbean.dev/MagicBeanDev/LongshotLauncher/releases"
        exit 1
    }
}

Create-Shortcut (Join-Path ([Environment]::GetFolderPath("Desktop")) "Longshot Launcher.lnk") $InstalledExe $InstallDir
$startPrograms = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
if (Test-Path $startPrograms) {
    Create-Shortcut (Join-Path $startPrograms "Longshot Launcher.lnk") $InstalledExe $InstallDir
}

# ------------------------------------------------------------------
# 2. Buscar archivo de Zelda (.nup)
# ------------------------------------------------------------------
Write-Title "2/4 Buscando archivo de Zelda ($TargetNupName)"

$resolvedNup = $null
if (-not [string]::IsNullOrWhiteSpace($NupPath) -and (Test-Path $NupPath)) {
    $resolvedNup = (Resolve-Path -LiteralPath $NupPath).Path
} else {
    $resolvedNup = Find-ZeldaNup $InstallDir
}

if (-not $resolvedNup) {
    Write-Warn "No se encontro automaticamente '$TargetNupName'."
    Write-Host "  Abriendo selector para que elijas tu archivo .nup..." -ForegroundColor Yellow
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Selecciona tu archivo de Zelda ($TargetNupName)"
        $dlg.Filter = "Archivo NUP (*.nup)|*.nup|Todos los archivos (*.*)|*.*"
        $dlg.InitialDirectory = Join-Path $env:USERPROFILE "Downloads"
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $resolvedNup = $dlg.FileName
        }
    } catch {}
}

if (-not $resolvedNup -or -not (Test-Path $resolvedNup)) {
    Write-Err "No se encontro ningun archivo .nup de Zelda."
    Write-Warn "Copia '$TargetNupName' en Descargas o en cualquier carpeta y vuelve a ejecutar el comando."
    exit 1
}

Write-Ok "Archivo de juego encontrado: $resolvedNup"

# ------------------------------------------------------------------
# 3. Vincular el archivo .nup automaticamente con LongshotLauncher
# ------------------------------------------------------------------
Write-Title "3/4 Vinculando juego con Longshot Launcher"

New-Item -ItemType Directory -Force -Path $LauncherHome | Out-Null

# 3a) launcher-settings.json (archivo principal de LongshotLauncher v2+)
$launcherSettingsPath = Join-Path $LauncherHome "launcher-settings.json"
$lsObj = Read-JsonObject $launcherSettingsPath
$lsObj["format"] = 2
if (-not $lsObj.ContainsKey("language") -or [string]::IsNullOrWhiteSpace([string]$lsObj["language"])) {
    $lsObj["language"] = "es"
}
$lsObj["nup"] = $resolvedNup
if ($lsObj.ContainsKey("romfs")) { $lsObj.Remove("romfs") }
if ($lsObj.ContainsKey("exefs")) { $lsObj.Remove("exefs") }
Write-Utf8NoBom $launcherSettingsPath ($lsObj | ConvertTo-Json -Depth 10)
Write-Ok "Vinculado en $launcherSettingsPath"

# 3b) settings.json (para que link_stable_source lo enlace automaticamente al primer perfil al arrancar)
$legacySettingsPath = Join-Path $LauncherHome "settings.json"
$stableMarkerPath = Join-Path $LauncherHome "stable-source-v1.json"
if (-not (Test-Path $stableMarkerPath)) {
    $stObj = Read-JsonObject $legacySettingsPath
    $stObj["format"] = 2
    $stObj["nup"] = $resolvedNup
    $stObj["romfs"] = $null
    $stObj["exefs"] = $null
    if (-not $stObj.ContainsKey("language")) { $stObj["language"] = "es" }
    if (-not $stObj.ContainsKey("relistedLostBuilds")) { $stObj["relistedLostBuilds"] = $true }
    if (-not $stObj.ContainsKey("keptFolders")) { $stObj["keptFolders"] = @() }
    if (-not $stObj.ContainsKey("keptFolderNames")) { $stObj["keptFolderNames"] = @() }
    Write-Utf8NoBom $legacySettingsPath ($stObj | ConvertTo-Json -Depth 10)
    Write-Ok "Preparado enlace automatico inicial en $legacySettingsPath"
}

# 3c) Si ya existe un perfil en Longshot\data\profiles, actualizar tambien su campo "game"
if (Test-Path $DataProfilesDir) {
    $profileFiles = Get-ChildItem -Path $DataProfilesDir -Filter "profile.json" -File -Recurse -ErrorAction SilentlyContinue
    foreach ($pf in $profileFiles) {
        $pObj = Read-JsonObject $pf.FullName
        $pObj["game"] = $resolvedNup
        Write-Utf8NoBom $pf.FullName ($pObj | ConvertTo-Json -Depth 10)
        Write-Ok "Perfil actualizado: $($pf.FullName)"
    }
}

# ------------------------------------------------------------------
# 4. Iniciar el port (Longshot Launcher, NO la partida)
# ------------------------------------------------------------------
Write-Title "4/4 Todo listo - Iniciando Longshot Launcher"
Write-Host "  El juego ya esta vinculado. Solo te queda pulsar Construir/Build en el launcher." -ForegroundColor White
if ($layout.IsPortable) {
    Write-Host "  Carpeta portable completa: $InstallDir" -ForegroundColor Gray
}
Write-Host ""

if (-not $NoLaunch) {
    $alreadyRunning = Get-Process -Name "LongshotLauncher" -ErrorAction SilentlyContinue
    if ($alreadyRunning) {
        Write-Host "  Reiniciando Longshot Launcher para aplicar el enlace del juego..." -ForegroundColor DarkGray
        $alreadyRunning | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 600
    }
    Start-Process -FilePath $InstalledExe -WorkingDirectory $InstallDir
    Write-Ok "Longshot Launcher iniciado (port abierto con el archivo vinculado)."
} else {
    Write-Ok "Modo -NoLaunch activo; puedes abrirlo desde: $InstalledExe"
}
