;; title: grid-stress-attestation
;; version: 1.0.0
;; summary: Grid stress attestation contract for ISO/RTO scarcity pricing and emergency alerts
;; description: Monitors and attests to grid stress conditions including scarcity pricing and emergency declarations

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-DATA (err u201))
(define-constant ERR-ATTESTATION-NOT-FOUND (err u202))
(define-constant ERR-ALREADY-ATTESTED (err u203))
(define-constant ERR-ISO-NOT-REGISTERED (err u204))
(define-constant ERR-ATTESTER-NOT-APPROVED (err u205))
(define-constant ERR-INVALID-PRICE (err u206))
(define-constant ERR-EXPIRED-ATTESTATION (err u207))

;; Price thresholds (in cents per kWh)
(define-constant SCARCITY-PRICE-THRESHOLD u10000) ;; $100/kWh
(define-constant HIGH-PRICE-THRESHOLD u5000)      ;; $50/kWh
(define-constant NORMAL-PRICE-THRESHOLD u1000)    ;; $10/kWh

;; Emergency alert levels
(define-constant ALERT-LEVEL-NORMAL u0)
(define-constant ALERT-LEVEL-ADVISORY u1)
(define-constant ALERT-LEVEL-WATCH u2)
(define-constant ALERT-LEVEL-WARNING u3)
(define-constant ALERT-LEVEL-EMERGENCY u4)

;; data vars
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var total-isos uint u0)
(define-data-var total-attestations uint u0)
(define-data-var attestation-active bool true)
(define-data-var attestation-counter uint u0)

;; data maps

;; ISO/RTO registry
(define-map grid-operators
  { iso-id: uint }
  {
    name: (string-ascii 50),
    region: (string-ascii 100),
    operator-type: (string-ascii 20),
    active: bool,
    registered-at: uint
  }
)

;; Grid stress attestations
(define-map stress-attestations
  { attestation-id: uint }
  {
    iso-id: uint,
    timestamp: uint,
    price-per-kwh: uint,
    alert-level: uint,
    capacity-reserve: uint,
    demand-mw: uint,
    attester: principal,
    verified: bool,
    attestation-hash: (buff 32)
  }
)

;; Emergency alert records
(define-map emergency-alerts
  { alert-id: uint }
  {
    iso-id: uint,
    alert-level: uint,
    alert-type: (string-ascii 30),
    issued-at: uint,
    expires-at: uint,
    description: (string-ascii 200),
    active: bool
  }
)

;; Scarcity pricing events
(define-map scarcity-events
  { event-id: uint }
  {
    iso-id: uint,
    start-time: uint,
    end-time: uint,
    peak-price: uint,
    duration-blocks: uint,
    severity: (string-ascii 20)
  }
)

;; Approved attesters
(define-map approved-attesters
  { attester: principal }
  { approved: bool, approved-at: uint, attestation-count: uint }
)

;; Attester reputation
(define-map attester-reputation
  { attester: principal }
  { total-attestations: uint, verified-attestations: uint, last-attestation: uint }
)

;; Event counters
(define-data-var alert-counter uint u0)
(define-data-var event-counter uint u0)

;; private functions

(define-private (is-admin (caller principal))
  (is-eq caller (var-get contract-admin))
)

(define-private (is-approved-attester (attester principal))
  (default-to false
    (get approved (map-get? approved-attesters { attester: attester }))
  )
)

(define-private (calculate-price-severity (price uint))
  (if (>= price SCARCITY-PRICE-THRESHOLD)
    "extreme"
    (if (>= price HIGH-PRICE-THRESHOLD)
      "high"
      (if (>= price NORMAL-PRICE-THRESHOLD)
        "elevated"
        "normal"
      )
    )
  )
)

(define-private (is-scarcity-condition (price uint) (alert-level uint))
  (or 
    (>= price SCARCITY-PRICE-THRESHOLD)
    (>= alert-level ALERT-LEVEL-WARNING)
  )
)

(define-private (update-attester-stats (attester principal))
  (let
    (
      (current-stats (default-to 
        { total-attestations: u0, verified-attestations: u0, last-attestation: u0 }
        (map-get? attester-reputation { attester: attester })
      ))
    )
    (map-set attester-reputation
      { attester: attester }
      {
        total-attestations: (+ (get total-attestations current-stats) u1),
        verified-attestations: (get verified-attestations current-stats),
        last-attestation: stacks-block-height
      }
    )
  )
)

;; public functions

;; Admin: Set new admin
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Admin: Register ISO/RTO
(define-public (register-iso (iso-id uint) (name (string-ascii 50)) 
                              (region (string-ascii 100)) (operator-type (string-ascii 20)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? grid-operators { iso-id: iso-id })) ERR-ALREADY-ATTESTED)
    (map-set grid-operators
      { iso-id: iso-id }
      {
        name: name,
        region: region,
        operator-type: operator-type,
        active: true,
        registered-at: stacks-block-height
      }
    )
    (var-set total-isos (+ (var-get total-isos) u1))
    (ok iso-id)
  )
)

;; Admin: Approve attester
(define-public (approve-attester (attester principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set approved-attesters
      { attester: attester }
      { approved: true, approved-at: stacks-block-height, attestation-count: u0 }
    )
    (ok true)
  )
)

;; Admin: Revoke attester
(define-public (revoke-attester (attester principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (let ((current (unwrap! (map-get? approved-attesters { attester: attester }) ERR-ATTESTER-NOT-APPROVED)))
      (map-set approved-attesters
        { attester: attester }
        (merge current { approved: false })
      )
      (ok true)
    )
  )
)

;; Admin: Toggle attestation system
(define-public (toggle-attestation-system)
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set attestation-active (not (var-get attestation-active)))
    (ok (var-get attestation-active))
  )
)

;; Attester: Submit grid stress attestation
(define-public (submit-attestation (iso-id uint) (timestamp uint) (price-per-kwh uint)
                                    (alert-level uint) (capacity-reserve uint) (demand-mw uint)
                                    (attestation-hash (buff 32)))
  (begin
    (asserts! (var-get attestation-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-approved-attester tx-sender) ERR-ATTESTER-NOT-APPROVED)
    (asserts! (is-some (map-get? grid-operators { iso-id: iso-id })) ERR-ISO-NOT-REGISTERED)
    (asserts! (> price-per-kwh u0) ERR-INVALID-PRICE)
    (asserts! (<= alert-level ALERT-LEVEL-EMERGENCY) ERR-INVALID-DATA)
    
    (let ((attestation-id (+ (var-get attestation-counter) u1)))
      ;; Store attestation
      (map-set stress-attestations
        { attestation-id: attestation-id }
        {
          iso-id: iso-id,
          timestamp: timestamp,
          price-per-kwh: price-per-kwh,
          alert-level: alert-level,
          capacity-reserve: capacity-reserve,
          demand-mw: demand-mw,
          attester: tx-sender,
          verified: false,
          attestation-hash: attestation-hash
        }
      )
      
      ;; Update counters
      (var-set attestation-counter attestation-id)
      (var-set total-attestations (+ (var-get total-attestations) u1))
      
      ;; Update attester stats
      (update-attester-stats tx-sender)
      
      ;; Create scarcity event if conditions met
      (if (is-scarcity-condition price-per-kwh alert-level)
        (let ((event-id (+ (var-get event-counter) u1)))
          (map-set scarcity-events
            { event-id: event-id }
            {
              iso-id: iso-id,
              start-time: timestamp,
              end-time: u0,
              peak-price: price-per-kwh,
              duration-blocks: u0,
              severity: (calculate-price-severity price-per-kwh)
            }
          )
          (var-set event-counter event-id)
          (ok attestation-id)
        )
        (ok attestation-id)
      )
    )
  )
)

;; Admin: Issue emergency alert
(define-public (issue-emergency-alert (iso-id uint) (alert-level uint) (alert-type (string-ascii 30))
                                       (expires-at uint) (description (string-ascii 200)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? grid-operators { iso-id: iso-id })) ERR-ISO-NOT-REGISTERED)
    (asserts! (<= alert-level ALERT-LEVEL-EMERGENCY) ERR-INVALID-DATA)
    
    (let ((alert-id (+ (var-get alert-counter) u1)))
      (map-set emergency-alerts
        { alert-id: alert-id }
        {
          iso-id: iso-id,
          alert-level: alert-level,
          alert-type: alert-type,
          issued-at: stacks-block-height,
          expires-at: expires-at,
          description: description,
          active: true
        }
      )
      (var-set alert-counter alert-id)
      (ok alert-id)
    )
  )
)

;; Admin: Cancel emergency alert
(define-public (cancel-alert (alert-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (let ((alert (unwrap! (map-get? emergency-alerts { alert-id: alert-id }) ERR-ATTESTATION-NOT-FOUND)))
      (map-set emergency-alerts
        { alert-id: alert-id }
        (merge alert { active: false })
      )
      (ok true)
    )
  )
)

;; Admin: Verify attestation
(define-public (verify-attestation (attestation-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (let ((attestation (unwrap! (map-get? stress-attestations { attestation-id: attestation-id }) 
                                ERR-ATTESTATION-NOT-FOUND)))
      (map-set stress-attestations
        { attestation-id: attestation-id }
        (merge attestation { verified: true })
      )
      
      ;; Update attester reputation
      (let
        (
          (attester (get attester attestation))
          (current-rep (unwrap! (map-get? attester-reputation { attester: attester })
                                ERR-ATTESTER-NOT-APPROVED))
        )
        (map-set attester-reputation
          { attester: attester }
          (merge current-rep 
            { verified-attestations: (+ (get verified-attestations current-rep) u1) }
          )
        )
      )
      (ok true)
    )
  )
)

;; read only functions

;; Get ISO information
(define-read-only (get-iso (iso-id uint))
  (map-get? grid-operators { iso-id: iso-id })
)

;; Get attestation
(define-read-only (get-attestation (attestation-id uint))
  (map-get? stress-attestations { attestation-id: attestation-id })
)

;; Get emergency alert
(define-read-only (get-alert (alert-id uint))
  (map-get? emergency-alerts { alert-id: alert-id })
)

;; Get scarcity event
(define-read-only (get-scarcity-event (event-id uint))
  (map-get? scarcity-events { event-id: event-id })
)

;; Check if scarcity condition exists
(define-read-only (is-scarcity-active (attestation-id uint))
  (match (map-get? stress-attestations { attestation-id: attestation-id })
    attestation (is-scarcity-condition 
                  (get price-per-kwh attestation)
                  (get alert-level attestation)
                )
    false
  )
)

;; Check attester approval
(define-read-only (is-attester-approved (attester principal))
  (is-approved-attester attester)
)

;; Get attester reputation
(define-read-only (get-attester-reputation (attester principal))
  (map-get? attester-reputation { attester: attester })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-isos: (var-get total-isos),
    total-attestations: (var-get total-attestations),
    total-alerts: (var-get alert-counter),
    total-scarcity-events: (var-get event-counter),
    attestation-active: (var-get attestation-active)
  }
)

;; Get admin
(define-read-only (get-admin)
  (var-get contract-admin)
)

