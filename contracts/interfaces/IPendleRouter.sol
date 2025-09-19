// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// NOTE: Simplified interface to abstract Pendle minting for PT/YT from a base token (e.g., USDe via SY).
interface IPendleRouter {
    // Mint PT & YT by contributing an input token via SY
    function mintPtAndYt(
        address syToken,
        address tokenIn,
        uint256 amountTokenIn,
        uint256 minPt,
        uint256 minYt,
        address receiverPt,
        address receiverYt
    ) external returns (uint256 ptMinted, uint256 ytMinted);
}

