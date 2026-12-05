BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE otp_challenges
  DROP CONSTRAINT IF EXISTS otp_challenges_role_check,
  ADD CONSTRAINT otp_challenges_role_check CHECK (
    role IN (
      'user', 'doctor', 'admin',
      'password-reset-link:user',
      'password-reset-link:doctor',
      'password-reset-link:admin'
    )
    OR role ~ '^admin-create:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  );

COMMIT;
