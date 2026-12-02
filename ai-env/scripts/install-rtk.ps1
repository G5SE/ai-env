# Installe rtk sous Windows, comme install.sh de rtk : dernière version, somme SHA-256 vérifiée,
# binaire posé dans ~/.local/bin (ou $env:RTK_INSTALL_DIR). RTK_EDITION=oss : édition Apache-2.0.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
# Proxy d'entreprise authentifiant (réponse 407) : identifiants de la session Windows.
if ([Net.WebRequest]::DefaultWebProxy) {
    [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials
}

if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64') {
    throw 'rtk : seul Windows x86_64 est publié'
}
$prefixe = if ($env:RTK_EDITION -eq 'oss') { 'rtk-oss' } else { 'rtk' }
$archive = "$prefixe-x86_64-pc-windows-msvc.zip"
$base = if ($env:RTK_VERSION) { "https://github.com/rtk-ai/rtk/releases/download/$env:RTK_VERSION" }
        else { 'https://github.com/rtk-ai/rtk/releases/latest/download' }
$dest = if ($env:RTK_INSTALL_DIR) { $env:RTK_INSTALL_DIR } else { Join-Path $HOME '.local\bin' }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("rtk-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host "rtk : téléchargement de $base/$archive"
    Invoke-WebRequest -UseBasicParsing -Uri "$base/checksums.txt" -OutFile "$tmp\checksums.txt"
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$archive" -OutFile "$tmp\$archive"
    $ligne = Get-Content "$tmp\checksums.txt" | Where-Object { $_ -match "\s\*?$([regex]::Escape($archive))$" } | Select-Object -First 1
    if (-not $ligne) { throw "rtk : somme de $archive absente de checksums.txt" }
    $attendue = ($ligne -split '\s+')[0].ToLower()
    $reelle = (Get-FileHash -Algorithm SHA256 "$tmp\$archive").Hash.ToLower()
    if ($attendue -ne $reelle) { throw "rtk : somme SHA-256 différente (attendue $attendue, obtenue $reelle)" }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead("$tmp\$archive")
    try {
        if ($zip.Entries | Where-Object { $_.FullName -match '^[\\/]|(^|[\\/])\.\.([\\/]|$)|:' }) { throw 'rtk : archive avec des chemins dangereux' }
    } finally { $zip.Dispose() }
    Expand-Archive -Path "$tmp\$archive" -DestinationPath "$tmp\x"
    $exe = Get-ChildItem -Path "$tmp\x" -Recurse -Filter 'rtk.exe' | Select-Object -First 1
    if (-not $exe) { throw 'rtk : rtk.exe absent de l''archive' }
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item -Force $exe.FullName (Join-Path $dest 'rtk.exe')
    & (Join-Path $dest 'rtk.exe') --version
    if (($env:Path -split ';') -notcontains $dest) {
        Write-Host "rtk : $dest n'est pas dans le PATH. PowerShell, puis rouvrir le terminal et l'assistant :"
        Write-Host "  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ';$dest', 'User')"
    }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
