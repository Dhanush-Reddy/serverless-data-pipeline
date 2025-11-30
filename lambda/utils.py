import boto3
import pg8000.native
import os
import json
import logging

logger = logging.getLogger()

def get_db_connection():
    """
    Establishes a connection to the PostgreSQL database using pg8000.
    """
    try:
        conn = pg8000.native.Connection(
            user=os.environ.get('DB_USER'),
            password=os.environ.get('DB_PASSWORD'),
            host=os.environ.get('DB_HOST'),
            port=int(os.environ.get('DB_PORT', 5432)),
            database=os.environ.get('DB_NAME')
        )
        return conn
    except Exception as e:
        logger.error(f"Failed to connect to database: {str(e)}")
        raise e

def send_to_dlq(dlq_url, message):
    """
    Sends a message to the SQS Dead Letter Queue.
    """
    sqs = boto3.client('sqs')
    try:
        sqs.send_message(
            QueueUrl=dlq_url,
            MessageBody=json.dumps(message)
        )
        logger.info("Message sent to DLQ")
    except Exception as e:
        logger.error(f"Failed to send to DLQ: {str(e)}")

def move_s3_object(s3_client, bucket, key, target_prefix):
    """
    Moves an object within S3 to a new prefix (folder).
    """
    try:
        filename = key.split('/')[-1]
        new_key = f"{target_prefix}{filename}"
        
        # Copy object
        copy_source = {'Bucket': bucket, 'Key': key}
        s3_client.copy_object(CopySource=copy_source, Bucket=bucket, Key=new_key)
        
        # Delete original
        s3_client.delete_object(Bucket=bucket, Key=key)
        
        logger.info(f"Moved {key} to {new_key}")
    except Exception as e:
        logger.error(f"Failed to move S3 object {key}: {str(e)}")
