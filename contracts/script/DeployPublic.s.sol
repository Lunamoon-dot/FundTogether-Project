// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Script } from "forge-std/Script.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";

/// Deployment to a public chain, against an existing USDC token. The signer comes from the
/// forge command line (--account <keystore>), never from this file or the repository.
///
/// Environment:
///   FT_TOKEN            address of the USDC ERC-20 (6 decimals)
///   FT_MIN_CONTRIBUTION, FT_JUDGE_BOND                  in token base units
///   FT_CORRECTION_WINDOW, FT_DRAW_WINDOW, FT_COMMIT_WINDOW, FT_REVEAL_WINDOW   in seconds
contract DeployPublic is Script {
    function run() external {
        address token = vm.envAddress("FT_TOKEN");
        require(token.code.length > 0, "FT_TOKEN is not a contract on this chain");

        vm.startBroadcast();
        CampaignEscrow escrow = new CampaignEscrow(
            IERC20(token),
            vm.envUint("FT_MIN_CONTRIBUTION"),
            uint64(vm.envUint("FT_CORRECTION_WINDOW")),
            vm.envUint("FT_JUDGE_BOND"),
            uint64(vm.envUint("FT_DRAW_WINDOW")),
            uint64(vm.envUint("FT_COMMIT_WINDOW")),
            uint64(vm.envUint("FT_REVEAL_WINDOW"))
        );
        vm.stopBroadcast();

        vm.writeFile(
            string.concat("deployments/", vm.toString(block.chainid), ".json"),
            string.concat(
                '{"chainId":',
                vm.toString(block.chainid),
                ',"startBlock":',
                vm.toString(block.number),
                ',"token":"',
                vm.toString(token),
                '","escrow":"',
                vm.toString(address(escrow)),
                '","court":"',
                vm.toString(address(escrow.court())),
                '"}'
            )
        );
    }
}
