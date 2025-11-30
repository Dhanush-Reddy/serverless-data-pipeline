# AWS Setup Guide for Serverless Data Pipeline

This guide details the steps to configure your AWS environment to run the serverless data pipeline.

## Prerequisites
1.  **AWS Account**: You need an active AWS account.
2.  **AWS CLI**: Installed and configured with `aws configure`.
    -   **Check if installed**: Open your terminal (PowerShell or Command Prompt) and run `aws --version`.
    -   **Troubleshooting**: If you installed it but it says "not recognized":
        -   The installer might not have added it to your PATH.
        -   **Temporary Fix**: Run this command in PowerShell: `$env:Path += ";C:\Program Files\Amazon\AWSCLIV2"`
        -   **Permanent Fix**: Search Windows for "Edit the system environment variables", click "Environment Variables", find "Path" in "System variables", click Edit, and add `C:\Program Files\Amazon\AWSCLIV2`.
    -   **Configuration**: After installing, run `aws configure` in your terminal and enter your Access Key, Secret Key, Region (e.g., `us-east-1`), and Output format (`json`).

## Step 1: Provision Infrastructure
You can use the provided script `infra/aws_cli_scripts.sh` or follow these manual steps.

### Option A: Using the Script
**For Windows (PowerShell):**
1.  Navigate to the `infra` directory:
    ```powershell
    cd serverless-data-pipeline/infra
    ```
2.  Run the PowerShell script:
    ```powershell
    .\aws_cli_scripts.ps1
    ```

**For Linux / Mac / Git Bash:**
1.  Navigate to the `infra` directory:
    ```bash
    cd serverless-data-pipeline/infra
    ```
2.  Make the script executable and run it:
    ```bash
    chmod +x aws_cli_scripts.sh
    ./aws_cli_scripts.sh
    ```
    *Note: Review the script first to change passwords and identifiers.*

### Option B: Manual Setup (Console)
1.  **S3 Bucket**:
    -   Create a bucket (e.g., `my-pipeline-bucket-123`).
    -   Create folders: `uploads/`, `processed/`, `failed/`.
2.  **SQS Queue**:
    -   Create a standard queue named `pipeline-dlq`.
    -   Note the **URL** (e.g., `https://sqs.us-east-1.amazonaws.com/123456789012/pipeline-dlq`).
3.  **RDS PostgreSQL**:
    -   Create a PostgreSQL database (Free Tier: `db.t3.micro`).
    -   **Public Access**: Yes (for initial setup/debugging) or No (if using a VPN/Bastion). *For this guide, we assume you can connect to it.*
    -   Note the **Endpoint**, **Port**, **Master Username**, and **Password**.
    -   **Security Group**: Allow inbound traffic on port 5432 from your IP (for setup) and from the Lambda Security Group.

## Step 2: Database Initialization
You need to create the table in your new RDS database.
1.  Install a SQL client (e.g., DBeaver, pgAdmin) or use `psql`.
2.  Connect to the RDS endpoint using the credentials you created.
3.  Run the SQL from `sql/schema.sql`.

## Step 3: Lambda Layer (Pandas & NumPy)
AWS Lambda runs on Linux. If you are on Windows/Mac, simply `pip install` won't work for binary packages like Pandas.
**Easiest Method: AWS Data Wrangler (AWS SDK for pandas) Layer**
1.  Go to the AWS Lambda Console -> **Layers** -> **Add Layer**.
2.  Choose **AWS layers**.
3.  Select **AWSDataWrangler-Python39** (or matching your Python version).
4.  Click **Add**.

*Alternatively, build your own using Docker:*
```bash
docker run -v $(pwd):/var/task "public.ecr.aws/sam/build-python3.9" /bin/sh -c "pip install pandas numpy -t python/lib/python3.9/site-packages/; zip -r pandas_layer.zip python > /dev/null"
```

## Step 4: Deploy Lambda Function
1.  **Zip the code**:
    ```bash
    cd serverless-data-pipeline/lambda
    zip -r ../function.zip handler.py utils.py
    # If not using a layer for psycopg2, you need to install it locally into the package:
    # pip install psycopg2-binary -t . 
    ```
    *Note: `psycopg2-binary` might also need a Linux build. It's recommended to add a layer for `psycopg2` as well or use the Docker build method above for all dependencies.*

2.  **Create Function**:
    -   Go to Lambda Console -> **Create function**.
    -   Name: `serverless-pipeline-function`.
    -   Runtime: `Python 3.9`.
    -   Role: Use the role created in Step 1 (`serverless-pipeline-role`).

3.  **Upload Code**: Upload the `function.zip` file.

4.  **Configuration -> Environment Variables**:
    -   `DB_HOST`: Your RDS Endpoint
    -   `DB_NAME`: `pipelinedb`
    -   `DB_USER`: `adminuser`
    -   `DB_PASSWORD`: Your Password
    -   `BUCKET_NAME`: Your S3 Bucket Name
    -   `DLQ_URL`: Your SQS Queue URL

5.  **Configuration -> General Configuration**:
    -   Timeout: Increase to 1 min.
    -   Memory: 256 MB (Pandas needs memory).

6.  **Add Trigger**:
    -   Select **S3**.
    -   Bucket: Your Bucket.
    -   Event types: `PUT`, `POST`.
    -   Prefix: `uploads/`.

## Step 5: Test
1.  Upload `sample-data/sample_upload.csv` to the `uploads/` folder in your S3 bucket.
2.  Check **CloudWatch Logs** for the Lambda function.
3.  Check the **RDS Database** to see if rows were inserted.
4.  Check the **S3 Bucket** to see if the file moved to `processed/`.
