$ErrorActionPreference = "Stop"

$AppDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$RepoRoot = (Resolve-Path (Join-Path $AppDir "..")).Path
$LauncherDir = Join-Path $AppDir "launcher"
$IconPath = Join-Path $AppDir "public\exam-study.ico"
$CoreExe = Join-Path $LauncherDir "ExamStudyCore.exe"
$LegacyCoreExe = Join-Path $LauncherDir "StudyForgeCore.exe"
$CoreBuildDistDir = Join-Path $AppDir "build\pyinstaller-dist"
$BootstrapSource = Join-Path $LauncherDir "StudyForgeBootstrap.cs"
$BootstrapName = -join ((0xC2DC, 0xD5D8, 0x0020, 0xC790, 0xB8CC, 0x0020, 0xC554, 0xAE30, 0x0020, 0xD504, 0xB85C, 0xADF8, 0xB7A8, 0x002E, 0x0065, 0x0078, 0x0065) | ForEach-Object { [char]$_ })
$BootstrapExe = Join-Path $RepoRoot $BootstrapName
$PyInstaller = Join-Path $AppDir ".venv\Scripts\pyinstaller.exe"
$Csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"

if (-not (Test-Path -LiteralPath $Csc)) {
    throw "C# compiler not found: $Csc"
}

$IconGenerator = @'
from pathlib import Path
from PIL import Image, ImageDraw
import os

icon_path = Path(os.environ["STUDYFORGE_ICON_PATH"])
sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
BARS = [((10, 11, 39, 20), 4.5, "#c3bbff"), ((10, 25, 54, 40), 5, "#ffe08a"), ((10, 45, 33, 53), 4, "#6cc99d")]


def draw_icon(size):
    over = 8
    scale = size * over / 64
    image = Image.new("RGBA", (size * over, size * over), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((0, 0, size * over - 1, size * over - 1), radius=15 * scale, fill="#3a3350")
    for box, radius, color in BARS:
        draw.rounded_rectangle([value * scale for value in box], radius=radius * scale, fill=color)
    return image.resize((size, size), Image.LANCZOS)


images = [draw_icon(size) for size in sizes]
images[-1].save(icon_path, sizes=[(s, s) for s in sizes], append_images=images[:-1])
'@

$env:STUDYFORGE_ICON_PATH = $IconPath
try {
    $IconPython = Join-Path $AppDir ".venv\Scripts\python.exe"
    if (Test-Path -LiteralPath $IconPython) {
        $IconGenerator | & $IconPython -
        if ($LASTEXITCODE -ne 0) {
            throw "Icon generation failed"
        }
    }
    elseif (-not (Test-Path -LiteralPath $IconPath)) {
        $IconGenerator | python -
        if ($LASTEXITCODE -ne 0) {
            throw "Icon generation failed"
        }
    }
    else {
        Write-Host "Reused existing icon $IconPath"
    }
}
finally {
    Remove-Item Env:\STUDYFORGE_ICON_PATH -ErrorAction SilentlyContinue
}

if (Test-Path -LiteralPath $PyInstaller) {
    if (Test-Path -LiteralPath $CoreBuildDistDir) {
        Remove-Item -LiteralPath $CoreBuildDistDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $CoreBuildDistDir | Out-Null

    & $PyInstaller `
        --clean `
        --noconfirm `
        --onedir `
        --noconsole `
        --name "ExamStudyCore" `
        --distpath $CoreBuildDistDir `
        --workpath (Join-Path $AppDir "build\pyinstaller") `
        --specpath (Join-Path $AppDir "build") `
        --paths (Join-Path $AppDir "backend") `
        --icon $IconPath `
        --collect-submodules "reportlab" `
        --collect-data "reportlab" `
        --exclude-module tkinter `
        --exclude-module pytest `
        --exclude-module pandas `
        --exclude-module matplotlib `
        --exclude-module pyarrow `
        --exclude-module numpy `
        (Join-Path $LauncherDir "studyforge_launcher.py")
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller failed"
    }

    $BuiltCoreExe = Join-Path $CoreBuildDistDir "ExamStudyCore\ExamStudyCore.exe"
    if (-not (Test-Path -LiteralPath $BuiltCoreExe)) {
        throw "Built core executable not found: $BuiltCoreExe"
    }
    $InternalDir = Join-Path $LauncherDir "_internal"
    if (Test-Path -LiteralPath $InternalDir) {
        Remove-Item -LiteralPath $InternalDir -Recurse -Force
    }
    Copy-Item -LiteralPath (Join-Path $CoreBuildDistDir "ExamStudyCore\_internal") -Destination $InternalDir -Recurse
    Copy-Item -LiteralPath $BuiltCoreExe -Destination $CoreExe -Force
}
elseif (Test-Path -LiteralPath $LegacyCoreExe) {
    Move-Item -LiteralPath $LegacyCoreExe -Destination $CoreExe -Force
    Write-Host "Reused existing core as $CoreExe"
}
elseif (-not (Test-Path -LiteralPath $CoreExe)) {
    throw "PyInstaller not found and no existing core executable is available."
}

$BootstrapBuildDir = Join-Path ([System.IO.Path]::GetTempPath()) "studyforge-bootstrap-build"
if (Test-Path -LiteralPath $BootstrapBuildDir) {
    Remove-Item -LiteralPath $BootstrapBuildDir -Recurse -Force
}
New-Item -ItemType Directory -Path $BootstrapBuildDir | Out-Null
$TempSource = Join-Path $BootstrapBuildDir "StudyForgeBootstrap.cs"
$TempIcon = Join-Path $BootstrapBuildDir "exam-study.ico"
$TempExe = Join-Path $BootstrapBuildDir "StudyForgeBootstrap.exe"
Copy-Item -LiteralPath $BootstrapSource -Destination $TempSource
Copy-Item -LiteralPath $IconPath -Destination $TempIcon

try {
    & $Csc `
        /nologo `
        /target:winexe `
        /platform:anycpu `
        /optimize+ `
        "/win32icon:$TempIcon" `
        "/out:$TempExe" `
        "/reference:System.Windows.Forms.dll" `
        "/reference:System.Drawing.dll" `
        $TempSource
    if ($LASTEXITCODE -ne 0) {
        throw "C# bootstrap build failed"
    }
    Copy-Item -LiteralPath $TempExe -Destination $BootstrapExe -Force
}
finally {
    Remove-Item -LiteralPath $BootstrapBuildDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Built $BootstrapExe"
Write-Host "Built $CoreExe"
