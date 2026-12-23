@echo off
rem Creates the trekbase database with schema, data, views and indexes.
setlocal
cd /d "%~dp0"
where psql >nul 2>nul || set "PATH=C:\Program Files\PostgreSQL\18\bin;%PATH%"

psql -w -X -P pager=off -h localhost -U postgres -d postgres -f database/run_all.sql
if errorlevel 1 (
    echo.
    echo SETUP FAILED. For a password error, check %APPDATA%\postgresql\pgpass.conf
    pause
    exit /b 1
)
echo.
echo SETUP FINISHED.
pause
