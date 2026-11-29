<#
  构建脚本（Windows + MSYS2/MinGW）
  用法:
    .\build.ps1              仅构建
    .\build.ps1 -Run         构建并渲染一张 phong
    .\build.ps1 -Run -Mode texture
#>
param(
    [switch]$Run,
    [string]$Mode = "phong"
)

$ErrorActionPreference = 'Stop'
$root  = $PSScriptRoot
$build = Join-Path $root 'build'

# MSYS2 的 UCRT64 工具链；换成你自己的 OpenCV 路径即可
$prefix = "D:/msys64/ucrt64"

Write-Host "== 配置 ==" -ForegroundColor Cyan
cmake -S $root -B $build -G Ninja -DCMAKE_PREFIX_PATH=$prefix -DCMAKE_BUILD_TYPE=Release
if ($LASTEXITCODE -ne 0) { throw "CMake 配置失败" }

Write-Host "== 构建 ==" -ForegroundColor Cyan
cmake --build $build
if ($LASTEXITCODE -ne 0) { throw "构建失败" }

if ($Run) {
    Push-Location $build
    & '.\SoftRenderer.exe' 'output.png' $Mode
    Pop-Location
}