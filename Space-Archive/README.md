# StarCache - Decentralized Space Mission Data Archive

A blockchain-based system for managing space exploration data and mission logs built on the Stacks blockchain using Clarity smart contracts.

## Overview

StarCache provides a decentralized, immutable archive system for space mission data with role-based access control, clearance levels, and mission management capabilities. The contract enables commanders to create mission archives, grant crew members access with different clearance levels, and manage mission data securely on-chain.

## Features

- Create and manage mission archives
- Role-based access control with three clearance levels
- Secure data transmission and storage with hash verification
- Telemetry data management
- Archive online/offline status control
- Command transfer capabilities
- Emergency system shutdown functionality
- Crew clearance management

## Architecture

### Data Structures

**mission-archives**
- Stores mission metadata including commander, name, launch time, status, and transmission count
- Key: archive-id (uint)

**mission-data**
- Stores individual data entries with hash, telemetry, timestamps, and security level
- Key: archive-id (uint) + data-id (string-ascii 32)

**crew-clearances**
- Maps crew members to their clearance levels for specific archives
- Key: archive-id (uint) + astronaut (principal)

**astronaut-archives**
- Tracks which archives an astronaut has access to
- Key: astronaut (principal)

### Clearance Levels

1. **CLEARANCE_MONITOR (Level 1)**: Read-only access to mission data
2. **CLEARANCE_OPERATE (Level 2)**: Can transmit and update mission data
3. **CLEARANCE_COMMAND (Level 3)**: Full control including data purging and archive management

## Public Functions

### Mission Management

#### initiate-mission
Creates a new mission archive.

```clarity
(initiate-mission (mission-name (string-ascii 64)))
```

**Parameters:**
- mission-name: Name of the mission (1-64 characters)

**Returns:** archive-id (uint)

**Access:** Any user when system is not shutdown

---

#### toggle-archive-status
Sets an archive online or offline.

```clarity
(toggle-archive-status (archive-id uint) (offline bool))
```

**Parameters:**
- archive-id: ID of the archive
- offline: true to take offline, false to bring online

**Returns:** (ok true) on success

**Access:** Requires CLEARANCE_COMMAND

---

#### reassign-command
Transfers command of an archive to a new commander.

```clarity
(reassign-command (archive-id uint) (new-commander principal))
```

**Parameters:**
- archive-id: ID of the archive
- new-commander: Principal address of new commander

**Returns:** (ok true) on success

**Access:** Current mission commander only

### Data Operations

#### transmit-data
Logs new mission data to an archive.

```clarity
(transmit-data 
    (archive-id uint) 
    (data-id (string-ascii 32)) 
    (data-hash (buff 32))
    (telemetry (string-ascii 256))
    (security-level uint))
```

**Parameters:**
- archive-id: Target archive ID
- data-id: Unique identifier for the data entry (1-32 characters)
- data-hash: Hash of the data (32 bytes)
- telemetry: Telemetry information (1-256 characters)
- security-level: Security level (0-3)

**Returns:** (ok true) on success

**Access:** Requires CLEARANCE_OPERATE, archive must be online

---

#### access-data
Retrieves mission data from an archive.

```clarity
(access-data (archive-id uint) (data-id (string-ascii 32)))
```

**Parameters:**
- archive-id: Archive ID
- data-id: Data entry identifier

**Returns:** Data record with hash, telemetry, timestamps, and security level

**Access:** Requires CLEARANCE_MONITOR, archive must be online

---

#### update-telemetry
Updates telemetry information for existing data.

```clarity
(update-telemetry 
    (archive-id uint) 
    (data-id (string-ascii 32))
    (new-telemetry (string-ascii 256)))
```

**Parameters:**
- archive-id: Archive ID
- data-id: Data entry identifier
- new-telemetry: New telemetry information (1-256 characters)

**Returns:** (ok true) on success

**Access:** Requires CLEARANCE_OPERATE, archive must be online

---

#### purge-data
Permanently removes data from an archive.

```clarity
(purge-data (archive-id uint) (data-id (string-ascii 32)))
```

**Parameters:**
- archive-id: Archive ID
- data-id: Data entry identifier to purge

**Returns:** (ok true) on success

**Access:** Requires CLEARANCE_COMMAND, archive must be online

### Clearance Management

#### issue-clearance
Grants clearance to a crew member for an archive.

```clarity
(issue-clearance 
    (archive-id uint) 
    (astronaut principal) 
    (clearance-rank uint))
```

**Parameters:**
- archive-id: Archive ID
- astronaut: Principal address of crew member
- clearance-rank: Clearance level to grant (1-3)

**Returns:** (ok true) on success

**Access:** Mission commander only

---

#### revoke-clearance
Removes a crew member's clearance from an archive.

```clarity
(revoke-clearance (archive-id uint) (astronaut principal))
```

**Parameters:**
- archive-id: Archive ID
- astronaut: Principal address of crew member

**Returns:** (ok true) on success

**Access:** Mission commander only

### System Control

#### emergency-shutdown
Activates or deactivates system-wide emergency shutdown.

```clarity
(emergency-shutdown (shutdown bool))
```

**Parameters:**
- shutdown: true to shutdown, false to restore

**Returns:** (ok true) on success

**Access:** Mission control (contract deployer) only

## Read-Only Functions

### get-archive-info
Returns information about a mission archive.

```clarity
(get-archive-info (archive-id uint))
```

---

### get-crew-clearance
Returns clearance information for a crew member on an archive.

```clarity
(get-crew-clearance (archive-id uint) (astronaut principal))
```

---

### get-astronaut-archives
Returns list of archives an astronaut has access to.

```clarity
(get-astronaut-archives (astronaut principal))
```

---

### data-exists
Checks if a data entry exists in an archive.

```clarity
(data-exists (archive-id uint) (data-id (string-ascii 32)))
```

---

### get-next-archive-id
Returns the next archive ID that will be assigned.

```clarity
(get-next-archive-id)
```

---

### is-system-shutdown
Returns current system shutdown status.

```clarity
(is-system-shutdown)
```

## Error Codes

- **ERR_ACCESS_RESTRICTED (u100)**: Operation not permitted due to access restrictions or system shutdown
- **ERR_DATA_NOT_FOUND (u101)**: Requested data entry does not exist
- **ERR_DATA_ALREADY_LOGGED (u102)**: Data entry with this ID already exists
- **ERR_PARAMETERS_INVALID (u103)**: Invalid parameters provided
- **ERR_ARCHIVE_NOT_FOUND (u104)**: Archive does not exist
- **ERR_CLEARANCE_INSUFFICIENT (u105)**: User lacks required clearance level
- **ERR_ARCHIVE_OFFLINE (u106)**: Archive is offline and unavailable
- **ERR_VERIFICATION_FAILURE (u107)**: Data verification failed

## Usage Examples

### Creating a Mission Archive

```clarity
(contract-call? .starcache initiate-mission "Apollo-51")
;; Returns: (ok u1)
```

### Granting Clearance

```clarity
(contract-call? .starcache issue-clearance u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u2)
;; Returns: (ok true)
```

### Transmitting Data

```clarity
(contract-call? .starcache transmit-data 
    u1 
    "TELEMETRY-001" 
    0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef
    "Temperature: 273K, Pressure: 101kPa, Velocity: 7800m/s"
    u1)
;; Returns: (ok true)
```

### Accessing Data

```clarity
(contract-call? .starcache access-data u1 "TELEMETRY-001")
;; Returns: (ok {data-hash: 0x..., telemetry: "...", transmitted-at: u100, last-accessed: u150, security-level: u1})
```

## Security Considerations

1. Mission commanders have full control over their archives
2. Clearance levels are hierarchical - higher levels include all lower level permissions
3. Archive offline status prevents all data operations except status changes by commanders
4. System shutdown disables all operations except emergency-shutdown by mission control
5. Data IDs must be unique within each archive
6. Input validation prevents empty or malformed data
7. Commanders cannot grant themselves clearances or revoke their own access

## Deployment

Deploy the contract to the Stacks blockchain using Clarinet or other Clarity development tools.

```bash
clarinet contract deploy starcache
```