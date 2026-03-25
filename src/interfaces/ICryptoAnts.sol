// SPDX-License-Identifier: Unlicense
pragma solidity >=0.8.4 <0.9.0;

import {IEgg} from './IEgg.sol';
import {IERC721} from '@openzeppelin/token/ERC721/IERC721.sol';

/**
 * @title ICryptoAnts
 * @dev Interface for the CryptoAnts NFT game.
 *
 * Core ideas:
 * - Users buy indivisible EGG ERC20 tokens with ETH.
 * - EGGs are burned to mint ANT ERC721 tokens (ants).
 * - Ants can be sold back for less ETH than the egg price.
 * - Ants can lay eggs via a VRF-based random process with cooldowns and death chances.
 * - Governance can tune core economic / randomness parameters.
 */
interface ICryptoAnts is IERC721 {
  /*//////////////////////////////////////////////////////////////
                             EVENTS
  //////////////////////////////////////////////////////////////*/

  /**
   * @dev Emitted when `buyer` successfully buys `amount` eggs via {buyEggs}.
   *      `amount` is the exact number of EGG tokens minted to `buyer`.
   */
  event EggsBought(address indexed buyer, uint256 amount);

  /**
   * @dev Emitted when a new ant with ID `antId` is created via {createAnt}
   *      or {batchCreateAnts}.
   */
  event AntCreated(uint256 indexed antId);

  /**
   * @dev Emitted when an existing ant with ID `antId` is sold via {sellAnt}.
   */
  event AntSold(uint256 indexed antId);

  /**
   * @dev Emitted when randomness is requested for `antId` via {layEggs}.
   */
  event RandomnessRequested(uint256 indexed antId);

  /**
   * @dev Emitted when a VRF randomness request is fulfilled.
   * @param requestId The Chainlink VRF request ID.
   * @param randomWords The random words returned by the VRF coordinator.
   */
  event RandomnessRequestFulfilled(uint256 indexed requestId, uint256[] randomWords);

  /**
   * @dev Emitted when eggs are successfully collected for `antId` via {collectEggs}.
   *      `eggsLaid` is the number of new EGG tokens minted to the ant’s owner.
   */
  event EggsCollected(uint256 indexed antId, uint256 eggsLaid);

  /**
   * @dev Emitted when an ant with ID `antId` dies during egg-laying as a result
   *      of randomness in {collectEggs}.
   */
  event SmallAntDied(uint256 indexed antId);

  /**
   * @dev Emitted when the egg price is updated by governance via {setEggPrice}.
   * @param oldPrice The previous egg price (in wei per egg).
   * @param newPrice The new egg price (in wei per egg).
   */
  event EggPriceUpdated(uint256 oldPrice, uint256 newPrice);

  /**
   * @dev Emitted when the maximum death chance (in basis points) is updated
   *      by governance via {setMaxDeathChance}.
   */
  event MaxDeathChanceUpdated(uint256 oldBps, uint256 newBps);

  /**
   * @dev Emitted when the maximum number of eggs an ant can lay in a single
   *      operation is updated by governance via {setMaxEggsToLay}.
   */
  event MaxEggsToLayUpdated(uint256 oldMax, uint256 newMax);

  /*//////////////////////////////////////////////////////////////
                              ERRORS
  //////////////////////////////////////////////////////////////*/

  /// @dev Thrown when `address(0)` is supplied where a non-zero address is required.
  error ZeroAddress();

  /// @dev Thrown when a provided `amount` is zero but must be strictly positive.
  error InvalidAmount();

  /// @dev Thrown when `msg.value` is less than the required ETH (e.g. in {buyEggs}).
  error WrongEtherSent();

  /// @dev Thrown when a provided price is invalid (e.g. zero or not strictly lower than egg price).
  error InvalidPrice();

  /// @dev Thrown when a provided value (e.g. death chance, max eggs) is invalid.
  error InvalidValue();

  /// @dev Thrown when an ETH transfer via low-level call fails.
  error TransferFailed();

  /// @dev Thrown when a caller is not the owner of `antId` where ownership is required.
  error NotOwner(uint256 antId);

  /// @dev Thrown when {layEggs} is called while the cooldown for `antId` is still active.
  error CooldownStillActive(uint256 antId);

  /// @dev Thrown when {layEggs} is called but there is already an unfinished randomness request for `antId`.
  error EggLayingInProgress(uint256 antId);

  /// @dev Thrown when {collectEggs} is called but there is no randomness request to collect for `antId`.
  error NothingToCollect();

  /// @dev Thrown when {collectEggs} is called but the randomness result has not yet been written.
  error EggsNotLaidYet();

  /*//////////////////////////////////////////////////////////////
                         READ-ONLY FUNCTIONS
  //////////////////////////////////////////////////////////////*/

  /// @notice Returns the total number of ants that have ever been created.
  function getAntsCreated() external view returns (uint256 antsCreated);

  /// @notice Returns the current egg price in wei per egg.
  function getEggPrice() external view returns (uint256 eggPrice);

  /// @notice Returns the current death chance in basis points (out of 10_000).
  function getDeathChanceBps() external view returns (uint256 deathChanceBps);

  /// @notice Returns the current maximum number of eggs that can be laid in a single operation.
  function getMaxEggsToLay() external view returns (uint256 maxEggsToLay);

  /// @notice Returns the last timestamp when `antId` laid eggs (or zero if never).
  function getLastEggLaidAt(uint256 antId) external view returns (uint256 lastEggLaidAt);

  /// @notice Returns the VRF request ID associated with the last {layEggs} call for `antId`, or zero if none.
  function getAntRequestId(uint256 antId) external view returns (uint256 requestId);

  /// @notice Returns the stored randomness result associated with a VRF request ID (0 if not yet fulfilled).
  function getRequestResult(uint256 requestId) external view returns (uint256 randomness);

  /// @notice Returns whether egg-laying is currently in progress for `antId`.
  function isEggLayingInProgress(uint256 antId) external view returns (bool inProgress);

  /*//////////////////////////////////////////////////////////////
                         USER-FACING FUNCTIONS
  //////////////////////////////////////////////////////////////*/

  /**
   * @notice Buy `amount` eggs by sending ETH.
   * @dev
   * - Reverts with {InvalidAmount} if `amount == 0`.
   * - Reverts with {WrongEtherSent} if `msg.value < amount * eggPrice`.
   * - Mints `amount` EGG tokens to `msg.sender`.
   * - Refunds any excess ETH back to `msg.sender`, reverts with {TransferFailed} if refund fails.
   * - Emits {EggsBought}.
   */
  function buyEggs(uint256 amount) external payable;

  /**
   * @notice Burn one egg and create a single new ant for the caller.
   * @dev
   * - Reverts if the caller has fewer than 1 EGG.
   * - Burns 1 EGG from `msg.sender` and mints a new ant NFT to `msg.sender`.
   * - Increments the internal ant counter.
   * - Emits {AntCreated}.
   */
  function createAnt() external returns (uint256 antId);

  /**
   * @notice Burn `amount` eggs and create multiple new ants for the caller.
   * @dev
   * - Reverts with {InvalidAmount} if `amount == 0`.
   * - Burns `amount` EGG from `msg.sender`.
   * - Mints `amount` new ant NFTs to `msg.sender`.
   * - Emits {AntCreated} for each new ant.
   */
  function batchCreateAnts(uint256 amount) external returns (uint256[] memory antIds);

  /**
   * @notice Sell an existing ant back to the contract for ETH.
   * @dev
   * - Reverts with {NotOwner} if `msg.sender` is not the owner of `antId`.
   * - Reverts with {InvalidPrice} if `antPrice` is not a valid sell price
   *   (e.g. not strictly lower than the egg price).
   * - Reverts with {TransferFailed} if the ETH transfer fails.
   * - Burns the ant NFT and pays `antPrice` wei to `msg.sender`.
   * - Emits {AntSold}.
   */
  function sellAnt(uint256 antId, uint256 antPrice) external;

  /**
   * @notice Starts an egg-laying process for `antId`, requesting randomness
   *         from Chainlink VRF and starting a cooldown.
   * @dev
   * - Reverts with {NotOwner} if `msg.sender` is not the owner of `antId`.
   * - Reverts with {CooldownStillActive} if the cooldown for `antId` has not expired.
   * - Reverts with {EggLayingInProgress} if a previous randomness request for `antId`
   *   is still pending.
   * - Records the VRF request ID and timestamp.
   * - Emits {RandomnessRequested}.
   */
  function layEggs(uint256 antId) external payable;

  /**
   * @notice Finalizes the egg-laying process for `antId`, mints eggs to the owner
   *         or kills the ant depending on randomness.
   * @dev
   * - Reverts with {NothingToCollect} if there is no randomness request for `antId`.
   * - Reverts with {EggsNotLaidYet} if the randomness result has not yet been stored.
   * - Mints a random number of eggs to the ant owner if the ant survives, emitting {EggsCollected}.
   * - Burns the ant and emits {SmallAntDied} if the ant dies.
   */
  function collectEggs(uint256 antId) external;

  /*//////////////////////////////////////////////////////////////
                        GOVERNANCE FUNCTIONS
  //////////////////////////////////////////////////////////////*/

  /**
   * @notice Sets the egg price in wei per egg.
   * @dev
   * - Only callable by the owner.
   * - Reverts with {InvalidPrice} if `eggPrice == 0`.
   * - Emits {EggPriceUpdated}.
   */
  function setEggPrice(uint256 eggPrice) external;

  /**
   * @notice Sets the maximum death chance for ants in basis points.
   * @dev
   * - Only callable by the owner.
   * - Reverts with {InvalidValue} if `deathChanceBps > 10_000`.
   * - Emits {MaxDeathChanceUpdated}.
   */
  function setMaxDeathChance(uint256 deathChanceBps) external;

  /**
   * @notice Sets the maximum number of eggs an ant can lay in a single operation.
   * @dev
   * - Only callable by the owner.
   * - Reverts with {InvalidValue} if `maxEggsToLay == 0`.
   * - Emits {MaxEggsToLayUpdated}.
   */
  function setMaxEggsToLay(uint256 maxEggsToLay) external;

  /**
   * @notice Withdraws the entire ETH balance of the contract to `to`.
   * @dev
   * - Only callable by the owner.
   * - Reverts with {ZeroAddress} if `to` is the zero address.
   * - Reverts with {TransferFailed} if the ETH transfer fails.
   */
  function emergencyWithdraw(address to) external;
}
