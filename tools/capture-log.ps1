<#
  Capture a UART/serial debug log from the board into a timestamped file,
  ready to attach to Continue for /analyze-comm or /analyze-bug.

  Examples:
    capture-log.bat                                  (lists COM ports, asks for settings)
    capture-log.bat -Port COM5 -Baud 115200 -Name zone2_mute
    capture-log.bat -Port COM5 -Baud 115200 -Hex -Seconds 30     (binary frames as hex)

  Stop with Ctrl+C. Logs are saved in %USERPROFILE%\fw-logs (on this laptop only).
#>
param(
    [string]$Port,
    [int]$Baud = 115200,
    [string]$Name = "log",
    [int]$Seconds = 0,          # 0 = until Ctrl+C
    [switch]$Hex,               # print received bytes as hex (for binary protocols)
    [string]$OutDir = (Join-Path $env:USERPROFILE "fw-logs")
)

$ports = [System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object
if (-not $Port) {
    if (-not $ports) { Write-Host "No COM ports found. Is the USB-UART adapter connected?" -ForegroundColor Red; exit 1 }
    Write-Host "Available COM ports: $($ports -join ', ')"
    $Port = Read-Host "COM port (e.g. $($ports[0]))"
    $b = Read-Host "Baud rate [$Baud]"; if ($b) { $Baud = [int]$b }
    $n = Read-Host "Short name for this log [$Name]"; if ($n) { $Name = $n }
}
if ($ports -notcontains $Port) { Write-Host "Warning: $Port not in the list ($($ports -join ', '))" -ForegroundColor Yellow }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$safeName = ($Name -replace '[^\w\-]', '_')
$file = Join-Path $OutDir ("{0}_{1}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"), $safeName)

$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, ([System.IO.Ports.Parity]::None), 8, ([System.IO.Ports.StopBits]::One)
$sp.ReadTimeout = 200
$sp.Encoding = [System.Text.Encoding]::GetEncoding(28591)   # Latin-1: every byte maps to one char
$writer = New-Object System.IO.StreamWriter($file, $false, [System.Text.Encoding]::UTF8)
$writer.AutoFlush = $true
$writer.WriteLine("# Port=$Port Baud=$Baud Mode=$(if ($Hex) {'hex'} else {'text'}) Start=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff')")

$start = Get-Date
$lines = 0
try {
    $sp.Open()
    Write-Host "Capturing $Port @ $Baud -> $file" -ForegroundColor Green
    Write-Host "Press Ctrl+C to stop." -ForegroundColor Gray
    $buf = ""
    while ($true) {
        if ($Seconds -gt 0 -and ((Get-Date) - $start).TotalSeconds -ge $Seconds) { break }
        $n = $sp.BytesToRead
        if ($n -le 0) { Start-Sleep -Milliseconds 10; continue }
        $bytes = New-Object byte[] $n
        $read = $sp.Read($bytes, 0, $n)
        $ts = Get-Date -Format "HH:mm:ss.fff"
        if ($Hex) {
            $hexText = ($bytes[0..($read - 1)] | ForEach-Object { $_.ToString("X2") }) -join " "
            $line = "$ts RX: $hexText"
            $writer.WriteLine($line); Write-Host $line; $lines++
        } else {
            $buf += [System.Text.Encoding]::GetEncoding(28591).GetString($bytes, 0, $read)
            while (($i = $buf.IndexOf("`n")) -ge 0) {
                $text = $buf.Substring(0, $i).TrimEnd("`r")
                $buf = $buf.Substring($i + 1)
                $line = "$ts $text"
                $writer.WriteLine($line); Write-Host $line; $lines++
            }
        }
    }
} catch {
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($buf) { $writer.WriteLine("$(Get-Date -Format 'HH:mm:ss.fff') $buf") }
    if ($sp.IsOpen) { $sp.Close() }
    $writer.Close()
    Write-Host ""
    Write-Host "Saved $lines lines to: $file" -ForegroundColor Green
    Write-Host "Tip: open it in VS Code, select the lines around the failure, press Ctrl+L, then /analyze-comm."
}
