# Serverless Event-Driven Data Pipeline

## Overview
This project implements a serverless data pipeline on AWS. It processes CSV/Excel files uploaded to S3, validates them using Pandas in a Lambda function, ingests valid data into PostgreSQL (RDS), and handles errors via an SQS Dead Letter Queue (DLQ).

## Architecture
1. **S3 Bucket**: Entry point for data files (`uploads/`).
2. **Lambda Function**: Triggered by S3 create events.
   - Validates data structure and types.
   - Transforms data.
   - Inserts valid records into RDS.
   - Sends invalid records to DLQ.
   - Moves files to `processed/` or `failed/`.
3. **RDS PostgreSQL**: Persistent storage for validated data.
4. **SQS DLQ**: Captures failed records for manual review/replay.

## Setup

### Prerequisites
- AWS CLI configured
- Python 3.9+
- PostgreSQL client (optional, for verification)

### Installation
1. **Infrastructure**: Run the scripts in `infra/` to provision AWS resources.
   ```bash
   cd infra
   ./aws_cli_scripts.sh
   ```
   *Note: You may need to adjust permissions and resource names.*

2. **Database**: Connect to your RDS instance and run `sql/schema.sql` to create the table.

3. **Lambda Layer**:
   - Build a Lambda Layer containing `pandas` and `numpy`.
   - Upload it to AWS and note the ARN.
   - Attach it to your Lambda function.

4. **Deployment**:
   - The GitHub Actions workflow in `.github/workflows/deploy.yml` handles automated deployment on push to `main`.
   - Ensure you set `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` in your GitHub repository secrets.

## Usage
Upload a CSV file to the `uploads/` folder in your S3 bucket.
```bash
aws s3 cp sample-data/sample_upload.csv s3://YOUR_BUCKET_NAME/uploads/
```

Check CloudWatch Logs for processing status.

## Directory Structure
- `lambda/`: Application code.
- `infra/`: Infrastructure setup scripts.
- `sql/`: Database schema.
- `sample-data/`: Test files.
