// SPDX-License-Identifier: Unlicense
pragma solidity >=0.8.4 <0.9.0;

import {IERC20} from '@openzeppelin/token/ERC20/IERC20.sol';

/**
 * @title IEgg
 * @dev Interface for the EGG ERC20 token used in the CryptoAnts game.
 *
 * EGGs are:
 * - Standard ERC20 tokens (via IERC20).
 * - Indivisible (decimals = 0 in the implementation).
 * - Minted and burned exclusively by the CryptoAnts contract.
 */
interface IEgg is IERC20 {
  /**
   * @dev Thrown when a caller that is not authorized (e.g. not the CryptoAnts
   *      contract) attempts to call a restricted function such as {mint} or {burn}.
   */
  error Unauthorized();

  /**
   * @dev Thrown when a supplied address is zero address.
   */
  error ZeroAddress();

  /**
   * @notice Mints `_amount` EGG tokens to `_to`.
   * @dev
   * - Intended to be callable only by the CryptoAnts contract.
   * - Reverts with {Unauthorized} in the implementation if called by any other address.
   * - MUST emit the standard ERC20 {Transfer} event from the zero address.
   * @param _to The address receiving the newly minted EGG tokens.
   * @param _amount The number of EGG tokens to mint.
   */
  function mint(address _to, uint256 _amount) external;

  /**
   * @notice Burns `_amount` EGG tokens from `_from`.
   * @dev
   * - Intended to be callable only by the CryptoAnts contract.
   * - Reverts with {Unauthorized} in the implementation if called by any other address.
   * - MUST emit the standard ERC20 {Transfer} event to the zero address.
   * @param _from The address whose EGG tokens will be burned.
   * @param _amount The number of EGG tokens to burn.
   */
  function burn(address _from, uint256 _amount) external;
}
