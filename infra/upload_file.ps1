param (
    [Parameter(Mandatory = $true)]
    [string]$FilePath
)

# Ensure AWS CLI is in path
if ($env:Path -notlike "*AWSCLIV2*") {
    $env:Path += ";C:\Program Files\Amazon\AWSCLIV2"
}

Write-Host "Finding Pipeline Bucket..."
$BUCKET = aws s3api list-buckets --query "Buckets[?contains(Name, 'serverless-pipeline-bucket')].Name" --output text | Select-Object -First 1

if (-not $BUCKET) {
    Write-Error "Could not find the pipeline bucket!"
    exit 1
}

Write-Host "Found Bucket: $BUCKET"

$FileName = Split-Path $FilePath -Leaf
$S3Path = "s3://$BUCKET/uploads/$FileName"

Write-Host "Uploading $FileName to $S3Path..."
aws s3 cp $FilePath $S3Path

Write-Host "Upload Complete!"
