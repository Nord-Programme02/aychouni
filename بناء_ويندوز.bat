@echo off
chcp 65001 >nul
title بناء برنامج محل عيشوني لويندوز

echo ===================================================
echo    جاري بناء نسخة ويندوز (Release + MSIX)
echo ===================================================
echo.

cd /d "%~dp0"

echo [1/3] تحديث الحزم...
call flutter pub get
if %ERRORLEVEL% neq 0 (
    echo [خطأ] فشل flutter pub get
    pause
    exit /b 1
)

echo [2/3] بناء نسخة ويندوز النهائية (Release)...
call flutter build windows --release
if %ERRORLEVEL% neq 0 (
    echo [خطأ] فشل بناء نسخة ويندوز
    pause
    exit /b 1
)

echo [3/3] إنشاء حزمة التثبيت (MSIX)...
call dart run msix:create
if %ERRORLEVEL% neq 0 (
    echo [تنبيه] تعذر إنشاء ملف MSIX، لكن مجلد Release جاهز للتشغيل المباشر:
    echo build\windows\x64\runner\Release\aychouni.exe
    pause
    exit /b 0
)

echo.
echo ===================================================
echo    تم البناء بنجاح!
echo    الملف التنفيذي: build\windows\x64\runner\Release\aychouni.exe
echo    حزمة التثبيت:  build\windows\x64\runner\Release\aychouni.msix
echo ===================================================
echo.
pause
