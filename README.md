# 🏪 Decentralized Oracle Marketplace for Commodity Prices

A robust decentralized oracle system built on Stacks blockchain that aggregates commodity price data from multiple reporters with built-in staking and slashing mechanisms to ensure data integrity.

## 🚀 Features

- **📊 Multi-Reporter System**: Multiple data providers submit price feeds
- **💰 Staking Mechanism**: Reporters stake STX tokens to participate
- **⚡ Slashing Protection**: Automatic penalties for outlier reports
- **🎯 Consensus Algorithm**: Median-based price aggregation
- **🔒 Robust Validation**: Comprehensive error handling and validation

## 📋 Contract Overview

The smart contract manages a decentralized marketplace where:
- Reporters register by staking minimum 1,000,000 microSTX
- Price reports are submitted for different commodities
- Consensus prices are calculated using median aggregation
- Outlier reporters face automatic slashing penalties
- Final prices are stored on-chain for consumption

## 🛠️ Usage

### Register as a Reporter

```clarity
(contract-call? .Decentralized-Oracle-Marketplace register-reporter)
```

Requires minimum stake of 1,000,000 microSTX in wallet.

### Submit Price Report

```clarity
(contract-call? .Decentralized-Oracle-Marketplace submit-price-report "GOLD" u185000)
```

Submit price data for a commodity (price in smallest units).

### Finalize Round

```clarity
(contract-call? .Decentralized-Oracle-Marketplace finalize-round "GOLD")
```

Calculates consensus price and triggers slashing for outliers.

### Query Current Price

```clarity
(contract-call? .Decentralized-Oracle-Marketplace get-commodity-price "GOLD")
```

Returns latest consensus price data for a commodity.

## 📊 Key Parameters

| Parameter | Value | Description |
|-----------|--------|-------------|
| MIN_STAKE | 1,000,000 | Minimum stake required (microSTX) |
| SLASHING_PENALTY | 500,000 | Penalty for bad reports (microSTX) |
| MIN_REPORTERS | 3 | Minimum reports needed for consensus |
| DEVIATION_THRESHOLD | 1000 | Max deviation (10% in basis points) |
| REPORT_WINDOW | 144 | Blocks between valid reports |

## 🔍 Read-Only Functions

- `get-reporter(principal)` - Get reporter details
- `get-commodity-price(commodity)` - Get latest price
- `get-current-round()` - Current reporting round
- `is-reporter-active(principal)` - Check reporter status

## ⚠️ Error Codes

- `u100` - Unauthorized operation
- `u101` - Already registered
- `u102` - Not registered
- `u103` - Insufficient stake
- `u104` - Invalid price data
- `u105` - Report too old
- `u106` - Already reported this round
- `u107` - No consensus reached

## 🏗️ Development

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testing

### Testing

```bash
clarinet console
```

### Deployment

```bash
clarinet deploy --testnet
```

## 📜 License

This project is open source and available under the MIT License.

## 🤝 Contributing

Contributions welcome! Please open an issue or submit a PR.

---

Built with ❤️ on Stacks blockchain
