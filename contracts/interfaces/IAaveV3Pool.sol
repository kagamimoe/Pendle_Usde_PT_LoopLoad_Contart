// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IAaveV3Pool {
    // Supply underlying asset to Aave v3
    function supply(address asset, uint256 amount, address onBehalfOf, uint16 referralCode) external;

    // Borrow underlying asset from Aave v3
    function borrow(address asset, uint256 amount, uint256 interestRateMode, uint16 referralCode, address onBehalfOf) external;

    // Repay borrowed amount
    function repay(address asset, uint256 amount, uint256 interestRateMode, address onBehalfOf) external returns (uint256);

    // Simple flash loan (Aave v3)
    function flashLoanSimple(address receiverAddress, address asset, uint256 amount, bytes calldata params, uint16 referralCode) external;

    // Enable E-Mode for better collateralization
    function setUserEMode(uint8 categoryId) external;

    // Read account data to determine safe borrow amounts
    function getUserAccountData(address user)
        external
        view
        returns (
            uint256 totalCollateralBase,
            uint256 totalDebtBase,
            uint256 availableBorrowsBase,
            uint256 currentLiquidationThreshold,
            uint256 ltv,
            uint256 healthFactor
        );
}

// Receiver interface for Aave v3 simple flash loan
interface IFlashLoanSimpleReceiver {
    function executeOperation(
        address asset,
        uint256 amount,
        uint256 premium,
        address initiator,
        bytes calldata params
    ) external returns (bool);
}
