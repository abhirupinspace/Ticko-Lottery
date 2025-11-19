# Deployment Guide for TICKO Lottery System

## Prerequisites

1. **Environment Setup**

   Create a `.env` file in the project root:

   ```bash
   # RPC Endpoints
   SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_ALCHEMY_KEY

   # API Keys
   ETHERSCAN_API_KEY=YOUR_ETHERSCAN_API_KEY

   # Deployment Addresses
   PRIVATE_KEY=0x...  # Deployer private key
   FOUNDER_ADDRESS=0x...  # Founder wallet address
   DAO_ADDRESS=0x...  # DAO treasury address
   ```

2. **Get Sepolia ETH**

   Get testnet ETH from:
   - https://sepoliafaucet.com/
   - https://faucet.quicknode.com/ethereum/sepolia

3. **Get Sepolia USDT**

   Sepolia USDT: `0xaA8E23Fb1079EA71e0a56F48a2aA51851D8433D0`
   - Request from faucet or use existing balance

## Deployment Steps

### 1. Dry Run (Simulation)

Test the deployment locally first:

```bash
forge script script/Deploy.s.sol --rpc-url sepolia
```

### 2. Deploy to Sepolia

```bash
forge script script/Deploy.s.sol \
  --rpc-url sepolia \
  --broadcast \
  --verify \
  -vvvv
```

### 3. Verify Contracts (if auto-verification fails)

The script will output verification commands. Run them manually if needed:

```bash
# Example (use actual addresses from deployment)
forge verify-contract <TOKEN_ADDRESS> src/TickoToken.sol:TickoToken \
  --chain sepolia \
  --constructor-args $(cast abi-encode "constructor(address,address,address)" <ICO> <FOUNDER> <DAO>)
```

## Post-Deployment Checklist

### 1. Verify Contract State

```bash
# Check TICKO token
cast call <TICKO_ADDRESS> "totalSupply()(uint256)" --rpc-url sepolia
cast call <TICKO_ADDRESS> "balanceOf(address)(uint256)" <ICO_ADDRESS> --rpc-url sepolia

# Check ICO
cast call <ICO_ADDRESS> "remainingTicko()(uint256)" --rpc-url sepolia

# Check Lottery
cast call <LOTTERY_ADDRESS> "spinsPaused()(bool)" --rpc-url sepolia
cast call <LOTTERY_ADDRESS> "jackpotBalance()(uint256)" --rpc-url sepolia
```

### 2. Test ICO Purchase

```bash
# Approve USDT spending
cast send <USDT_ADDRESS> "approve(address,uint256)" <ICO_ADDRESS> 1000000000 \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY

# Buy TICKO (1000 USDT = 500 TICKO)
cast send <ICO_ADDRESS> "buyTicko(uint256)" 1000000000 \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY
```

### 3. Seed Jackpot (after ICO or manually)

```bash
# DAO seeds jackpot
cast send <USDT_ADDRESS> "approve(address,uint256)" <LOTTERY_ADDRESS> 10000000000 \
  --rpc-url sepolia \
  --private-key $DAO_PRIVATE_KEY

cast send <LOTTERY_ADDRESS> "seedPot(uint256)" 10000000000 \
  --rpc-url sepolia \
  --private-key $DAO_PRIVATE_KEY
```

## Important Notes

### Gelato VRF Configuration

**IMPORTANT:** Before deployment, you must:

1. **Register with Gelato VRF** on Sepolia
2. **Get the VRF Operator address** for Sepolia
3. **Update** `GELATO_VRF_OPERATOR_SEPOLIA` in `Deploy.s.sol`

Visit: https://app.gelato.network/vrf

### Contract Addresses

#### Sepolia Testnet
- **USDT**: `0xaA8E23Fb1079EA71e0a56F48a2aA51851D8433D0`
- **Gelato VRF Operator**: Update after registration
- **Gelato Relay**: `0xd8253782c45a12053594b9deB72d8e8aB2Fca54c` (if using)

## Testing the Lottery

### 1. Play a Spin

```bash
# Approve USDT for lottery
cast send <USDT_ADDRESS> "approve(address,uint256)" <LOTTERY_ADDRESS> 2000000 \
  --rpc-url sepolia \
  --private-key $PLAYER_PRIVATE_KEY

# Spin (costs 2 USDT)
cast send <LOTTERY_ADDRESS> "spin()" \
  --rpc-url sepolia \
  --private-key $PLAYER_PRIVATE_KEY
```

### 2. Fulfill VRF (via Gelato)

Gelato will automatically fulfill the VRF request. Monitor on:
- https://app.gelato.network/

### 3. Check Results

```bash
# Check if you won
cast logs --address <LOTTERY_ADDRESS> \
  --from-block <START_BLOCK> \
  --to-block latest \
  --rpc-url sepolia

# Check jackpot
cast call <LOTTERY_ADDRESS> "jackpotBalance()(uint256)" --rpc-url sepolia
```

## Troubleshooting

### Issue: "Spins paused"
- **Cause**: Jackpot needs to be seeded
- **Solution**: Call `seedPot()` with USDT

### Issue: "Insufficient USDT balance"
- **Cause**: Not enough USDT in wallet
- **Solution**: Get Sepolia USDT from faucet

### Issue: VRF not fulfilling
- **Cause**: Gelato VRF operator not configured
- **Solution**: Register contract with Gelato VRF dashboard

## Useful Commands

```bash
# Check gas prices
cast gas-price --rpc-url sepolia

# Get transaction receipt
cast receipt <TX_HASH> --rpc-url sepolia

# Get block number
cast block-number --rpc-url sepolia

# Get contract code (verify deployment)
cast code <CONTRACT_ADDRESS> --rpc-url sepolia
```

## Security Notes

- **Private Keys**: Never commit `.env` file or expose private keys
- **Testnet Only**: These scripts are for Sepolia testnet
- **Audit**: Get contracts audited before mainnet deployment
- **Gas Limits**: Monitor gas usage on testnet first
