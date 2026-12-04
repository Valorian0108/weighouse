# scripts/

M1+ deliverables:

- `deploy.sh` — ordered `addpkg` (feedmath → oracle → demo), `-simulate only` pass first,
  **idempotent**: detects already-deployed packages and skips/updates (ledger O16).
- `demo-flow.sh` — live dashboard → kill a source (staleness fires) → poison a source via
  demo-mode (deviation guard fires) → restore. Prints tx hashes at every step.
- `crash-source.sh` — writes demo-mode overrides for one source.
