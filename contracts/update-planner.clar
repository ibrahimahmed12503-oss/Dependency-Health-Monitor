;; update-planner.clar
;; Batches safe upgrades with canary deployments
;; Manages update scheduling and rollback capabilities

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-status (err u203))
(define-constant err-batch-full (err u204))
(define-constant err-unauthorized (err u205))
(define-constant err-invalid-percentage (err u206))

;; Status constants
(define-constant status-pending u0)
(define-constant status-in-progress u1)
(define-constant status-canary u2)
(define-constant status-completed u3)
(define-constant status-failed u4)
(define-constant status-rolled-back u5)

;; Deployment constants
(define-constant max-batch-size u50)
(define-constant canary-threshold u10) ;; 10% of traffic

;; Data Variables
(define-data-var total-batches uint u0)
(define-data-var total-updates uint u0)
(define-data-var total-canaries uint u0)
(define-data-var total-rollbacks uint u0)

;; Data Maps
(define-map update-batches
  { batch-id: (string-ascii 50) }
  {
    name: (string-ascii 100),
    status: uint,
    created-at: uint,
    created-by: principal,
    scheduled-for: uint,
    completed-at: uint,
    update-count: uint,
    max-size: uint
  }
)

(define-map batch-updates
  { batch-id: (string-ascii 50), update-index: uint }
  {
    package-name: (string-ascii 100),
    from-version: (string-ascii 50),
    to-version: (string-ascii 50),
    status: uint,
    added-at: uint
  }
)

(define-map canary-deployments
  { canary-id: uint }
  {
    batch-id: (string-ascii 50),
    package-name: (string-ascii 100),
    version: (string-ascii 50),
    traffic-percentage: uint,
    deployed-at: uint,
    success-rate: uint,
    active: bool
  }
)

(define-map rollback-history
  { rollback-id: uint }
  {
    batch-id: (string-ascii 50),
    package-name: (string-ascii 100),
    rolled-back-to: (string-ascii 50),
    reason: (string-utf8 200),
    executed-at: uint,
    executed-by: principal
  }
)

(define-map batch-approvers
  { batch-id: (string-ascii 50), approver: principal }
  { approved: bool, approved-at: uint }
)

;; Private Functions
(define-private (is-valid-status (status uint))
  (and (>= status status-pending) (<= status status-rolled-back))
)

(define-private (is-valid-percentage (percentage uint))
  (and (>= percentage u0) (<= percentage u100))
)

;; Public Functions

;; Create a new update batch
(define-public (create-batch (batch-id (string-ascii 50)) (name (string-ascii 100)) (scheduled-for uint) (max-size uint))
  (begin
    (asserts! (is-none (map-get? update-batches { batch-id: batch-id })) err-already-exists)
    (asserts! (<= max-size max-batch-size) err-batch-full)
    
    (map-set update-batches
      { batch-id: batch-id }
      {
        name: name,
        status: status-pending,
        created-at: stacks-block-height,
        created-by: tx-sender,
        scheduled-for: scheduled-for,
        completed-at: u0,
        update-count: u0,
        max-size: max-size
      }
    )
    
    (var-set total-batches (+ (var-get total-batches) u1))
    (ok true)
  )
)

;; Add update to batch
(define-public (add-update-to-batch 
  (batch-id (string-ascii 50)) 
  (package-name (string-ascii 100)) 
  (from-version (string-ascii 50)) 
  (to-version (string-ascii 50))
)
  (let
    (
      (batch (unwrap! (map-get? update-batches { batch-id: batch-id }) err-not-found))
      (current-count (get update-count batch))
    )
    (asserts! (< current-count (get max-size batch)) err-batch-full)
    (asserts! (is-eq (get status batch) status-pending) err-invalid-status)
    
    (map-set batch-updates
      { batch-id: batch-id, update-index: current-count }
      {
        package-name: package-name,
        from-version: from-version,
        to-version: to-version,
        status: status-pending,
        added-at: stacks-block-height
      }
    )
    
    (map-set update-batches
      { batch-id: batch-id }
      (merge batch { update-count: (+ current-count u1) })
    )
    
    (var-set total-updates (+ (var-get total-updates) u1))
    (ok true)
  )
)

;; Deploy canary
(define-public (deploy-canary 
  (batch-id (string-ascii 50)) 
  (package-name (string-ascii 100)) 
  (version (string-ascii 50)) 
  (traffic-percentage uint)
)
  (let
    (
      (canary-id (var-get total-canaries))
      (batch (unwrap! (map-get? update-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-valid-percentage traffic-percentage) err-invalid-percentage)
    (asserts! (<= traffic-percentage canary-threshold) err-invalid-percentage)
    
    (map-set canary-deployments
      { canary-id: canary-id }
      {
        batch-id: batch-id,
        package-name: package-name,
        version: version,
        traffic-percentage: traffic-percentage,
        deployed-at: stacks-block-height,
        success-rate: u0,
        active: true
      }
    )
    
    (map-set update-batches
      { batch-id: batch-id }
      (merge batch { status: status-canary })
    )
    
    (var-set total-canaries (+ canary-id u1))
    (ok canary-id)
  )
)

;; Update canary success rate
(define-public (update-canary-success-rate (canary-id uint) (success-rate uint))
  (let
    (
      (canary (unwrap! (map-get? canary-deployments { canary-id: canary-id }) err-not-found))
    )
    (asserts! (is-valid-percentage success-rate) err-invalid-percentage)
    (map-set canary-deployments
      { canary-id: canary-id }
      (merge canary { success-rate: success-rate })
    )
    (ok true)
  )
)

;; Execute batch
(define-public (execute-batch (batch-id (string-ascii 50)))
  (let
    (
      (batch (unwrap! (map-get? update-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (or (is-eq (get status batch) status-pending) (is-eq (get status batch) status-canary)) err-invalid-status)
    (asserts! (>= stacks-block-height (get scheduled-for batch)) err-unauthorized)
    
    (map-set update-batches
      { batch-id: batch-id }
      (merge batch { status: status-in-progress })
    )
    (ok true)
  )
)

;; Complete batch
(define-public (complete-batch (batch-id (string-ascii 50)))
  (let
    (
      (batch (unwrap! (map-get? update-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq (get status batch) status-in-progress) err-invalid-status)
    
    (map-set update-batches
      { batch-id: batch-id }
      (merge batch { 
        status: status-completed,
        completed-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Rollback update
(define-public (rollback-update 
  (batch-id (string-ascii 50)) 
  (package-name (string-ascii 100)) 
  (rolled-back-to (string-ascii 50))
  (reason (string-utf8 200))
)
  (let
    (
      (rollback-id (var-get total-rollbacks))
      (batch (unwrap! (map-get? update-batches { batch-id: batch-id }) err-not-found))
    )
    (map-set rollback-history
      { rollback-id: rollback-id }
      {
        batch-id: batch-id,
        package-name: package-name,
        rolled-back-to: rolled-back-to,
        reason: reason,
        executed-at: stacks-block-height,
        executed-by: tx-sender
      }
    )
    
    (map-set update-batches
      { batch-id: batch-id }
      (merge batch { status: status-rolled-back })
    )
    
    (var-set total-rollbacks (+ rollback-id u1))
    (ok rollback-id)
  )
)

;; Approve batch
(define-public (approve-batch (batch-id (string-ascii 50)))
  (begin
    (asserts! (is-some (map-get? update-batches { batch-id: batch-id })) err-not-found)
    (map-set batch-approvers
      { batch-id: batch-id, approver: tx-sender }
      { approved: true, approved-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Deactivate canary
(define-public (deactivate-canary (canary-id uint))
  (let
    (
      (canary (unwrap! (map-get? canary-deployments { canary-id: canary-id }) err-not-found))
    )
    (map-set canary-deployments
      { canary-id: canary-id }
      (merge canary { active: false })
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-batch (batch-id (string-ascii 50)))
  (map-get? update-batches { batch-id: batch-id })
)

(define-read-only (get-batch-update (batch-id (string-ascii 50)) (update-index uint))
  (map-get? batch-updates { batch-id: batch-id, update-index: update-index })
)

(define-read-only (get-canary (canary-id uint))
  (map-get? canary-deployments { canary-id: canary-id })
)

(define-read-only (get-rollback (rollback-id uint))
  (map-get? rollback-history { rollback-id: rollback-id })
)

(define-read-only (get-approval (batch-id (string-ascii 50)) (approver principal))
  (map-get? batch-approvers { batch-id: batch-id, approver: approver })
)

(define-read-only (get-total-batches)
  (ok (var-get total-batches))
)

(define-read-only (get-total-updates)
  (ok (var-get total-updates))
)

(define-read-only (get-total-canaries)
  (ok (var-get total-canaries))
)

(define-read-only (get-total-rollbacks)
  (ok (var-get total-rollbacks))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: update-planner
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

