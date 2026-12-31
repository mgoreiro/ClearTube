# Genera dist\ClearTube-<versión>-setup.exe (Windows).
# Requisitos: Flutter en el PATH e Inno Setup 6 instalado.
#   powershell -File tool\build_installer.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

# La versión del instalador, de pubspec.yaml (única fuente de verdad).
$ver = [regex]::Match((Get-Content pubspec.yaml -Raw), '(?m)^version:\s*(\d+\.\d+\.\d+)').Groups[1].Value
$iss = Get-Content installer\cleartube.iss -Raw
if ($iss -notmatch "#define AppVersion `"$([regex]::Escape($ver))`"") {
  throw "La versión de installer\cleartube.iss no coincide con pubspec.yaml ($ver)"
}

flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build falló' }

# Runtime de Visual C++ (despliegue local).
$redist = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft Visual Studio\2022\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT" -Directory -ErrorAction SilentlyContinue |
  Sort-Object FullName | Select-Object -Last 1
if (-not $redist) { throw 'No se encontró Microsoft.VC143.CRT (instala las Build Tools de C++)' }

$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'No se encontró Inno Setup 6' }

& $iscc "/DVcRedist=$($redist.FullName)" installer\cleartube.iss
if ($LASTEXITCODE -ne 0) { throw 'ISCC falló' }

$out = "dist\ClearTube-$ver-setup.exe"
$h = Get-FileHash $out -Algorithm SHA256
"{0}  {1:N1} MB`nSHA-256 {2}" -f $out, ((Get-Item $out).Length / 1MB), $h.Hash
"$($h.Hash.ToLower())  ClearTube-$ver-setup.exe" | Set-Content "dist\ClearTube-$ver-setup.exe.sha256" -Encoding ascii
