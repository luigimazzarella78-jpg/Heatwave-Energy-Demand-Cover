;; title: wetbulb-heatindex-oracle
;; version: 1.0.0
;; summary: Oracle contract for Wet Bulb Globe Temperature and Heat Index data feeds
;; description: Manages reanalysis and station feeds for WBGT/HI thresholds to trigger parametric insurance coverage

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-DATA (err u101))
(define-constant ERR-STATION-NOT-FOUND (err u102))
(define-constant ERR-READING-EXISTS (err u103))
(define-constant ERR-THRESHOLD-NOT-MET (err u104))
(define-constant ERR-INVALID-TIMESTAMP (err u105))
(define-constant ERR-ORACLE-NOT-APPROVED (err u106))

;; Threshold constants (in tenths of degrees Celsius)
(define-constant WBGT-EXTREME-THRESHOLD u320) ;; 32.0C
(define-constant WBGT-DANGER-THRESHOLD u280)  ;; 28.0C
(define-constant HI-EXTREME-THRESHOLD u410)   ;; 41.0C
(define-constant HI-DANGER-THRESHOLD u390)    ;; 39.0C

;; data vars
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var total-stations uint u0)
(define-data-var total-readings uint u0)
(define-data-var data-feed-active bool true)

;; data maps

;; Station registry: tracks weather stations providing data
(define-map weather-stations
  { station-id: uint }
  {
    name: (string-ascii 50),
    location: (string-ascii 100),
    latitude: int,
    longitude: int,
    elevation: uint,
    active: bool,
    registered-at: uint
  }
)

;; Environmental readings: stores WBGT and HI measurements
(define-map environmental-readings
  { station-id: uint, timestamp: uint }
  {
    wbgt: uint,           ;; Wet Bulb Globe Temperature (tenths of C)
    heat-index: uint,     ;; Heat Index (tenths of C)
    temperature: uint,    ;; Ambient temp (tenths of C)
    humidity: uint,       ;; Relative humidity (percentage)
    recorded-by: principal,
    verified: bool
  }
)

;; Threshold breach events
(define-map threshold-breaches
  { breach-id: uint }
  {
    station-id: uint,
    timestamp: uint,
    wbgt-value: uint,
    hi-value: uint,
    severity: (string-ascii 20),
    breach-type: (string-ascii 10)
  }
)

;; Approved data oracles
(define-map approved-oracles
  { oracle: principal }
  { approved: bool, approved-at: uint }
)

;; Oracle reputation tracking
(define-map oracle-stats
  { oracle: principal }
  { readings-submitted: uint, last-submission: uint }
)

;; Breach counter
(define-data-var breach-counter uint u0)

;; private functions

(define-private (is-admin (caller principal))
  (is-eq caller (var-get contract-admin))
)

(define-private (is-approved-oracle (oracle principal))
  (default-to false 
    (get approved (map-get? approved-oracles { oracle: oracle }))
  )
)

(define-private (calculate-severity (wbgt uint) (hi uint))
  (if (or (>= wbgt WBGT-EXTREME-THRESHOLD) (>= hi HI-EXTREME-THRESHOLD))
    "extreme"
    (if (or (>= wbgt WBGT-DANGER-THRESHOLD) (>= hi HI-DANGER-THRESHOLD))
      "danger"
      "caution"
    )
  )
)

(define-private (determine-breach-type (wbgt uint) (hi uint))
  (if (and (>= wbgt WBGT-DANGER-THRESHOLD) (>= hi HI-DANGER-THRESHOLD))
    "both"
    (if (>= wbgt WBGT-DANGER-THRESHOLD)
      "wbgt"
      (if (>= hi HI-DANGER-THRESHOLD)
        "hi"
        "none"
      )
    )
  )
)

(define-private (record-breach (station-id uint) (timestamp uint) (wbgt uint) (hi uint))
  (let
    (
      (breach-id (+ (var-get breach-counter) u1))
      (severity (calculate-severity wbgt hi))
      (breach-type (determine-breach-type wbgt hi))
    )
    (if (not (is-eq breach-type "none"))
      (begin
        (map-set threshold-breaches
          { breach-id: breach-id }
          {
            station-id: station-id,
            timestamp: timestamp,
            wbgt-value: wbgt,
            hi-value: hi,
            severity: severity,
            breach-type: breach-type
          }
        )
        (var-set breach-counter breach-id)
        true
      )
      false
    )
  )
)

;; public functions

;; Admin: Set new contract admin
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Admin: Register a weather station
(define-public (register-station (station-id uint) (name (string-ascii 50)) (location (string-ascii 100)) 
                                  (latitude int) (longitude int) (elevation uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? weather-stations { station-id: station-id })) ERR-READING-EXISTS)
    (map-set weather-stations
      { station-id: station-id }
      {
        name: name,
        location: location,
        latitude: latitude,
        longitude: longitude,
        elevation: elevation,
        active: true,
        registered-at: stacks-block-height
      }
    )
    (var-set total-stations (+ (var-get total-stations) u1))
    (ok station-id)
  )
)

;; Admin: Approve data oracle
(define-public (approve-oracle (oracle principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set approved-oracles
      { oracle: oracle }
      { approved: true, approved-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Admin: Revoke oracle approval
(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set approved-oracles
      { oracle: oracle }
      { approved: false, approved-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Admin: Toggle data feed status
(define-public (toggle-data-feed)
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set data-feed-active (not (var-get data-feed-active)))
    (ok (var-get data-feed-active))
  )
)

;; Admin: Deactivate station
(define-public (deactivate-station (station-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (let ((station (unwrap! (map-get? weather-stations { station-id: station-id }) ERR-STATION-NOT-FOUND)))
      (map-set weather-stations
        { station-id: station-id }
        (merge station { active: false })
      )
      (ok true)
    )
  )
)

;; Oracle: Submit environmental reading
(define-public (submit-reading (station-id uint) (timestamp uint) (wbgt uint) 
                                (heat-index uint) (temperature uint) (humidity uint))
  (begin
    (asserts! (var-get data-feed-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-approved-oracle tx-sender) ERR-ORACLE-NOT-APPROVED)
    (asserts! (is-some (map-get? weather-stations { station-id: station-id })) ERR-STATION-NOT-FOUND)
    (asserts! (> timestamp u0) ERR-INVALID-TIMESTAMP)
    (asserts! (<= humidity u100) ERR-INVALID-DATA)
    
    ;; Store the reading
    (map-set environmental-readings
      { station-id: station-id, timestamp: timestamp }
      {
        wbgt: wbgt,
        heat-index: heat-index,
        temperature: temperature,
        humidity: humidity,
        recorded-by: tx-sender,
        verified: false
      }
    )
    
    ;; Update oracle stats
    (let ((current-stats (default-to { readings-submitted: u0, last-submission: u0 }
                                       (map-get? oracle-stats { oracle: tx-sender }))))
      (map-set oracle-stats
        { oracle: tx-sender }
        {
          readings-submitted: (+ (get readings-submitted current-stats) u1),
          last-submission: stacks-block-height
        }
      )
    )
    
    ;; Check for threshold breaches
    (record-breach station-id timestamp wbgt heat-index)
    
    (var-set total-readings (+ (var-get total-readings) u1))
    (ok true)
  )
)

;; Admin: Verify a reading
(define-public (verify-reading (station-id uint) (timestamp uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (let ((reading (unwrap! (map-get? environmental-readings { station-id: station-id, timestamp: timestamp }) 
                            ERR-STATION-NOT-FOUND)))
      (map-set environmental-readings
        { station-id: station-id, timestamp: timestamp }
        (merge reading { verified: true })
      )
      (ok true)
    )
  )
)

;; read only functions

;; Get station information
(define-read-only (get-station (station-id uint))
  (map-get? weather-stations { station-id: station-id })
)

;; Get environmental reading
(define-read-only (get-reading (station-id uint) (timestamp uint))
  (map-get? environmental-readings { station-id: station-id, timestamp: timestamp })
)

;; Get threshold breach
(define-read-only (get-breach (breach-id uint))
  (map-get? threshold-breaches { breach-id: breach-id })
)

;; Check if threshold is breached
(define-read-only (is-threshold-breached (station-id uint) (timestamp uint))
  (match (map-get? environmental-readings { station-id: station-id, timestamp: timestamp })
    reading (or 
              (>= (get wbgt reading) WBGT-DANGER-THRESHOLD)
              (>= (get heat-index reading) HI-DANGER-THRESHOLD)
            )
    false
  )
)

;; Get oracle approval status
(define-read-only (is-oracle-approved (oracle principal))
  (is-approved-oracle oracle)
)

;; Get oracle statistics
(define-read-only (get-oracle-stats (oracle principal))
  (map-get? oracle-stats { oracle: oracle })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-stations: (var-get total-stations),
    total-readings: (var-get total-readings),
    total-breaches: (var-get breach-counter),
    data-feed-active: (var-get data-feed-active)
  }
)

;; Get admin
(define-read-only (get-admin)
  (var-get contract-admin)
)

