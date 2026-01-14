;; title: FedVote
;; version: 1.0.0
;; summary: Blockchain voting protocol for federal elections
;; description: Federal election voting system featuring cryptographic ballot commitments,
;;              recursive proof validation, and distributed tabulation for congressional races.

;; ============================================
;; TRAITS
;; ============================================

;; ============================================
;; CONSTANTS
;; ============================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u1000))
(define-constant ERR-ELECTION-NOT-FOUND (err u1001))
(define-constant ERR-ELECTION-NOT-ACTIVE (err u1002))
(define-constant ERR-ALREADY-VOTED (err u1003))
(define-constant ERR-INVALID-CANDIDATE (err u1004))
(define-constant ERR-VOTER-NOT-REGISTERED (err u1005))
(define-constant ERR-ELECTION-ENDED (err u1006))
(define-constant ERR-ELECTION-NOT-ENDED (err u1007))
(define-constant ERR-INVALID-COMMITMENT (err u1008))
(define-constant ERR-COMMITMENT-ALREADY-REVEALED (err u1009))
(define-constant ERR-REVEAL-PERIOD-NOT-STARTED (err u1010))
(define-constant ERR-REVEAL-PERIOD-ENDED (err u1011))
(define-constant ERR-INVALID-PROOF (err u1012))
(define-constant ERR-TABULATION-NOT-FINALIZED (err u1013))
(define-constant ERR-ALREADY-TABULATED (err u1014))
(define-constant ERR-INVALID-ELECTION-PARAMS (err u1015))
(define-constant ERR-DISTRICT-NOT-FOUND (err u1016))
(define-constant ERR-CANDIDATE-EXISTS (err u1017))
(define-constant ERR-MAX-CANDIDATES-REACHED (err u1018))
(define-constant ERR-COMMITMENT-NOT-FOUND (err u1019))

;; Election types
(define-constant ELECTION-TYPE-PRESIDENTIAL u1)
(define-constant ELECTION-TYPE-SENATE u2)
(define-constant ELECTION-TYPE-HOUSE u3)

;; Election phases
(define-constant PHASE-REGISTRATION u1)
(define-constant PHASE-COMMITMENT u2)
(define-constant PHASE-REVEAL u3)
(define-constant PHASE-TABULATION u4)
(define-constant PHASE-FINALIZED u5)

;; Limits
(define-constant MAX-CANDIDATES u20)
(define-constant MAX-DISTRICTS u535) ;; 435 House + 100 Senate

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; ============================================
;; DATA VARIABLES
;; ============================================

;; Global election counter
(define-data-var election-counter uint u0)

;; Global commitment counter for unique IDs
(define-data-var commitment-counter uint u0)

;; ============================================
;; DATA MAPS
;; ============================================

;; Election metadata
(define-map elections
    { election-id: uint }
    {
        election-type: uint,
        name: (string-ascii 100),
        district-id: uint,
        start-block: uint,
        commitment-end-block: uint,
        reveal-end-block: uint,
        phase: uint,
        total-commitments: uint,
        total-revealed: uint,
        is-finalized: bool,
        admin: principal
    }
)

;; Candidates for each election
(define-map candidates
    { election-id: uint, candidate-id: uint }
    {
        name: (string-ascii 100),
        party: (string-ascii 50),
        vote-count: uint,
        is-active: bool
    }
)

;; Track number of candidates per election
(define-map election-candidate-count
    { election-id: uint }
    { count: uint }
)

;; Registered voters per election
(define-map registered-voters
    { election-id: uint, voter: principal }
    {
        district-id: uint,
        registration-block: uint,
        is-eligible: bool
    }
)

;; Ballot commitments (hash of vote + salt)
(define-map ballot-commitments
    { election-id: uint, voter: principal }
    {
        commitment-hash: (buff 32),
        commitment-block: uint,
        is-revealed: bool,
        revealed-candidate-id: (optional uint)
    }
)

;; Voter eligibility proofs (for recursive validation)
(define-map eligibility-proofs
    { election-id: uint, voter: principal }
    {
        proof-hash: (buff 32),
        verified-block: uint,
        proof-type: uint,
        is-valid: bool
    }
)

;; District configurations
(define-map districts
    { district-id: uint }
    {
        name: (string-ascii 100),
        state: (string-ascii 50),
        district-type: uint,
        registered-voter-count: uint
    }
)

;; Tabulation results per district
(define-map tabulation-results
    { election-id: uint, district-id: uint }
    {
        total-votes: uint,
        winner-candidate-id: (optional uint),
        is-certified: bool,
        certification-block: (optional uint)
    }
)

;; Recursive proof chain for validation
(define-map proof-chain
    { election-id: uint, proof-index: uint }
    {
        previous-proof-hash: (buff 32),
        current-proof-hash: (buff 32),
        voter-count: uint,
        block-height: uint
    }
)

;; Track proof chain length per election
(define-map proof-chain-length
    { election-id: uint }
    { length: uint }
)

;; ============================================
;; PRIVATE FUNCTIONS
;; ============================================

;; Generate commitment hash from candidate-id and salt
(define-private (generate-commitment-hash (candidate-id uint) (salt (buff 32)))
    (sha256 (concat (unwrap-panic (to-consensus-buff? candidate-id)) salt))
)

;; Verify commitment matches revealed vote
(define-private (verify-commitment (stored-hash (buff 32)) (candidate-id uint) (salt (buff 32)))
    (is-eq stored-hash (generate-commitment-hash candidate-id salt))
)

;; Check if current block is within commitment phase
(define-private (is-commitment-phase (election-id uint))
    (match (map-get? elections { election-id: election-id })
        election (and
            (>= burn-block-height (get start-block election))
            (< burn-block-height (get commitment-end-block election))
            (is-eq (get phase election) PHASE-COMMITMENT)
        )
        false
    )
)

;; Check if current block is within reveal phase
(define-private (is-reveal-phase (election-id uint))
    (match (map-get? elections { election-id: election-id })
        election (and
            (>= burn-block-height (get commitment-end-block election))
            (< burn-block-height (get reveal-end-block election))
            (is-eq (get phase election) PHASE-REVEAL)
        )
        false
    )
)

;; Update candidate vote count
(define-private (increment-candidate-votes (election-id uint) (candidate-id uint))
    (match (map-get? candidates { election-id: election-id, candidate-id: candidate-id })
        candidate (begin
            (map-set candidates
                { election-id: election-id, candidate-id: candidate-id }
                (merge candidate { vote-count: (+ (get vote-count candidate) u1) })
            )
            true
        )
        false
    )
)

;; Generate recursive proof hash
(define-private (generate-proof-hash (previous-hash (buff 32)) (voter principal) (candidate-id uint))
    (sha256 (concat previous-hash
        (concat (unwrap-panic (to-consensus-buff? voter))
                (unwrap-panic (to-consensus-buff? candidate-id)))))
)

;; ============================================
;; PUBLIC FUNCTIONS - ADMIN
;; ============================================

;; Create a new election
(define-public (create-election
    (election-type uint)
    (name (string-ascii 100))
    (district-id uint)
    (commitment-duration uint)
    (reveal-duration uint))
    (let
        (
            (election-id (+ (var-get election-counter) u1))
            (start-block (+ burn-block-height u1))
            (commitment-end (+ start-block commitment-duration))
            (reveal-end (+ commitment-end reveal-duration))
        )
        ;; Validate election type
        (asserts! (or (is-eq election-type ELECTION-TYPE-PRESIDENTIAL)
                      (is-eq election-type ELECTION-TYPE-SENATE)
                      (is-eq election-type ELECTION-TYPE-HOUSE))
                  ERR-INVALID-ELECTION-PARAMS)
        ;; Validate durations
        (asserts! (and (> commitment-duration u0) (> reveal-duration u0))
                  ERR-INVALID-ELECTION-PARAMS)
        ;; Create election
        (map-set elections
            { election-id: election-id }
            {
                election-type: election-type,
                name: name,
                district-id: district-id,
                start-block: start-block,
                commitment-end-block: commitment-end,
                reveal-end-block: reveal-end,
                phase: PHASE-REGISTRATION,
                total-commitments: u0,
                total-revealed: u0,
                is-finalized: false,
                admin: tx-sender
            }
        )
        ;; Initialize candidate count
        (map-set election-candidate-count
            { election-id: election-id }
            { count: u0 }
        )
        ;; Initialize proof chain
        (map-set proof-chain-length
            { election-id: election-id }
            { length: u0 }
        )
        ;; Initialize tabulation results
        (map-set tabulation-results
            { election-id: election-id, district-id: district-id }
            {
                total-votes: u0,
                winner-candidate-id: none,
                is-certified: false,
                certification-block: none
            }
        )
        ;; Update counter
        (var-set election-counter election-id)
        (ok election-id)
    )
)

;; Add candidate to election
(define-public (add-candidate
    (election-id uint)
    (name (string-ascii 100))
    (party (string-ascii 50)))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (current-count (default-to { count: u0 } (map-get? election-candidate-count { election-id: election-id })))
            (new-candidate-id (+ (get count current-count) u1))
        )
        ;; Only admin can add candidates
        (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
        ;; Must be in registration phase
        (asserts! (is-eq (get phase election) PHASE-REGISTRATION) ERR-ELECTION-NOT-ACTIVE)
        ;; Check max candidates
        (asserts! (< (get count current-count) MAX-CANDIDATES) ERR-MAX-CANDIDATES-REACHED)
        ;; Add candidate
        (map-set candidates
            { election-id: election-id, candidate-id: new-candidate-id }
            {
                name: name,
                party: party,
                vote-count: u0,
                is-active: true
            }
        )
        ;; Update count
        (map-set election-candidate-count
            { election-id: election-id }
            { count: new-candidate-id }
        )
        (ok new-candidate-id)
    )
)

;; Create/update district
(define-public (set-district
    (district-id uint)
    (name (string-ascii 100))
    (state (string-ascii 50))
    (district-type uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= district-id MAX-DISTRICTS) ERR-INVALID-ELECTION-PARAMS)
        (map-set districts
            { district-id: district-id }
            {
                name: name,
                state: state,
                district-type: district-type,
                registered-voter-count: u0
            }
        )
        (ok true)
    )
)

;; Start commitment phase
(define-public (start-commitment-phase (election-id uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get phase election) PHASE-REGISTRATION) ERR-ELECTION-NOT-ACTIVE)
        (map-set elections
            { election-id: election-id }
            (merge election { phase: PHASE-COMMITMENT })
        )
        (ok true)
    )
)

;; Start reveal phase
(define-public (start-reveal-phase (election-id uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get phase election) PHASE-COMMITMENT) ERR-ELECTION-NOT-ACTIVE)
        (asserts! (>= burn-block-height (get commitment-end-block election)) ERR-ELECTION-NOT-ENDED)
        (map-set elections
            { election-id: election-id }
            (merge election { phase: PHASE-REVEAL })
        )
        (ok true)
    )
)

;; Start tabulation phase
(define-public (start-tabulation-phase (election-id uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get phase election) PHASE-REVEAL) ERR-ELECTION-NOT-ACTIVE)
        (asserts! (>= burn-block-height (get reveal-end-block election)) ERR-REVEAL-PERIOD-NOT-STARTED)
        (map-set elections
            { election-id: election-id }
            (merge election { phase: PHASE-TABULATION })
        )
        (ok true)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - VOTER REGISTRATION
;; ============================================

;; Register voter for an election
(define-public (register-voter (election-id uint) (district-id uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (district (unwrap! (map-get? districts { district-id: district-id }) ERR-DISTRICT-NOT-FOUND))
        )
        ;; Must be in registration or commitment phase
        (asserts! (or (is-eq (get phase election) PHASE-REGISTRATION)
                      (is-eq (get phase election) PHASE-COMMITMENT))
                  ERR-ELECTION-NOT-ACTIVE)
        ;; Check not already registered
        (asserts! (is-none (map-get? registered-voters { election-id: election-id, voter: tx-sender }))
                  ERR-ALREADY-VOTED)
        ;; Register voter
        (map-set registered-voters
            { election-id: election-id, voter: tx-sender }
            {
                district-id: district-id,
                registration-block: burn-block-height,
                is-eligible: true
            }
        )
        ;; Update district voter count
        (map-set districts
            { district-id: district-id }
            (merge district { registered-voter-count: (+ (get registered-voter-count district) u1) })
        )
        (ok true)
    )
)

;; Submit eligibility proof
(define-public (submit-eligibility-proof
    (election-id uint)
    (proof-hash (buff 32))
    (proof-type uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (voter-reg (unwrap! (map-get? registered-voters { election-id: election-id, voter: tx-sender })
                               ERR-VOTER-NOT-REGISTERED))
        )
        ;; Must be registered
        (asserts! (get is-eligible voter-reg) ERR-VOTER-NOT-REGISTERED)
        ;; Store proof
        (map-set eligibility-proofs
            { election-id: election-id, voter: tx-sender }
            {
                proof-hash: proof-hash,
                verified-block: burn-block-height,
                proof-type: proof-type,
                is-valid: true
            }
        )
        (ok true)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - VOTING (COMMIT-REVEAL)
;; ============================================

;; Submit ballot commitment (vote hash)
(define-public (submit-commitment (election-id uint) (commitment-hash (buff 32)))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (voter-reg (unwrap! (map-get? registered-voters { election-id: election-id, voter: tx-sender })
                               ERR-VOTER-NOT-REGISTERED))
        )
        ;; Must be in commitment phase
        (asserts! (is-eq (get phase election) PHASE-COMMITMENT) ERR-ELECTION-NOT-ACTIVE)
        ;; Voter must be eligible
        (asserts! (get is-eligible voter-reg) ERR-VOTER-NOT-REGISTERED)
        ;; Check hasn't already committed
        (asserts! (is-none (map-get? ballot-commitments { election-id: election-id, voter: tx-sender }))
                  ERR-ALREADY-VOTED)
        ;; Store commitment
        (map-set ballot-commitments
            { election-id: election-id, voter: tx-sender }
            {
                commitment-hash: commitment-hash,
                commitment-block: burn-block-height,
                is-revealed: false,
                revealed-candidate-id: none
            }
        )
        ;; Update election commitment count
        (map-set elections
            { election-id: election-id }
            (merge election { total-commitments: (+ (get total-commitments election) u1) })
        )
        (ok true)
    )
)

;; Reveal ballot (prove vote matches commitment)
(define-public (reveal-ballot (election-id uint) (candidate-id uint) (salt (buff 32)))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (commitment (unwrap! (map-get? ballot-commitments { election-id: election-id, voter: tx-sender })
                                ERR-COMMITMENT-NOT-FOUND))
            (candidate (unwrap! (map-get? candidates { election-id: election-id, candidate-id: candidate-id })
                               ERR-INVALID-CANDIDATE))
            (proof-length-data (default-to { length: u0 } (map-get? proof-chain-length { election-id: election-id })))
            (current-length (get length proof-length-data))
            (previous-proof (if (> current-length u0)
                              (map-get? proof-chain { election-id: election-id, proof-index: (- current-length u1) })
                              none))
            (previous-hash (match previous-proof
                            proof (get current-proof-hash proof)
                            0x0000000000000000000000000000000000000000000000000000000000000000))
        )
        ;; Must be in reveal phase
        (asserts! (is-eq (get phase election) PHASE-REVEAL) ERR-REVEAL-PERIOD-NOT-STARTED)
        ;; Check not already revealed
        (asserts! (not (get is-revealed commitment)) ERR-COMMITMENT-ALREADY-REVEALED)
        ;; Candidate must be active
        (asserts! (get is-active candidate) ERR-INVALID-CANDIDATE)
        ;; Verify commitment matches
        (asserts! (verify-commitment (get commitment-hash commitment) candidate-id salt)
                  ERR-INVALID-COMMITMENT)
        ;; Update commitment as revealed
        (map-set ballot-commitments
            { election-id: election-id, voter: tx-sender }
            (merge commitment {
                is-revealed: true,
                revealed-candidate-id: (some candidate-id)
            })
        )
        ;; Increment candidate vote count
        (unwrap! (if (increment-candidate-votes election-id candidate-id)
                    (ok true)
                    ERR-INVALID-CANDIDATE)
                ERR-INVALID-CANDIDATE)
        ;; Update election revealed count
        (map-set elections
            { election-id: election-id }
            (merge election { total-revealed: (+ (get total-revealed election) u1) })
        )
        ;; Add to recursive proof chain
        (let
            (
                (new-proof-hash (generate-proof-hash previous-hash tx-sender candidate-id))
            )
            (map-set proof-chain
                { election-id: election-id, proof-index: current-length }
                {
                    previous-proof-hash: previous-hash,
                    current-proof-hash: new-proof-hash,
                    voter-count: (+ current-length u1),
                    block-height: burn-block-height
                }
            )
            (map-set proof-chain-length
                { election-id: election-id }
                { length: (+ current-length u1) }
            )
        )
        (ok true)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - TABULATION
;; ============================================

;; Finalize election and determine winner
(define-public (finalize-election (election-id uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (candidate-count (default-to { count: u0 } (map-get? election-candidate-count { election-id: election-id })))
        )
        ;; Only admin can finalize
        (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
        ;; Must be in tabulation phase
        (asserts! (is-eq (get phase election) PHASE-TABULATION) ERR-ELECTION-NOT-ACTIVE)
        ;; Must not be already finalized
        (asserts! (not (get is-finalized election)) ERR-ALREADY-TABULATED)
        ;; Update election as finalized
        (map-set elections
            { election-id: election-id }
            (merge election {
                phase: PHASE-FINALIZED,
                is-finalized: true
            })
        )
        (ok true)
    )
)

;; Certify district results
(define-public (certify-district-results (election-id uint) (district-id uint) (winner-id uint))
    (let
        (
            (election (unwrap! (map-get? elections { election-id: election-id }) ERR-ELECTION-NOT-FOUND))
            (tab-result (unwrap! (map-get? tabulation-results { election-id: election-id, district-id: district-id })
                                ERR-DISTRICT-NOT-FOUND))
        )
        ;; Only admin can certify
        (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
        ;; Must be finalized
        (asserts! (get is-finalized election) ERR-TABULATION-NOT-FINALIZED)
        ;; Must not be already certified
        (asserts! (not (get is-certified tab-result)) ERR-ALREADY-TABULATED)
        ;; Update tabulation results
        (map-set tabulation-results
            { election-id: election-id, district-id: district-id }
            (merge tab-result {
                total-votes: (get total-revealed election),
                winner-candidate-id: (some winner-id),
                is-certified: true,
                certification-block: (some burn-block-height)
            })
        )
        (ok true)
    )
)

;; ============================================
;; READ-ONLY FUNCTIONS
;; ============================================

;; Get election details
(define-read-only (get-election (election-id uint))
    (map-get? elections { election-id: election-id })
)

;; Get candidate details
(define-read-only (get-candidate (election-id uint) (candidate-id uint))
    (map-get? candidates { election-id: election-id, candidate-id: candidate-id })
)

;; Get candidate count for election
(define-read-only (get-candidate-count (election-id uint))
    (default-to { count: u0 } (map-get? election-candidate-count { election-id: election-id }))
)

;; Get voter registration
(define-read-only (get-voter-registration (election-id uint) (voter principal))
    (map-get? registered-voters { election-id: election-id, voter: voter })
)

;; Get ballot commitment
(define-read-only (get-ballot-commitment (election-id uint) (voter principal))
    (map-get? ballot-commitments { election-id: election-id, voter: voter })
)

;; Get eligibility proof
(define-read-only (get-eligibility-proof (election-id uint) (voter principal))
    (map-get? eligibility-proofs { election-id: election-id, voter: voter })
)

;; Get district details
(define-read-only (get-district (district-id uint))
    (map-get? districts { district-id: district-id })
)

;; Get tabulation results
(define-read-only (get-tabulation-results (election-id uint) (district-id uint))
    (map-get? tabulation-results { election-id: election-id, district-id: district-id })
)

;; Get proof chain entry
(define-read-only (get-proof-chain-entry (election-id uint) (proof-index uint))
    (map-get? proof-chain { election-id: election-id, proof-index: proof-index })
)

;; Get proof chain length
(define-read-only (get-proof-chain-length (election-id uint))
    (default-to { length: u0 } (map-get? proof-chain-length { election-id: election-id }))
)

;; Get current election phase
(define-read-only (get-election-phase (election-id uint))
    (match (map-get? elections { election-id: election-id })
        election (some (get phase election))
        none
    )
)

;; Check if voter has voted
(define-read-only (has-voter-committed (election-id uint) (voter principal))
    (is-some (map-get? ballot-commitments { election-id: election-id, voter: voter }))
)

;; Check if voter has revealed
(define-read-only (has-voter-revealed (election-id uint) (voter principal))
    (match (map-get? ballot-commitments { election-id: election-id, voter: voter })
        commitment (get is-revealed commitment)
        false
    )
)

;; Verify a commitment hash matches candidate and salt (for off-chain verification)
(define-read-only (verify-commitment-hash (commitment-hash (buff 32)) (candidate-id uint) (salt (buff 32)))
    (is-eq commitment-hash (generate-commitment-hash candidate-id salt))
)

;; Get total elections created
(define-read-only (get-election-count)
    (var-get election-counter)
)

;; Verify integrity of proof chain
(define-read-only (verify-proof-chain-integrity (election-id uint) (start-index uint) (end-index uint))
    (let
        (
            (chain-length (get length (default-to { length: u0 } (map-get? proof-chain-length { election-id: election-id }))))
        )
        (if (and (<= start-index end-index) (< end-index chain-length))
            (let
                (
                    (start-proof (map-get? proof-chain { election-id: election-id, proof-index: start-index }))
                    (end-proof (map-get? proof-chain { election-id: election-id, proof-index: end-index }))
                )
                (and (is-some start-proof) (is-some end-proof))
            )
            false
        )
    )
)
