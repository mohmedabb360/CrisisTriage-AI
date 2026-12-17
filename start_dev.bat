@echo off
title CrisisTriage-AI Local Backend Launcher
echo ============================================
echo   CrisisTriage-AI - Yerel Sunucu Baslatma
echo ============================================
echo.

set "ADB_EXE=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
if exist "%ADB_EXE%" (
    echo [1/2] Telefon USB koprusu kuruluyor (adb reverse tcp:8000 tcp:8000)...
    "%ADB_EXE%" reverse tcp:8000 tcp:8000
    if errorlevel 1 (
        echo [!] Telefon USB ile bagli degil veya hata ayiklama kapali. Yine de sunucu baslatiliyor...
    ) else (
        echo [OK] USB koprusu hazir!
    )
) else (
    echo [!] adb.exe bulunamadi. Sadece yerel sunucu baslatiliyor...
)

echo.
echo [2/2] FastAPI + YOLOv8 sunucusu 8000 portunda baslatiliyor...
cd /d "%~dp0backend"
call venv\Scripts\activate.bat
uvicorn main:app --port 8000
pause
