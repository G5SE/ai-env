@echo off
rem Lanceur Windows : « ai-env » sans extension n'est pas exécutable hors de sh.
rem Le python du PATH d'abord (un ancien lanceur py peut choisir un Python plus vieux) ;
rem le test écarte aussi l'alias du Microsoft Store.
python -c "import sys; sys.exit(sys.version_info < (3, 8))" >nul 2>&1
if %errorlevel%==0 (
    python "%~dp0ai-env" %*
) else (
    py -3 "%~dp0ai-env" %*
)
exit /b %errorlevel%
