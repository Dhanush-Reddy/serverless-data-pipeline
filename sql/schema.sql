CREATE TABLE IF NOT EXISTS patient_billing (
    id SERIAL PRIMARY KEY,
    patient_id VARCHAR(50) NOT NULL,
    event_timestamp TIMESTAMP NOT NULL,
    description TEXT,
    amount DECIMAL(10, 2) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_patient_id ON patient_billing(patient_id);
CREATE INDEX IF NOT EXISTS idx_event_timestamp ON patient_billing(event_timestamp);
