# Configuration
$FUNCTION_NAME = "serverless-pipeline-function"
$ROLE_NAME = "serverless-pipeline-role"
$RUNTIME = "python3.9"
$HANDLER = "handler.lambda_handler"
$ZIP_FILE = "function.zip"

# Get Account ID and Role ARN
$ACCOUNT_ID = aws sts get-caller-identity --query "Account" --output text
$ROLE_ARN = "arn:aws:iam::$ACCOUNT_ID:role/$ROLE_NAME"

# Get Resources (You might need to update these if you changed them)
$BUCKET_NAME = aws s3api list-buckets --query "Buckets[?contains(Name, 'serverless-pipeline-bucket')].Name" --output text | Select-Object -First 1
$DLQ_URL = aws sqs get-queue-url --queue-name pipeline-dlq --query "QueueUrl" --output text
$DB_ENDPOINT = aws rds describe-db-instances --db-instance-identifier my-pipeline-db --query "DBInstances[0].Endpoint.Address" --output text

Write-Host "--- Configuration ---"
Write-Host "Bucket: $BUCKET_NAME"
Write-Host "DLQ: $DLQ_URL"
Write-Host "DB: $DB_ENDPOINT"

# 1. Zip the code
Write-Host "`n1. Zipping code..."
if (Test-Path $ZIP_FILE) { Remove-Item $ZIP_FILE }
Compress-Archive -Path "..\lambda\handler.py", "..\lambda\utils.py" -DestinationPath $ZIP_FILE

# 2. Check if function exists
$FunctionExists = aws lambda get-function --function-name $FUNCTION_NAME 2>$null

if ($FunctionExists) {
    Write-Host "`n2. Updating existing function..."
    aws lambda update-function-code --function-name $FUNCTION_NAME --zip-file fileb://$ZIP_FILE
}
else {
    Write-Host "`n2. Creating new function..."
    aws lambda create-function `
        --function-name $FUNCTION_NAME `
        --runtime $RUNTIME `
        --role $ROLE_ARN `
        --handler $HANDLER `
        --zip-file fileb://$ZIP_FILE `
        --timeout 60 `
        --memory-size 256
}

# 3. Update Configuration (Env Vars)
Write-Host "`n3. Updating configuration..."
aws lambda update-function-configuration `
    --function-name $FUNCTION_NAME `
    --environment "Variables={BUCKET_NAME=$BUCKET_NAME,DLQ_URL=$DLQ_URL,DB_HOST=$DB_ENDPOINT,DB_NAME=pipelinedb,DB_USER=adminuser,DB_PASSWORD=securepassword123}"

# 4. Add S3 Trigger
Write-Host "`n4. Adding S3 Trigger..."
# Grant permission to S3 to invoke Lambda
$PermissionExists = aws lambda get-policy --function-name $FUNCTION_NAME 2>$null
if (-not ($PermissionExists -match "s3-trigger-permission")) {
    aws lambda add-permission `
        --function-name $FUNCTION_NAME `
        --statement-id s3-trigger-permission `
        --action lambda:InvokeFunction `
        --principal s3.amazonaws.com `
        --source-arn "arn:aws:s3:::$BUCKET_NAME"
}

# Configure S3 bucket notification
$NotificationConfig = @{
    LambdaFunctionConfigurations = @(
        @{
            LambdaFunctionArn = "arn:aws:lambda:us-east-1:$($ACCOUNT_ID):function:$FUNCTION_NAME"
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
} | ConvertTo-Json -Depth 5

Set-Content -Path "s3-notification.json" -Value $NotificationConfig
aws s3api put-bucket-notification-configuration --bucket $BUCKET_NAME --notification-configuration file://s3-notification.json
Remove-Item "s3-notification.json"

Write-Host "`nSUCCESS! Function deployed and trigger configured."
Write-Host "IMPORTANT: You still need to add the 'AWSDataWrangler-Python39' layer manually in the AWS Console for Pandas to work."
