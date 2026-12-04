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

    [string]$SigningKey = (Join-Path $env:USERPROFILE ".lifeos\update_signing_key.pem"),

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
# 生产安装目录。打包后的 exe 从 <安装目录>\data\updates 提供更新，
# 只写开发目录的话生产客户端永远看不到新清单。
$productionStageRoot = "D:\LifeOS-server\data\updates"
if (Test-Path -LiteralPath (Split-Path $productionStageRoot -Parent)) {
    $stageRoots += $productionStageRoot
}
$stageRoots = @($stageRoots | Select-Object -Unique)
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
    # 先写临时文件，签名成功后再替换 latest.json，避免签名失败时
    # 在生产目录留下一份无法通过验签的清单。
    $manifestPath = Join-Path $StageDirectory "latest.json.tmp"
    $manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8
    Copy-Item -LiteralPath $ArtifactPath -Destination (Join-Path $StageDirectory $file) -Force
    $python = Join-Path $serverRoot ".venv\Scripts\python.exe"
    $signer = Join-Path $serverRoot "tools\update_manifest_signing.py"
    if (-not (Test-Path -LiteralPath $python)) {
        throw "没有找到签名工具 Python: $python"
    }
    if (-not (Test-Path -LiteralPath $SigningKey)) {
        throw "没有找到更新签名私钥: $SigningKey"
    }
    & $python $signer sign `
        --private-key $SigningKey `
        --platform $PlatformName.ToLowerInvariant() `
        --manifest $manifestPath
    if ($LASTEXITCODE -ne 0) {
        Remove-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue
        throw "$PlatformName 更新清单签名失败"
    }
    $finalManifest = Join-Path $StageDirectory "latest.json"
    Move-Item -LiteralPath $manifestPath -Destination $finalManifest -Force
    Write-Host "$PlatformName manifest: $finalManifest"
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
Write-Host "注意: 客户端内置公钥验签，任何仍是旧格式（无 signature 字段）的 latest.json 都会被拒绝，"
Write-Host "      升级到带验签的服务端前，先对现存清单重跑一次 update_manifest_signing.py sign。"
Write-Host "重启新版服务端后，客户端“应用更新”即可看到清单。"
