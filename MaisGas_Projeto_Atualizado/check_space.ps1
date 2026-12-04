Get-ChildItem C:\Users\JAMPONES -Directory | ForEach-Object {
    $files = Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue
    $s = ($files | Measure-Object Length -Sum).Sum
    [pscustomobject]@{N=$_.Name; GB=[math]::Round($s/1GB,2)}
} | Sort GB -Desc | Select -First 20 | ft -Auto