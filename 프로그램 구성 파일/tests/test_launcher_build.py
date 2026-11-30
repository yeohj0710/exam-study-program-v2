from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[2]
BUILD_LAUNCHERS = PROJECT_ROOT / "프로그램 구성 파일" / "scripts" / "build_windows_launchers.ps1"
BOOTSTRAP_SOURCE = PROJECT_ROOT / "프로그램 구성 파일" / "launcher" / "StudyForgeBootstrap.cs"


def test_windows_launcher_bundles_reportlab_for_pdf_export_imports():
    script = BUILD_LAUNCHERS.read_text(encoding="utf-8")

    assert '--collect-submodules "reportlab"' in script
    assert '--collect-data "reportlab"' in script


def test_windows_launcher_builds_core_in_temp_dist_before_replacing_existing_exe():
    script = BUILD_LAUNCHERS.read_text(encoding="utf-8")

    assert "$CoreBuildDistDir" in script
    assert "--distpath $CoreBuildDistDir" in script
    assert "$BuiltCoreExe = Join-Path $CoreBuildDistDir \"ExamStudyCore\\ExamStudyCore.exe\"" in script
    assert "--onedir" in script
    assert "Copy-Item -LiteralPath $BuiltCoreExe -Destination $CoreExe -Force" in script
    assert "Remove-Item -LiteralPath $CoreExe -Force" not in script


def test_bootstrap_waits_for_core_exe_during_distribution_update():
    source = BOOTSTRAP_SOURCE.read_text(encoding="utf-8")

    assert "while (!File.Exists(coreExe) && DateTime.UtcNow < fileDeadline)" in source


def test_bootstrap_opens_without_loading_window_or_closed_port_waits():
    source = BOOTSTRAP_SOURCE.read_text(encoding="utf-8")
    launcher = (BOOTSTRAP_SOURCE.parent / "studyforge_launcher.py").read_text(encoding="utf-8")

    assert "SplashForm" not in source
    assert "GetActiveTcpListeners" in source
    assert "connect_ex" not in launcher
    assert "tkinter" not in launcher
