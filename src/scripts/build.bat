@echo off
REM ==============================================================================
REM Build Script for GAN FPGA Implementation
REM Target: Basys 3 (Artix-7)
REM ==============================================================================

echo.
echo ==========================================
echo GAN FPGA Build Script
echo Target: Basys 3 (Artix-7)
echo ==========================================
echo.

REM Check if Vivado is in PATH
where vivado >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo ERROR: Vivado not found in PATH!
    echo Please run this script from Vivado command prompt or add Vivado to PATH.
    echo Example: C:\Xilinx\Vivado\2023.1\settings64.bat
    pause
    exit /b 1
)

REM Navigate to scripts directory
cd /d "%~dp0"

REM Run Vivado in batch mode
echo Running Vivado synthesis and implementation...
vivado -mode batch -source build.tcl -log build.log -journal build.jou

if %ERRORLEVEL% neq 0 (
    echo.
    echo ERROR: Build failed! Check build.log for details.
    pause
    exit /b 1
)

echo.
echo ==========================================
echo BUILD SUCCESSFUL!
echo ==========================================
echo.
echo Bitstream location:
echo   vivado_project\gan_fpga.runs\impl_1\gan_top.bit
echo.
echo To program Basys 3:
echo   1. Open Vivado Hardware Manager
echo   2. Connect Basys 3 via USB
echo   3. Program device with gan_top.bit
echo.

pause
