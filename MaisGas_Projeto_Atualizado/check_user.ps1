Get-ChildItem C:\Users\JAMPONES -Directory | ForEach-Object {
    $f = Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue
    $s = ($f | Measure-Object Length -Sum).Sum
    if ($s -gt 100MB) {
        [pscustomobject]@{N=$_.Name; GB=[math]::Round($s/1GB,2)}
    }
} | Sort GB -Desc | ft -Auto