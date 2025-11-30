# Configuration
$FUNCTION_NAME = "serverless-pipeline-function"
$ROLE_NAME = "serverless-pipeline-role"
$RUNTIME = "python3.9"
$HANDLER = "handler.lambda_handler"
$ZIP_FILE = "function.zip"
$REGION = "us-east-1" # Force region to match resources
$LAYER_ARN = "arn:aws:lambda:us-east-1:336392948345:layer:AWSSDKPandas-Python39:25"

Write-Host "--- Complete Deployment Script ---"

# 0. Cleanup PyCache to avoid file locking errors
Write-Host "0. Cleaning up temporary files..."
Get-ChildItem -Path "..\lambda" -Recurse -Filter "__pycache__" | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
if (Test-Path "..\lambda\package") { Remove-Item "..\lambda\package" -Recurse -Force }
if (Test-Path $ZIP_FILE) { Remove-Item $ZIP_FILE }

# 1. Install dependencies locally
Write-Host "1. Installing dependencies (pg8000)..."
New-Item -ItemType Directory -Path "..\lambda\package" | Out-Null
pip install pg8000 scramp asn1crypto -t "..\lambda\package" --quiet

# 2. Zip dependencies and code
Write-Host "2. Creating Zip package..."
# Zip dependencies
Set-Location "..\lambda\package"
Compress-Archive -Path * -DestinationPath "..\..\infra\$ZIP_FILE" -Force
Set-Location "..\..\infra"
# Add handler code
Compress-Archive -Path "..\lambda\handler.py", "..\lambda\utils.py" -Update -DestinationPath $ZIP_FILE

# 3. Get Infrastructure Details
Write-Host "3. Fetching infrastructure details..."
$ACCOUNT_ID = aws sts get-caller-identity --query "Account" --output text
$ROLE_ARN = "arn:aws:iam::${ACCOUNT_ID}:role/$ROLE_NAME"
$BUCKET_NAME = aws s3api list-buckets --query "Buckets[?contains(Name, 'serverless-pipeline-bucket')].Name" --output text | Select-Object -First 1
$DLQ_URL = aws sqs get-queue-url --queue-name pipeline-dlq --query "QueueUrl" --output text --region $REGION
$DB_ENDPOINT = aws rds describe-db-instances --db-instance-identifier my-pipeline-db --query "DBInstances[0].Endpoint.Address" --output text --region $REGION

if (-not $BUCKET_NAME) { Write-Error "Could not find S3 bucket!"; exit }
if (-not $DB_ENDPOINT) { Write-Error "Could not find DB Endpoint!"; exit }

Write-Host "   Bucket: $BUCKET_NAME"
Write-Host "   DB: $DB_ENDPOINT"

# 4. Create or Update Function
Write-Host "4. Deploying Lambda function..."
$FunctionExists = aws lambda get-function --function-name $FUNCTION_NAME --region $REGION 2>$null

if ($FunctionExists) {
    Write-Host "   Updating existing function code..."
    aws lambda update-function-code --function-name $FUNCTION_NAME --zip-file fileb://$ZIP_FILE --region $REGION | Out-Null
    
    Write-Host "   Waiting for function update to complete..."
    aws lambda wait function-updated --function-name $FUNCTION_NAME --region $REGION
}
else {
    Write-Host "   Creating new function..."
    aws lambda create-function `
        --function-name $FUNCTION_NAME `
        --runtime $RUNTIME `
        --role $ROLE_ARN `
        --handler $HANDLER `
        --zip-file fileb://$ZIP_FILE `
        --layers $LAYER_ARN `
        --timeout 60 `
        --memory-size 256 `
        --region $REGION | Out-Null

    Write-Host "   Waiting for function to become active..."
    aws lambda wait function-active --function-name $FUNCTION_NAME --region $REGION
}

# 5. Update Configuration
Write-Host "5. Updating environment variables..."
aws lambda update-function-configuration `
    --function-name $FUNCTION_NAME `
    --environment "Variables={BUCKET_NAME=$BUCKET_NAME,DLQ_URL=$DLQ_URL,DB_HOST=$DB_ENDPOINT,DB_NAME=pipelinedb,DB_USER=adminuser,DB_PASSWORD=securepassword123}" `
    --layers $LAYER_ARN `
    --region $REGION | Out-Null

# 6. Add S3 Trigger
Write-Host "6. Configuring S3 Trigger..."
# Grant permission
$PermissionExists = aws lambda get-policy --function-name $FUNCTION_NAME --region $REGION 2>$null
if (-not ($PermissionExists -match "s3-trigger-permission")) {
    aws lambda add-permission `
        --function-name $FUNCTION_NAME `
        --statement-id s3-trigger-permission `
        --action lambda:InvokeFunction `
        --principal s3.amazonaws.com `
        --source-arn "arn:aws:s3:::$BUCKET_NAME" `
        --region $REGION | Out-Null
}

# Configure Bucket Notification
$NotificationConfig = @{
    LambdaFunctionConfigurations = @(
        @{
            LambdaFunctionArn = "arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${FUNCTION_NAME}"
            Events            = @("s3:ObjectCreated:*")
            Filter            = @{
                Key = @{
                    FilterRules = @(
                        @{ Name = "prefix"; Value = "uploads/" }
                    )
                }
            }
        }
    )
} | ConvertTo-Json -Depth 10

Set-Content -Path "s3-notification.json" -Value $NotificationConfig
aws s3api put-bucket-notification-configuration --bucket $BUCKET_NAME --notification-configuration file://s3-notification.json --region $REGION
Remove-Item "s3-notification.json"

Write-Host "`nSUCCESS! Deployment Complete."
Write-Host "You can now upload a file to S3 to test the pipeline."
