DO $$
DECLARE
  owner_type text;
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'money.ledgers'::regclass AND conname = 'ledgers_auth_user_fkey'
  ) THEN
    RETURN;
  END IF;

  SELECT format_type(atttypid, atttypmod) INTO owner_type
  FROM pg_attribute
  WHERE attrelid = 'neon_auth."user"'::regclass AND attname = 'id' AND NOT attisdropped;

  IF owner_type = 'uuid' THEN
    ALTER TABLE money.ledgers ALTER COLUMN user_id TYPE uuid USING user_id::uuid;
  ELSIF owner_type IS DISTINCT FROM 'text' AND owner_type NOT LIKE 'character varying%' THEN
    RAISE EXCEPTION 'Unsupported Neon Auth user ID type';
  END IF;

  ALTER TABLE money.ledgers ADD CONSTRAINT ledgers_auth_user_fkey
    FOREIGN KEY (user_id) REFERENCES neon_auth."user" (id) ON DELETE CASCADE;
END
$$
