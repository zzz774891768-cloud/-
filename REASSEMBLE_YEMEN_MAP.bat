@echo off
setlocal
set "SRC=%~dp0tools\source_data"
for %%F in ("%SRC%\yemen-261229.osm.pbf.part001" "%SRC%\yemen-261229.osm.pbf.part002" "%SRC%\yemen-261229.osm.pbf.part003") do (
  if not exist "%%~F" (echo ERROR: Missing %%~nxF & exit /b 1)
)
copy /b /y "%SRC%\yemen-261229.osm.pbf.part001"+"%SRC%\yemen-261229.osm.pbf.part002"+"%SRC%\yemen-261229.osm.pbf.part003" "%SRC%\yemen-261229.osm.pbf" >nul
if errorlevel 1 (echo ERROR: Could not join map data & exit /b 1)
set "EXPECTED=28e49c1d37ba3a0d029cab1af04b3af0788e840445629dc90d5f878813f6af62"
set "ACTUAL="
for /f "tokens=1" %%H in ('certutil -hashfile "%SRC%\yemen-261229.osm.pbf" SHA256 ^| findstr /r /i "^[0-9a-f][0-9a-f ]*$"') do set "ACTUAL=%%H"
set "ACTUAL=%ACTUAL: =%"
if /i not "%ACTUAL%"=="%EXPECTED%" (echo ERROR: SHA-256 mismatch & del "%SRC%\yemen-261229.osm.pbf" & exit /b 1)
echo SUCCESS: Yemen map data reassembled and SHA-256 verified.
exit /b 0
