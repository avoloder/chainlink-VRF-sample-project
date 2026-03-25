// SPDX-License-Identifier: Unlicense
pragma solidity ^0.8.19;

import {IEgg} from './interfaces/IEgg.sol';
import {ERC20} from '@openzeppelin/token/ERC20/ERC20.sol';

contract Egg is ERC20, IEgg {
  address internal immutable ANTS;

  modifier onlyAnts() {
    if (msg.sender != ANTS) revert Unauthorized();
    _;
  }

  constructor(address ants) ERC20('EGG', 'EGG') {
    if (ants == address(0)) revert ZeroAddress();
    ANTS = ants;
  }

  function mint(address to, uint256 amount) external override onlyAnts {
    _mint(to, amount);
  }

  function burn(address from, uint256 amount) external override onlyAnts {
    _burn(from, amount);
  }

  function decimals() public pure override returns (uint8) {
    return 0;
  }
}
