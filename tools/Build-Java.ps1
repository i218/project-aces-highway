[CmdletBinding()]
param (
    [Parameter(Mandatory)] [string] $GameDirectory,
    [string] $JdkDirectory
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$gameJar = Join-Path (Resolve-Path -LiteralPath $GameDirectory).Path 'projectzomboid.jar'
if (-not (Test-Path -LiteralPath $gameJar -PathType Leaf)) { throw 'projectzomboid.jar is missing.' }
$buddyJar = Join-Path (Split-Path -Parent $gameJar) 'ZombieBuddy.jar'
if (-not (Test-Path -LiteralPath $buddyJar -PathType Leaf)) { throw 'ZombieBuddy.jar is missing.' }
$classpath = $gameJar + [IO.Path]::PathSeparator + $buddyJar
$compiler = 'javac'
$archiver = 'jar'
if ($JdkDirectory) {
    $compiler = Join-Path $JdkDirectory 'bin/javac'
    $archiver = Join-Path $JdkDirectory 'bin/jar'
}
$classes = New-Item -ItemType Directory -Path (Join-Path $repo 'build/java/classes') -Force
$compiledPackage = Join-Path $classes.FullName 'aces/w900'
if (Test-Path -LiteralPath $compiledPackage) {
    Get-ChildItem -LiteralPath $compiledPackage -Filter '*.class' -File |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName }
}
# AcesW900CargoStorage.lua exclusively uses Core's VehicleCargo service.
# The Lua-only dedicated-server round trip covers convoy spawn, restart,
# rejected placement, retry and a second unload with the same receipt.
# The old implementation stays in source as a reference for its manifest format.
$javaSources = Get-ChildItem -LiteralPath (Join-Path $repo 'src/java/aces/w900') -Filter '*.java' -File |
    Where-Object Name -ne 'AircraftRoadCargo.java'
& $compiler --release 21 -g:none -encoding UTF-8 -cp $classpath -d $classes.FullName @($javaSources.FullName)
if ($LASTEXITCODE -ne 0) { throw 'W900 Java compilation failed.' }
$media = Join-Path $repo 'Contents/mods/AcesW900/42/media/java'
New-Item -ItemType Directory -Force -Path $media | Out-Null
& $archiver --create --no-manifest --date=2020-01-01T00:00:00Z --file (Join-Path $media 'AcesW900.jar') -C $classes.FullName aces/w900
if ($LASTEXITCODE -ne 0) { throw 'W900 JAR packaging failed.' }
