# Integration Config & Requirements

This document lists all addresses, ABIs, and prerequisites needed to deploy and operate the PT-USDe loop contract safely on mainnet (or a fork).

## Required Addresses (per network)
- USDe token: `USDE` (ERC20)
- Aave V3 Pool: `POOL`
- Pendle Router (MarketRouter): `PENDLE_ROUTER`
- Target PT token: `PT_USDE_...` (e.g., `PT-USDe-25SEP2025`)
- Matching SY token for the PT market: `SY_USDE_...`
- Optional (if used): Aave PoolConfigurator (for E-Mode), Morpho FlashLoan provider

Provide a JSON map by chainId, for example:
```json
{
  "1": {
    "USDE": "0x...",
    "AAVE_POOL": "0x...",
    "PENDLE_ROUTER": "0x...",
    "PT": "0x...",
    "SY": "0x..."
  }
}
```

## ABIs
- Pendle Router (function: `mintPtAndYt(address sy,address tokenIn,uint256 amount,uint256 minPt,uint256 minYt,address receiverPt,address receiverYt) returns (uint256,uint256)`). Supply verified ABI JSON or npm package path.
- Aave V3 Pool (functions: `supply`, `borrow`, `repay`, `flashLoanSimple`, `getUserAccountData`).
- ERC20 (standard `approve/transfer/transferFrom/decimals`).

## User Prerequisites
- Approvals: User must approve `USDE` to the Looper contract for `principal`.
- Aave account settings: If leveraging E-Mode, user must enable E-Mode before calling `loopWithFlashLoan` (Aave’s `setUserEMode` is per-caller).
- Gas: Ensure sufficient ETH for gas on the target chain.

## Contract Configuration
- PT allowlist: Call `setPTAllowlist(PT, true)`.
- Limits: `setConfig(maxLoops, maxLtvBps, borrowSafetyBps)`.
  - `maxLoops`: 1–20 (default 10)
  - `maxLtvBps`: up to 9500 (default 9000)
  - `borrowSafetyBps`: 5000–9900; limits per-loop borrow to a % of Aave-reported available (default 9500)

## Operational Flow (multi-loop)
1. Flash loan USDe to bootstrap liquidity.
2. Mint PT/YT with `principal + flash`; send YT to user, hold PT in contract.
3. Supply PT to Aave on behalf of user (user owns aTokens and risk).
4. Repeat (loops-1) times: borrow USDe on behalf of user, mint PT/YT, supply PT on behalf of user.
5. Borrow `amount + premium` USDe on behalf of user to repay the flash loan.

## Risk & Safety Notes
- Price assumptions: Logic assumes Aave’s `availableBorrowsBase` reflects safe capacity. Set `borrowSafetyBps` conservatively (e.g., 90–95%).
- PT valuation and oracle wiring are handled by Aave’s risk engine; do not assume 1:1.
- Failure behavior: Any revert during callback rolls back the flash loan.

## What To Provide
- Final address JSON (by chain) and verified ABI files.
- Target `PT/SY` pairing and Pendle Router version.
- Desired defaults for `maxLoops`, `maxLtvBps`, `borrowSafetyBps`.
- Whether to use Aave flash loan or Morpho provider.
- E-Mode category IDs (if used) and whether users will pre-enable E-Mode.
