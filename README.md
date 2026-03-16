
No cross-contract calls or traits are used. Payments occur via built-in `stx-transfer?` to the teacher and a platform fee recipient.

## Features
- Register lessons with metadata (title, description-hash), price (uSTX), and optional max seats
- Activate/deactivate lessons and update price/metadata by the teacher
- Purchase lesson access in STX; mints a non-transferable enrollment token
- Platform fee (basis points) configurable by contract owner
- Pause/unpause purchases by contract owner
- Read-only queries for lessons and enrollments

## Data Model
- `lessons`: map of `lesson-id` -> `{ teacher, title, description-hash, price, max-seats, seats-sold, active }`
- `enrollments`: map of `token-id` -> `{ owner, lesson-id, issued-at }`
- `student-index`: map of `(owner, lesson-id)` -> `token-id`
- `token-id-counter`: auto-incrementing `uint`
- `contract-owner`, `fee-recipient`, `fee-bips`, `paused`

## Public Entry Points (high-level)
- `add-lesson(lesson-id, title, description-hash, price, max-seats)`
- `update-lesson(lesson-id, title, description-hash, price, max-seats, active)`
- `purchase(lesson-id)` – transfers STX, mints token, enforces seat cap/active state
- `transfer-ownership(new-owner)` – contract owner only
- `set-fee(fee-recipient, fee-bips)` – contract owner only
- `set-paused(flag)` – contract owner only

## Read-Only
- `get-lesson(lesson-id)`
- `get-enrollment(token-id)`
- `get-enrollment-by(owner, lesson-id)`
- `has-access(owner, lesson-id)`
- `get-fee()` / `get-owner()` / `get-paused()`

## Development

Prerequisites: Clarinet installed.

Commands:
- `clarinet check` – typecheck and lint contracts
- `clarinet test` – run tests (none provided by default)

Project structure:
- `contracts/lingua-market.clar` – main contract
- `Clarinet.toml` / `package.json` – project config
- `docs/` – PR templates and messages

## Notes
- All tokens are non-transferable and purely represent access. To revoke access or refund, additional logic would be required.
- Prices and fees are in microSTX (`uint`).
