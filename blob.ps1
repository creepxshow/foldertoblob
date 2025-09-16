# Move ps_transcripts folder to a blob container named after the computer name
# Auth: Managed Identity
# Requires role: Storage Blob Data Contributor on the storage account

$StorageAccountName = "cruzstoragetest"
$ContainerName      = $env:COMPUTERNAME.ToLower()  # container names must be lowercase
$SourcePath         = "C:\ps_transcripts"

# 1) Sign in with Managed Identity
Connect-AzAccount -Identity | Out-Null

# 2) Build a context
$ctx = New-AzStorageContext -StorageAccountName $StorageAccountName -UseConnectedAccount

# 3) Ensure container exists
$existing = Get-AzStorageContainer -Context $ctx -Name $ContainerName -ErrorAction SilentlyContinue
if (-not $existing) {
    New-AzStorageContainer -Name $ContainerName -Context $ctx -Permission Off | Out-Null
    Write-Host "Created container: $ContainerName"
}

# 4) Upload & delete files
if (-not (Test-Path $SourcePath -PathType Container)) {
    throw "Source folder not found: $SourcePath"
}

$root  = (Resolve-Path $SourcePath).Path
$files = Get-ChildItem -LiteralPath $root -File -Recurse

foreach ($f in $files) {
    $rel      = $f.FullName.Substring($root.Length).TrimStart('\','/')
    $blobPath = $rel -replace '\\','/'   # keep folder structure in blob

    $up = Set-AzStorageBlobContent -File $f.FullName -Container $ContainerName `
                                   -Blob $blobPath -Context $ctx -Force -ErrorAction Stop

    # quick verify by size
    $remote = Get-AzStorageBlob -Container $ContainerName -Blob $blobPath -Context $ctx
    if ($remote.ICloudBlob.Properties.Length -eq $f.Length) {
        Remove-Item -LiteralPath $f.FullName -Force
        Write-Host "Moved: $rel"
    } else {
        Write-Warning "Size mismatch; kept local: $rel"
    }
}

Write-Host "Done. All files from $SourcePath uploaded to container $ContainerName."
