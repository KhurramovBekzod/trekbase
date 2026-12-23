@echo off
rem Restores the newest backup into trekbase_restore_test and compares row counts.
rem The trekbase database is only read. Use "/quiet" to run without the pause.
setlocal enabledelayedexpansion
cd /d "%~dp0dumps"
where pg_restore >nul 2>nul || set "PATH=C:\Program Files\PostgreSQL\18\bin;%PATH%"
set "CONNECT=-w -h localhost -U postgres"
set "TESTDB=trekbase_restore_test"

set "DUMP="
for /f "delims=" %%f in ('dir /b /on "trekbase_*_full.dump" 2^>nul') do set "DUMP=%%f"
if not defined DUMP (
    echo No backup found. Run backup.bat first.
    goto failed
)
echo Newest backup: %DUMP%

echo.
echo [1/3] Checking the file with pg_restore --list
pg_restore --list "%DUMP%" > "%TEMP%\trekbase_list.txt" || goto failed
for /f %%n in ('find /c "TABLE DATA" ^< "%TEMP%\trekbase_list.txt"') do echo       The file is readable and has data for %%n tables

echo.
echo [2/3] Restoring into %TESTDB%
dropdb %CONNECT% --if-exists --force %TESTDB% || goto failed
createdb %CONNECT% -T template0 %TESTDB% || goto failed
pg_restore %CONNECT% --exit-on-error -d %TESTDB% "%DUMP%" || goto failed
echo       Restore finished without errors

echo.
echo [3/3] Comparing row counts
echo       table                trekbase   restored
set "DIFFERENT=0"
set "TABLES=0"
for /f %%t in ('psql %CONNECT% -X -d trekbase -Atc "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY 1"') do (
    set "A=?"
    set "B=missing"
    for /f %%a in ('psql %CONNECT% -X -d trekbase -Atc "SELECT COUNT(*) FROM %%t"') do set "A=%%a"
    for /f %%b in ('psql %CONNECT% -X -d %TESTDB% -Atc "SELECT COUNT(*) FROM %%t"') do set "B=%%b"
    set "RESULT=OK"
    if not "!A!"=="!B!" set "RESULT=DIFFERENT" & set /a DIFFERENT+=1
    set "T=%%t                    "
    set "A=         !A!"
    set "B=         !B!"
    echo       !T:~0,20! !A:~-8!   !B:~-8!   !RESULT!
    set /a TABLES+=1
)
if %TABLES%==0 goto failed
echo.
if %DIFFERENT%==0 (
    echo RESTORE TEST PASSED: all %TABLES% tables have the same number of rows.
) else (
    echo %DIFFERENT% TABLES ARE DIFFERENT. This is normal only if trekbase changed after the backup.
)
if /i not "%~1"=="/quiet" pause
exit /b %DIFFERENT%

:failed
echo.
echo RESTORE TEST FAILED.
if /i not "%~1"=="/quiet" pause
exit /b 1
