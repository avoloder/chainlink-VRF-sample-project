// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.4 <0.9.0;

import {Script} from 'forge-std/Script.sol';
import {CryptoAnts} from 'src/CryptoAnts.sol';

contract Deploy is Script {
  address constant CHAINLINK_WRAPPER = 0x195f15F2d49d693cE265b4fB0fdDbE15b1850Cc1;

  address constant OWNER = 0x0072108525Fff1B5A7632bb8FE0576d9e06718fe;

  uint256 constant EGG_PRICE = 0.01 ether;
  uint256 constant DEATH_BPS = 3000; // 30%
  uint256 constant MAX_EGGS_TO_LAY = 20;

  function run() external {
    uint256 deployerPk = vm.envUint('DEPLOYER_PRIVATE_KEY');
    vm.startBroadcast(deployerPk);

    CryptoAnts cryptoAnts = new CryptoAnts(OWNER, CHAINLINK_WRAPPER, EGG_PRICE, DEATH_BPS, MAX_EGGS_TO_LAY);

    vm.stopBroadcast();
  }
}
