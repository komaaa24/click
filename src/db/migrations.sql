-- Core payments table with safe idempotent migrations
CREATE TABLE IF NOT EXISTS payments (
  id SERIAL PRIMARY KEY,
  user_id INTEGER NOT NULL,
  amount NUMERIC(14,2) NOT NULL,
  status VARCHAR(32) NOT NULL DEFAULT 'PENDING',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Add click_merchant_trans_id column if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'payments' AND column_name = 'click_merchant_trans_id'
  ) THEN
    ALTER TABLE payments ADD COLUMN click_merchant_trans_id VARCHAR(128);
  END IF;
END $$;

-- Add click_payment_id column if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'payments' AND column_name = 'click_payment_id'
  ) THEN
    ALTER TABLE payments ADD COLUMN click_payment_id BIGINT;
  END IF;
END $$;

-- Set NOT NULL constraint on click_merchant_trans_id after data migration
-- For new installations, this will work immediately
-- For existing installations, you need to ensure all rows have values first
DO $$
BEGIN
  -- First, fill any NULL values with UUID (for existing data)
  UPDATE payments 
  SET click_merchant_trans_id = gen_random_uuid()::text 
  WHERE click_merchant_trans_id IS NULL;
  
  -- Then add NOT NULL constraint if not exists
  IF EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'payments' 
      AND column_name = 'click_merchant_trans_id'
      AND is_nullable = 'YES'
  ) THEN
    ALTER TABLE payments ALTER COLUMN click_merchant_trans_id SET NOT NULL;
  END IF;
END $$;

-- Create unique index safely
CREATE UNIQUE INDEX IF NOT EXISTS payments_click_merchant_trans_id_uq
  ON payments (click_merchant_trans_id);

CREATE INDEX IF NOT EXISTS payments_user_id_idx
  ON payments (user_id);

CREATE INDEX IF NOT EXISTS payments_status_idx
  ON payments (status);

-- updated_at maintenance trigger
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS payments_set_updated_at ON payments;
CREATE TRIGGER payments_set_updated_at
BEFORE UPDATE ON payments
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();

