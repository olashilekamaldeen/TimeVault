# TimeVault - Conditional Disclosure Protocol

## Overview

TimeVault is a Clarity smart contract for the Stacks blockchain that implements a conditional disclosure mechanism. It allows users to create sealed vaults containing encrypted content that can only be revealed when specific safeguard conditions are breached and sufficient warnings have been collected.

## Core Concept

The contract operates on a "dead man's switch" principle where secrets remain protected until predetermined conditions fail. This can be used for:
- Whistleblower protection mechanisms
- Emergency information disclosure systems
- Conditional release of sensitive data
- Decentralized escrow for information

## Key Features

### 1. Vault Creation
Users can create sealed vaults containing:
- **Cipher Content**: Encrypted data (up to 500 characters)
- **Safeguard Conditions**: Up to 5 protection rules that define when the vault should be unsealed

### 2. Warning System
- Any user can submit warnings when they detect a safeguard condition has been breached
- Each warning requires evidence (up to 300 characters)
- Warnings are permanently recorded on-chain
- Each user can only submit one warning per vault (prevents spam)

### 3. Verification Layer
- Authorized verifiers can validate warnings for authenticity
- Only the protocol overseer can grant verifier authorization
- Verification adds an additional layer of trust to the warning system

### 4. Conditional Unsealing
A vault can be unsealed when:
- The warning count meets or exceeds the minimum threshold (default: 3)
- The vault originator provides the decrypted content
- OR the protocol overseer performs an emergency override

## Contract Structure

### Data Maps

**sealed-vaults**
- Stores all vault information including encrypted content, safeguard conditions, warning counts, and unsealing status

**safeguard-warnings**
- Records all warnings submitted for each vault with evidence and verification status

**authorized-verifiers**
- Maintains the list of principals authorized to verify warnings

### Key Functions

#### Public Functions

**create-vault**
```clarity
(create-vault (cipher-content (string-ascii 500)) (safeguard-conditions (list 5 (string-ascii 100))))
```
Creates a new sealed vault with encrypted content and protection rules.

**send-warning**
```clarity
(send-warning (vault-id uint) (breached-condition (string-ascii 100)) (evidence (string-ascii 300)))
```
Submits a warning about a breached safeguard condition with supporting evidence.

**verify-warning**
```clarity
(verify-warning (vault-id uint) (source principal))
```
Verifies a warning submission (authorized verifiers only).

**unseal-vault**
```clarity
(unseal-vault (vault-id uint) (decrypted-content (string-ascii 500)))
```
Unseals a vault by providing the decrypted content (requires minimum warnings met).

**overseer-unseal**
```clarity
(overseer-unseal (vault-id uint) (decrypted-content (string-ascii 500)))
```
Emergency override to unseal any vault (protocol overseer only).

**grant-verifier-authorization**
```clarity
(grant-verifier-authorization (verifier principal))
```
Grants authorization to a new verifier (protocol overseer only).

**update-warning-threshold**
```clarity
(update-warning-threshold (new-minimum uint))
```
Updates the minimum warning count required for unsealing (1-10 range).

#### Read-Only Functions

**get-vault-info**
- Returns vault details (hides revealed content if vault is still sealed)

**get-warning-details**
- Returns specific warning information for a vault and sender

**get-warning-threshold**
- Returns the current minimum warning requirement

**get-vault-count**
- Returns the total number of vaults created

**is-verifier-authorized**
- Checks if a principal has verifier authorization

## Usage Example

### Creating a Vault
```clarity
(contract-call? .timevault create-vault 
  "encrypted_data_here" 
  (list "Rule1: Must check in weekly" "Rule2: Must respond to emails"))
```

### Submitting a Warning
```clarity
(contract-call? .timevault send-warning 
  u1 
  "Rule1: Must check in weekly" 
  "No check-in detected for 30 days - last activity: 2024-01-15")
```

### Unsealing a Vault
```clarity
(contract-call? .timevault unseal-vault 
  u1 
  "decrypted_secret_information")
```

## Security Considerations

1. **Encryption**: Content should be encrypted off-chain before storage
2. **One Warning Per User**: Prevents warning spam from single actors
3. **Verification Layer**: Optional validation adds trust but isn't required for unsealing
4. **Originator Control**: Only the vault creator can unseal (unless overseer override)
5. **Immutable Warnings**: All warnings are permanent on-chain records

## Error Codes

- `u100` - Overseer-only function
- `u101` - Not authorized
- `u102` - Vault not found
- `u103` - Safeguards still active
- `u104` - Already unsealed
- `u105` - Insufficient warnings
- `u106` - Invalid parameter
- `u107` - Duplicate warning

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Max Cipher Content**: 500 ASCII characters
- **Max Safeguard Conditions**: 5 per vault
- **Max Evidence Length**: 300 ASCII characters
- **Max Warning Sources**: 10 per vault
- **Default Warning Threshold**: 3
