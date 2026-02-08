## Overview

HaulX is a decentralized truck rental platform built on the Stacks blockchain using Clarity smart contracts. The system enables automatic payment per mileage driven, providing a transparent and trustless rental experience for both truck owners and renters.

## Features

- **Truck Registration**: Owners can register their trucks with pricing per mile and deposit requirements
- **Rental Management**: Renters can browse available trucks and initiate rentals with deposit payment
- **Mileage Tracking**: Automatic tracking of mileage driven during rental period
- **Auto-Payment**: Payments calculated and processed based on actual miles driven
- **Deposit Handling**: Security deposits held in contract and refunded after rental completion
- **Rental History**: Complete audit trail of all rental transactions
- **Owner Controls**: Truck owners can update pricing, availability, and truck status

## Core Functionality

### For Truck Owners
1. Register trucks with details (model, year, capacity)
2. Set pricing per mile and security deposit amount
3. Update truck availability status
4. Receive automatic payments after rental completion
5. View rental history for their trucks

### For Renters
1. Browse available trucks
2. Start rental by paying security deposit
3. Report mileage at rental completion
4. Automatic payment calculation based on miles driven
5. Receive deposit refund (minus rental cost)

## Smart Contract Architecture

The HaulX contract manages:
- Truck registry with owner information
- Active rental tracking
- Payment processing and escrow
- Mileage calculation and verification
- Deposit management

## Technical Specifications

- **Language**: Clarity
- **Blockchain**: Stacks
- **Token**: STX (Stacks tokens)
- **Contract Type**: Single contract, no cross-contract calls

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Basic understanding of Clarity and Stacks blockchain

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd haulx

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Usage

1. **Register a Truck**
   - Owner calls `register-truck` with truck details and pricing
   - Truck is added to registry with unique ID

2. **Start a Rental**
   - Renter calls `start-rental` with truck ID
   - Security deposit is transferred to contract
   - Rental period begins with starting mileage recorded

3. **Complete Rental**
   - Renter calls `complete-rental` with ending mileage
   - Payment calculated: (miles driven × price per mile)
   - Payment sent to owner, remaining deposit refunded to renter

## Security Features

- Deposit escrow ensures payment guarantee
- Only authorized users can modify their trucks
- Validation checks prevent invalid mileage entries
- Atomic payment processing prevents partial failures

## License

MIT

## Support

For issues and questions, please open an issue on GitHub.
