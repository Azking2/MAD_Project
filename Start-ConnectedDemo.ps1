param(
    [string]$DesktopProject = (Join-Path $PSScriptRoot '..\..\Desktop Development\DAD_Project'),
    [string]$DeviceId,
    [ValidateRange(1,65535)][int]$Port = 5097
)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $project = Join-Path $DesktopProject 'ListLink.Desktop\ListLink.Desktop.csproj'
    if (!(Test-Path -LiteralPath $project)) { throw 'Supply -DesktopProject with the path to DAD_Project.' }
    $sdk = $env:ANDROID_HOME
    if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (!$sdk -and (Test-Path android/local.properties)) {
        $line = Get-Content android/local.properties | Where-Object { $_ -like 'sdk.dir=*' } | Select-Object -First 1
        if ($line) { $sdk = $line.Substring(8).Replace('\\','\').Replace('\:',':') }
    }
    $adb = if ($sdk) { Join-Path $sdk 'platform-tools\adb.exe' } else { (Get-Command adb).Source }
    $devices = @(& $adb devices | ForEach-Object { if ($_ -match '^(\S+)\s+device$') { $Matches[1] } })
    if (!$DeviceId -and $devices.Count -eq 1) { $DeviceId = $devices[0] }
    if (!$DeviceId -or $DeviceId -notin $devices) { throw 'Start an Android emulator or connect a USB debugging device. For multiple devices, supply -DeviceId.' }

    $endpoint = "http://127.0.0.1:$Port"
    $configDir = Join-Path $env:LOCALAPPDATA 'ListLinkDAD'
    [void][IO.Directory]::CreateDirectory($configDir)
    $config = Join-Path $configDir "android-pairing-$Port.json"
    if (!(Test-Path -LiteralPath $config)) {
        $settings = @{ LISTLINK_API_BASE_URL = $endpoint; LISTLINK_API_KEY = [Guid]::NewGuid().ToString('N') }
        [IO.File]::WriteAllText($config, ($settings | ConvertTo-Json))
    }
    $pairing = Get-Content -Raw $config | ConvertFrom-Json
    $headers = @{ 'X-ListLink-Api-Key' = $pairing.LISTLINK_API_KEY }
    $listener = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object Port -eq $Port
    if (!$listener) {
        & dotnet build $project --nologo
        if ($LASTEXITCODE) { throw 'Desktop build failed.' }
        $exe = Join-Path (Split-Path $project) 'bin\Debug\net10.0\ListLink.Desktop.exe'
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = (Resolve-Path $exe).Path
        $info.UseShellExecute = $false
        $info.EnvironmentVariables['LISTLINK_API_URL'] = $endpoint
        $info.EnvironmentVariables['LISTLINK_MOBILE_API_KEY'] = $pairing.LISTLINK_API_KEY
        $info.EnvironmentVariables['LISTLINK_ENABLE_MOBILE_API'] = 'true'
        $desktop = [Diagnostics.Process]::Start($info)
        for ($i = 0; $i -lt 60; $i++) {
            if ($desktop.HasExited) { throw 'Desktop exited before the connection was ready.' }
            try { $null = Invoke-RestMethod "$endpoint/health" -TimeoutSec 1; break } catch { Start-Sleep -Milliseconds 500 }
        }
    }
    try { $null = Invoke-RestMethod "$endpoint/api/v1/mobile/buyers" -Headers $headers -TimeoutSec 5 }
    catch { throw "Could not authenticate with the desktop on port $Port. Close the other listener or use -Port with a free port." }
    $flutterOptions = @("--dart-define-from-file=$config")
    if ($DeviceId -match '^emulator-\d+$') {
        $flutterOptions += '--dart-define=LISTLINK_ANDROID_EMULATOR=true'
    } else {
        & $adb -s $DeviceId reverse "tcp:$Port" "tcp:$Port"
        if ($LASTEXITCODE) { throw 'Android port forwarding failed.' }
    }
    & flutter run -d $DeviceId @flutterOptions --no-resident
    if ($LASTEXITCODE) { throw 'Flutter could not launch Landing Ledger.' }
} finally {
    Pop-Location
}
