# TICKO Lottery System

**Version:** 1.0.0
**Solidity:** 0.8.24
**License:** MIT

A decentralized lottery system utilizing Gelato VRF for provably fair randomness. The system features a trustless architecture with no admin controls, automated token distribution, and epoch-based holder rewards.

---

## Table of Contents

- [System Overview](#system-overview)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Verification](#verification)
- [Security Considerations](#security-considerations)
- [Contract Specifications](#contract-specifications)

---

## System Overview

### Core Components

The TICKO lottery system consists of three primary smart contracts:

1. **TickoToken** - ERC20 token with voting capabilities (ERC20Votes)
2. **TickoICO** - Trustless Initial Coin Offering contract
3. **TickoLottery** - Main lottery mechanism with Gelato VRF integration

### Key Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Total Token Supply | 2,000,000 TICKO | Fixed supply, no minting |
| ICO Allocation | 1,000,000 TICKO | 50% for public sale |
| Founder Allocation | 500,000 TICKO | 25% for team |
| DAO Allocation | 500,000 TICKO | 25% for treasury |
| ICO Price | 2 USDT per TICKO | Fixed price |
| Spin Cost | 2 USDT | Cost per lottery entry |
| Random Range | 1 to 1,000,000,000 | Numerical range for RNG |
| Winner Payout | 80% of jackpot | Immediate transfer |
| Holder Reward | 20% of jackpot | Epoch-based distribution |

### Game Mechanics

**Win Condition:** `X % Y == 0`

- X = Randomly generated jackpot number (set when jackpot cycle starts)
- Y = Randomly generated player number (unique per spin)
- Player wins if Y is a divisor of X

**Example:**
- If X = 120
- Player spins and receives Y = 10
- Calculation: 120 % 10 = 0
- Result: Winner (receives 80% of jackpot)

---

## Architecture

### Contract Inheritance

```
TickoToken
├── ERC20 (OpenZeppelin)
├── ERC20Permit (OpenZeppelin)
└── ERC20Votes (OpenZeppelin)

TickoICO
├── ReentrancyGuard (OpenZeppelin)
└── SafeERC20 (OpenZeppelin)

TickoLottery
├── GelatoVRFConsumerBase (Gelato)
├── ReentrancyGuard (OpenZeppelin)
└── SafeERC20 (OpenZeppelin)
```

### Data Flow

```
ICO Sale (2 USDT/TICKO)
    ↓
ICO Sellout → Auto-finalize
    ↓
Transfer USDT → Lottery (seedPot)
    ↓
Request VRF for X → Gelato VRF
    ↓
Receive X → Unpause spins
    ↓
Player spins (2 USDT) → Request VRF for Y
    ↓
Receive Y → Check: X % Y == 0?
    ├─ YES → Pay winner (80%), create epoch (20%)
    └─ NO → Continue game
```

### Dependencies

```json
{
  "openzeppelin-contracts": "v5.0.2",
  "gelato-vrf-contracts": "latest",
  "forge-std": "latest"
}
```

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
  # Verify installation
  git --version
  ```

- **Node.js** (v16+, optional for scripts)
  ```bash
  node --version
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
FOUNDER_ADDRESS=0x...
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
[⠢] Compiling...
[⠆] Compiling 3 files with 0.8.24
[⠰] Solc 0.8.24 finished in X.XXs
Compiler run successful!
```

---

## Testing

### Test Suite Overview

The test suite includes 31 comprehensive tests covering all contract functionality:

| Contract | Tests | Coverage |
|----------|-------|----------|
| TickoToken | 9 tests | Token transfers, delegation, snapshots, permits |
| TickoICO | 18 tests | Purchase, finalization, edge cases |
| TickoLottery | 4 tests | VRF integration, spins, rewards |

### Run All Tests

```bash
forge test
```

Expected output:
```
Ran 3 test suites in XXXms (XXXms CPU time): 31 tests passed, 0 failed, 0 skipped
```

### Detailed Test Execution

**Verbose output (shows test names):**
```bash
forge test -vv
```

**Very verbose (shows traces):**
```bash
forge test -vvv
```

**Extreme verbosity (shows all traces):**
```bash
forge test -vvvv
```

### Specific Test Suites

**Test TickoToken only:**
```bash
forge test --match-contract TickoTokenTest
```

**Test TickoICO only:**
```bash
forge test --match-contract TickoICOTest
```

**Test TickoLottery only:**
```bash
forge test --match-contract TickoLotteryTest
```

### Specific Test Functions

**Test a specific function:**
```bash
forge test --match-test test_BuyTicko
```

**Test with pattern matching:**
```bash
forge test --match-test "test_RevertWhen*"
```

### Fuzz Testing

**Run with custom fuzz iterations:**
```bash
forge test --fuzz-runs 10000
```

**Run specific fuzz test:**
```bash
forge test --match-test testFuzz_Transfer --fuzz-runs 5000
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

**Generate detailed coverage:**
```bash
forge coverage --report lcov
```

**View coverage in browser (requires lcov):**
```bash
forge coverage --report lcov
genhtml lcov.info -o coverage
open coverage/index.html
```

### Test File Structure

```
test/
├── TickoToken.t.sol      # Token functionality tests
├── TickoICO.t.sol        # ICO and finalization tests
├── TickoLottery.t.sol    # Lottery and VRF tests
└── mocks/
    ├── MockERC20.sol     # Mock USDT for testing
    └── MockVRFOperator.sol  # Mock Gelato VRF
```

### Critical Test Cases

**Security tests:**
- Reentrancy protection
- Integer overflow/underflow
- Access control
- Input validation

**Edge cases:**
- Zero amount transfers
- Boundary conditions
- Invalid addresses
- State transitions

**Integration tests:**
- VRF randomness flow
- ICO to Lottery seed transfer
- Epoch reward claiming

---

## Deployment

### Pre-Deployment Checklist

- [ ] All tests passing (`forge test`)
- [ ] Gas optimizations reviewed (`forge test --gas-report`)
- [ ] Environment variables configured
- [ ] Deployment addresses verified
- [ ] Network connectivity confirmed
- [ ] Sufficient gas funds available

### Sepolia Testnet Deployment

**Step 1: Verify configuration**

```bash
# Check RPC connection
cast block-number --rpc-url $SEPOLIA_RPC_URL

# Check deployer balance
cast balance $DEPLOYER_ADDRESS --rpc-url $SEPOLIA_RPC_URL
```

**Step 2: Dry run (simulation)**

```bash
forge script script/Deploy.s.sol \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY \
  -vvvv
```

Review the output carefully. Verify:
- Estimated gas costs
- Contract sizes
- Deployment order
- No errors in simulation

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

The script will output addresses:
```
TickoToken: 0x...
TickoLottery: 0x...
TickoICO: 0x...
```

Save these to `deployments/sepolia.json`:

```json
{
  "network": "sepolia",
  "timestamp": "2024-01-01T00:00:00Z",
  "contracts": {
    "TickoToken": "0x...",
    "TickoLottery": "0x...",
    "TickoICO": "0x..."
  },
  "parameters": {
    "founder": "0x...",
    "dao": "0x...",
    "vrfOperator": "0x..."
  }
}
```

### Mainnet Deployment

**Deployment command (when ready):**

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

### Deployment Script Details

The deployment script (`script/Deploy.s.sol`) performs:

1. **Deploy TickoToken**
   - Mints 2M tokens
   - Distributes to deployer (temp), founder, DAO

2. **Deploy TickoLottery**
   - Sets USDT, TICKO, VRF operator, DAO addresses
   - Starts with spins paused

3. **Deploy TickoICO**
   - Links to TICKO token, USDT, lottery
   - Awaits token transfer

4. **Transfer TICKO to ICO**
   - Deployer transfers 1M TICKO to ICO contract
   - ICO ready for public sale

### Gas Estimates

| Operation | Estimated Gas | Cost @ 50 gwei |
|-----------|---------------|----------------|
| Deploy TickoToken | ~2,000,000 | ~0.1 ETH |
| Deploy TickoLottery | ~3,500,000 | ~0.175 ETH |
| Deploy TickoICO | ~1,500,000 | ~0.075 ETH |
| Transfer TICKO | ~50,000 | ~0.0025 ETH |
| **Total** | **~7,050,000** | **~0.35 ETH** |

*Note: Actual costs vary with gas prices*

---

## Verification

### Contract Verification on Etherscan

**Automatic verification (included in deployment):**

The `--verify` flag automatically verifies contracts. If this fails, verify manually:

**Manual verification:**

```bash
# TickoToken
forge verify-contract \
  --chain-id 11155111 \
  --num-of-optimizations 200 \
  --watch \
  --constructor-args $(cast abi-encode "constructor(address,address,address)" $ICO_ADDRESS $FOUNDER_ADDRESS $DAO_ADDRESS) \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --compiler-version v0.8.24+commit.e11b9ed9 \
  $TICKO_TOKEN_ADDRESS \
  src/TickoToken.sol:TickoToken

# TickoICO
forge verify-contract \
  --chain-id 11155111 \
  --num-of-optimizations 200 \
  --watch \
  --constructor-args $(cast abi-encode "constructor(address,address,address)" $TICKO_TOKEN_ADDRESS $USDT_ADDRESS $LOTTERY_ADDRESS) \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --compiler-version v0.8.24+commit.e11b9ed9 \
  $ICO_ADDRESS \
  src/TickoICO.sol:TickoICO

# TickoLottery
forge verify-contract \
  --chain-id 11155111 \
  --num-of-optimizations 200 \
  --watch \
  --constructor-args $(cast abi-encode "constructor(address,address,address,address)" $USDT_ADDRESS $TICKO_TOKEN_ADDRESS $VRF_OPERATOR $DAO_ADDRESS) \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --compiler-version v0.8.24+commit.e11b9ed9 \
  $LOTTERY_ADDRESS \
  src/TickoLottery.sol:TickoLottery
```

### Functional Verification

**After deployment, verify core functionality:**

**1. Check TickoToken:**
```bash
# Total supply
cast call $TICKO_TOKEN_ADDRESS "totalSupply()(uint256)" --rpc-url sepolia

# ICO balance
cast call $TICKO_TOKEN_ADDRESS "balanceOf(address)(uint256)" $ICO_ADDRESS --rpc-url sepolia

# Expected: 1000000000000000000000000 (1M tokens with 18 decimals)
```

**2. Check TickoICO:**
```bash
# Verify TICKO address
cast call $ICO_ADDRESS "TICKO_TOKEN()(address)" --rpc-url sepolia

# Verify USDT address
cast call $ICO_ADDRESS "USDT()(address)" --rpc-url sepolia

# Verify lottery address
cast call $ICO_ADDRESS "LOTTERY()(address)" --rpc-url sepolia

# Check ICO allocation
cast call $ICO_ADDRESS "TOTAL_ICO_ALLOCATION()(uint256)" --rpc-url sepolia
```

**3. Check TickoLottery:**
```bash
# Verify spins are paused initially
cast call $LOTTERY_ADDRESS "spinsPaused()(bool)" --rpc-url sepolia
# Expected: true

# Verify jackpot balance is zero
cast call $LOTTERY_ADDRESS "jackpotBalance()(uint256)" --rpc-url sepolia
# Expected: 0

# Verify current epoch
cast call $LOTTERY_ADDRESS "currentEpoch()(uint256)" --rpc-url sepolia
# Expected: 0
```

### Integration Testing

**Test ICO purchase (requires testnet USDT):**

```bash
# Approve ICO to spend USDT
cast send $USDT_ADDRESS \
  "approve(address,uint256)" \
  $ICO_ADDRESS \
  1000000000000000000000000 \
  --private-key $TEST_PRIVATE_KEY \
  --rpc-url sepolia

# Buy TICKO tokens
cast send $ICO_ADDRESS \
  "buyTicko(uint256)" \
  2000000 \
  --private-key $TEST_PRIVATE_KEY \
  --rpc-url sepolia
```

**Verify purchase:**
```bash
# Check buyer's TICKO balance
cast call $TICKO_TOKEN_ADDRESS "balanceOf(address)(uint256)" $BUYER_ADDRESS --rpc-url sepolia
```

### Gelato VRF Registration

**After deployment, register with Gelato VRF:**

1. Visit https://app.gelato.network/vrf
2. Connect wallet (deployer address)
3. Register TickoLottery contract address
4. Fund the VRF subscription with LINK/ETH
5. Test VRF requests

**Verify VRF integration:**
```bash
# Seed jackpot (this will trigger VRF request)
# First, approve lottery to spend USDT
cast send $USDT_ADDRESS \
  "approve(address,uint256)" \
  $LOTTERY_ADDRESS \
  100000000 \
  --private-key $PRIVATE_KEY \
  --rpc-url sepolia

# Seed with 100 USDT
cast send $LOTTERY_ADDRESS \
  "seedPot(uint256)" \
  100000000 \
  --private-key $PRIVATE_KEY \
  --rpc-url sepolia

# Wait for VRF fulfillment (check events)
# Then verify spins are unpaused
cast call $LOTTERY_ADDRESS "spinsPaused()(bool)" --rpc-url sepolia
# Expected: false (after VRF fulfillment)
```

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

5. **Immutable Design**
   - No upgrade mechanisms
   - No admin functions for withdrawal
   - No pause functionality (except VRF-driven)

### Known Limitations

1. **Gelato VRF Dependency**
   - System requires Gelato VRF availability
   - If VRF service is down, new spins cannot complete
   - Mitigation: Gelato has high uptime SLA

2. **Delegation Requirement**
   - Users must delegate TICKO tokens to themselves to receive holder rewards
   - Non-delegated tokens do not count for epoch rewards
   - Mitigation: Clear documentation and UI prompts

3. **Integer Division Precision**
   - Reward calculations may have minor dust amounts (< 1 wei)
   - Acceptable loss for the system
   - Mitigation: Documented and acknowledged

4. **Win Probability**
   - Theoretical probability is 1 in 1 billion per spin
   - Actual probability varies based on X value properties
   - Mitigation: Gelato VRF ensures fair randomness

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

### Emergency Procedures

**If Critical Bug Discovered:**
1. Immediately alert users via all channels
2. Document the issue thoroughly
3. Prepare fix if possible
4. Coordinate with security team
5. Plan migration if necessary

**Contact Information:**
- Security Email: security@ticko.xyz
- Emergency Contact: [To be specified]

---

## Contract Specifications

### TickoToken.sol

**Type:** ERC20 with Votes and Permit extensions
**Size:** 75 lines of code

**Constructor Parameters:**
- `icoAddress` (address): Receives 1M TICKO
- `founderAddress` (address): Receives 500k TICKO
- `daoAddress` (address): Receives 500k TICKO

**Key Functions:**
- `delegate(address delegatee)`: Delegate voting power
- `getPastVotes(address account, uint256 blockNumber)`: Get historical votes
- `getPastTotalSupply(uint256 blockNumber)`: Get historical supply

**Immutable Properties:**
- Total supply: 2,000,000 TICKO
- Decimals: 18
- No minting capability
- No burning capability
- No admin controls

### TickoICO.sol

**Type:** Trustless ICO contract
**Size:** 208 lines of code

**Constructor Parameters:**
- `_tickoToken` (address): TICKO token address
- `_usdt` (address): USDT token address
- `_lottery` (address): Lottery contract address

**Key Functions:**
- `buyTicko(uint256 usdtAmount)`: Purchase TICKO with USDT
- `finalize()`: Manually finalize ICO (if sold out)
- `remainingTicko()`: View remaining TICKO
- `getICOStatus()`: View comprehensive ICO state

**Constants:**
- `TOTAL_ICO_ALLOCATION`: 1,000,000 TICKO
- `PRICE_PER_TICKO`: 2 USDT (2000000 with 6 decimals)

**Immutable Properties:**
- No admin withdrawal
- Automatic finalization on sellout
- All funds sent to lottery
- No refund mechanism

### TickoLottery.sol

**Type:** Lottery with Gelato VRF integration
**Size:** 424 lines of code

**Constructor Parameters:**
- `_usdt` (address): USDT token address
- `_tickoToken` (address): TICKO token address
- `operatorAddress` (address): Gelato VRF operator
- `_daoTreasury` (address): DAO treasury address

**Key Functions:**
- `seedPot(uint256 amount)`: Add USDT to jackpot
- `spin()`: Enter lottery (costs 2 USDT)
- `claimHolderReward(uint256 epochId, uint256 withdrawAmount, uint256 seedAmount)`: Claim epoch rewards
- `calculatePendingReward(uint256 epochId, address holder)`: View pending rewards
- `getLotteryState()`: View current lottery state

**Constants:**
- `SPIN_COST`: 2 USDT (2000000 with 6 decimals)
- `RANDOM_RANGE`: 1,000,000,000
- `WINNER_PERCENTAGE`: 80
- `HOLDER_PERCENTAGE`: 20

**Immutable Properties:**
- VRF operator cannot be changed
- No admin control over jackpot
- Automated epoch creation
- No manual winner selection

---

## Additional Resources

### Etherscan Contract Verification

After deployment, contracts will be available on Etherscan:

**Sepolia:**
- https://sepolia.etherscan.io/address/[CONTRACT_ADDRESS]

**Mainnet:**
- https://etherscan.io/address/[CONTRACT_ADDRESS]

### Gelato VRF Documentation

- Dashboard: https://app.gelato.network/vrf
- Docs: https://docs.gelato.network/web3-services/vrf
- Contract: https://github.com/gelatodigital/vrf-contracts

### Support

For technical questions or security concerns:
- Email: security@ticko.xyz
- Repository Issues: [GitHub Issues URL]

---

## License

MIT License - See LICENSE file for details

---

## Disclaimer

This software is provided "as is" without warranty of any kind, express or implied. The TICKO lottery system involves financial risk and blockchain uncertainty. Users acknowledge:

- Smart contract risks including bugs and exploits
- Blockchain network risks including congestion and forks
- Regulatory uncertainty in various jurisdictions
- Potential loss of all funds contributed
- No guarantee of VRF service availability
- No guarantee of profit or winnings

**NOT AUDITED FOR PRODUCTION USE** - Do not deploy to mainnet without completing a professional security audit.

Users should:
- Conduct independent verification
- Consult legal and financial advisors
- Only use funds they can afford to lose
- Understand all contract mechanics before participating

---

**Document Version:** 1.0.0
**Last Updated:** 2024-01-01
**Solidity Version:** 0.8.24
**Network Compatibility:** Ethereum, Sepolia Testnet
