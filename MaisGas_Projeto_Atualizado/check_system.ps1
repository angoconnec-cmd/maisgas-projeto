$paths = @(
    "C:\Windows\Temp",
    "C:\Windows\SoftwareDistribution\Download",
    "C:\Users\JAMPONES\AppData\Local\Temp",
    "C:\Users\JAMPONES\AppData\Local\Microsoft\Windows\INetCache",
    "C:\Users\JAMPONES\AppData\Local\Packages",
    "C:\ProgramData\Microsoft\Windows\WER",
    "C:\Windows\Logs",
    "C:\Windows\Minidump"
)

$results = @()
foreach ($p in $paths) {
    if (Test-Path $p) {
        $files = Get-ChildItem $p -Recurse -File -ErrorAction SilentlyContinue
        $s = ($files | Measure-Object Length -Sum).Sum
        $results += [pscustomobject]@{Path=$p; GB=[math]::Round($s/1GB,2)}
    }
}
$results | Sort GB -Desc | ft -Auto

"hiberfil.sys: " + [math]::Round((Get-Item C:\hiberfil.sys -ErrorAction SilentlyContinue).Length/1GB,2) + " GB"
"pagefile.sys: " + [math]::Round((Get-Item C:\pagefile.sys -ErrorAction SilentlyContinue).Length/1GB,2) + " GB"