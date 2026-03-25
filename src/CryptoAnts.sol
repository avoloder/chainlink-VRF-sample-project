//SPDX-License-Identifier: Unlicense
pragma solidity >=0.8.4 <0.9.0;

import {Egg} from './Egg.sol';
import {ICryptoAnts} from './interfaces/ICryptoAnts.sol';
import {IEgg} from './interfaces/IEgg.sol';
import {VRFV2PlusWrapperConsumerBase} from '@chainlink/src/v0.8/vrf/dev/VRFV2PlusWrapperConsumerBase.sol';
import {VRFV2PlusClient} from '@chainlink/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol';
import {Ownable} from '@openzeppelin/access/Ownable.sol';
import {Ownable2Step} from '@openzeppelin/access/Ownable2Step.sol';
import {ERC721} from '@openzeppelin/token/ERC721/ERC721.sol';
import {Multicall} from '@openzeppelin/utils/Multicall.sol';
import {ReentrancyGuard} from '@openzeppelin/utils/ReentrancyGuard.sol';

contract CryptoAnts is ERC721, VRFV2PlusWrapperConsumerBase, Ownable2Step, Multicall, ReentrancyGuard, ICryptoAnts {
  // Chainlink VRF configuration
  uint32 public constant CALLBACK_GAS_LIMIT = 100_000;
  uint16 public constant REQUEST_CONFIRMATIONS = 3;
  uint32 public constant NUM_WORDS = 1;

  // Constants
  uint256 public constant BASIS_POINTS = 10_000;
  uint256 public constant COOLDOWN_PERIOD = 10 minutes;

  // Immutables
  IEgg public immutable EGGS;

  // Storage variables
  uint256 internal _antsCreated;
  uint256 internal _eggPrice;
  uint256 internal _deathChanceBps;
  uint256 internal _maxEggsToLay;

  mapping(uint256 => uint256) internal _lastEggLaidAt; // ant ID -> timestamp
  mapping(uint256 => uint256) internal _antIdToRequestId; // ant ID -> randomness request id
  mapping(uint256 => uint256) internal _requestIdToResult; // randomness request id -> result

  constructor(
    address manager,
    address wrapperAddress,
    uint256 eggPrice,
    uint256 deathChanceBps,
    uint256 maxEggsToLay
  ) ERC721('Crypto Ants', 'ANTS') VRFV2PlusWrapperConsumerBase(wrapperAddress) Ownable(manager) {
    if (manager == address(0)) revert ZeroAddress();
    if (wrapperAddress == address(0)) revert ZeroAddress();
    EGGS = new Egg(address(this));

    _setEggPrice(eggPrice);
    _setMaxDeathChance(deathChanceBps);
    _setMaxEggsToLay(maxEggsToLay);
  }

  // ------------------- External Functions -------------------

  function buyEggs(uint256 amount) external payable override nonReentrant {
    if (amount == 0) revert InvalidAmount();
    uint256 totalPrice = amount * _eggPrice;
    if (msg.value < totalPrice) revert WrongEtherSent();

    EGGS.mint(msg.sender, amount);

    // Make sure to return excess funds, if any
    if (msg.value > totalPrice) {
      uint256 refund;
      // Use unchecked to save gas, we already checked for underflow
      unchecked {
        refund = msg.value - totalPrice;
      }
      _refund(msg.sender, refund);
    }

    emit EggsBought(msg.sender, amount);
  }

  function createAnt() external returns (uint256 antId) {
    antId = ++_antsCreated;
    // First burn the egg from the msg.sender
    EGGS.burn(msg.sender, 1);
    _mint(msg.sender, antId);
    emit AntCreated(antId);
  }

  function batchCreateAnts(uint256 amount) external returns (uint256[] memory antIds) {
    if (amount == 0) revert InvalidAmount();

    EGGS.burn(msg.sender, amount);

    antIds = new uint256[](amount);
    uint256 totalAnts = _antsCreated;

    for (uint256 i = 0; i < amount; i++) {
      antIds[i] = ++totalAnts;
      _mint(msg.sender, antIds[i]);
      emit AntCreated(antIds[i]);
    }

    _antsCreated = totalAnts;
  }

  function sellAnt(uint256 antId, uint256 antPrice) external nonReentrant {
    if (_requireOwned(antId) != msg.sender) revert NotOwner(antId);
    if (antPrice >= _eggPrice) revert InvalidPrice();
    _burn(antId);
    (bool success,) = payable(msg.sender).call{value: antPrice}('');
    if (!success) revert TransferFailed();
    emit AntSold(antId);
  }

  function layEggs(uint256 antId) external payable nonReentrant {
    if (_requireOwned(antId) != msg.sender) revert NotOwner(antId);
    if (_lastEggLaidAt[antId] != 0 && block.timestamp < _lastEggLaidAt[antId] + COOLDOWN_PERIOD) {
      revert CooldownStillActive(antId);
    }

    // Check if the laying is already in progress
    if (isEggLayingInProgress(antId)) {
      revert EggLayingInProgress(antId);
    }

    _requestRandomness(antId);
  }

  function collectEggs(uint256 antId) external {
    uint256 requestId = _antIdToRequestId[antId];
    address owner = _requireOwned(antId);

    if (requestId == 0) revert NothingToCollect();
    if (_requestIdToResult[requestId] == 0) revert EggsNotLaidYet();

    delete _antIdToRequestId[antId];

    uint256 randomness = _requestIdToResult[requestId];
    uint256 eggRandomness = uint256(keccak256(abi.encode(randomness, 'EGGS')));
    uint256 deathRandomness = uint256(keccak256(abi.encode(randomness, 'DEATH')));

    uint256 eggsLaid = (eggRandomness % _maxEggsToLay) + 1;
    bool died = (deathRandomness % BASIS_POINTS) < _deathChanceBps;

    if (!died) {
      EGGS.mint(owner, eggsLaid);
      emit EggsCollected(antId, eggsLaid);
    } else {
      _burn(antId);
      emit SmallAntDied(antId);
    }
  }

  // ------------------- View Functions -------------------------

  function getAntsCreated() external view returns (uint256) {
    return _antsCreated;
  }

  function getEggPrice() external view returns (uint256) {
    return _eggPrice;
  }

  function getDeathChanceBps() external view returns (uint256) {
    return _deathChanceBps;
  }

  function getMaxEggsToLay() external view returns (uint256) {
    return _maxEggsToLay;
  }

  function isEggLayingInProgress(uint256 antId) public view returns (bool) {
    return _antIdToRequestId[antId] != 0;
  }

  function getLastEggLaidAt(uint256 antId) external view returns (uint256) {
    return _lastEggLaidAt[antId];
  }

  function getAntRequestId(uint256 antId) external view returns (uint256) {
    return _antIdToRequestId[antId];
  }

  function getRequestResult(uint256 requestId) external view returns (uint256) {
    return _requestIdToResult[requestId];
  }

  // ------------------- Governance Functions -------------------

  function setMaxDeathChance(uint256 deathChanceBps) external onlyOwner {
    _setMaxDeathChance(deathChanceBps);
  }

  function setMaxEggsToLay(uint256 maxEggsToLay) external onlyOwner {
    _setMaxEggsToLay(maxEggsToLay);
  }

  function setEggPrice(uint256 newEggPrice) external onlyOwner {
    _setEggPrice(newEggPrice);
  }

  function emergencyWithdraw(address to) external onlyOwner {
    if (to == address(0)) revert ZeroAddress();
    uint256 balance = address(this).balance;
    (bool success,) = payable(to).call{value: balance}('');
    if (!success) revert TransferFailed();
  }

  // ------------------- Internal Functions -------------------
  function _setEggPrice(uint256 newEggPrice) internal {
    if (newEggPrice == 0) revert InvalidPrice();
    uint256 oldPrice = _eggPrice;
    _eggPrice = newEggPrice;
    emit EggPriceUpdated(oldPrice, newEggPrice);
  }

  function _setMaxDeathChance(uint256 deathChanceBps) internal {
    if (deathChanceBps > BASIS_POINTS) revert InvalidValue();
    uint256 oldBps = _deathChanceBps;
    _deathChanceBps = deathChanceBps;
    emit MaxDeathChanceUpdated(oldBps, deathChanceBps);
  }

  function _setMaxEggsToLay(uint256 maxEggsToLay) internal {
    if (maxEggsToLay == 0) revert InvalidValue();
    uint256 oldMax = _maxEggsToLay;
    _maxEggsToLay = maxEggsToLay;
    emit MaxEggsToLayUpdated(oldMax, maxEggsToLay);
  }

  function _refund(address recipient, uint256 amount) internal {
    if (amount == 0) return;
    (bool success,) = payable(recipient).call{value: amount}('');
    if (!success) revert TransferFailed();
  }

  function _requestRandomness(uint256 antId) internal {
    bytes memory extraArgs = VRFV2PlusClient._argsToBytes(VRFV2PlusClient.ExtraArgsV1({nativePayment: true}));
    uint256 requestId;
    uint256 reqPrice;

    (requestId, reqPrice) =
      requestRandomnessPayInNative(CALLBACK_GAS_LIMIT, REQUEST_CONFIRMATIONS, NUM_WORDS, extraArgs);

    _antIdToRequestId[antId] = requestId;
    _lastEggLaidAt[antId] = block.timestamp;

    // Refund any excess funds, if any
    if (msg.value > reqPrice) {
      uint256 refund;
      // Use unchecked to save gas, we already checked for underflow
      unchecked {
        refund = msg.value - reqPrice;
      }
      _refund(msg.sender, refund);
    }

    emit RandomnessRequested(antId);
  }

  // ------------------- Chainlink VRF Callback -------------------
  function fulfillRandomWords(uint256 _requestId, uint256[] memory _randomWords) internal override {
    _requestIdToResult[_requestId] = _randomWords[0];
    emit RandomnessRequestFulfilled(_requestId, _randomWords);
  }

  receive() external payable {}
}
