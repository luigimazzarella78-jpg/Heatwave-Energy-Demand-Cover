;; title: peak-load-payouts
;; version: 1.0.0
;; summary: Payout management for peak load and price spike events
;; description: Manages parametric insurance policies with payouts tied to coincident peak hours and price spikes

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-POLICY (err u301))
(define-constant ERR-POLICY-NOT-FOUND (err u302))
(define-constant ERR-POLICY-EXPIRED (err u303))
(define-constant ERR-INSUFFICIENT-FUNDS (err u304))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u305))
(define-constant ERR-CLAIM-NOT-FOUND (err u306))
(define-constant ERR-THRESHOLD-NOT-MET (err u307))
(define-constant ERR-POLICY-INACTIVE (err u308))
(define-constant ERR-PREMIUM-NOT-PAID (err u309))
(define-constant ERR-PAYOUT-FAILED (err u310))

;; Policy status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-CLAIMED u3)
(define-constant STATUS-CANCELLED u4)

;; Claim status constants
(define-constant CLAIM-PENDING u0)
(define-constant CLAIM-APPROVED u1)
(define-constant CLAIM-REJECTED u2)
(define-constant CLAIM-PAID u3)

;; data vars
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-policies uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-payouts-made uint u0)
(define-data-var contract-pool-balance uint u0)
(define-data-var payouts-enabled bool true)

;; data maps

;; Insurance policies
(define-map insurance-policies
  { policy-id: uint }
  {
    policyholder: principal,
    coverage-amount: uint,
    premium-amount: uint,
    start-block: uint,
    end-block: uint,
    price-threshold: uint,
    heat-threshold: uint,
    status: uint,
    premium-paid: bool,
    created-at: uint
  }
)

;; Policy claims
(define-map policy-claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    claim-amount: uint,
    trigger-timestamp: uint,
    trigger-price: uint,
    trigger-heat-value: uint,
    claim-status: uint,
    filed-at: uint,
    processed-at: uint
  }
)

;; Peak load events
(define-map peak-load-events
  { event-id: uint }
  {
    timestamp: uint,
    price-per-kwh: uint,
    heat-index: uint,
    duration-blocks: uint,
    severity: (string-ascii 20),
    policies-triggered: uint
  }
)

;; Policyholder accounts
(define-map policyholder-accounts
  { holder: principal }
  {
    total-policies: uint,
    active-policies: uint,
    total-premiums-paid: uint,
    total-claims-filed: uint,
    total-payouts-received: uint
  }
)

;; Payout history
(define-map payout-history
  { payout-id: uint }
  {
    policy-id: uint,
    recipient: principal,
    amount: uint,
    paid-at: uint,
    transaction-hash: (buff 32)
  }
)

;; Event counter
(define-data-var event-counter uint u0)
(define-data-var payout-counter uint u0)

;; private functions

(define-private (is-admin (caller principal))
  (is-eq caller (var-get contract-admin))
)

(define-private (calculate-payout (coverage-amount uint) (trigger-price uint) (price-threshold uint))
  (let
    (
      (price-excess (if (> trigger-price price-threshold)
                       (- trigger-price price-threshold)
                       u0))
      (multiplier (/ price-excess u100))
    )
    (if (> price-excess u0)
      (if (< (+ (/ coverage-amount u2) (* multiplier u10)) coverage-amount)
        (+ (/ coverage-amount u2) (* multiplier u10))
        coverage-amount
      )
      u0
    )
  )
)

(define-private (is-policy-valid (policy-id uint))
  (match (map-get? insurance-policies { policy-id: policy-id })
    policy (and
             (is-eq (get status policy) STATUS-ACTIVE)
             (get premium-paid policy)
             (>= stacks-block-height (get start-block policy))
             (<= stacks-block-height (get end-block policy))
           )
    false
  )
)

(define-private (update-policyholder-stats (holder principal) (premium uint))
  (let
    (
      (current-stats (default-to
        { total-policies: u0, active-policies: u0, total-premiums-paid: u0,
          total-claims-filed: u0, total-payouts-received: u0 }
        (map-get? policyholder-accounts { holder: holder })
      ))
    )
    (map-set policyholder-accounts
      { holder: holder }
      {
        total-policies: (+ (get total-policies current-stats) u1),
        active-policies: (+ (get active-policies current-stats) u1),
        total-premiums-paid: (+ (get total-premiums-paid current-stats) premium),
        total-claims-filed: (get total-claims-filed current-stats),
        total-payouts-received: (get total-payouts-received current-stats)
      }
    )
  )
)

(define-private (record-payout (policy-id uint) (recipient principal) (amount uint))
  (let ((payout-id (+ (var-get payout-counter) u1)))
    (map-set payout-history
      { payout-id: payout-id }
      {
        policy-id: policy-id,
        recipient: recipient,
        amount: amount,
        paid-at: stacks-block-height,
        transaction-hash: 0x00
      }
    )
    (var-set payout-counter payout-id)
    (var-set total-payouts-made (+ (var-get total-payouts-made) amount))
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

;; Admin: Toggle payout system
(define-public (toggle-payouts)
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set payouts-enabled (not (var-get payouts-enabled)))
    (ok (var-get payouts-enabled))
  )
)

;; Admin: Fund contract pool
(define-public (fund-pool (amount uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-pool-balance (+ (var-get contract-pool-balance) amount))
    (ok true)
  )
)

;; Create insurance policy
(define-public (create-policy (coverage-amount uint) (premium-amount uint) 
                              (duration-blocks uint) (price-threshold uint) (heat-threshold uint))
  (let
    (
      (policy-id (+ (var-get policy-counter) u1))
      (start-block stacks-block-height)
      (end-block (+ stacks-block-height duration-blocks))
    )
    (asserts! (> coverage-amount u0) ERR-INVALID-POLICY)
    (asserts! (> premium-amount u0) ERR-INVALID-POLICY)
    (asserts! (> duration-blocks u0) ERR-INVALID-POLICY)
    
    (map-set insurance-policies
      { policy-id: policy-id }
      {
        policyholder: tx-sender,
        coverage-amount: coverage-amount,
        premium-amount: premium-amount,
        start-block: start-block,
        end-block: end-block,
        price-threshold: price-threshold,
        heat-threshold: heat-threshold,
        status: STATUS-PENDING,
        premium-paid: false,
        created-at: stacks-block-height
      }
    )
    
    (var-set policy-counter policy-id)
    (var-set total-policies (+ (var-get total-policies) u1))
    (ok policy-id)
  )
)

;; Pay policy premium
(define-public (pay-premium (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
      (premium (get premium-amount policy))
    )
    (asserts! (is-eq tx-sender (get policyholder policy)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get premium-paid policy)) ERR-PREMIUM-NOT-PAID)
    (asserts! (is-eq (get status policy) STATUS-PENDING) ERR-POLICY-INACTIVE)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { premium-paid: true, status: STATUS-ACTIVE })
    )
    
    (update-policyholder-stats tx-sender premium)
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    (var-set contract-pool-balance (+ (var-get contract-pool-balance) premium))
    (ok true)
  )
)

;; File a claim
(define-public (file-claim (policy-id uint) (trigger-timestamp uint) 
                           (trigger-price uint) (trigger-heat-value uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
      (claim-id (+ (var-get claim-counter) u1))
    )
    (asserts! (is-eq tx-sender (get policyholder policy)) ERR-NOT-AUTHORIZED)
    (asserts! (is-policy-valid policy-id) ERR-POLICY-INACTIVE)
    (asserts! (>= trigger-price (get price-threshold policy)) ERR-THRESHOLD-NOT-MET)
    (asserts! (>= trigger-heat-value (get heat-threshold policy)) ERR-THRESHOLD-NOT-MET)
    
    (let ((claim-amount (calculate-payout 
                         (get coverage-amount policy)
                         trigger-price
                         (get price-threshold policy))))
      
      (map-set policy-claims
        { claim-id: claim-id }
        {
          policy-id: policy-id,
          claimant: tx-sender,
          claim-amount: claim-amount,
          trigger-timestamp: trigger-timestamp,
          trigger-price: trigger-price,
          trigger-heat-value: trigger-heat-value,
          claim-status: CLAIM-PENDING,
          filed-at: stacks-block-height,
          processed-at: u0
        }
      )
      
      (var-set claim-counter claim-id)
      
      ;; Update policyholder stats
      (let
        (
          (holder-stats (unwrap! (map-get? policyholder-accounts { holder: tx-sender })
                                 ERR-NOT-AUTHORIZED))
        )
        (map-set policyholder-accounts
          { holder: tx-sender }
          (merge holder-stats
            { total-claims-filed: (+ (get total-claims-filed holder-stats) u1) }
          )
        )
      )
      
      (ok claim-id)
    )
  )
)

;; Admin: Approve and process claim
(define-public (approve-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? policy-claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
      (policy (unwrap! (map-get? insurance-policies { policy-id: (get policy-id claim) })
                       ERR-POLICY-NOT-FOUND))
      (payout-amount (get claim-amount claim))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (var-get payouts-enabled) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get claim-status claim) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
    (asserts! (>= (var-get contract-pool-balance) payout-amount) ERR-INSUFFICIENT-FUNDS)
    
    ;; Process payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get claimant claim))))
    
    ;; Update claim status
    (map-set policy-claims
      { claim-id: claim-id }
      (merge claim { claim-status: CLAIM-PAID, processed-at: stacks-block-height })
    )
    
    ;; Update policy status
    (map-set insurance-policies
      { policy-id: (get policy-id claim) }
      (merge policy { status: STATUS-CLAIMED })
    )
    
    ;; Update balances
    (var-set contract-pool-balance (- (var-get contract-pool-balance) payout-amount))
    
    ;; Record payout
    (record-payout (get policy-id claim) (get claimant claim) payout-amount)
    
    ;; Update policyholder stats
    (let
      (
        (holder-stats (unwrap! (map-get? policyholder-accounts { holder: (get claimant claim) })
                               ERR-NOT-AUTHORIZED))
      )
      (map-set policyholder-accounts
        { holder: (get claimant claim) }
        (merge holder-stats
          { 
            total-payouts-received: (+ (get total-payouts-received holder-stats) payout-amount),
            active-policies: (- (get active-policies holder-stats) u1)
          }
        )
      )
    )
    
    (ok payout-amount)
  )
)

;; Admin: Reject claim
(define-public (reject-claim (claim-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (let ((claim (unwrap! (map-get? policy-claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND)))
      (asserts! (is-eq (get claim-status claim) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
      (map-set policy-claims
        { claim-id: claim-id }
        (merge claim { claim-status: CLAIM-REJECTED, processed-at: stacks-block-height })
      )
      (ok true)
    )
  )
)

;; Cancel policy
(define-public (cancel-policy (policy-id uint))
  (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get policyholder policy)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status policy) STATUS-ACTIVE) ERR-POLICY-INACTIVE)
    
    (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { status: STATUS-CANCELLED })
    )
    
    ;; Update active policies count
    (let
      (
        (holder-stats (unwrap! (map-get? policyholder-accounts { holder: tx-sender })
                               ERR-NOT-AUTHORIZED))
      )
      (map-set policyholder-accounts
        { holder: tx-sender }
        (merge holder-stats
          { active-policies: (- (get active-policies holder-stats) u1) }
        )
      )
    )
    (ok true)
  )
)

;; read only functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? policy-claims { claim-id: claim-id })
)

;; Get policyholder account
(define-read-only (get-policyholder-account (holder principal))
  (map-get? policyholder-accounts { holder: holder })
)

;; Get payout details
(define-read-only (get-payout (payout-id uint))
  (map-get? payout-history { payout-id: payout-id })
)

;; Check if policy is valid
(define-read-only (check-policy-validity (policy-id uint))
  (is-policy-valid policy-id)
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-policies: (var-get total-policies),
    total-premiums-collected: (var-get total-premiums-collected),
    total-payouts-made: (var-get total-payouts-made),
    contract-pool-balance: (var-get contract-pool-balance),
    total-claims: (var-get claim-counter),
    payouts-enabled: (var-get payouts-enabled)
  }
)

;; Get admin
(define-read-only (get-admin)
  (var-get contract-admin)
)

