-- Commit the new enum value before referencing it in a constraint.
ALTER TYPE "PaymentAttemptState" ADD VALUE 'FAILED';
