import boto3
import urllib.request
import sys

def authorize_ip():
    print("--- Authorizing Local IP ---")
    
    # 1. Get Public IP
    try:
        print("Fetching public IP...")
        my_ip = urllib.request.urlopen('https://checkip.amazonaws.com').read().decode('utf8').strip()
        print(f"Your Public IP is: {my_ip}")
    except Exception as e:
        print(f"Error getting public IP: {e}")
        return

    # 2. Get Security Group ID
    try:
        rds = boto3.client('rds', region_name='us-east-1')
        ec2 = boto3.client('ec2', region_name='us-east-1')
        
        print("Finding RDS Security Group...")
        # Describe the DB to find the SG
        db_instances = rds.describe_db_instances(DBInstanceIdentifier='my-pipeline-db')
        vpc_security_groups = db_instances['DBInstances'][0]['VpcSecurityGroups']
        
        if not vpc_security_groups:
            print("No Security Groups found for this RDS instance.")
            return
            
        sg_id = vpc_security_groups[0]['VpcSecurityGroupId']
        print(f"Found Security Group ID: {sg_id}")
        
        # 3. Authorize Ingress
        print(f"Authorizing {my_ip}/32 on port 5432...")
        try:
            ec2.authorize_security_group_ingress(
                GroupId=sg_id,
                IpProtocol='tcp',
                FromPort=5432,
                ToPort=5432,
                CidrIp=f'{my_ip}/32'
            )
            print("SUCCESS: IP authorized.")
        except Exception as e:
            if 'InvalidPermission.Duplicate' in str(e):
                print("IP already authorized.")
            else:
                print(f"Error authorizing IP: {e}")
                
    except Exception as e:
        print(f"AWS Error: {e}")

if __name__ == "__main__":
    authorize_ip()
