@echo off
REM ===========================================================================
REM  Запуск "Дрожь"
REM
REM  Использование:
REM    run_game.bat              — запустить игру (единый зимний мир)
REM    run_game.bat --editor     — открыть проект в редакторе Godot
REM    run_game.bat --headless   — прогнать без окна (проверка ошибок)
REM    run_game.bat --winter     — зимняя процедурная локация 500x500
REM    run_game.bat --legacy     — старая сцена деревни (8 роботов)
REM    run_game.bat --stop       — закрыть запущенный Godot
REM ===========================================================================
setlocal
cd /d "%~dp0"

set "PROJECT_DIR=%~dp0"
set "PROJECT_DIR=%PROJECT_DIR:~0,-1%"

REM --- Ищем Godot: сначала рядом с проектом, потом в PATH, потом известные пути.
set "GODOT="

if exist "%PROJECT_DIR%\Godot.exe" set "GODOT=%PROJECT_DIR%\Godot.exe"

if not defined GODOT call :find_in_path
if not defined GODOT call :find_in_dirs
if not defined GODOT goto :no_godot

echo Godot: %GODOT%
echo Проект: %PROJECT_DIR%
echo.

if /i "%~1"=="--stop" goto :do_stop
if /i "%~1"=="--editor" goto :do_editor
if /i "%~1"=="--headless" goto :do_headless
if /i "%~1"=="--winter" goto :do_winter
if /i "%~1"=="--legacy" goto :do_legacy
goto :do_play


:find_in_path
for %%I in (Godot_v4.7.2-stable_mono_win64_console.exe Godot_v4.7.2-stable_mono_win64.exe Godot.exe godot.exe) do call :try_path_where %%I
goto :eof


:try_path_where
if defined GODOT goto :eof
for /f "delims=" %%P in ('where %~1 2^>nul') do (
    if not defined GODOT set "GODOT=%%P"
)
goto :eof


:find_in_dirs
call :try_dir "D:\Godot"
call :try_dir "C:\Godot"
call :try_dir "D:\Tools\Godot"
call :try_dir "C:\Tools\Godot"
call :try_dir "C:\Program Files\Godot"
goto :eof


:try_dir
if defined GODOT goto :eof
if not exist "%~1" goto :eof
for /f "delims=" %%F in ('dir /b /s "%~1\Godot*_console.exe" 2^>nul') do (
    if not defined GODOT set "GODOT=%%F"
)
if defined GODOT goto :eof
for /f "delims=" %%F in ('dir /b /s "%~1\Godot*.exe" 2^>nul') do (
    if not defined GODOT set "GODOT=%%F"
)
goto :eof


:no_godot
echo.
echo [ОШИБКА] Godot не найден.
echo.
echo Положи Godot.exe в папку проекта или добавь его в PATH.
echo Известный путь сейчас: D:\Godot
echo.
pause
exit /b 1


:do_stop
echo Останавливаю Godot...
taskkill /f /im Godot*.exe >nul 2>&1
echo Готово.
exit /b 0


:do_editor
echo Запускаю редактор...
start "" "%GODOT%" --editor --path "%PROJECT_DIR%"
exit /b 0


:do_headless
echo Запускаю в headless-режиме (проверка ошибок)...
"%GODOT%" --headless --path "%PROJECT_DIR%" --quit-after 600
echo.
echo Код возврата: %errorlevel%
pause
exit /b %errorlevel%


:do_winter
REM --- Зимняя процедурная локация 500x500 (отдельная сцена).
echo Запускаю зимний биом...
echo (Esc — вернуть курсор, Ctrl+R — перегенерировать мир)
echo.
"%GODOT%" --path "%PROJECT_DIR%" res://scenes/winter_biome.tscn
exit /b 0


:do_legacy
REM --- Старая сцена деревни: 8 роботов, статическая раскладка.
echo Запускаю старую сцену деревни...
echo.
"%GODOT%" --path "%PROJECT_DIR%" res://scenes/world.tscn
exit /b 0


:do_play
REM --- Обычный запуск игры: единый зимний мир.
echo Запускаю игру (единый зимний мир)...
echo (закрыть — нажми Ctrl+C или закрой окно)
echo.
echo "%GODOT%" | find /i "_console" >nul
if not errorlevel 1 (
    "%GODOT%" --path "%PROJECT_DIR%" res://scenes/winter_biome.tscn
) else (
    start "" "%GODOT%" --path "%PROJECT_DIR%" res://scenes/winter_biome.tscn
)
exit /b 0
