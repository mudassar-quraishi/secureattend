$ErrorActionPreference = 'Stop'
$sdkDir = "$env:LOCALAPPDATA\Android\Sdk"
$cmdlineDir = "$sdkDir\cmdline-tools\latest"
$zipPath = "$env:TEMP\cmdline-tools.zip"

Write-Host "Target SDK Directory: $sdkDir"

if (-not (Test-Path "$cmdlineDir\bin\sdkmanager.bat")) {
    New-Item -ItemType Directory -Force -Path $cmdlineDir | Out-Null
    Write-Host "Downloading Android Command-line Tools (~146 MB)..."
    Invoke-WebRequest -Uri "https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip" -OutFile $zipPath
    
    Write-Host "Extracting Command-line Tools..."
    $extractTemp = "$env:TEMP\cmdline-temp"
    if (Test-Path $extractTemp) { Remove-Item -Recurse -Force $extractTemp }
    Expand-Archive -Path $zipPath -DestinationPath $extractTemp -Force
    
    Write-Host "Installing to $cmdlineDir..."
    Copy-Item -Path "$extractTemp\cmdline-tools\*" -Destination $cmdlineDir -Recurse -Force
    Remove-Item -Recurse -Force $extractTemp
    Remove-Item -Force $zipPath
}

Write-Host "Setting environment variables and flutter config..."
[Environment]::SetEnvironmentVariable('ANDROID_HOME', $sdkDir, 'User')
$env:ANDROID_HOME = $sdkDir

& flutter config --android-sdk "$sdkDir"

$sdkmanager = "$cmdlineDir\bin\sdkmanager.bat"

Write-Host "Accepting licenses..."
$licenseDir = "$sdkDir\licenses"
New-Item -ItemType Directory -Force -Path $licenseDir | Out-Null
Set-Content -Path "$licenseDir\android-sdk-license" -Value "24333f8a63b1d8f69f327777b7534132782e45b8`n8933bad161af4178b1185d1a37fbf41ea5269c55`nd56f5187479451eabf01fb78af6dfcb131a6481e"
Set-Content -Path "$licenseDir\android-sdk-preview-license" -Value "84831b9409646a256e307e100b2026dcbc0a07a9"

Write-Host "Installing platform-tools, build-tools;34.0.0, and platforms;android-34..."
$installProcess = Start-Process -FilePath $sdkmanager -ArgumentList "--sdk_root=`"$sdkDir`"", "`"platform-tools`"", "`"build-tools;34.0.0`"", "`"platforms;android-34`"" -NoNewWindow -Wait -PassThru

if ($installProcess.ExitCode -eq 0) {
    Write-Host "Android SDK components installed successfully!"
} else {
    Write-Host "sdkmanager exited with code $($installProcess.ExitCode)"
}

Write-Host "Android SDK Setup Complete."
