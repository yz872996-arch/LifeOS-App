param(
    [Parameter(Mandatory = $true)]
    [string]$Version,

    [Parameter(Mandatory = $true)]
    [int]$Build,

    [ValidateSet("windows", "android", "all")]
    [string]$Platform = "all",

    [string]$OutputRoot = "D:\dev\lifeos-release",

    [string]$Notes = "",

    [string]$ServerData = "",

    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$appRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$releaseRoot = Join-Path $OutputRoot $Version
$serverRoot = (Resolve-Path (Join-Path $appRoot "..\..\lifeos_src")).Path
# 开发模式的数据目录是 lifeos_src 本身，打包后的 exe 则使用 lifeos_src\data。
$stageRoots = @(
    (Join-Path $serverRoot "updates"),
    (Join-Path $serverRoot "data\updates")
)
if ($ServerData) {
    $stageRoots = @($ServerData)
}

if ($Version -notmatch "^[0-9A-Za-z._+-]{1,40}$") {
    throw "版本号只能包含数字、字母、点、下划线、加号和连字符"
}

New-Item -ItemType Directory -Force -Path $releaseRoot | Out-Null
Push-Location $appRoot
try {
    $targets = if ($Platform -eq "all") {
        @("windows", "android")
    } else {
        @($Platform)
    }

    if (-not $SkipBuild -and $targets -contains "windows") {
        & flutter build windows --release --build-name $Version --build-number $Build
        if ($LASTEXITCODE -ne 0) {
            throw "Windows 构建失败"
        }
    }
    if (-not $SkipBuild -and $targets -contains "android") {
        & flutter build apk --release --build-name $Version --build-number $Build
        if ($LASTEXITCODE -ne 0) {
            throw "Android 构建失败，请先检查 android/key.properties 中的签名配置"
        }
    }
} finally {
    Pop-Location
}

function Write-Manifest {
    param(
        [string]$PlatformName,
        [string]$ArtifactPath,
        [string]$StageDirectory
    )

    $file = Split-Path $ArtifactPath -Leaf
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $ArtifactPath).Hash.ToLowerInvariant()
    $size = (Get-Item -LiteralPath $ArtifactPath).Length
    $manifest = [ordered]@{
        version = $Version
        build = $Build
        mandatory = $false
        notes = $Notes
        file = $file
        sha256 = $hash
        size = $size
    }
    $manifestPath = Join-Path $StageDirectory "latest.json"
    $manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8
    Copy-Item -LiteralPath $ArtifactPath -Destination (Join-Path $StageDirectory $file) -Force
    Write-Host "$PlatformName manifest: $manifestPath"
}

if ($targets -contains "windows") {
    $windowsBuild = Join-Path $appRoot "build\windows\x64\runner\Release"
    if (-not (Test-Path -LiteralPath $windowsBuild)) {
        throw "没有找到 Windows 构建目录: $windowsBuild"
    }
    $windowsZip = Join-Path $releaseRoot "LifeOS-$Version-windows-x64.zip"
    if (Test-Path -LiteralPath $windowsZip) {
        Remove-Item -LiteralPath $windowsZip -Force
    }
    Compress-Archive -Path (Join-Path $windowsBuild "*") -DestinationPath $windowsZip -CompressionLevel Optimal
    foreach ($stageRoot in $stageRoots) {
        $windowsStage = Join-Path $stageRoot "windows"
        New-Item -ItemType Directory -Force -Path $windowsStage | Out-Null
        Write-Manifest -PlatformName "Windows" -ArtifactPath $windowsZip -StageDirectory $windowsStage
    }
}

if ($targets -contains "android") {
    $apk = Join-Path $appRoot "build\app\outputs\flutter-apk\app-release.apk"
    if (-not (Test-Path -LiteralPath $apk)) {
        throw "没有找到 Android APK: $apk"
    }
    $androidApk = Join-Path $releaseRoot "LifeOS-$Version-android.apk"
    Copy-Item -LiteralPath $apk -Destination $androidApk -Force
    foreach ($stageRoot in $stageRoots) {
        $androidStage = Join-Path $stageRoot "android"
        New-Item -ItemType Directory -Force -Path $androidStage | Out-Null
        Write-Manifest -PlatformName "Android" -ArtifactPath $androidApk -StageDirectory $androidStage
    }
}

Write-Host ""
Write-Host "发布完成: $releaseRoot"
Write-Host ("服务端升级目录: " + ($stageRoots -join " | "))
Write-Host "重启新版服务端后，客户端“应用更新”即可看到清单。"
