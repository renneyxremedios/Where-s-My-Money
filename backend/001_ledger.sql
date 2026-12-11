CREATE SCHEMA IF NOT EXISTS money;
REVOKE ALL ON SCHEMA money FROM PUBLIC;

CREATE TABLE IF NOT EXISTS money.ledgers (
  user_id text PRIMARY KEY,
  revision integer NOT NULL CHECK (revision > 0),
  snapshot text NOT NULL,
  import_key text
);
REVOKE ALL ON money.ledgers FROM PUBLIC;
