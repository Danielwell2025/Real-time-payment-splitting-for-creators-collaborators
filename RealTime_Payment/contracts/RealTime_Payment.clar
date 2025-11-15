;; Real-time Payment Splitting Contract for Creators/Collaborators
;; Uses timestamp-based tracking and percentage-based splits

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-percentage (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-project-inactive (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-invalid-split (err u108))
(define-constant err-max-collaborators (err u109))

;; Maximum 10 collaborators per project
(define-constant max-collaborators u10)

;; Data Variables
(define-data-var project-nonce uint u0)

;; Data Maps

;; Projects map - stores project information
(define-map projects
    uint ;; project-id
    {
        creator: principal,
        name: (string-ascii 50),
        total-received: uint,
        total-distributed: uint,
        is-active: bool,
        created-at: uint,
        collaborator-count: uint
    }
)

;; Collaborator splits - stores each collaborator's split percentage
(define-map collaborator-splits
    {project-id: uint, collaborator: principal}
    {
        percentage: uint, ;; out of 10000 (100.00%)
        total-earned: uint,
        total-withdrawn: uint,
        pending-balance: uint,
        joined-at: uint,
        is-active: bool
    }
)

;; Project balances - tracks undistributed funds
(define-map project-balances
    uint ;; project-id
    uint ;; balance in micro-STX
)

;; Collaborator list for each project (for iteration)
(define-map project-collaborators
    {project-id: uint, index: uint}
    principal
)

;; Read-only functions

(define-read-only (get-project-info (project-id uint))
    (map-get? projects project-id)
)

(define-read-only (get-collaborator-split (project-id uint) (collaborator principal))
    (map-get? collaborator-splits {project-id: project-id, collaborator: collaborator})
)

(define-read-only (get-project-balance (project-id uint))
    (default-to u0 (map-get? project-balances project-id))
)

(define-read-only (get-collaborator-at-index (project-id uint) (index uint))
    (map-get? project-collaborators {project-id: project-id, index: index})
)

(define-read-only (calculate-split-amount (total-amount uint) (percentage uint))
    (/ (* total-amount percentage) u10000)
)

(define-read-only (get-pending-earnings (project-id uint) (collaborator principal))
    (match (map-get? collaborator-splits {project-id: project-id, collaborator: collaborator})
        split-data
        (ok (get pending-balance split-data))
        (err err-not-found)
    )
)

;; Public functions

;; Create a new project with collaborators and their split percentages
(define-public (create-project 
    (name (string-ascii 50))
    (collaborators (list 10 principal))
    (percentages (list 10 uint))
    (timestamp uint))
    (let
        (
            (project-id (+ (var-get project-nonce) u1))
            (total-percentage (fold + percentages u0))
            (collab-count (len collaborators))
        )
        ;; Validate total percentage equals 100.00%
        (asserts! (is-eq total-percentage u10000) err-invalid-percentage)
        (asserts! (is-eq (len collaborators) (len percentages)) err-invalid-split)
        (asserts! (<= collab-count max-collaborators) err-max-collaborators)
        (asserts! (> collab-count u0) err-invalid-split)
        
        ;; Create project
        (map-set projects project-id {
            creator: tx-sender,
            name: name,
            total-received: u0,
            total-distributed: u0,
            is-active: true,
            created-at: timestamp,
            collaborator-count: collab-count
        })
        
        ;; Initialize project balance
        (map-set project-balances project-id u0)
        
        ;; Add collaborators with their splits
        (map add-collaborator-to-project 
            collaborators 
            percentages 
            (list project-id project-id project-id project-id project-id 
                  project-id project-id project-id project-id project-id)
            (list timestamp timestamp timestamp timestamp timestamp 
                  timestamp timestamp timestamp timestamp timestamp)
            (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9))
        
        ;; Increment nonce
        (var-set project-nonce project-id)
        (ok project-id)
    )
)

;; Helper function to add collaborator
(define-private (add-collaborator-to-project 
    (collaborator principal) 
    (percentage uint) 
    (project-id uint) 
    (timestamp uint)
    (index uint))
    (begin
        (map-set collaborator-splits 
            {project-id: project-id, collaborator: collaborator}
            {
                percentage: percentage,
                total-earned: u0,
                total-withdrawn: u0,
                pending-balance: u0,
                joined-at: timestamp,
                is-active: true
            })
        (map-set project-collaborators 
            {project-id: project-id, index: index}
            collaborator)
        true
    )
)

;; Receive payment and automatically split it
(define-public (receive-payment (project-id uint) (amount uint))
    (let
        (
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
            (current-balance (get-project-balance project-id))
        )
        (asserts! (get is-active project-data) err-project-inactive)
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update project totals
        (map-set projects project-id (merge project-data {
            total-received: (+ (get total-received project-data) amount)
        }))
        
        ;; Distribute to all collaborators
        (try! (distribute-payment project-id amount (get collaborator-count project-data)))
        
        (ok true)
    )
)

;; Distribute payment to all collaborators
(define-private (distribute-payment (project-id uint) (amount uint) (collab-count uint))
    (begin
        (if (>= collab-count u1) (unwrap! (update-collaborator-balance project-id u0 amount) (err u0)) true)
        (if (>= collab-count u2) (unwrap! (update-collaborator-balance project-id u1 amount) (err u0)) true)
        (if (>= collab-count u3) (unwrap! (update-collaborator-balance project-id u2 amount) (err u0)) true)
        (if (>= collab-count u4) (unwrap! (update-collaborator-balance project-id u3 amount) (err u0)) true)
        (if (>= collab-count u5) (unwrap! (update-collaborator-balance project-id u4 amount) (err u0)) true)
        (if (>= collab-count u6) (unwrap! (update-collaborator-balance project-id u5 amount) (err u0)) true)
        (if (>= collab-count u7) (unwrap! (update-collaborator-balance project-id u6 amount) (err u0)) true)
        (if (>= collab-count u8) (unwrap! (update-collaborator-balance project-id u7 amount) (err u0)) true)
        (if (>= collab-count u9) (unwrap! (update-collaborator-balance project-id u8 amount) (err u0)) true)
        (if (>= collab-count u10) (unwrap! (update-collaborator-balance project-id u9 amount) (err u0)) true)
        (ok true)
    )
)

;; Update individual collaborator's balance
(define-private (update-collaborator-balance (project-id uint) (index uint) (total-amount uint))
    (match (map-get? project-collaborators {project-id: project-id, index: index})
        collaborator
        (match (map-get? collaborator-splits {project-id: project-id, collaborator: collaborator})
            split-data
            (let
                (
                    (share (calculate-split-amount total-amount (get percentage split-data)))
                )
                (map-set collaborator-splits 
                    {project-id: project-id, collaborator: collaborator}
                    (merge split-data {
                        total-earned: (+ (get total-earned split-data) share),
                        pending-balance: (+ (get pending-balance split-data) share)
                    }))
                (ok true)
            )
            (ok true)
        )
        (ok true)
    )
)

;; Collaborator withdraws their earnings
(define-public (withdraw-earnings (project-id uint))
    (let
        (
            (split-data (unwrap! (map-get? collaborator-splits {project-id: project-id, collaborator: tx-sender}) err-not-found))
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
            (pending-amount (get pending-balance split-data))
        )
        (asserts! (> pending-amount u0) err-invalid-amount)
        (asserts! (get is-active split-data) err-project-inactive)
        
        ;; Transfer STX from contract to collaborator
        (try! (as-contract (stx-transfer? pending-amount tx-sender tx-sender)))
        
        ;; Update collaborator split data
        (map-set collaborator-splits 
            {project-id: project-id, collaborator: tx-sender}
            (merge split-data {
                total-withdrawn: (+ (get total-withdrawn split-data) pending-amount),
                pending-balance: u0
            }))
        
        ;; Update project total distributed
        (map-set projects project-id (merge project-data {
            total-distributed: (+ (get total-distributed project-data) pending-amount)
        }))
        
        (ok pending-amount)
    )
)

;; Creator updates a collaborator's split percentage
(define-public (update-collaborator-split 
    (project-id uint) 
    (collaborator principal) 
    (new-percentage uint)
    (all-percentages (list 10 uint)))
    (let
        (
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
            (split-data (unwrap! (map-get? collaborator-splits {project-id: project-id, collaborator: collaborator}) err-not-found))
            (total-percentage (fold + all-percentages u0))
        )
        (asserts! (is-eq tx-sender (get creator project-data)) err-unauthorized)
        (asserts! (is-eq total-percentage u10000) err-invalid-percentage)
        
        (map-set collaborator-splits 
            {project-id: project-id, collaborator: collaborator}
            (merge split-data {
                percentage: new-percentage
            }))
        (ok true)
    )
)

;; Add new collaborator to existing project
(define-public (add-collaborator 
    (project-id uint) 
    (new-collaborator principal) 
    (percentage uint)
    (all-percentages (list 10 uint))
    (timestamp uint))
    (let
        (
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
            (collab-count (get collaborator-count project-data))
            (total-percentage (fold + all-percentages u0))
        )
        (asserts! (is-eq tx-sender (get creator project-data)) err-unauthorized)
        (asserts! (< collab-count max-collaborators) err-max-collaborators)
        (asserts! (is-none (map-get? collaborator-splits {project-id: project-id, collaborator: new-collaborator})) err-already-exists)
        (asserts! (is-eq total-percentage u10000) err-invalid-percentage)
        
        ;; Add new collaborator
        (map-set collaborator-splits 
            {project-id: project-id, collaborator: new-collaborator}
            {
                percentage: percentage,
                total-earned: u0,
                total-withdrawn: u0,
                pending-balance: u0,
                joined-at: timestamp,
                is-active: true
            })
        
        (map-set project-collaborators 
            {project-id: project-id, index: collab-count}
            new-collaborator)
        
        ;; Update project
        (map-set projects project-id (merge project-data {
            collaborator-count: (+ collab-count u1)
        }))
        
        (ok true)
    )
)

;; Remove collaborator from project
(define-public (remove-collaborator (project-id uint) (collaborator principal))
    (let
        (
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
            (split-data (unwrap! (map-get? collaborator-splits {project-id: project-id, collaborator: collaborator}) err-not-found))
        )
        (asserts! (is-eq tx-sender (get creator project-data)) err-unauthorized)
        
        ;; Deactivate collaborator (they can still withdraw pending balance)
        (map-set collaborator-splits 
            {project-id: project-id, collaborator: collaborator}
            (merge split-data {
                is-active: false,
                percentage: u0
            }))
        
        (ok true)
    )
)

;; Deactivate project (stops accepting new payments)
(define-public (deactivate-project (project-id uint))
    (let
        (
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get creator project-data)) err-unauthorized)
        
        (map-set projects project-id (merge project-data {
            is-active: false
        }))
        (ok true)
    )
)

;; Reactivate project
(define-public (reactivate-project (project-id uint))
    (let
        (
            (project-data (unwrap! (map-get? projects project-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get creator project-data)) err-unauthorized)
        
        (map-set projects project-id (merge project-data {
            is-active: true
        }))
        (ok true)
    )
)