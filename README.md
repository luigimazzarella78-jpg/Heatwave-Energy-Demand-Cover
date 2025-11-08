# Heatwave Energy Demand Cover

## Overview

Heatwave Energy Demand Cover is a parametric insurance protocol built on the Stacks blockchain that provides coverage for extreme heat events driving peak power costs or service interruptions. This smart contract system helps businesses and utilities manage financial risks associated with heat-driven energy demand spikes.

## Problem Statement

Extreme heat events increasingly stress electrical grids, leading to:
- Dramatic price spikes during peak demand periods
- Grid emergencies and potential service interruptions
- Unpredictable operational costs for energy-intensive businesses
- Financial strain on utilities managing capacity

Traditional insurance products struggle to respond quickly to these rapidly evolving climate risks. This protocol provides automated, transparent, and rapid parametric coverage based on objective environmental and grid stress metrics.

## Solution

The Heatwave Energy Demand Cover system uses three interconnected smart contracts to create a comprehensive parametric insurance solution:

### 1. Wetbulb Heatindex Oracle (`wetbulb-heatindex-oracle.clar`)

This contract manages environmental data feeds that trigger coverage conditions:
- **Wet Bulb Globe Temperature (WBGT)**: Combines temperature, humidity, wind, and solar radiation
- **Heat Index (HI)**: Measures apparent temperature based on heat and humidity
- **Data Sources**: Integrates reanalysis datasets and real-time station feeds
- **Threshold Management**: Defines critical heat levels that activate coverage

### 2. Grid Stress Attestation (`grid-stress-attestation.clar`)

This contract monitors and attests to grid stress conditions:
- **ISO/RTO Integration**: Tracks Independent System Operator and Regional Transmission Organization data
- **Scarcity Pricing**: Monitors when energy prices exceed normal ranges
- **Emergency Alerts**: Captures grid emergency declarations
- **Verification**: Provides cryptographic attestations of grid stress events

### 3. Peak Load Payouts (`peak-load-payouts.clar`)

This contract manages the actual insurance coverage and payouts:
- **Policy Management**: Registers coverage agreements with specific parameters
- **Coincident Peak Tracking**: Monitors when demand peaks align with heat events
- **Price Spike Detection**: Identifies when energy costs exceed policy thresholds
- **Automated Payouts**: Executes payments when trigger conditions are met

## How It Works

1. **Policy Creation**: Policyholders register coverage with defined thresholds, coverage amounts, and premiums
2. **Data Monitoring**: The oracle contract continuously receives environmental data
3. **Grid Attestation**: The attestation contract verifies grid stress conditions
4. **Trigger Evaluation**: The payout contract evaluates whether multiple conditions are met
5. **Automatic Settlement**: When thresholds are exceeded, payouts execute automatically

## Use Cases

### Commercial & Industrial
- Data centers managing cooling costs during heat waves
- Manufacturing facilities with energy-intensive operations
- Cold storage and refrigeration operators
- Large retail operations with climate control needs

### Utilities & Grid Operators
- Demand response program financing
- Capacity reserve management
- Peak shaving incentive programs

### Municipal & Government
- Public cooling center funding
- Emergency response budget protection
- Critical infrastructure risk management

## Technical Architecture

### Data Flow
```
Environmental Data → Wetbulb Oracle → Verification
         +
Grid Stress Data → Grid Attestation → Verification
         ↓
    Combined Assessment
         ↓
  Peak Load Payout Contract → Automated Payment
```

### Security Features
- Multi-source data validation
- Cryptographic attestations
- Time-locked settlements
- Admin controls with transparency

## Smart Contract Structure

Each contract is designed to be:
- **Autonomous**: Operates independently without cross-contract dependencies
- **Transparent**: All state changes are recorded on-chain
- **Verifiable**: Events and conditions can be audited by any party
- **Efficient**: Optimized for gas costs and processing speed

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts
- Stacks blockchain wallet

### Installation

```bash
# Clone the repository
git clone https://github.com/luigimazzarella78-jpg/Heatwave-Energy-Demand-Cover.git

# Navigate to project directory
cd Heatwave-Energy-Demand-Cover

# Run contract checks
clarinet check

# Run tests
npm test
```

### Development

```bash
# Create a new contract
clarinet contract new <contract-name>

# Check syntax
clarinet check

# Open Clarinet console for testing
clarinet console
```

## Contract Deployment

1. Test thoroughly in local environment
2. Deploy to testnet for integration testing
3. Audit contracts before mainnet deployment
4. Deploy to Stacks mainnet

## Configuration

Each contract includes configurable parameters:
- Heat thresholds (WBGT/HI values)
- Price spike thresholds (percentage or absolute)
- Coverage periods and durations
- Premium and payout amounts
- Admin addresses and permissions

## Roadmap

- [ ] Core contract development and testing
- [ ] Oracle integration with weather data providers
- [ ] Grid operator API integrations
- [ ] Web interface for policy management
- [ ] Mainnet deployment
- [ ] Multi-region expansion
- [ ] Additional parametric triggers (wildfire, wind, etc.)

## Contributing

Contributions are welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Make your changes with clear commits
4. Submit a pull request with detailed description

## License

This project is open source and available under the MIT License.

## Contact

For questions, partnership opportunities, or technical support:
- GitHub: [@luigimazzarella78-jpg](https://github.com/luigimazzarella78-jpg)
- Project Issues: [GitHub Issues](https://github.com/luigimazzarella78-jpg/Heatwave-Energy-Demand-Cover/issues)

## Disclaimer

This protocol provides parametric coverage based on objective data triggers. It is not traditional insurance and does not require proof of loss. Users should understand the terms and conditions of coverage before participating. Climate and energy data should be independently verified for accuracy.

---

**Built on Stacks • Powered by Clarity • Securing Energy Resilience**
