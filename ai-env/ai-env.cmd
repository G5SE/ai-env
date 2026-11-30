@echo off
rem Lanceur Windows : « ai-env » sans extension n'est pas exécutable hors de sh.
where py >nul 2>&1
if %errorlevel%==0 (
    py -3 "%~dp0ai-env" %*
) else (
    python "%~dp0ai-env" %*
)
exit /b %errorlevel%
