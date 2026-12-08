# Privacy requests

Requests come to privacy@duckrubberduck.com with an install ID. Reply within 30 days of the day the email arrives. That day is the cutoff.

## Delete

1. In Sentry, open Issues for the Tailmix UI project and search `user.id:<install ID>` over the full retention period.
2. Delete each matching issue.
3. If Sentry has events for the ID after the cutoff, the user left reports on. Ask them to turn off "Share crash reports", then delete those issues too.
4. Search again. Continue only when the search gives zero results.
5. Reply: the crash reports are deleted, and performance traces received up to the cutoff expire within 30 days of the cutoff.

Sentry has no per-user delete for performance transactions. They expire with the 30-day retention. Sentry help: "How do I complete a GDPR erasure request for a user in Sentry".

## Access

Search `user.id:<install ID>`, export the matching events, and send them to the requester.
