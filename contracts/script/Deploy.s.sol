// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Script } from "forge-std/Script.sol";
import { MockUSDC } from "../src/MockUSDC.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";
import { JudgeCourt } from "../src/JudgeCourt.sol";

/// Local demo deployment on Anvil. Uses Anvil's public test mnemonic: never use it elsewhere.
/// Accounts 0-9 receive 10,000 mUSDC each; accounts 5-9 each stake 200 mUSDC as Judges.
contract Deploy is Script {
    string internal constant MNEMONIC =
        "test test test test test test test test test test test junk";
    uint256 internal constant USDC = 1e6;

    function run() external {
        vm.startBroadcast(vm.deriveKey(MNEMONIC, 0));
        MockUSDC usdc = new MockUSDC();
        // Parameters of docs/SPEC.md section 3.
        CampaignEscrow escrow =
            new CampaignEscrow(
                usdc, 1 * USDC, 3 days, 20 * USDC, 500, 0, 1 days, 1 days, 1 days
            );
        for (uint32 i = 0; i < 10; i++) {
            usdc.mint(vm.addr(vm.deriveKey(MNEMONIC, i)), 10_000 * USDC);
        }
        vm.stopBroadcast();

        JudgeCourt court = escrow.court();
        for (uint32 i = 5; i < 10; i++) {
            vm.startBroadcast(vm.deriveKey(MNEMONIC, i));
            usdc.approve(address(court), type(uint256).max);
            court.stake(200 * USDC);
            vm.stopBroadcast();
        }

        vm.writeFile(
            "deployments/local.json",
            string.concat(
                '{"chainId":',
                vm.toString(block.chainid),
                ',"token":"',
                vm.toString(address(usdc)),
                '","escrow":"',
                vm.toString(address(escrow)),
                '","court":"',
                vm.toString(address(court)),
                '"}'
            )
        );
    }
}
