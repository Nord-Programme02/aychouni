@echo off
chcp 65001 >nul
title تثبيت برنامج محل عيشوني

echo ===================================================
echo       جاري تثبيت وتجهيز برنامج محل عيشوني
echo ===================================================
echo.

set "MSIX_FILE=%~dp0build\windows\x64\runner\Release\aychouni.msix"
if not exist "%MSIX_FILE%" set "MSIX_FILE=%~dp0aychouni.msix"
if not exist "%MSIX_FILE%" set "MSIX_FILE=%USERPROFILE%\Desktop\aychouni.msix"

if not exist "%MSIX_FILE%" (
    echo [خطأ] لم يتم العثور على ملف aychouni.msix!
    echo يرجى بناء الحزمة أولاً باستخدام الأمر: dart run msix:create
    pause
    exit /b 1
)

echo [1/3] منح صلاحيات القراءة لخدمة التثبيت لمنع خطأ 0x80070005...
icacls "%MSIX_FILE%" /grant "*S-1-15-2-1:(R)" /grant "Users:(R)" >nul 2>&1

echo [2/3] فك الحظر عن الحزمة (Unblock)...
powershell -NoProfile -Command "Unblock-File -Path '%MSIX_FILE%'" >nul 2>&1

echo [3/3] جاري تثبيت الحزمة على النظام...
powershell -NoProfile -Command "Add-AppxPackage -Path '%MSIX_FILE%'"

if %ERRORLEVEL% equ 0 (
    echo.
    echo ===================================================
    echo    تهانينا! تم تثبيت برنامج محل عيشوني بنجاح!
    echo ===================================================
) else (
    echo.
    echo حدث خطأ أثناء التثبيت المباشر. يمكنك الآن النقر المزدوج على ملف:
    echo %MSIX_FILE%
)

echo.
pause
