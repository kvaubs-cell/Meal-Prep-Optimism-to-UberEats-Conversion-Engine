;; Pan Cleaning Avoidance Index
;; Predicts takeout spikes when scrubbing is required

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-params (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-already-recorded (err u204))

;; Difficulty levels
(define-constant difficulty-easy u1)
(define-constant difficulty-moderate u2)
(define-constant difficulty-hard u3)
(define-constant difficulty-extreme u4)
(define-constant difficulty-nope u5)

;; Threshold constants
(define-constant low-threshold u30)
(define-constant medium-threshold u60)
(define-constant high-threshold u80)
(define-constant critical-threshold u90)

;; Data Variables
(define-data-var next-task-id uint u1)
(define-data-var global-avoidance-index uint u0)
(define-data-var total-tasks uint u0)
(define-data-var total-accumulated-difficulty uint u0)
(define-data-var last-index-update uint u0)

;; Data Maps
(define-map cleaning-tasks
    { task-id: uint }
    {
        owner: principal,
        description: (string-ascii 200),
        difficulty-level: uint,
        difficulty-score: uint,
        recorded-at: uint,
        completed: bool,
        completion-height: (optional uint)
    }
)

(define-map user-tasks
    { owner: principal }
    {
        task-ids: (list 100 uint),
        total-difficulty: uint,
        pending-tasks: uint,
        completed-tasks: uint
    }
)

(define-map user-avoidance-score
    { owner: principal }
    {
        current-score: uint,
        last-takeout-height: uint,
        takeout-count: uint,
        consecutive-avoidances: uint
    }
)

(define-map difficulty-weights
    { difficulty-level: uint }
    { weight: uint }
)

(define-map daily-index-snapshot
    { day: uint }
    {
        index-value: uint,
        total-tasks: uint,
        average-difficulty: uint,
        predicted-takeout-spike: bool
    }
)

(define-map task-completion-history
    { task-id: uint }
    {
        completed-by: principal,
        completion-time: uint,
        difficulty-overcome: uint,
        notes: (string-ascii 200)
    }
)

;; Initialize difficulty weights
(map-set difficulty-weights { difficulty-level: difficulty-easy } { weight: u10 })
(map-set difficulty-weights { difficulty-level: difficulty-moderate } { weight: u25 })
(map-set difficulty-weights { difficulty-level: difficulty-hard } { weight: u50 })
(map-set difficulty-weights { difficulty-level: difficulty-extreme } { weight: u80 })
(map-set difficulty-weights { difficulty-level: difficulty-nope } { weight: u100 })

;; Private Functions

(define-private (get-difficulty-weight (difficulty-level uint))
    (default-to u50 (get weight (map-get? difficulty-weights { difficulty-level: difficulty-level })))
)

(define-private (calculate-difficulty-score (difficulty-level uint) (base-difficulty uint))
    (let
        (
            (weight (get-difficulty-weight difficulty-level))
        )
        (+ base-difficulty (* weight u2))
    )
)

(define-private (update-global-index (new-difficulty uint))
    (let
        (
            (current-index (var-get global-avoidance-index))
            (total-diff (var-get total-accumulated-difficulty))
            (total (var-get total-tasks))
        )
        (if (> total u0)
            (var-set global-avoidance-index (/ (* (+ total-diff new-difficulty) u100) (+ total u1)))
            (var-set global-avoidance-index new-difficulty)
        )
        (var-set last-index-update stacks-block-height)
        true
    )
)

(define-private (calculate-takeout-probability-internal (avoidance-score uint))
    (if (>= avoidance-score critical-threshold)
        u95
        (if (>= avoidance-score high-threshold)
            u75
            (if (>= avoidance-score medium-threshold)
                u50
                (if (>= avoidance-score low-threshold)
                    u25
                    u10
                )
            )
        )
    )
)

(define-private (predict-spike (index-value uint) (task-count uint))
    (and (>= index-value high-threshold) (>= task-count u5))
)

;; Public Functions

(define-public (record-cleaning-task (difficulty-level uint) (description (string-ascii 200)))
    (let
        (
            (task-id (var-get next-task-id))
            (current-height stacks-block-height)
            (difficulty-score (calculate-difficulty-score difficulty-level difficulty-level))
            (user-data (default-to 
                { task-ids: (list), total-difficulty: u0, pending-tasks: u0, completed-tasks: u0 }
                (map-get? user-tasks { owner: tx-sender })))
            (avoidance-data (default-to
                { current-score: u0, last-takeout-height: u0, takeout-count: u0, consecutive-avoidances: u0 }
                (map-get? user-avoidance-score { owner: tx-sender })))
        )
        (asserts! (and (>= difficulty-level difficulty-easy) (<= difficulty-level difficulty-nope)) err-invalid-params)
        (asserts! (> (len description) u0) err-invalid-params)
        
        ;; Store task
        (map-set cleaning-tasks
            { task-id: task-id }
            {
                owner: tx-sender,
                description: description,
                difficulty-level: difficulty-level,
                difficulty-score: difficulty-score,
                recorded-at: current-height,
                completed: false,
                completion-height: none
            }
        )
        
        ;; Update user tasks
        (map-set user-tasks
            { owner: tx-sender }
            {
                task-ids: (unwrap-panic (as-max-len? (append (get task-ids user-data) task-id) u100)),
                total-difficulty: (+ (get total-difficulty user-data) difficulty-score),
                pending-tasks: (+ (get pending-tasks user-data) u1),
                completed-tasks: (get completed-tasks user-data)
            }
        )
        
        ;; Update user avoidance score
        (let
            (
                (new-score (+ (get current-score avoidance-data) (/ difficulty-score u2)))
            )
            (map-set user-avoidance-score
                { owner: tx-sender }
                {
                    current-score: (if (> new-score u100) u100 new-score),
                    last-takeout-height: (get last-takeout-height avoidance-data),
                    takeout-count: (get takeout-count avoidance-data),
                    consecutive-avoidances: (+ (get consecutive-avoidances avoidance-data) u1)
                }
            )
        )
        
        ;; Update global metrics
        (var-set next-task-id (+ task-id u1))
        (var-set total-tasks (+ (var-get total-tasks) u1))
        (var-set total-accumulated-difficulty (+ (var-get total-accumulated-difficulty) difficulty-score))
        (update-global-index difficulty-score)
        
        (ok task-id)
    )
)

(define-public (complete-task (task-id uint) (notes (string-ascii 200)))
    (let
        (
            (task (unwrap! (map-get? cleaning-tasks { task-id: task-id }) err-not-found))
            (current-height stacks-block-height)
            (user-data (unwrap! (map-get? user-tasks { owner: tx-sender }) err-not-found))
            (avoidance-data (unwrap! (map-get? user-avoidance-score { owner: tx-sender }) err-not-found))
        )
        (asserts! (is-eq (get owner task) tx-sender) err-unauthorized)
        (asserts! (not (get completed task)) err-already-recorded)
        
        ;; Update task
        (map-set cleaning-tasks
            { task-id: task-id }
            (merge task {
                completed: true,
                completion-height: (some current-height)
            })
        )
        
        ;; Record completion history
        (map-set task-completion-history
            { task-id: task-id }
            {
                completed-by: tx-sender,
                completion-time: current-height,
                difficulty-overcome: (get difficulty-score task),
                notes: notes
            }
        )
        
        ;; Update user tasks
        (map-set user-tasks
            { owner: tx-sender }
            (merge user-data {
                pending-tasks: (- (get pending-tasks user-data) u1),
                completed-tasks: (+ (get completed-tasks user-data) u1)
            })
        )
        
        ;; Reduce avoidance score
        (let
            (
                (reduction (/ (get difficulty-score task) u3))
                (new-score (if (> (get current-score avoidance-data) reduction)
                            (- (get current-score avoidance-data) reduction)
                            u0))
            )
            (map-set user-avoidance-score
                { owner: tx-sender }
                (merge avoidance-data {
                    current-score: new-score,
                    consecutive-avoidances: u0
                })
            )
        )
        
        (ok true)
    )
)

(define-public (record-takeout-order)
    (let
        (
            (current-height stacks-block-height)
            (avoidance-data (default-to
                { current-score: u0, last-takeout-height: u0, takeout-count: u0, consecutive-avoidances: u0 }
                (map-get? user-avoidance-score { owner: tx-sender })))
        )
        ;; Reset avoidance score and update takeout metrics
        (map-set user-avoidance-score
            { owner: tx-sender }
            {
                current-score: u0,
                last-takeout-height: current-height,
                takeout-count: (+ (get takeout-count avoidance-data) u1),
                consecutive-avoidances: u0
            }
        )
        
        (ok (get takeout-count avoidance-data))
    )
)

(define-public (snapshot-daily-index (day uint))
    (let
        (
            (index-value (var-get global-avoidance-index))
            (total (var-get total-tasks))
            (avg-diff (if (> total u0)
                        (/ (var-get total-accumulated-difficulty) total)
                        u0))
            (spike-predicted (predict-spike index-value total))
        )
        (map-set daily-index-snapshot
            { day: day }
            {
                index-value: index-value,
                total-tasks: total,
                average-difficulty: avg-diff,
                predicted-takeout-spike: spike-predicted
            }
        )
        
        (ok spike-predicted)
    )
)

;; Read-Only Functions

(define-read-only (get-task-info (task-id uint))
    (ok (unwrap! (map-get? cleaning-tasks { task-id: task-id }) err-not-found))
)

(define-read-only (get-user-tasks-info (owner principal))
    (ok (default-to 
        { task-ids: (list), total-difficulty: u0, pending-tasks: u0, completed-tasks: u0 }
        (map-get? user-tasks { owner: owner })))
)

(define-read-only (get-user-avoidance-score (owner principal))
    (ok (default-to
        { current-score: u0, last-takeout-height: u0, takeout-count: u0, consecutive-avoidances: u0 }
        (map-get? user-avoidance-score { owner: owner })))
)

(define-read-only (calculate-takeout-probability)
    (let
        (
            (user-data (default-to
                { current-score: u0, last-takeout-height: u0, takeout-count: u0, consecutive-avoidances: u0 }
                (map-get? user-avoidance-score { owner: tx-sender })))
        )
        (ok (calculate-takeout-probability-internal (get current-score user-data)))
    )
)

(define-read-only (get-global-index)
    (ok {
        index-value: (var-get global-avoidance-index),
        total-tasks: (var-get total-tasks),
        total-difficulty: (var-get total-accumulated-difficulty),
        last-update: (var-get last-index-update)
    })
)

(define-read-only (get-daily-snapshot (day uint))
    (ok (map-get? daily-index-snapshot { day: day }))
)

(define-read-only (get-task-completion-history (task-id uint))
    (ok (map-get? task-completion-history { task-id: task-id }))
)

(define-read-only (predict-user-takeout-likelihood (owner principal))
    (let
        (
            (user-data (default-to
                { current-score: u0, last-takeout-height: u0, takeout-count: u0, consecutive-avoidances: u0 }
                (map-get? user-avoidance-score { owner: owner })))
            (task-data (default-to
                { task-ids: (list), total-difficulty: u0, pending-tasks: u0, completed-tasks: u0 }
                (map-get? user-tasks { owner: owner })))
        )
        (ok {
            avoidance-score: (get current-score user-data),
            takeout-probability: (calculate-takeout-probability-internal (get current-score user-data)),
            pending-tasks: (get pending-tasks task-data),
            consecutive-avoidances: (get consecutive-avoidances user-data),
            recommendation: (if (>= (get current-score user-data) critical-threshold)
                            "Order takeout now!"
                            (if (>= (get current-score user-data) high-threshold)
                                "High risk - consider takeout"
                                (if (>= (get current-score user-data) medium-threshold)
                                    "Moderate risk - maybe meal prep?"
                                    "Low risk - you can cook!"
                                )
                            ))
        })
    )
)

(define-read-only (get-statistics)
    (ok {
        global-index: (var-get global-avoidance-index),
        total-tasks-recorded: (var-get total-tasks),
        total-accumulated-difficulty: (var-get total-accumulated-difficulty),
        next-task-id: (var-get next-task-id)
    })
)

