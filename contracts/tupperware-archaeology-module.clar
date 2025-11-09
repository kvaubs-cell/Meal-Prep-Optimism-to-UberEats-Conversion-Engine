;; Tupperware Archaeology Module
;; Dates leftovers by evolving bio-signatures

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-container (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-params (err u105))

;; Data Variables
(define-data-var next-container-id uint u1)
(define-data-var total-containers uint u0)
(define-data-var total-expired uint u0)
(define-data-var active-containers uint u0)

;; Container status constants
(define-constant status-fresh u1)
(define-constant status-aging u2)
(define-constant status-questionable u3)
(define-constant status-expired u4)
(define-constant status-discarded u5)

;; Freshness thresholds (in blocks)
(define-constant fresh-threshold u144)      ;; ~1 day
(define-constant aging-threshold u432)      ;; ~3 days
(define-constant questionable-threshold u1008) ;; ~7 days

;; Data Maps
(define-map containers
    { container-id: uint }
    {
        owner: principal,
        meal-description: (string-ascii 100),
        registration-height: uint,
        bio-signature-hash: (buff 32),
        last-inspection: uint,
        status: uint,
        freshness-score: uint,
        disposal-height: (optional uint)
    }
)

(define-map user-containers
    { owner: principal }
    { container-ids: (list 50 uint), total-count: uint }
)

(define-map container-history
    { container-id: uint, event-index: uint }
    {
        event-type: (string-ascii 50),
        event-height: uint,
        bio-signature: (buff 32),
        notes: (string-ascii 200)
    }
)

(define-map container-event-count
    { container-id: uint }
    { count: uint }
)

;; Bio-signature evolution tracking
(define-map bio-signature-evolution
    { container-id: uint, snapshot-index: uint }
    {
        snapshot-height: uint,
        signature: (buff 32),
        freshness-score: uint,
        predicted-status: uint
    }
)

(define-map bio-evolution-count
    { container-id: uint }
    { count: uint }
)

;; Private Functions

(define-private (calculate-freshness-score (registration-height uint) (current-height uint))
    (let
        (
            (age (- current-height registration-height))
        )
        (if (<= age fresh-threshold)
            u100
            (if (<= age aging-threshold)
                u75
                (if (<= age questionable-threshold)
                    u40
                    u10
                )
            )
        )
    )
)

(define-private (determine-status (age uint))
    (if (<= age fresh-threshold)
        status-fresh
        (if (<= age aging-threshold)
            status-aging
            (if (<= age questionable-threshold)
                status-questionable
                status-expired
            )
        )
    )
)

(define-private (generate-bio-signature (container-id uint) (height uint))
    (keccak256 (concat 
        (concat (unwrap-panic (to-consensus-buff? container-id)) 
                (unwrap-panic (to-consensus-buff? height)))
        (unwrap-panic (to-consensus-buff? tx-sender))
    ))
)

;; Public Functions

(define-public (register-container (meal-description (string-ascii 100)))
    (let
        (
            (container-id (var-get next-container-id))
            (current-height stacks-block-height)
            (bio-sig (generate-bio-signature container-id current-height))
            (user-data (default-to { container-ids: (list), total-count: u0 } 
                                   (map-get? user-containers { owner: tx-sender })))
        )
        (asserts! (> (len meal-description) u0) err-invalid-params)
        
        ;; Store container data
        (map-set containers
            { container-id: container-id }
            {
                owner: tx-sender,
                meal-description: meal-description,
                registration-height: current-height,
                bio-signature-hash: bio-sig,
                last-inspection: current-height,
                status: status-fresh,
                freshness-score: u100,
                disposal-height: none
            }
        )
        
        ;; Update user containers
        (map-set user-containers
            { owner: tx-sender }
            {
                container-ids: (unwrap-panic (as-max-len? (append (get container-ids user-data) container-id) u50)),
                total-count: (+ (get total-count user-data) u1)
            }
        )
        
        ;; Record initial event
        (map-set container-history
            { container-id: container-id, event-index: u0 }
            {
                event-type: "REGISTERED",
                event-height: current-height,
                bio-signature: bio-sig,
                notes: meal-description
            }
        )
        
        (map-set container-event-count
            { container-id: container-id }
            { count: u1 }
        )
        
        ;; Initial bio-signature snapshot
        (map-set bio-signature-evolution
            { container-id: container-id, snapshot-index: u0 }
            {
                snapshot-height: current-height,
                signature: bio-sig,
                freshness-score: u100,
                predicted-status: status-fresh
            }
        )
        
        (map-set bio-evolution-count
            { container-id: container-id }
            { count: u1 }
        )
        
        ;; Update counters
        (var-set next-container-id (+ container-id u1))
        (var-set total-containers (+ (var-get total-containers) u1))
        (var-set active-containers (+ (var-get active-containers) u1))
        
        (ok container-id)
    )
)

(define-public (inspect-container (container-id uint))
    (let
        (
            (container (unwrap! (map-get? containers { container-id: container-id }) err-not-found))
            (current-height stacks-block-height)
            (age (- current-height (get registration-height container)))
            (new-freshness (calculate-freshness-score (get registration-height container) current-height))
            (new-status (determine-status age))
            (new-bio-sig (generate-bio-signature container-id current-height))
            (event-count (get count (default-to { count: u0 } 
                                    (map-get? container-event-count { container-id: container-id }))))
            (bio-count (get count (default-to { count: u0 } 
                                  (map-get? bio-evolution-count { container-id: container-id }))))
        )
        (asserts! (is-eq (get owner container) tx-sender) err-unauthorized)
        
        ;; Update container
        (map-set containers
            { container-id: container-id }
            (merge container {
                last-inspection: current-height,
                status: new-status,
                freshness-score: new-freshness,
                bio-signature-hash: new-bio-sig
            })
        )
        
        ;; Record inspection event
        (map-set container-history
            { container-id: container-id, event-index: event-count }
            {
                event-type: "INSPECTED",
                event-height: current-height,
                bio-signature: new-bio-sig,
                notes: "Container inspection performed"
            }
        )
        
        (map-set container-event-count
            { container-id: container-id }
            { count: (+ event-count u1) }
        )
        
        ;; Record bio-signature evolution
        (map-set bio-signature-evolution
            { container-id: container-id, snapshot-index: bio-count }
            {
                snapshot-height: current-height,
                signature: new-bio-sig,
                freshness-score: new-freshness,
                predicted-status: new-status
            }
        )
        
        (map-set bio-evolution-count
            { container-id: container-id }
            { count: (+ bio-count u1) }
        )
        
        (ok { 
            freshness-score: new-freshness,
            status: new-status,
            age: age
        })
    )
)

(define-public (discard-container (container-id uint))
    (let
        (
            (container (unwrap! (map-get? containers { container-id: container-id }) err-not-found))
            (current-height stacks-block-height)
            (event-count (get count (default-to { count: u0 } 
                                    (map-get? container-event-count { container-id: container-id }))))
        )
        (asserts! (is-eq (get owner container) tx-sender) err-unauthorized)
        (asserts! (is-none (get disposal-height container)) err-invalid-params)
        
        ;; Update container status
        (map-set containers
            { container-id: container-id }
            (merge container {
                status: status-discarded,
                disposal-height: (some current-height),
                last-inspection: current-height
            })
        )
        
        ;; Record disposal event
        (map-set container-history
            { container-id: container-id, event-index: event-count }
            {
                event-type: "DISCARDED",
                event-height: current-height,
                bio-signature: (get bio-signature-hash container),
                notes: "Container disposed"
            }
        )
        
        (map-set container-event-count
            { container-id: container-id }
            { count: (+ event-count u1) }
        )
        
        ;; Update counters
        (if (is-eq (get status container) status-expired)
            (var-set total-expired (+ (var-get total-expired) u1))
            true
        )
        (var-set active-containers (- (var-get active-containers) u1))
        
        (ok true)
    )
)

;; Read-Only Functions

(define-read-only (get-container-info (container-id uint))
    (ok (unwrap! (map-get? containers { container-id: container-id }) err-not-found))
)

(define-read-only (get-container-age (container-id uint))
    (let
        (
            (container (unwrap! (map-get? containers { container-id: container-id }) err-not-found))
        )
        (ok (- stacks-block-height (get registration-height container)))
    )
)

(define-read-only (get-user-containers (owner principal))
    (ok (default-to { container-ids: (list), total-count: u0 } 
                    (map-get? user-containers { owner: owner })))
)

(define-read-only (get-container-history-event (container-id uint) (event-index uint))
    (ok (map-get? container-history { container-id: container-id, event-index: event-index }))
)

(define-read-only (get-bio-evolution (container-id uint) (snapshot-index uint))
    (ok (map-get? bio-signature-evolution { container-id: container-id, snapshot-index: snapshot-index }))
)

(define-read-only (get-statistics)
    (ok {
        total-containers: (var-get total-containers),
        active-containers: (var-get active-containers),
        total-expired: (var-get total-expired),
        next-id: (var-get next-container-id)
    })
)

(define-read-only (predict-expiration (container-id uint))
    (let
        (
            (container (unwrap! (map-get? containers { container-id: container-id }) err-not-found))
            (current-age (- stacks-block-height (get registration-height container)))
            (blocks-until-expired (if (>= current-age questionable-threshold)
                                    u0
                                    (- questionable-threshold current-age)))
        )
        (ok {
            current-age: current-age,
            blocks-until-expired: blocks-until-expired,
            estimated-expired-at: (+ (get registration-height container) questionable-threshold)
        })
    )
)

