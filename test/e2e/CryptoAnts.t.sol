// SPDX-License-Identifier: MIT
pragma solidity >=0.8.4 <0.9.0;

import {console} from '../../node_modules/forge-std/src/console.sol';
import {Test} from 'forge-std/Test.sol';
import {CryptoAnts} from 'src/CryptoAnts.sol';
import {IEgg} from 'src/Egg.sol';
import {TestUtils} from 'test/TestUtils.sol';

contract E2ECryptoAnts is Test, TestUtils {
  uint256 internal constant FORK_BLOCK = 9_817_118;
  address internal constant WRAPPER_ADDRESS = address(0);
  CryptoAnts internal _cryptoAnts;
  address internal _owner = makeAddr('owner');
  address internal _alice = makeAddr('alice');
  IEgg internal _eggs;

  function setUp() public {
    vm.createSelectFork(vm.rpcUrl('sepolia'), FORK_BLOCK);
    vm.etch(_alice, hex'');
    vm.deal(_alice, 1 ether);
    vm.txGasPrice(0);
    _cryptoAnts = new CryptoAnts(_owner, WRAPPER_ADDRESS, 0.01 ether, 3000, 20);
    _eggs = _cryptoAnts.EGGS();
    vm.deal(address(_cryptoAnts), 1 ether);
  }

  function testOnlyAllowCryptoAntsToMintEggs() public {
    vm.prank(_alice);
    vm.expectRevert(IEgg.Unauthorized.selector);
    _eggs.mint(_alice, 1000);
  }

  function testBuyAnEggAndCreateNewAnt() public {
    vm.startPrank(_alice);

    //Assert value before
    assertEq(_cryptoAnts.getAntsCreated(), 0);
    _cryptoAnts.buyEggs{value: 0.01 ether}(1);

    //Assert Alice has an egg
    assertEq(_eggs.balanceOf(_alice), 1);
    _cryptoAnts.createAnt();
    assertEq(_cryptoAnts.getAntsCreated(), 1);

    vm.stopPrank();
  }

  function testSendFundsToTheUserWhoSellsAnts() public {
    uint256 before = _alice.balance;

    vm.startPrank(_alice);
    _cryptoAnts.buyEggs{value: 0.01 ether}(1);
    _cryptoAnts.createAnt();
    vm.stopPrank();

    // Alice should have paid exactly 0.01 ether
    uint256 afterBuy = _alice.balance;
    assertEq(afterBuy, before - 0.01 ether);

    vm.prank(_alice);
    uint256 antId = _cryptoAnts.getAntsCreated();

    vm.startPrank(_alice);
    _cryptoAnts.sellAnt(antId, 0.004 ether);
    vm.stopPrank();

    // Alice should have received exactly 0.004 ether from the sale
    assertEq(_alice.balance, afterBuy + 0.004 ether);
  }

  function testBurnTheAntAfterTheUserSellsIt() public {
    // Create an ant
    vm.startPrank(_alice);
    _cryptoAnts.buyEggs{value: 0.01 ether}(1);
    _cryptoAnts.createAnt();
    vm.stopPrank();

    vm.prank(_alice);
    uint256 antId = _cryptoAnts.getAntsCreated();

    // Sell the ant
    vm.startPrank(_alice);
    _cryptoAnts.sellAnt(antId, 0.004 ether);
    vm.stopPrank();

    // Try to burn it
    // Should revert since it gets automatically burned when sold
    vm.expectRevert();
    _cryptoAnts.ownerOf(antId);
  }

  /*
    This is a completely optional test.
    Hint: you may need `warp` to handle the egg creation cooldown
  */
  function testBeAbleToCreate100AntsWithOnlyOneInitialEgg() public {
    // The following setup needs to be adjusted:
    // - no death chance
    // - exactly 1 egg per lay
    vm.startPrank(_owner);
    _cryptoAnts.setMaxDeathChance(0);
    //_cryptoAnts.setMaxEggsToLay(1);
    vm.stopPrank();

    // Buy 1 egg and create the first ant
    vm.startPrank(_alice);
    _cryptoAnts.buyEggs{value: 0.01 ether}(1);
    _cryptoAnts.createAnt();
    vm.stopPrank();

    uint256 farmerAntId = 1;

    // Each cycle:
    // 1) wait cooldown
    // 2) request randomness for laying eggs
    // 3) simulate wrapper fulfillment
    // 4) collect eggs (mints 1 egg)
    // 5) burn that egg to create one new ant
    //
    // Starting with 1 ant, repeating until we reach 100 ants total.

    uint256 counter = _cryptoAnts.getAntsCreated();
    while (counter < 100) {
      vm.warp(block.timestamp + _cryptoAnts.COOLDOWN_PERIOD() + 1);

      vm.prank(_alice);
      _cryptoAnts.layEggs(farmerAntId);

      uint256 requestId = _cryptoAnts.getAntRequestId(farmerAntId);
      assertTrue(requestId != 0);

      uint256[] memory words = new uint256[](1);
      words[0] = 1; // any non-zero word works since maxEggsToLay=1 and deathChance=0

      vm.prank(WRAPPER_ADDRESS);
      _cryptoAnts.rawFulfillRandomWords(requestId, words);

      vm.prank(_alice);
      _cryptoAnts.collectEggs(farmerAntId);

      vm.prank(_alice);
      _cryptoAnts.createAnt();
      counter = _cryptoAnts.getAntsCreated();
    }

    assertEq(_cryptoAnts.getAntsCreated(), 100);
  }
}
