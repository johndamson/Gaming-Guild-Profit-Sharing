;; Gaming Guild Profit Sharing Smart Contract
;; Robust implementation with comprehensive features

;; ============ CONSTANTS ============
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-GUILD-NOT-FOUND (err u404))
(define-constant ERR-MEMBER-NOT-FOUND (err u405))
(define-constant ERR-INVALID-INPUT (err u400))
(define-constant ERR-INSUFFICIENT-BALANCE (err u402))
(define-constant ERR-MEMBER-EXISTS (err u406))
(define-constant ERR-NO-PROFITS (err u407))
(define-constant ERR-INVALID-SHARE (err u408))
(define-constant MIN-SHARE u1)
(define-constant MAX-SHARE u100)

;; ============ DATA MAPS ============
(define-map guilds 
  { guild-id: uint }
  { name: (string-ascii 64), owner: principal, created-at: uint, total-profit: uint, active-members: uint }
)

(define-map members
  { guild-id: uint, member: principal }
  { share-percentage: uint, joined-at: uint, total-earned: uint, pending-withdrawal: uint, active: bool }
)

(define-map guild-balances
  { guild-id: uint }
  { balance: uint }
)

;; ============ STATE VARIABLES ============
(define-data-var guild-counter uint u0)
(define-data-var contract-balance uint u0)

;; ============ PRIVATE FUNCTIONS ============

;; Verify guild exists
(define-private (guild-exists? (guild-id uint))
  (is-some (map-get? guilds { guild-id: guild-id }))
)

;; Verify member is active
(define-private (member-exists? (guild-id uint) (member principal))
  (let
    (
      (member-data (map-get? members { guild-id: guild-id, member: member }))
    )
    (if (is-some member-data)
      (get active (unwrap-panic member-data))
      false
    )
  )
)

;; Check if caller is guild owner
(define-private (is-guild-owner? (guild-id uint) (caller principal))
  (let
    (
      (guild-data (map-get? guilds { guild-id: guild-id }))
    )
    (if (is-some guild-data)
      (is-eq (get owner (unwrap-panic guild-data)) caller)
      false
    )
  )
)

;; Validate share percentage
(define-private (valid-share? (share uint))
  (and (>= share MIN-SHARE) (<= share MAX-SHARE))
)

;; ============ PUBLIC FUNCTIONS ============

;; Create new guild
(define-public (create-guild (name (string-ascii 64)) (initial-share uint))
  (let
    (
      (new-guild-id (+ (var-get guild-counter) u1))
      (caller tx-sender)
    )
    ;; Fixed: replaced string-length with len function
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (valid-share? initial-share) ERR-INVALID-SHARE)
    (map-set guilds { guild-id: new-guild-id } { name: name, owner: caller, created-at: block-height, total-profit: u0, active-members: u1 })
    (map-set members { guild-id: new-guild-id, member: caller } { share-percentage: initial-share, joined-at: block-height, total-earned: u0, pending-withdrawal: u0, active: true })
    (map-set guild-balances { guild-id: new-guild-id } { balance: u0 })
    (var-set guild-counter new-guild-id)
    (ok new-guild-id)
  )
)

;; Add member to guild
(define-public (add-member (guild-id uint) (new-member principal) (share uint))
  (let
    (
      (caller tx-sender)
      (guild-data (map-get? guilds { guild-id: guild-id }))
    )
    (asserts! (guild-exists? guild-id) ERR-GUILD-NOT-FOUND)
    (asserts! (is-guild-owner? guild-id caller) ERR-UNAUTHORIZED)
    (asserts! (valid-share? share) ERR-INVALID-SHARE)
    (asserts! (not (member-exists? guild-id new-member)) ERR-MEMBER-EXISTS)
    (map-set members { guild-id: guild-id, member: new-member } { share-percentage: share, joined-at: block-height, total-earned: u0, pending-withdrawal: u0, active: true })
    (if (is-some guild-data)
      (let
        (
          (gd (unwrap-panic guild-data))
        )
        (map-set guilds { guild-id: guild-id } { name: (get name gd), owner: (get owner gd), created-at: (get created-at gd), total-profit: (get total-profit gd), active-members: (+ (get active-members gd) u1) })
        (ok true)
      )
      ERR-GUILD-NOT-FOUND
    )
  )
)

;; Remove member from guild
(define-public (remove-member (guild-id uint) (member principal))
  (let
    (
      (caller tx-sender)
      (member-data (map-get? members { guild-id: guild-id, member: member }))
    )
    (asserts! (guild-exists? guild-id) ERR-GUILD-NOT-FOUND)
    (asserts! (is-guild-owner? guild-id caller) ERR-UNAUTHORIZED)
    (asserts! (member-exists? guild-id member) ERR-MEMBER-NOT-FOUND)
    (if (is-some member-data)
      (let
        (
          (md (unwrap-panic member-data))
        )
        (map-set members { guild-id: guild-id, member: member } { share-percentage: (get share-percentage md), joined-at: (get joined-at md), total-earned: (get total-earned md), pending-withdrawal: (get pending-withdrawal md), active: false })
        (ok true)
      )
      ERR-MEMBER-NOT-FOUND
    )
  )
)

;; Deposit profit to guild
(define-public (deposit-profit (guild-id uint) (amount uint))
  (let
    (
      (current-balance (default-to u0 (get balance (map-get? guild-balances { guild-id: guild-id }))))
      (caller tx-sender)
    )
    (asserts! (guild-exists? guild-id) ERR-GUILD-NOT-FOUND)
    (asserts! (is-guild-owner? guild-id caller) ERR-UNAUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-INPUT)
    (map-set guild-balances { guild-id: guild-id } { balance: (+ current-balance amount) })
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok amount)
  )
)

;; Distribute profits to members
(define-public (distribute-profits (guild-id uint) (profit-amount uint))
  (let
    (
      (caller tx-sender)
      (guild-data (map-get? guilds { guild-id: guild-id }))
    )
    (asserts! (guild-exists? guild-id) ERR-GUILD-NOT-FOUND)
    (asserts! (is-guild-owner? guild-id caller) ERR-UNAUTHORIZED)
    (asserts! (> profit-amount u0) ERR-NO-PROFITS)
    (if (is-some guild-data)
      (let
        (
          (gd (unwrap-panic guild-data))
        )
        (map-set guilds { guild-id: guild-id } { name: (get name gd), owner: (get owner gd), created-at: (get created-at gd), total-profit: (+ (get total-profit gd) profit-amount), active-members: (get active-members gd) })
        (ok profit-amount)
      )
      ERR-GUILD-NOT-FOUND
    )
  )
)

;; Claim member earnings
(define-public (claim-earnings (guild-id uint) (amount uint))
  (let
    (
      (caller tx-sender)
      (member-data (map-get? members { guild-id: guild-id, member: caller }))
    )
    (asserts! (guild-exists? guild-id) ERR-GUILD-NOT-FOUND)
    (asserts! (member-exists? guild-id caller) ERR-MEMBER-NOT-FOUND)
    (asserts! (> amount u0) ERR-INVALID-INPUT)
    (if (is-some member-data)
      (let
        (
          (md (unwrap-panic member-data))
          (current-pending (get pending-withdrawal md))
        )
        (asserts! (>= current-pending amount) ERR-INSUFFICIENT-BALANCE)
        (map-set members { guild-id: guild-id, member: caller } { share-percentage: (get share-percentage md), joined-at: (get joined-at md), total-earned: (+ (get total-earned md) amount), pending-withdrawal: (- current-pending amount), active: (get active md) })
        (ok amount)
      )
      ERR-MEMBER-NOT-FOUND
    )
  )
)

;; Update member share
(define-public (update-member-share (guild-id uint) (member principal) (new-share uint))
  (let
    (
      (caller tx-sender)
      (member-data (map-get? members { guild-id: guild-id, member: member }))
    )
    (asserts! (guild-exists? guild-id) ERR-GUILD-NOT-FOUND)
    (asserts! (is-guild-owner? guild-id caller) ERR-UNAUTHORIZED)
    (asserts! (member-exists? guild-id member) ERR-MEMBER-NOT-FOUND)
    (asserts! (valid-share? new-share) ERR-INVALID-SHARE)
    (if (is-some member-data)
      (let
        (
          (md (unwrap-panic member-data))
        )
        (map-set members { guild-id: guild-id, member: member } { share-percentage: new-share, joined-at: (get joined-at md), total-earned: (get total-earned md), pending-withdrawal: (get pending-withdrawal md), active: (get active md) })
        (ok true)
      )
      ERR-MEMBER-NOT-FOUND
    )
  )
)

;; ============ READ-ONLY FUNCTIONS ============

(define-read-only (get-guild-info (guild-id uint))
  (map-get? guilds { guild-id: guild-id })
)

(define-read-only (get-member-info (guild-id uint) (member principal))
  (map-get? members { guild-id: guild-id, member: member })
)

(define-read-only (get-guild-balance (guild-id uint))
  (default-to u0 (get balance (map-get? guild-balances { guild-id: guild-id })))
)

(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

(define-read-only (get-total-guilds)
  (var-get guild-counter)
)
