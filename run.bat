@echo off
echo [*] Setting up adb reverse port forwarding...
where adb >nul 2>nul
if %ERRORLEVEL% equ 0 (
    adb reverse tcp:3001 tcp:3001
) else if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
    "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" reverse tcp:3001 tcp:3001
)
echo [*] Port 3001 forwarded. Starting Flutter...
flutter run %*
