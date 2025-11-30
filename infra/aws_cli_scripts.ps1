# Configuration
$TIMESTAMP = Get-Date -Format "yyyyMMdd-HHmmss"
$BUCKET_NAME = "my-serverless-pipeline-bucket-$TIMESTAMP"
$REGION = "us-east-1"
$DB_INSTANCE_IDENTIFIER = "my-pipeline-db"
$DB_NAME = "pipelinedb"
$DB_USER = "adminuser"
$DB_PASSWORD = "securepassword123" # Change this!
$DLQ_NAME = "pipeline-dlq"

# 1. Create S3 Bucket
Write-Host "Creating S3 Bucket: $BUCKET_NAME"
aws s3 mb "s3://$BUCKET_NAME" --region $REGION
aws s3api put-object --bucket $BUCKET_NAME --key uploads/
aws s3api put-object --bucket $BUCKET_NAME --key processed/
aws s3api put-object --bucket $BUCKET_NAME --key failed/

# 2. Create SQS DLQ
Write-Host "Creating SQS DLQ: $DLQ_NAME"
aws sqs create-queue --queue-name $DLQ_NAME

# 3. Create RDS Instance (PostgreSQL)
Write-Host "Creating RDS Instance..."
aws rds create-db-instance `
    --db-instance-identifier $DB_INSTANCE_IDENTIFIER `
    --db-instance-class db.t3.micro `
    --engine postgres `
    --master-username $DB_USER `
    --master-user-password $DB_PASSWORD `
    --allocated-storage 20 `
    --db-name $DB_NAME `
    --backup-retention-period 0 `
    --no-multi-az

# 4. Create IAM Role for Lambda
Write-Host "Creating IAM Role..."
$TrustPolicy = @{
    Version   = "2012-10-17"
    Statement = @(
        @{
            Effect    = "Allow"
            Principal = @{
                Service = "lambda.amazonaws.com"
            }
            Action    = "sts:AssumeRole"
        }
    )
} | ConvertTo-Json -Depth 3

Set-Content -Path "trust-policy.json" -Value $TrustPolicy

aws iam create-role --role-name serverless-pipeline-role --assume-role-policy-document file://trust-policy.json
# Attach basic execution role
aws iam attach-role-policy --role-name serverless-pipeline-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
# Attach S3 access (refine this in production)
aws iam attach-role-policy --role-name serverless-pipeline-role --policy-arn arn:aws:iam::aws:policy/AmazonS3FullAccess
# Attach SQS access
aws iam attach-role-policy --role-name serverless-pipeline-role --policy-arn arn:aws:iam::aws:policy/AmazonSQSFullAccess

# Clean up
Remove-Item "trust-policy.json"

Write-Host "Infrastructure setup commands executed."
