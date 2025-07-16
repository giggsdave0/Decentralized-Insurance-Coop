# 🛡️ Decentralized Insurance Coop

A blockchain-based mutual insurance cooperative built on Stacks blockchain using Clarity smart contracts

## 🌟 What is This?

The Decentralized Insurance Coop is a **mutualized insurance system** where members pool their resources together to provide coverage for each other. Unlike traditional insurance companies, there are no shareholders taking profits - all members share both the risks and benefits collectively.

## ✨ Key Features

- 🤝 **Mutual Ownership**: Every member is both insured and insurer
- 🗳️ **Democratic Claims Processing**: Members vote on claim approvals
- 💰 **Transparent Pool Management**: All funds and operations are on-chain
- ⚡ **Instant Payouts**: Approved claims are paid automatically
- 📊 **Weighted Voting**: Higher premiums = more voting power
- 🔒 **Trustless Operations**: No central authority needed

## 🎯 How Mutualization Works

### Traditional Insurance vs Mutual Insurance

| Traditional Insurance | Mutual Insurance (This Project) |
|----------------------|--------------------------------|
| 💼 Shareholders profit | 🤝 Members own everything |
| 📋 Company decides claims | 🗳️ Members vote on claims |
| 🏢 Corporate control | 👥 Democratic governance |
| 💸 Profits extracted | 💰 Surplus stays in pool |

### The Process

1. **🚪 Join the Coop**: Pay your premium to become a member
2. **🆘 File Claims**: Submit claims when you need coverage
3. **🗳️ Vote on Claims**: Help decide which claims should be paid
4. **💵 Get Payouts**: Receive funds automatically when claims are approved
5. **🔄 Continuous Coverage**: Pool grows stronger with more members

## 🛠️ Usage Guide

### For Members

#### Joining the Cooperative
```clarity
;; Join with minimum premium of 1 STX (1,000,000 microSTX)
(contract-call? .decentralized-insurance-coop join-coop u1000000)
```

#### Filing a Claim
```clarity
;; File a claim for 0.5 STX with description
(contract-call? .decentralized-insurance-coop file-claim u500000 "Car accident damage")
```

#### Voting on Claims
```clarity
;; Vote YES (true) or NO (false) on claim #1
(contract-call? .decentralized-insurance-coop vote-on-claim u1 true)
```

#### Processing Claims
```clarity
;; Process claim after voting period ends
(contract-call? .decentralized-insurance-coop process-claim u1)
```

### For Developers

#### Key Read-Only Functions
```clarity
;; Check if someone is a member
(contract-call? .decentralized-insurance-coop check-member-status 'SP1234...)

;; Get member information
(contract-call? .decentralized-insurance-coop get-member-info 'SP1234...)

;; Get claim details
(contract-call? .decentralized-insurance-coop get-claim-info u1)

;; Check pool statistics
(contract-call? .decentralized-insurance-coop get-pool-info)

;; Get voting weight for a member
(contract-call? .decentralized-insurance-coop get-voting-weight 'SP1234...)
```

## 📋 Contract Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| **Minimum Premium** | 1 STX | Lowest amount to join |
| **Voting Period** | 144 blocks | ~24 hours for voting |
| **Quorum** | 60% | Minimum member participation |
| **Approval Threshold** | 70% | Votes needed to approve |

## 🔄 Claim Lifecycle

```mermaid
graph LR
    A[📝 Claim Filed] --> B[🗳️ Voting Period]
    B --> C{Quorum Met?}
    C -->|No| D[❌ Expired]
    C -->|Yes| E{70% Approval?}
    E -->|No| F[🚫 Rejected]
    E -->|Yes| G[✅ Approved & Paid]
```

## 🎲 Voting Weight System

Your voting power is proportional to your premium contribution:

- **Premium of 1 STX** = 1 vote
- **Premium of 2 STX** = 2 votes  
- **Premium of 5 STX** = 5 votes

This ensures that members with more skin in the game have proportionally more influence while still maintaining democratic principles.

## 🔧 Development Setup

### Prerequisites
- Clarinet CLI installed
- Node.js for testing

### Local Development
```bash
# Clone the repository
git clone <repository-url>
cd decentralized-insurance-coop

# Check contract syntax
clarinet check

# Run tests
clarinet test

# Start local development environment
clarinet integrate
```

### Testing the Contract
```bash
# Unit tests
npm test

# Integration tests  
clarinet integrate
```

## 🚀 Deployment

Deploy to Stacks testnet:
```bash
clarinet deployments apply -p testnet
```

Deploy to mainnet:
```bash
clarinet deployments apply -p mainnet
```

## 🔐 Security Considerations

- ✅ **No Admin Keys**: Contract is fully decentralized
- ✅ **Overflow Protection**: All arithmetic operations are safe
- ✅ **Reentrancy Safe**: State updates before external calls
- ✅ **Access Control**: Only members can participate in governance
- ✅ **Time Locks**: Voting periods prevent rushed decisions

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## 📄 License

MIT License - feel free to use this as a foundation for your own mutual insurance projects!

## 🙋‍♀️ Support

- Create an issue for bugs or feature requests
- Join our community discussions
- Check the wiki for additional documentation

---

*Built with ❤️ for the decentralized future of insurance*
