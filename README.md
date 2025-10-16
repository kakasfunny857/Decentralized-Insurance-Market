# 🛡️ Decentralized Insurance Market

A blockchain-based insurance marketplace that demonstrates risk pooling concepts through smart contracts. Users can create policies, pool funds, file claims, and participate in decentralized claim validation.

## 🌟 Features

- **📋 Policy Creation**: Create custom insurance policies with coverage amounts and durations
- **💰 Risk Pooling**: Contribute to and benefit from a shared insurance fund
- **🔍 Claim Filing**: Submit claims with detailed descriptions
- **🗳️ Decentralized Voting**: Community-driven claim validation process
- **⚡ Automated Payouts**: Smart contract-based claim processing
- **📊 Transparency**: All transactions and votes are publicly verifiable
- **🧠 Dynamic Pricing**: AI-powered risk assessment and adaptive premium calculation
- **💎 Yield Staking**: Earn passive income on liquidity contributions with time-based rewards

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts

### Installation

1. Clone the repository
2. Navigate to the project directory
3. Run `clarinet check` to verify the contract

## 📖 Usage Guide

### 1. Creating a Policy 🏗️

```clarity
(contract-call? .decentralized-insurance-market create-policy u10000 u1440)
```

- `coverage-amount`: Maximum claim amount (in microSTX)
- `duration-blocks`: Policy duration in blocks
- Premium is dynamically calculated based on pool health and your risk profile

### 2. Contributing to Risk Pool 💵

```clarity
(contract-call? .decentralized-insurance-market contribute-to-pool u5000)
```

- Helps strengthen the insurance fund
- Gives voting rights in claim validation

### 2b. Staking Liquidity for Yield 💎

```clarity
(contract-call? .decentralized-insurance-market stake-liquidity u10000)
```

- Earn 8% annual yield (default) on staked amount
- APY increases when pool utilization is low
- Locked for minimum duration (1440 blocks)
- Voting rights included

### 3. Filing a Claim 📝

```clarity
(contract-call? .decentralized-insurance-market file-claim u1 u5000 "Car accident damage")
```

- Must be policy owner
- Claim amount cannot exceed policy coverage
- Includes description for validation

### 4. Voting on Claims 🗳️

```clarity
(contract-call? .decentralized-insurance-market vote-on-claim u1 true)
```

- Only contributors can vote
- `true` for approval, `false` for rejection
- Voting period: 1440 blocks (~10 days)

### 5. Processing Claims ⚖️

```clarity
(contract-call? .decentralized-insurance-market process-claim u1)
```

- Can only be processed after voting period
- Requires majority approval for payout
- Automatic fund distribution

### 6. Claiming Yield Rewards 💰

```clarity
(contract-call? .decentralized-insurance-market claim-yield)
```

- Claim accumulated yield without unstaking
- Resets yield calculation timer
- Funds paid from pool reserves

### 7. Unstaking Liquidity 📤

```clarity
(contract-call? .decentralized-insurance-market unstake-liquidity u5000)
```

- Withdraw staked funds plus pending yield
- Must meet minimum lock duration
- Partial or full unstaking supported

## 🔍 Read-Only Functions

### Check Policy Details
```clarity
(contract-call? .decentralized-insurance-market get-policy u1)
```

### View Claim Status
```clarity
(contract-call? .decentralized-insurance-market get-claim-status u1)
```

### Check Pool Funds
```clarity
(contract-call? .decentralized-insurance-market get-pool-funds)
```

### View User Contribution
```clarity
(contract-call? .decentralized-insurance-market get-user-contribution 'SP1234...)
```

### Get Pricing Information
```clarity
(contract-call? .decentralized-insurance-market get-pricing-info u10000 'SP1234...)
```

### Check User Risk Score
```clarity
(contract-call? .decentralized-insurance-market get-user-risk-score 'SP1234...)
```

### View Stake Information
```clarity
(contract-call? .decentralized-insurance-market get-stake-info 'SP1234...)
```

### Calculate Pending Yield
```clarity
(contract-call? .decentralized-insurance-market calculate-yield 'SP1234...)
```

### Check Current APY
```clarity
(contract-call? .decentralized-insurance-market calculate-apy 'SP1234...)
```

### Get Total Staked
```clarity
(contract-call? .decentralized-insurance-market get-total-staked)
```

## 💡 How Risk Pooling Works

1. **🏦 Fund Collection**: Users pay premiums that go into a shared pool
2. **🤝 Collective Risk**: Individual risks are spread across all participants
3. **📊 Democratic Validation**: Claims are validated by pool contributors
4. **💸 Shared Payouts**: Approved claims are paid from the collective fund
5. **💎 Yield Generation**: Stakers earn passive income while providing liquidity

## 🎯 Key Concepts Demonstrated

- **Risk Distribution**: Individual losses are absorbed by the group
- **Decentralized Governance**: Community decides on claim validity
- **Transparency**: All operations are on-chain and auditable
- **Automated Execution**: Smart contracts handle payouts automatically
- **Dynamic Risk Assessment**: Premiums adjust based on pool health and individual behavior
- **Behavioral Economics**: Users with better claim history receive lower premiums
- **Liquidity Mining**: Stake-to-earn mechanism incentivizes pool growth
- **Time-Value of Money**: Block-based yield calculation with compounding potential

## 🏗️ Contract Architecture

### Data Structures
- **Policies**: Coverage details, premiums, and expiration
- **Claims**: Claim details, voting results, and processing status
- **Votes**: Individual vote records for each claim
- **Contributions**: User pool contributions and voting rights
- **Liquidity Stakes**: Staking positions with yield tracking and lock periods

### Key Functions
- Policy management (create, cancel, extend)
- Claim lifecycle (file, vote, process)
- Pool operations (contribute, payout)
- Governance (voting, validation)
- Staking operations (stake, unstake, claim yield)
- Yield calculations (time-based rewards, dynamic APY)

## 📊 Example Workflow

1. **Alice** creates a policy with 10,000 μSTX coverage, pays 500 μSTX premium
2. **Bob** stakes 50,000 μSTX liquidity, earning 8% APY
3. **Charlie** contributes to the pool and creates his own policy
4. **Alice** files a claim for 5,000 μSTX with accident documentation
5. **Bob** and **Charlie** vote on Alice's claim based on evidence
6. If approved, 5,000 μSTX is automatically transferred to Alice
7. **Bob** claims his accumulated yield after 10 days (~400 μSTX)
8. Pool remains healthy with sustainable liquidity incentives

## 🔒 Security Features

- Owner-only policy operations
- Voting rights tied to pool contributions
- Time-locked claim processing
- Automated fund validation
- Transparent vote counting
- Minimum stake duration enforcement
- Balance checks before withdrawals

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests
5. Submit a pull request

## 📄 License

This project is for educational purposes and demonstrates decentralized insurance concepts.

---

*Built with ❤️ using Clarity smart contracts on Stacks blockchain*
