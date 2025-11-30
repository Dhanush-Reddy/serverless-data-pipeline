# Configuration
$FUNCTION_NAME = "serverless-pipeline-function"
$ZIP_FILE = "function.zip"

Write-Host "--- Packaging and Updating Lambda ---"

# 1. Install dependencies locally to a 'package' folder
Write-Host "1. Installing dependencies (pg8000)..."
if (Test-Path "..\lambda\package") { Remove-Item "..\lambda\package" -Recurse -Force }
New-Item -ItemType Directory -Path "..\lambda\package" | Out-Null
pip install pg8000 scramp asn1crypto -t "..\lambda\package"

# 2. Zip dependencies and code
Write-Host "2. Creating Zip package..."
if (Test-Path $ZIP_FILE) { Remove-Item $ZIP_FILE }

# Zip dependencies first
Set-Location "..\lambda\package"
Compress-Archive -Path * -DestinationPath "..\..\infra\$ZIP_FILE"
Set-Location "..\..\infra"

# Add handler code to the zip
Compress-Archive -Path "..\lambda\handler.py", "..\lambda\utils.py" -Update -DestinationPath $ZIP_FILE

# 3. Update Lambda Code
Write-Host "3. Uploading to AWS..."
aws lambda update-function-code --function-name $FUNCTION_NAME --zip-file fileb://$ZIP_FILE

Write-Host "SUCCESS! Code updated with dependencies."
