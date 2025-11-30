import psycopg2
import os

def init_db():
    print("--- Database Initialization ---")
    db_host = input("Enter your RDS Endpoint (e.g., my-db.xxx.us-east-1.rds.amazonaws.com): ").strip().strip('"').strip("'")
    db_password = input("Enter your DB Password (default: securepassword123): ").strip() or "securepassword123"
    
    # Default config from our setup script
    db_name = "pipelinedb"
    db_user = "adminuser"
    db_port = 5432

    print(f"\nConnecting to {db_name} at {db_host}...")
    
    try:
        conn = psycopg2.connect(
            host=db_host,
            database=db_name,
            user=db_user,
            password=db_password,
            port=db_port
        )
        cur = conn.cursor()
        
        # Read schema file
        schema_path = os.path.join(os.path.dirname(__file__), '../sql/schema.sql')
        with open(schema_path, 'r') as f:
            schema_sql = f.read()
            
        print("Running schema.sql...")
        cur.execute(schema_sql)
        conn.commit()
        
        print("\nSUCCESS! Database initialized with table 'patient_billing'.")
        
        cur.close()
        conn.close()
        
    except Exception as e:
        print(f"\nERROR: Could not initialize database.\n{e}")
        print("\nTroubleshooting:")
        print("1. Check if the Security Group allows your IP.")
        print("2. Verify the password.")
        print("3. Ensure the RDS instance status is 'Available'.")

if __name__ == "__main__":
    init_db()
