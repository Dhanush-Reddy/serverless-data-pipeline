import json
import os
import boto3
import pandas as pd
import io
import logging
from utils import get_db_connection, send_to_dlq, move_s3_object

# Configure logging
logger = logging.getLogger()
logger.setLevel(os.environ.get('LOG_LEVEL', 'INFO'))

s3_client = boto3.client('s3')

def lambda_handler(event, context):
    """
    Main entry point for S3 event processing.
    """
    logger.info("Received event: %s", json.dumps(event))

    # Get environment variables
    bucket_name = os.environ.get('BUCKET_NAME')
    dlq_url = os.environ.get('DLQ_URL')
    
    if not bucket_name or not dlq_url:
        logger.error("Missing required environment variables: BUCKET_NAME or DLQ_URL")
        return {
            'statusCode': 500,
            'body': json.dumps('Configuration error')
        }

    for record in event.get('Records', []):
        try:
            # Extract bucket and key from the event
            event_bucket = record['s3']['bucket']['name']
            key = record['s3']['object']['key']
            
            # Ensure we only process files from the 'uploads/' prefix
            if not key.startswith('uploads/'):
                logger.info(f"Skipping file {key} as it is not in 'uploads/'")
                continue

            logger.info(f"Processing file: {key} from bucket: {event_bucket}")

            # Download file from S3
            response = s3_client.get_object(Bucket=event_bucket, Key=key)
            file_content = response['Body'].read()
            
            # Read into Pandas DataFrame
            try:
                if key.endswith('.csv'):
                    df = pd.read_csv(io.BytesIO(file_content))
                elif key.endswith('.xlsx'):
                    df = pd.read_excel(io.BytesIO(file_content))
                else:
                    logger.warning(f"Unsupported file type: {key}")
                    move_s3_object(s3_client, event_bucket, key, 'failed/')
                    continue
            except Exception as e:
                logger.error(f"Failed to parse file {key}: {str(e)}")
                send_to_dlq(dlq_url, {'file': key, 'error': 'Parse Error', 'details': str(e)})
                move_s3_object(s3_client, event_bucket, key, 'failed/')
                continue

            # Validation and Transformation
            valid_rows = []
            invalid_rows = []
            
            # Example validation logic (customize as needed)
            required_columns = ['patient_id', 'event_timestamp', 'amount']
            
            if not all(col in df.columns for col in required_columns):
                 logger.error(f"Missing columns in {key}. Required: {required_columns}")
                 send_to_dlq(dlq_url, {'file': key, 'error': 'Missing Columns', 'details': f"Columns found: {list(df.columns)}"})
                 move_s3_object(s3_client, event_bucket, key, 'failed/')
                 continue

            for index, row in df.iterrows():
                try:
                    # Basic validation
                    if pd.isna(row['patient_id']) or pd.isna(row['amount']):
                        raise ValueError("Missing required fields")
                    
                    # Type conversion/enforcement
                    row['amount'] = float(row['amount'])
                    # row['event_timestamp'] = pd.to_datetime(row['event_timestamp']) # Example

                    valid_rows.append(row)
                except Exception as e:
                    invalid_rows.append({'row_index': index, 'data': row.to_dict(), 'error': str(e)})

            # Ingest valid rows to RDS
            if valid_rows:
                try:
                    conn = get_db_connection()
                    # pg8000.native connection doesn't use a cursor object in the same way for simple inserts, 
                    # but for parameterized queries we can use conn.run()
                    
                    # Example insert - adjust SQL to match your schema
                    insert_query = """
                        INSERT INTO patient_billing (patient_id, event_timestamp, description, amount)
                        VALUES (:patient_id, :event_timestamp, :description, :amount)
                    """
                    
                    for row in valid_rows:
                        conn.run(insert_query, 
                            patient_id=row['patient_id'], 
                            event_timestamp=row['event_timestamp'], 
                            description=row.get('description', ''), 
                            amount=row['amount']
                        )
                    
                    # pg8000 autocommits by default in native mode usually, but let's be safe if using legacy interface.
                    # In pg8000.native, there is no commit(), it's autocommit.
                    conn.close()
                    logger.info(f"Successfully inserted {len(valid_rows)} rows.")
                except Exception as e:
                    logger.error(f"Database insertion failed: {str(e)}")
                    send_to_dlq(dlq_url, {'file': key, 'error': 'DB Insert Error', 'details': str(e)})
                    # If DB fails, we might want to fail the whole file or handle partially
                    # For now, let's move to failed to be safe
                    move_s3_object(s3_client, event_bucket, key, 'failed/')
                    continue

            # Handle invalid rows
            if invalid_rows:
                logger.warning(f"Found {len(invalid_rows)} invalid rows in {key}")
                for invalid in invalid_rows:
                    send_to_dlq(dlq_url, {'file': key, 'type': 'Invalid Row', 'details': invalid})

            # Move to processed
            move_s3_object(s3_client, event_bucket, key, 'processed/')
            logger.info(f"File {key} processed successfully.")

        except Exception as e:
            logger.error(f"Error processing record: {str(e)}")
            send_to_dlq(dlq_url, {'record': str(record), 'error': 'Unhandled Exception', 'details': str(e)})
            # Attempt to move to failed if we know the key
            if 'key' in locals():
                 move_s3_object(s3_client, event_bucket, key, 'failed/')
            
    return {
        'statusCode': 200,
        'body': json.dumps('Processing complete')
    }
