@echo off
rem Makes 4 backup files with the same timestamp and keeps the newest 7 backups.
rem Use "backup.bat /quiet" to run without the pause at the end.
setlocal
cd /d "%~dp0dumps"
where pg_dump >nul 2>nul || set "PATH=C:\Program Files\PostgreSQL\18\bin;%PATH%"
for /f %%t in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "NAME=trekbase_%%t"
set "CONNECT=-w -h localhost -U postgres"

echo [1/4] Full backup, custom format
pg_dump %CONNECT% -Fc -f "%NAME%_full.dump" trekbase || goto failed
echo [2/4] Full backup, plain SQL
pg_dump %CONNECT% -f "%NAME%_plain.sql" trekbase || goto failed
echo [3/4] Schema only
pg_dump %CONNECT% --schema-only -f "%NAME%_schema.sql" trekbase || goto failed
echo [4/4] Data only (a warning about guides is normal, a guide can have a mentor in the same table)
pg_dump %CONNECT% --data-only -f "%NAME%_data.sql" trekbase || goto failed

echo.
echo Deleting backups older than the newest 7:
for /f "skip=7 delims=" %%f in ('dir /b /o-n "trekbase_*_full.dump"') do call :delete_set "%%f"

echo.
echo BACKUP FINISHED: %NAME%
dir /b "%NAME%_*"
if /i not "%~1"=="/quiet" pause
exit /b 0

:delete_set
set "OLD=%~1"
set "OLD=%OLD:_full.dump=%"
echo   %OLD%
del "%OLD%_full.dump" "%OLD%_plain.sql" "%OLD%_schema.sql" "%OLD%_data.sql" 2>nul
exit /b 0

:failed
echo.
echo BACKUP FAILED. Old backups were not deleted. Unfinished files are removed.
del "%NAME%_*" 2>nul
if /i not "%~1"=="/quiet" pause
exit /b 1
