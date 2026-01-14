# FedVote

A blockchain voting protocol for federal elections and congressional races built on the Stacks blockchain using Clarity smart contracts.

## Overview

FedVote is a decentralized voting system designed for federal elections, featuring cryptographic ballot commitments, recursive proof validation, and distributed tabulation. The protocol implements a commit-reveal voting scheme to ensure vote privacy during the election period while maintaining full transparency and auditability after results are finalized.

## Features

### Election Types Support
- Presidential elections
- Senate races
- House of Representatives races

### Cryptographic Commit-Reveal Voting
- Voters submit a hash (commitment) of their vote during the commitment phase
- Votes remain private until the reveal phase begins
- Cryptographic verification ensures votes cannot be changed after commitment

### Recursive Proof Validation
- Each revealed vote is chained to previous votes using cryptographic hashes
- Creates an immutable, verifiable chain of all votes cast
- Enables integrity verification of the entire voting record

### Phased Election Management
- **Registration Phase**: Voter registration and candidate enrollment
- **Commitment Phase**: Voters submit encrypted ballot commitments
- **Reveal Phase**: Voters reveal their votes with cryptographic proofs
- **Tabulation Phase**: Vote counting and result certification
- **Finalized Phase**: Election results are certified and immutable

### District-Based Organization
- Support for up to 535 districts (435 House + 100 Senate)
- Per-district voter registration tracking
- District-level result certification

## Technical Specifications

| Specification | Value |
|---------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Clarity Version | 3 |
| Max Candidates per Election | 20 |
| Max Districts | 535 |
| Hash Algorithm | SHA-256 |

### Data Structures

- **Elections**: Stores election metadata, phase information, and vote counts
- **Candidates**: Tracks candidate details and vote tallies per election
- **Registered Voters**: Maps voters to elections with district and eligibility data
- **Ballot Commitments**: Stores vote commitment hashes and reveal status
- **Eligibility Proofs**: Stores voter eligibility verification proofs
- **Proof Chain**: Maintains recursive proof validation chain
- **Tabulation Results**: Stores certified results per district

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/docs/stacks-cli) (optional, for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/FedVote.git
cd FedVote
```

2. Install Clarinet (if not already installed):
```bash
brew install clarinet
# or
cargo install clarinet
```

3. Run tests:
```bash
cd FedVote_contract
clarinet test
```

4. Launch local console:
```bash
clarinet console
```

## Usage Examples

### Creating an Election

```clarity
;; Create a Senate election for district 1
;; commitment-duration: 1000 blocks, reveal-duration: 500 blocks
(contract-call? .FedVote create-election u2 "2024 Senate Race - California" u1 u1000 u500)
```

### Setting Up a District

```clarity
;; Create a district (contract owner only)
(contract-call? .FedVote set-district u1 "California District 1" "California" u2)
```

### Adding Candidates

```clarity
;; Add candidates to an election (election admin only)
(contract-call? .FedVote add-candidate u1 "John Smith" "Democratic")
(contract-call? .FedVote add-candidate u1 "Jane Doe" "Republican")
```

### Voter Registration

```clarity
;; Register as a voter for an election
(contract-call? .FedVote register-voter u1 u1)
```

### Submitting a Vote (Commitment Phase)

```clarity
;; Generate commitment off-chain: SHA256(candidate-id || salt)
;; Then submit the commitment hash
(contract-call? .FedVote submit-commitment u1 0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef)
```

### Revealing a Vote

```clarity
;; Reveal your vote with the candidate ID and original salt
(contract-call? .FedVote reveal-ballot u1 u1 0xabcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890)
```

### Querying Election Data

```clarity
;; Get election details
(contract-call? .FedVote get-election u1)

;; Get candidate information
(contract-call? .FedVote get-candidate u1 u1)

;; Check if a voter has committed
(contract-call? .FedVote has-voter-committed u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Verify proof chain integrity
(contract-call? .FedVote verify-proof-chain-integrity u1 u0 u100)
```

## Contract Functions Documentation

### Administrative Functions

| Function | Description | Access |
|----------|-------------|--------|
| `create-election` | Creates a new election with specified type, name, district, and phase durations | Public |
| `add-candidate` | Adds a candidate to an election | Election Admin |
| `set-district` | Creates or updates a district configuration | Contract Owner |
| `start-commitment-phase` | Transitions election to commitment phase | Election Admin |
| `start-reveal-phase` | Transitions election to reveal phase | Election Admin |
| `start-tabulation-phase` | Transitions election to tabulation phase | Election Admin |
| `finalize-election` | Finalizes election and locks results | Election Admin |
| `certify-district-results` | Certifies results for a specific district | Election Admin |

### Voter Functions

| Function | Description | Access |
|----------|-------------|--------|
| `register-voter` | Registers voter for an election in a specific district | Public |
| `submit-eligibility-proof` | Submits cryptographic eligibility proof | Registered Voter |
| `submit-commitment` | Submits encrypted ballot commitment | Registered Voter |
| `reveal-ballot` | Reveals vote and proves it matches commitment | Committed Voter |

### Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-election` | Returns election metadata |
| `get-candidate` | Returns candidate details |
| `get-candidate-count` | Returns number of candidates in an election |
| `get-voter-registration` | Returns voter registration status |
| `get-ballot-commitment` | Returns voter's ballot commitment |
| `get-eligibility-proof` | Returns voter's eligibility proof |
| `get-district` | Returns district configuration |
| `get-tabulation-results` | Returns certified results for a district |
| `get-proof-chain-entry` | Returns specific entry in proof chain |
| `get-proof-chain-length` | Returns length of proof chain |
| `get-election-phase` | Returns current phase of an election |
| `has-voter-committed` | Checks if voter has submitted commitment |
| `has-voter-revealed` | Checks if voter has revealed their vote |
| `verify-commitment-hash` | Verifies a commitment hash matches candidate and salt |
| `get-election-count` | Returns total number of elections created |
| `verify-proof-chain-integrity` | Verifies integrity of proof chain segment |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1000 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u1001 | ERR-ELECTION-NOT-FOUND | Election ID does not exist |
| u1002 | ERR-ELECTION-NOT-ACTIVE | Election is not in the required phase |
| u1003 | ERR-ALREADY-VOTED | Voter has already submitted a commitment |
| u1004 | ERR-INVALID-CANDIDATE | Candidate ID is invalid or inactive |
| u1005 | ERR-VOTER-NOT-REGISTERED | Voter is not registered for this election |
| u1006 | ERR-ELECTION-ENDED | Election has already ended |
| u1007 | ERR-ELECTION-NOT-ENDED | Election has not yet ended |
| u1008 | ERR-INVALID-COMMITMENT | Revealed vote does not match commitment |
| u1009 | ERR-COMMITMENT-ALREADY-REVEALED | Vote has already been revealed |
| u1010 | ERR-REVEAL-PERIOD-NOT-STARTED | Reveal phase has not begun |
| u1011 | ERR-REVEAL-PERIOD-ENDED | Reveal phase has ended |
| u1012 | ERR-INVALID-PROOF | Eligibility proof is invalid |
| u1013 | ERR-TABULATION-NOT-FINALIZED | Cannot certify before finalization |
| u1014 | ERR-ALREADY-TABULATED | Results already certified |
| u1015 | ERR-INVALID-ELECTION-PARAMS | Invalid election parameters |
| u1016 | ERR-DISTRICT-NOT-FOUND | District ID does not exist |
| u1017 | ERR-CANDIDATE-EXISTS | Candidate already registered |
| u1018 | ERR-MAX-CANDIDATES-REACHED | Maximum candidate limit exceeded |
| u1019 | ERR-COMMITMENT-NOT-FOUND | No commitment found for voter |

## Deployment Guide

### Local Development

1. Start a local Clarinet console:
```bash
cd FedVote_contract
clarinet console
```

2. Deploy and interact with the contract in the REPL.

### Testnet Deployment

1. Configure your Clarinet.toml with testnet settings.

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply deployment:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet first.

2. Generate mainnet deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully.

4. Apply deployment with appropriate STX for fees:
```bash
clarinet deployments apply --mainnet
```

## Security Considerations

### Vote Privacy
- The commit-reveal scheme ensures votes remain private until the reveal phase
- Commitment hashes use SHA-256, providing strong cryptographic security
- Salt values must be randomly generated and kept secret until reveal

### Access Control
- Election administration functions are restricted to the election admin
- District configuration is restricted to the contract owner
- Voter eligibility is verified before allowing commitments

### Immutability
- Once committed, votes cannot be changed
- The recursive proof chain creates a tamper-evident record
- Finalized elections cannot be modified

### Best Practices
- Generate cryptographically secure random salts (32 bytes minimum)
- Keep salt values secret until the reveal phase
- Verify commitment hashes off-chain before submission
- Monitor block heights to ensure timely reveal of votes
- Audit the proof chain to verify election integrity

### Known Limitations
- Voters who fail to reveal during the reveal phase forfeit their vote
- No mechanism for vote delegation or proxy voting
- District-level results must be manually certified by admin

## License

This project is open source. See LICENSE file for details.

## Contributing

Contributions are welcome. Please submit pull requests with appropriate tests and documentation.
