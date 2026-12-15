# Runs every minute: only while Coopanion is running, make sure SnowLuma is
# running and the QQ process is injected. Stops SnowLuma a couple of minutes
# after Coopanion closes.
#
# Secrets are not in this file. They are read from secrets.json next to this
# script (git-ignored); see secrets.example.json for the expected shape.
# Every setting can be overridden there: paths, ports, passwords, timeouts.
$ErrorActionPreference = 'Continue'

# Resolve once: task schedulers start us with an arbitrary working directory.
$base = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }

$secretsPath = Join-Path $base 'secrets.json'
$cfg = $null
if (Test-Path $secretsPath) {
  try {
    $cfg = Get-Content $secretsPath -Raw -Encoding UTF8 | ConvertFrom-Json
  } catch {
    $cfg = $null
  }
}

function Cfg($name, $default) {
  if ($cfg -and $null -ne $cfg.$name -and "$($cfg.$name)" -ne '') { return $cfg.$name }
  return $default
}

$log          = Join-Path $base (Cfg 'logFile' 'bridge.log')
$seenFile     = Join-Path $base (Cfg 'seenFile' 'bridge-seen.txt')
$password     = Cfg 'snowLumaPassword' ''
$webui        = Cfg 'snowLumaUrl' 'http://127.0.0.1:5099'
$processName  = Cfg 'triggerProcess' 'Coopanion'
$nodePathHint = Cfg 'snowLumaCommandLineHint' '*SnowLuma*index.mjs*'
$startScript  = join-Path $base (Cfg 'startScript' 'run-hidden.vbs')
$idleMinutes  = [int](Cfg 'idleMinutes' 2)
$bootTimeoutS = [int](Cfg 'startTimeoutSeconds' 60)
$loginTimeout = [int](Cfg 'loginTimeoutSeconds' 60)

function Log($m) {
  Add-Content -Path $log -Value ("[{0}] {1}" -f (Get-Date).ToString('MM-dd HH:mm:ss'), $m) -Encoding UTF8
}

function Get-SnowLumaNode {
  Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like $nodePathHint } |
    Select-Object -First 1
}

if (-not $password) {
  Log 'secrets.json missing or snowLumaPassword empty; cannot log in. See secrets.example.json.'
  exit 1
}

$app = Get-Process -Name $processName -ErrorAction SilentlyContinue

if (-not $app) {
  if (Test-Path $seenFile) {
    $last = (Get-Item $seenFile).LastWriteTime
    $idle = (Get-Date) - $last
    if ($idle.TotalMinutes -ge $idleMinutes) {
      $node = Get-SnowLumaNode
      if ($node) {
        Log ("{0} closed for {1} min; stopping SnowLuma pid={2}" -f $processName, [int]$idle.TotalMinutes, $node.ProcessId)
        Stop-Process -Id $node.ProcessId -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
      }
      Remove-Item $seenFile -Force -ErrorAction SilentlyContinue
    }
  }
  exit 0
}

Set-Content -Path $seenFile -Value (Get-Date).ToString('o') -Encoding ASCII

# 1) is SnowLuma running
$node = Get-SnowLumaNode
if (-not $node) {
  Log ("{0} running, SnowLuma not running; starting it" -f $processName)
  Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + $startScript + '"') -WindowStyle Hidden
  $deadline = (Get-Date).AddSeconds($bootTimeoutS)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 2
    $node = Get-SnowLumaNode
    if ($node) { break }
  }
  if (-not $node) { Log 'SnowLuma did not start in time'; exit 1 }
  Log ("SnowLuma started pid={0}" -f $node.ProcessId)
}

# 2) wait for the WebUI and log in
$login = $null
$deadline = (Get-Date).AddSeconds($loginTimeout)
while ((Get-Date) -lt $deadline) {
  try {
    $login = Invoke-RestMethod -Uri "$webui/api/login" -Method Post -ContentType 'application/json' -Body (@{ password = $password } | ConvertTo-Json) -TimeoutSec 5
    if ($login -and $login.token) { break }
  } catch {
    $login = $null
  }
  Start-Sleep -Seconds 2
}
if (-not $login -or -not $login.token) { Log 'SnowLuma webui not answering login'; exit 1 }

# 3) make sure a QQ account is online
$headers = @{ Authorization = "Bearer $($login.token)" }

$qq = (Invoke-RestMethod -Uri "$webui/api/qq-list" -Headers $headers -TimeoutSec 10).list
if ($qq -and $qq.Count -gt 0) { exit 0 }

$procs = (Invoke-RestMethod -Uri "$webui/api/processes" -Headers $headers -TimeoutSec 10).list
$target = $procs | Where-Object { $_.name -eq 'QQ.exe' -and -not $_.injected } | Select-Object -First 1
if ($target) {
  Log ("injecting QQ pid={0}" -f $target.pid)
  try {
    Invoke-RestMethod -Uri ("$webui/api/processes/" + $target.pid + "/load") -Method Post -Headers $headers -ContentType 'application/json' -Body '{}' -TimeoutSec 60 | Out-Null
    Start-Sleep -Seconds 6
    $qq2 = (Invoke-RestMethod -Uri "$webui/api/qq-list" -Headers $headers -TimeoutSec 10).list
    if ($qq2 -and $qq2.Count -gt 0) { Log ("QQ online: " + $qq2[0].uin) }
  } catch {
    Log ("load failed: " + $_.Exception.Message)
  }
} else {
  $qqProcs = $procs | Where-Object { $_.name -eq 'QQ.exe' }
  if (-not $qqProcs) { Log 'waiting for QQ client' }
}
exit 0
