@echo off
if exist SRC\BUILD.OK del SRC\BUILD.OK
if exist SRC\BUILD.ERR del SRC\BUILD.ERR
if not exist PASCAL\TPC.EXE goto notools
if not exist PASCAL\TURBO.TPL goto notools
if not exist SRC\DIST\NUL mkdir SRC\DIST
cd SRC
if exist KBVER.INC del KBVER.INC
..\PASCAL\TPC.EXE ..\PASCAL\MKVER.PAS /B /E. > GAME.LOG
if errorlevel 1 goto suberr
MKVER.EXE >> GAME.LOG
if errorlevel 1 goto suberr
del MKVER.EXE
set LAPOPT=/DLAPLAND
if "%KB2_PLAIN%"=="1" set LAPOPT=
if "%1"=="PLAIN" set LAPOPT=
..\PASCAL\TPC.EXE KB2.PAS /ULAPLAND %LAPOPT% /B /L >> GAME.LOG
if errorlevel 1 goto suberr
..\PASCAL\TPC.EXE RSPACK.PAS %LAPOPT% /B /L > RSPACK.LOG
if errorlevel 1 goto suberr
RSPACK.EXE > PACK.LOG
if errorlevel 1 goto suberr
if not "%LAPOPT%"=="" goto lap
rem A plain rebuild can reuse a seasonal DIST. Keep all player saves.
for %%f in (LAPENEMY LAPFLAKE LAPMOUNT LAPOBJ1 LAPOBJ2) do if exist DIST\%%f.PIC del DIST\%%f.PIC
for %%f in (LAPSAND LAPSTONE LAPTOWN LAPWATER LAPWIN LAPWOOD) do if exist DIST\%%f.PIC del DIST\%%f.PIC
for %%f in (LAPJOY LAPSNOW LAPWIN) do if exist DIST\MUSIC\%%f.MUS del DIST\MUSIC\%%f.MUS
goto nolap
:lap
..\PASCAL\TPC.EXE LAPLAND\LAPPACK.PAS /ULAPLAND /B /E. > LAPPACK.LOG
if errorlevel 1 goto suberr
LAPPACK.EXE >> LAPPACK.LOG
if errorlevel 1 goto suberr
copy /b LAPLAND\LAPFLAKE.PIC DIST\LAPFLAKE.PIC >> LAPPACK.LOG
if errorlevel 1 goto suberr
copy /b LAPLAND\LAPSTONE.PIC DIST\LAPSTONE.PIC >> LAPPACK.LOG
if errorlevel 1 goto suberr
:nolap
copy /b KB2.EXE DIST\KB2.EXE > COPY.LOG
if errorlevel 1 goto suberr
if not exist DIST\MUSIC\NUL mkdir DIST\MUSIC
..\PASCAL\TPC.EXE MUSIC\MUSPACK.PAS %LAPOPT% /B /L /E. > MUSIC.LOG
if errorlevel 1 goto suberr
MUSPACK.EXE >> MUSIC.LOG
if errorlevel 1 goto suberr
copy /b DOC\KB2.DOC DIST\KB2.DOC >> COPY.LOG
if errorlevel 1 goto suberr
copy /b DOC\MAPS.TXT DIST\MAPS.TXT >> COPY.LOG
if errorlevel 1 goto suberr
cd ..
echo OK> SRC\BUILD.OK
echo Complete DOS build finished.
goto end
:notools
echo Turbo Pascal 7.0 TPC.EXE and TURBO.TPL are required in PASCAL.
goto error
:suberr
cd ..
:error
echo FAILED> SRC\BUILD.ERR
echo Build failed. See SRC log files.
:end
