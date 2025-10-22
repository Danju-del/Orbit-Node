;; StarCache - Decentralized Space Mission Data Archive
;; A blockchain-based system for managing space exploration data and mission logs

;; Constants
(define-constant MISSION_CONTROL tx-sender)
(define-constant ERR_ACCESS_RESTRICTED (err u100))
(define-constant ERR_DATA_NOT_FOUND (err u101))
(define-constant ERR_DATA_ALREADY_LOGGED (err u102))
(define-constant ERR_PARAMETERS_INVALID (err u103))
(define-constant ERR_ARCHIVE_NOT_FOUND (err u104))
(define-constant ERR_CLEARANCE_INSUFFICIENT (err u105))
(define-constant ERR_ARCHIVE_OFFLINE (err u106))
(define-constant ERR_VERIFICATION_FAILURE (err u107))

;; Data structures
(define-map mission-archives 
    { archive-id: uint } 
    { 
        commander: principal,
        mission-name: (string-ascii 64),
        launched-at: uint,
        is-offline: bool,
        transmission-count: uint
    }
)

(define-map mission-data
    { archive-id: uint, data-id: (string-ascii 32) }
    {
        data-hash: (buff 32),
        telemetry: (string-ascii 256),
        transmitted-at: uint,
        last-accessed: uint,
        security-level: uint
    }
)

(define-map crew-clearances
    { archive-id: uint, astronaut: principal }
    { 
        clearance-rank: uint,
        issued-at: uint,
        issued-by: principal
    }
)

(define-map astronaut-archives
    { astronaut: principal }
    { archive-ids: (list 100 uint) }
)

;; Data variables
(define-data-var next-archive-id uint u1)
(define-data-var system-shutdown bool false)

;; Clearance ranks
(define-constant CLEARANCE_MONITOR u1)
(define-constant CLEARANCE_OPERATE u2)
(define-constant CLEARANCE_COMMAND u3)

;; Private functions
(define-private (is-mission-control)
    (is-eq tx-sender MISSION_CONTROL)
)

(define-private (is-mission-commander (archive-id uint))
    (match (map-get? mission-archives { archive-id: archive-id })
        archive-record (is-eq tx-sender (get commander archive-record))
        false
    )
)

(define-private (has-clearance-rank (archive-id uint) (astronaut principal) (required-rank uint))
    (or 
        (is-mission-commander archive-id)
        (match (map-get? crew-clearances { archive-id: archive-id, astronaut: astronaut })
            clearance-record (>= (get clearance-rank clearance-record) required-rank)
            false
        )
    )
)

(define-private (is-archive-offline (archive-id uint))
    (match (map-get? mission-archives { archive-id: archive-id })
        archive-record (get is-offline archive-record)
        true
    )
)

(define-private (increment-transmission-count (archive-id uint))
    (match (map-get? mission-archives { archive-id: archive-id })
        archive-record 
        (map-set mission-archives 
            { archive-id: archive-id }
            (merge archive-record { transmission-count: (+ (get transmission-count archive-record) u1) })
        )
        false
    )
)

(define-private (add-archive-to-astronaut (astronaut principal) (archive-id uint))
    (let ((current-archives (default-to { archive-ids: (list) } (map-get? astronaut-archives { astronaut: astronaut }))))
        (map-set astronaut-archives
            { astronaut: astronaut }
            { archive-ids: (unwrap-panic (as-max-len? (append (get archive-ids current-archives) archive-id) u100)) }
        )
    )
)

(define-private (validate-data-hash (data-hash (buff 32)))
    (> (len data-hash) u0)
)

(define-private (validate-telemetry (telemetry (string-ascii 256)))
    (> (len telemetry) u0)
)

(define-private (validate-data-id (data-id (string-ascii 32)))
    (> (len data-id) u0)
)

(define-private (validate-astronaut (astronaut principal))
    (not (is-eq astronaut tx-sender))
)

;; Public functions

;; Create a new mission archive
(define-public (initiate-mission (mission-name (string-ascii 64)))
    (let ((archive-id (var-get next-archive-id)))
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (> (len mission-name) u0) ERR_PARAMETERS_INVALID)
        
        (map-set mission-archives
            { archive-id: archive-id }
            {
                commander: tx-sender,
                mission-name: mission-name,
                launched-at: block-height,
                is-offline: false,
                transmission-count: u0
            }
        )
        
        (add-archive-to-astronaut tx-sender archive-id)
        (var-set next-archive-id (+ archive-id u1))
        
        (ok archive-id)
    )
)

;; Log mission data
(define-public (transmit-data 
    (archive-id uint) 
    (data-id (string-ascii 32)) 
    (data-hash (buff 32))
    (telemetry (string-ascii 256))
    (security-level uint)
)
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (has-clearance-rank archive-id tx-sender CLEARANCE_OPERATE) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (not (is-archive-offline archive-id)) ERR_ARCHIVE_OFFLINE)
        (asserts! (validate-data-id data-id) ERR_PARAMETERS_INVALID)
        (asserts! (validate-data-hash data-hash) ERR_PARAMETERS_INVALID)
        (asserts! (validate-telemetry telemetry) ERR_PARAMETERS_INVALID)
        (asserts! (<= security-level u3) ERR_PARAMETERS_INVALID)
        
        (asserts! (is-none (map-get? mission-data { archive-id: archive-id, data-id: data-id })) ERR_DATA_ALREADY_LOGGED)
        
        (map-set mission-data
            { archive-id: archive-id, data-id: data-id }
            {
                data-hash: data-hash,
                telemetry: telemetry,
                transmitted-at: block-height,
                last-accessed: block-height,
                security-level: security-level
            }
        )
        
        (increment-transmission-count archive-id)
        (ok true)
    )
)

;; Retrieve mission data
(define-public (access-data (archive-id uint) (data-id (string-ascii 32)))
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (has-clearance-rank archive-id tx-sender CLEARANCE_MONITOR) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (not (is-archive-offline archive-id)) ERR_ARCHIVE_OFFLINE)
        (asserts! (validate-data-id data-id) ERR_PARAMETERS_INVALID)
        
        (match (map-get? mission-data { archive-id: archive-id, data-id: data-id })
            data-record
            (begin
                (map-set mission-data
                    { archive-id: archive-id, data-id: data-id }
                    (merge data-record { last-accessed: block-height })
                )
                (increment-transmission-count archive-id)
                (ok data-record)
            )
            ERR_DATA_NOT_FOUND
        )
    )
)

;; Update telemetry information
(define-public (update-telemetry 
    (archive-id uint) 
    (data-id (string-ascii 32))
    (new-telemetry (string-ascii 256))
)
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (has-clearance-rank archive-id tx-sender CLEARANCE_OPERATE) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (not (is-archive-offline archive-id)) ERR_ARCHIVE_OFFLINE)
        (asserts! (validate-data-id data-id) ERR_PARAMETERS_INVALID)
        (asserts! (validate-telemetry new-telemetry) ERR_PARAMETERS_INVALID)
        
        (match (map-get? mission-data { archive-id: archive-id, data-id: data-id })
            data-record
            (begin
                (map-set mission-data
                    { archive-id: archive-id, data-id: data-id }
                    (merge data-record { 
                        telemetry: new-telemetry,
                        last-accessed: block-height 
                    })
                )
                (ok true)
            )
            ERR_DATA_NOT_FOUND
        )
    )
)

;; Purge mission data
(define-public (purge-data (archive-id uint) (data-id (string-ascii 32)))
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (has-clearance-rank archive-id tx-sender CLEARANCE_COMMAND) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (not (is-archive-offline archive-id)) ERR_ARCHIVE_OFFLINE)
        (asserts! (validate-data-id data-id) ERR_PARAMETERS_INVALID)
        
        (asserts! (is-some (map-get? mission-data { archive-id: archive-id, data-id: data-id })) ERR_DATA_NOT_FOUND)
        
        (map-delete mission-data { archive-id: archive-id, data-id: data-id })
        (ok true)
    )
)

;; Issue clearance to crew member
(define-public (issue-clearance 
    (archive-id uint) 
    (astronaut principal) 
    (clearance-rank uint)
)
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (is-mission-commander archive-id) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (<= clearance-rank CLEARANCE_COMMAND) ERR_PARAMETERS_INVALID)
        (asserts! (validate-astronaut astronaut) ERR_PARAMETERS_INVALID)
        
        (map-set crew-clearances
            { archive-id: archive-id, astronaut: astronaut }
            {
                clearance-rank: clearance-rank,
                issued-at: block-height,
                issued-by: tx-sender
            }
        )
        
        (add-archive-to-astronaut astronaut archive-id)
        (ok true)
    )
)

;; Revoke crew clearance
(define-public (revoke-clearance (archive-id uint) (astronaut principal))
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (is-mission-commander archive-id) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (validate-astronaut astronaut) ERR_PARAMETERS_INVALID)
        
        (map-delete crew-clearances { archive-id: archive-id, astronaut: astronaut })
        (ok true)
    )
)

;; Toggle archive online/offline status
(define-public (toggle-archive-status (archive-id uint) (offline bool))
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (has-clearance-rank archive-id tx-sender CLEARANCE_COMMAND) ERR_CLEARANCE_INSUFFICIENT)
        
        (match (map-get? mission-archives { archive-id: archive-id })
            archive-record
            (begin
                (map-set mission-archives
                    { archive-id: archive-id }
                    (merge archive-record { is-offline: offline })
                )
                (ok true)
            )
            ERR_ARCHIVE_NOT_FOUND
        )
    )
)

;; Transfer mission command
(define-public (reassign-command (archive-id uint) (new-commander principal))
    (begin
        (asserts! (not (var-get system-shutdown)) ERR_ACCESS_RESTRICTED)
        (asserts! (is-mission-commander archive-id) ERR_CLEARANCE_INSUFFICIENT)
        (asserts! (not (is-eq new-commander tx-sender)) ERR_PARAMETERS_INVALID)
        
        (match (map-get? mission-archives { archive-id: archive-id })
            archive-record
            (begin
                (map-set mission-archives
                    { archive-id: archive-id }
                    (merge archive-record { commander: new-commander })
                )
                (add-archive-to-astronaut new-commander archive-id)
                (ok true)
            )
            ERR_ARCHIVE_NOT_FOUND
        )
    )
)

;; Emergency system shutdown (mission control only)
(define-public (emergency-shutdown (shutdown bool))
    (begin
        (asserts! (is-mission-control) ERR_ACCESS_RESTRICTED)
        (var-set system-shutdown shutdown)
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-archive-info (archive-id uint))
    (map-get? mission-archives { archive-id: archive-id })
)

(define-read-only (get-crew-clearance (archive-id uint) (astronaut principal))
    (map-get? crew-clearances { archive-id: archive-id, astronaut: astronaut })
)

(define-read-only (get-astronaut-archives (astronaut principal))
    (map-get? astronaut-archives { astronaut: astronaut })
)

(define-read-only (data-exists (archive-id uint) (data-id (string-ascii 32)))
    (is-some (map-get? mission-data { archive-id: archive-id, data-id: data-id }))
)

(define-read-only (get-next-archive-id)
    (var-get next-archive-id)
)

(define-read-only (is-system-shutdown)
    (var-get system-shutdown)
)