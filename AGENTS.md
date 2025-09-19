# Repository Guidelines

## Project Structure & Module Organization
- `contracts/` — core Solidity contracts (e.g., `PendleUsdePtLoop.sol`).
- `interfaces/` — external-facing `I*.sol` interfaces.
- `script/` — deployment and ops scripts (e.g., `Deploy.s.sol`).
- `test/` — unit/integration tests.
- `lib/` — external libs (e.g., installed with Foundry).
- `docs/` — specs and notes. Move `aave PT闪电贷循环贷需求文档.txt` here.

## Build, Test, and Development Commands
- Foundry (recommended):
  - `forge build` — compile contracts.
  - `forge test -vv` — run tests with verbose logs.
  - `forge coverage` — generate coverage report.
  - `forge snapshot` — record gas usage snapshot.
- Hardhat (if used):
  - `npx hardhat compile` — compile.
  - `npx hardhat test` — run tests.

## Coding Style & Naming Conventions
- Solidity `^0.8.x`, 4-space indentation, no tabs.
- Contracts/Libs: `PascalCase` (e.g., `PendleRouterHelper`). Functions/vars: `mixedCase`. Constants/immutables: `UPPER_CASE`.
- Interfaces prefixed with `I` (e.g., `IPendleRouter`). Custom errors over revert strings.
- Use NatSpec on external/public functions; document storage/layout for upgradeable patterns.
- Lint/format: `solhint` and `prettier-plugin-solidity` where configured. Run `pnpm lint` or `npm run lint` if scripts exist.

## Testing Guidelines
- Prefer Foundry tests in `test/*.t.sol`. Name tests `ContractName.t.sol` with `setUp()` and `test*()` methods.
- Aim for >90% coverage on core modules; include reentrancy, access control, solvency, and integration paths (Aave/Pendle flows).
- Run against mainnet forks when applicable (RPC via `.env`). Example: `forge test --fork-url $MAINNET_RPC_URL`.

## Commit & Pull Request Guidelines
- Use Conventional Commits: `feat:`, `fix:`, `refactor:`, `test:`, `chore:`. Scope when helpful (e.g., `feat(contracts): add loop logic`).
- PRs must include: clear description, linked issues, test results, gas report deltas, and any risk/assumption notes. Add screenshots/tx links for fork/integration changes.

## Security & Configuration Tips
- Never commit secrets. Use `.env` and add `.env.example` with required vars (e.g., `MAINNET_RPC_URL`, `PRIVATE_KEY`).
- Run static analysis when available: `slither .` and review diff-based gas snapshots.
- Validate external addresses (Pendle/Aave) per network; centralize in `script/config/addresses.json`.
