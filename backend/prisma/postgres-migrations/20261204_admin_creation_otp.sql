-- Administrator creation codes use a separate scope tied to the issuing admin.
ALTER TABLE otp_challenges
  DROP CONSTRAINT IF EXISTS otp_challenges_role_check,
  ADD CONSTRAINT otp_challenges_role_check CHECK (
    role IN ('user', 'doctor', 'admin') OR
    role ~ '^admin-create:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  );
