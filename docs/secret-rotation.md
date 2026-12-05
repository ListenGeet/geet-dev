# Secret rotation

1. Create the replacement credential in the provider, keeping the old credential active during rollout when the provider supports overlap.
2. Update the matching environment entry in the dev service first. Deploy and verify the affected flow without printing or logging the credential.
3. Update production and GitHub environment secrets, then redeploy or restart every service that consumes it.
4. Revoke the old credential and check provider audit logs for unexpected use.
5. If a credential was committed, treat it as compromised: revoke it first, scan the full Git history, then coordinate history cleanup before sharing the repository again.

Rotate keys individually so failures can be tied to one integration. Never paste secret values into issues, logs, pull requests, or this repository.
