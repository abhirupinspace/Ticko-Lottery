# TICKO Lottery System

**Version:** 2.0.0
**Solidity:** 0.8.24
**License:** MIT

A decentralized lottery system with dual-currency support (ETH and USDT) utilizing Gelato VRF for provably fair randomness and Pyth Network for real-time price feeds.

---

## Table of Contents

- [System Overview](#system-overview)
- [Architecture](#architecture)
- [Key Features](#key-features)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [Contract Specifications](#contract-specifications)

---

## System Overview

### Core Components

The TICKO lottery system consists of three primary smart contracts:

1. **TickoToken** - ERC20 token with voting capabilities (ERC20Votes)
2. **TickoPresale** - Dual-currency presale with claim-based distribution
3. **TickoLottery** - Main lottery mechanism with dual jackpot pools

### Tokenomics

| Allocation | Amount | Percentage |
|------------|--------|------------|
| Total Supply | 25,000,000 TICKO | 100% |
| Presale | 10,000,000 TICKO | 40% |
| DEX Liquidity | 2,500,000 TICKO | 10% |
| Ecosystem + Marketing | 12,500,000 TICKO | 50% |

### Presale Pricing

- **ETH:** 1 TICKO = 0.0005 ETH (fixed)
- **USDT:** Dynamic pricing based on Pyth Network ETH/USD price feed
  - Formula: USDT price = 0.0005 ETH × ETH/USD price
  - Example: If ETH = $3,000, then 1 TICKO = $1.50

### Lottery Configuration

| Parameter | Value | Description |
|-----------|-------|-------------|
| ETH Spin Cost | 0.005 ETH | Cost per spin in ETH |
| USDT Spin Cost | 20 USDT | Cost per spin in USDT |
| Win Condition | X == Y | Strict equality check |
| Random Range | 1 to 1,000,000,000 | Range for random numbers |
| Winner Payout | 80% | Percentage of jackpot to winner |
| Holder Reward | 20% | Percentage to TICKO holders |

### Game Mechanics

**Win Condition:** `X == Y` (Strict Equality)

- X = Randomly generated jackpot number (set at cycle start via VRF)
- Y = Randomly generated player number (unique per spin via VRF)
- Player wins if X exactly equals Y
- Win probability: 1 in 1,000,000,000 per spin

**Dual Jackpot Pools:**
- ETH spins contribute to ETH jackpot pool
- USDT spins contribute to USDT jackpot pool
- Winners receive 80% from both pools proportionally
- TICKO holders share 20% from both pools based on token ownership

---

## Architecture

### Contract Inheritance

```
TickoToken
├── ERC20 (OpenZeppelin)
├── ERC20Permit (OpenZeppelin)
└── ERC20Votes (OpenZeppelin)

TickoPresale
├── ReentrancyGuard (OpenZeppelin)
├── Ownable (OpenZeppelin)
└── SafeERC20 (OpenZeppelin)

TickoLottery
├── GelatoVRFConsumerBase (Gelato)
├── ReentrancyGuard (OpenZeppelin)
└── SafeERC20 (OpenZeppelin)
```

### Data Flow

```
Presale (ETH/USDT) → Purchase TICKO
    ↓
Presale Ends → Users Claim TICKO
    ↓
Seed Jackpots (ETH and/or USDT)
    ↓
Request VRF for X → Gelato VRF
    ↓
Receive X → Unpause spins
    ↓
Player spins (ETH or USDT) → Request VRF for Y
    ↓
Receive Y → Check: X == Y?
    ├─ YES → Pay winner (80% both pools), create epoch (20%)
    └─ NO → Continue game
```

### Dependencies

```json
{
  "openzeppelin-contracts": "v5.0.2",
  "gelato-vrf-contracts": "latest",
  "pyth-sdk-solidity": "latest",
  "forge-std": "latest"
}
```

---

## Key Features

### Presale Features

- **Dual Currency Support:** Purchase with ETH or USDT
- **Dynamic USDT Pricing:** Real-time price adjustments via Pyth Network
- **Claim-Based Distribution:** Tokens not transferred until presale ends
- **Automatic/Manual End:** Ends when sold out or admin triggers
- **Price Confidence Checks:** Validates Pyth price reliability
- **Admin Controls:** Manual end, fund withdrawal, unsold token recovery

### Lottery Features

- **Dual Jackpot Pools:** Separate ETH and USDT pools
- **Multi-Asset Payouts:** Winners receive from both pools
- **Strict Equality Win Condition:** High-precision random matching
- **Epoch-Based Rewards:** Proportional distribution to TICKO holders
- **VRF Security:** Gelato VRF ensures fair randomness
- **No Admin Control:** Fully decentralized after deployment

---

## Prerequisites

### Required Software

- **Foundry** (latest version)
  ```bash
  curl -L https://foundry.paradigm.xyz | bash
  foundryup
  ```

- **Git**
  ```bash
  git --version
  ```

### Network Requirements

**Sepolia Testnet:**
- RPC URL (Alchemy/Infura)
- Sepolia ETH for gas
- Etherscan API key for verification

**Mainnet (Production):**
- Ethereum RPC URL
- ETH for gas
- Professional audit completion required

---

## Installation

### 1. Clone Repository

```bash
git clone https://github.com/abhirupinspace/Ticko-Lottery.git
cd tko
```

### 2. Install Dependencies

```bash
forge install
```

This will install:
- OpenZeppelin Contracts
- Gelato VRF Contracts
- Pyth Network SDK
- Forge Standard Library

### 3. Configure Environment

```bash
cp .env.example .env
```

Edit `.env` with your credentials:

```bash
# RPC Endpoints
SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY
MAINNET_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_API_KEY

# Private Keys (NEVER COMMIT THESE)
PRIVATE_KEY=0x...

# Deployment Addresses
DEX_LIQUIDITY_ADDRESS=0x...
ECOSYSTEM_ADDRESS=0x...
DAO_ADDRESS=0x...

# API Keys
ETHERSCAN_API_KEY=YOUR_ETHERSCAN_API_KEY
```

### 4. Build Contracts

```bash
forge build
```

Expected output:
```
Compiling...
Compiler run successful!
```

---

## Testing

### Test Suite Overview

The test suite includes comprehensive tests covering all contract functionality:

| Contract | Test File | Coverage |
|----------|-----------|----------|
| TickoToken | TickoToken.t.sol.old | Token transfers, delegation, snapshots |
| TickoPresale | TickoPresale.t.sol | Price conversion, purchasing, claiming |
| TickoLottery | TickoLottery.t.sol.old | VRF integration, spins, rewards |

### Run All Tests

```bash
forge test
```

### Presale Price Conversion Tests

```bash
forge test --match-contract TickoPresaleTest -vv
```

Expected output:
```
Ran 10 tests for test/TickoPresale.t.sol:TickoPresaleTest
[PASS] testBuyWithETH()
[PASS] testBuyWithUSDT_ValidPrice()
[PASS] testPriceConversion_ETH3000()
[PASS] testPriceConversion_ETH10000()
[PASS] testPriceConversion_ETH1000()
[PASS] testPriceConversion_HighConfidence()
[PASS] testClaimTokens_BeforePresaleEnd()
[PASS] testEndPresaleAndClaim()
[PASS] testPresaleStatus()
[PASS] testCalculatePriceExamples()

Suite result: ok. 10 passed; 0 failed
```

### Specific Test Functions

**Test a specific function:**
```bash
forge test --match-test testPriceConversion_ETH3000
```

**Test with verbose output:**
```bash
forge test --match-test testPriceConversion -vvv
```

### Gas Reporting

**Generate gas report:**
```bash
forge test --gas-report
```

**Save gas report to file:**
```bash
forge test --gas-report > gas-report.txt
```

### Coverage Analysis

**Generate coverage report:**
```bash
forge coverage
```

---

## Deployment

### Pre-Deployment Checklist

- [ ] All tests passing (`forge test`)
- [ ] Gas optimizations reviewed
- [ ] Environment variables configured
- [ ] Deployment addresses verified
- [ ] Network connectivity confirmed
- [ ] Sufficient gas funds available
- [ ] Pyth price feed ID confirmed
- [ ] Gelato VRF operator address confirmed

### Sepolia Testnet Deployment

**Step 1: Verify configuration**

```bash
cast block-number --rpc-url $SEPOLIA_RPC_URL
cast balance $DEPLOYER_ADDRESS --rpc-url $SEPOLIA_RPC_URL
```

**Step 2: Dry run (simulation)**

```bash
forge script script/Deploy.s.sol \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY \
  -vvvv
```

**Step 3: Execute deployment**

```bash
forge script script/Deploy.s.sol \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  -vvvv
```

**Step 4: Save deployment addresses**

The script will output addresses. Save to `deployments/sepolia.json`:

```json
{
  "network": "sepolia",
  "timestamp": "2024-01-01T00:00:00Z",
  "contracts": {
    "TickoToken": "0x...",
    "TickoLottery": "0x...",
    "TickoPresale": "0x..."
  },
  "parameters": {
    "dexLiquidity": "0x...",
    "ecosystem": "0x...",
    "dao": "0x...",
    "pythOracle": "0xDd24F84d36BF92C65F92307595335bdFab5Bbd21",
    "vrfOperator": "0x..."
  }
}
```

### Mainnet Deployment

```bash
forge script script/Deploy.s.sol \
  --rpc-url mainnet \
  --private-key $PRIVATE_KEY \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --legacy \
  -vvvv
```

### Gas Estimates

| Operation | Estimated Gas | Cost @ 50 gwei |
|-----------|---------------|----------------|
| Deploy TickoToken | ~2,500,000 | ~0.125 ETH |
| Deploy TickoLottery | ~4,000,000 | ~0.200 ETH |
| Deploy TickoPresale | ~3,500,000 | ~0.175 ETH |
| Transfer TICKO | ~50,000 | ~0.0025 ETH |
| **Total** | **~10,050,000** | **~0.50 ETH** |

---

## Security Considerations

### Audit Status

**Current Status:** Internal review completed
**Professional Audit:** Required before mainnet deployment
**Bug Bounty:** Planned post-audit

### Security Features Implemented

1. **ReentrancyGuard**
   - Applied to all state-changing functions
   - Prevents reentrancy attacks

2. **SafeERC20**
   - All token transfers use SafeERC20
   - Handles tokens with non-standard return values

3. **Checks-Effects-Interactions Pattern**
   - State changes before external calls
   - Prevents manipulation

4. **Input Validation**
   - Zero address checks
   - Amount validation
   - State verification

5. **Pyth Price Validation**
   - Staleness checks (60-second threshold)
   - Confidence interval validation
   - Sanity checks on calculated prices

6. **Immutable Design**
   - No upgrade mechanisms on lottery
   - Limited admin functions on presale
   - No pause functionality (except VRF-driven)

### Known Limitations

1. **Gelato VRF Dependency**
   - System requires Gelato VRF availability
   - Mitigation: Gelato has high uptime SLA

2. **Pyth Network Dependency**
   - Presale USDT pricing requires Pyth oracle
   - Mitigation: Pyth is widely used and reliable

3. **Delegation Requirement**
   - Users must delegate TICKO tokens to receive holder rewards
   - Mitigation: Clear documentation and UI prompts

4. **Win Probability**
   - Strict equality: 1 in 1 billion chance per spin
   - Mitigation: Intentional design, clearly communicated

### Recommended Security Practices

**For Operators:**
- Use hardware wallet for deployment
- Enable multi-sig for critical operations
- Monitor contract events continuously
- Maintain emergency communication channels

**For Users:**
- Verify contract addresses on Etherscan
- Start with small test transactions
- Understand delegation requirements
- Never share private keys

---

## Contract Specifications

### TickoToken.sol

**Type:** ERC20 with Votes and Permit extensions
**Size:** ~75 lines of code

**Constructor Parameters:**
- `presaleAddress` (address): Receives 10M TICKO
- `dexLiquidityAddress` (address): Receives 2.5M TICKO
- `ecosystemAddress` (address): Receives 12.5M TICKO

**Key Functions:**
- `delegate(address delegatee)`: Delegate voting power
- `getPastVotes(address, uint256)`: Get historical votes
- `getPastTotalSupply(uint256)`: Get historical supply

**Immutable Properties:**
- Total supply: 25,000,000 TICKO
- Decimals: 18
- No minting capability
- No burning capability
- No admin controls

### TickoPresale.sol

**Type:** Dual-currency presale with Pyth integration
**Size:** ~400 lines of code

**Constructor Parameters:**
- `_tickoToken` (address): TICKO token address
- `_usdt` (address): USDT token address
- `_pyth` (address): Pyth Network oracle address
- `_ethUsdPriceFeedId` (bytes32): ETH/USD price feed ID

**Key Functions:**
- `buyWithETH()`: Purchase TICKO with ETH
- `buyWithUSDT(uint256, bytes[])`: Purchase with USDT
- `claimTokens()`: Claim purchased tokens
- `endPresale()`: Admin function to end presale
- `withdrawFunds()`: Admin function to withdraw funds
- `getCurrentUsdtPrice()`: View current USDT price

**Constants:**
- `TOTAL_PRESALE_ALLOCATION`: 10,000,000 TICKO
- `PRICE_PER_TICKO_ETH`: 0.0005 ETH
- `MAX_CONFIDENCE_INTERVAL`: 1e9 (price confidence threshold)
- `MAX_USDT_PRICE`: 10,000 USDT (sanity check)

### TickoLottery.sol

**Type:** Dual-currency lottery with VRF integration
**Size:** ~575 lines of code

**Constructor Parameters:**
- `_usdt` (address): USDT token address
- `_tickoToken` (address): TICKO token address
- `operatorAddress` (address): Gelato VRF operator
- `_daoTreasury` (address): DAO treasury address

**Key Functions:**
- `spinWithETH()`: Play lottery with ETH
- `spinWithUSDT()`: Play lottery with USDT
- `seedPotETH()`: Seed ETH jackpot
- `seedPotUSDT(uint256)`: Seed USDT jackpot
- `claimHolderReward(...)`: Claim epoch rewards

**Constants:**
- `SPIN_COST_ETH`: 0.005 ETH
- `SPIN_COST_USDT`: 20 USDT
- `RANDOM_RANGE`: 1,000,000,000
- `WINNER_PERCENTAGE`: 80
- `HOLDER_PERCENTAGE`: 20

---

## Additional Resources

### Pyth Network

**Mainnet Addresses:**
- Ethereum: `0x4305FB66699C3B2702D4d05CF36551390A4c69C6`
- Arbitrum: `0xff1a0f4744e8582DF1aE09D5611b887B6a12925C`
- Base: `0x8250f4aF4B972684F7b336503E2D6dFeDeB1487a`

**Testnet (Sepolia):**
- Address: `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`

**ETH/USD Price Feed ID:**
```
0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace
```

**Documentation:**
- https://docs.pyth.network/price-feeds/use-real-time-data

### Gelato VRF

**Dashboard:** https://app.gelato.network/vrf
**Docs:** https://docs.gelato.network/web3-services/vrf
**Contract:** https://github.com/gelatodigital/vrf-contracts

### OpenZeppelin

**Contracts:** https://docs.openzeppelin.com/contracts/5.x/
**GitHub:** https://github.com/OpenZeppelin/openzeppelin-contracts

---

## Support

For technical questions or security concerns:
- **GitHub Issues:** [Repository Issues](https://github.com/abhirupinspace/Ticko-Lottery/issues)
- **Email:** security@ticko.xyz

---

## License

MIT License - See LICENSE file for details

---

## Disclaimer

This software is provided "as is" without warranty of any kind. The TICKO lottery system involves financial risk and blockchain uncertainty. Users acknowledge:

- Smart contract risks including bugs and exploits
- Blockchain network risks including congestion and forks
- Regulatory uncertainty in various jurisdictions
- Potential loss of all funds contributed
- No guarantee of VRF or Pyth service availability
- No guarantee of profit or winnings

**NOT AUDITED FOR PRODUCTION USE** - Do not deploy to mainnet without completing a professional security audit.

Users should:
- Conduct independent verification
- Consult legal and financial advisors
- Only use funds they can afford to lose
- Understand all contract mechanics before participating

---

**Document Version:** 2.0.0
**Last Updated:** 2025-11-20
**Solidity Version:** 0.8.24
**Network Compatibility:** Ethereum, Sepolia Testnet
