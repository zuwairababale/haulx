;; HaulX - Truck Rental Smart Contract
;; Auto-pay per mileage driven system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-not-available (err u104))
(define-constant err-already-rented (err u105))
(define-constant err-not-rented (err u106))
(define-constant err-invalid-mileage (err u107))
(define-constant err-insufficient-deposit (err u108))
(define-constant err-payment-failed (err u109))
(define-constant err-invalid-price (err u110))
(define-constant err-invalid-truck-data (err u111))

;; Data Variables
(define-data-var truck-id-nonce uint u0)
(define-data-var rental-id-nonce uint u0)
(define-data-var total-trucks-registered uint u0)
(define-data-var total-rentals-completed uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee

;; Data Maps

;; Truck registry
(define-map trucks
    { truck-id: uint }
    {
        owner: principal,
        model: (string-ascii 50),
        year: uint,
        capacity-tons: uint,
        price-per-mile: uint,
        security-deposit: uint,
        is-available: bool,
        total-miles-driven: uint,
        total-rentals: uint,
        registration-block: uint
    }
)

;; Active rentals
(define-map active-rentals
    { rental-id: uint }
    {
        truck-id: uint,
        renter: principal,
        start-mileage: uint,
        start-block: uint,
        deposit-paid: uint,
        is-active: bool
    }
)

;; Rental history
(define-map rental-history
    { rental-id: uint }
    {
        truck-id: uint,
        renter: principal,
        owner: principal,
        start-mileage: uint,
        end-mileage: uint,
        miles-driven: uint,
        total-cost: uint,
        start-block: uint,
        end-block: uint,
        deposit-refunded: uint
    }
)

;; Track which truck is currently rented
(define-map truck-current-rental
    { truck-id: uint }
    { rental-id: uint }
)

;; Owner's trucks
(define-map owner-trucks
    { owner: principal, index: uint }
    { truck-id: uint }
)

;; Owner truck count
(define-map owner-truck-count
    { owner: principal }
    { count: uint }
)

;; Renter's rental history count
(define-map renter-rental-count
    { renter: principal }
    { count: uint }
)

;; Public Functions

;; Register a new truck
(define-public (register-truck (model (string-ascii 50)) (year uint) (capacity-tons uint) (price-per-mile uint) (security-deposit uint))
    (let
        (
            (new-truck-id (+ (var-get truck-id-nonce) u1))
            (owner-count (default-to u0 (get count (map-get? owner-truck-count { owner: tx-sender }))))
        )
        ;; Validation
        (asserts! (> price-per-mile u0) err-invalid-price)
        (asserts! (> security-deposit u0) err-invalid-price)
        (asserts! (> year u1900) err-invalid-truck-data)
        (asserts! (> capacity-tons u0) err-invalid-truck-data)
        (asserts! (> (len model) u0) err-invalid-truck-data)
        
        ;; Create truck entry
        (map-set trucks
            { truck-id: new-truck-id }
            {
                owner: tx-sender,
                model: model,
                year: year,
                capacity-tons: capacity-tons,
                price-per-mile: price-per-mile,
                security-deposit: security-deposit,
                is-available: true,
                total-miles-driven: u0,
                total-rentals: u0,
                registration-block: stacks-block-height
            }
        )
        
        ;; Update owner trucks mapping
        (map-set owner-trucks
            { owner: tx-sender, index: owner-count }
            { truck-id: new-truck-id }
        )
        
        ;; Update owner truck count
        (map-set owner-truck-count
            { owner: tx-sender }
            { count: (+ owner-count u1) }
        )
        
        ;; Update counters
        (var-set truck-id-nonce new-truck-id)
        (var-set total-trucks-registered (+ (var-get total-trucks-registered) u1))
        
        (ok new-truck-id)
    )
)

;; Start a rental
(define-public (start-rental (truck-id uint) (starting-mileage uint))
    (let
        (
            (truck (unwrap! (map-get? trucks { truck-id: truck-id }) err-not-found))
            (new-rental-id (+ (var-get rental-id-nonce) u1))
            (deposit-amount (get security-deposit truck))
            (renter-count (default-to u0 (get count (map-get? renter-rental-count { renter: tx-sender }))))
        )
        ;; Validations
        (asserts! (get is-available truck) err-not-available)
        (asserts! (is-none (map-get? truck-current-rental { truck-id: truck-id })) err-already-rented)
        (asserts! (not (is-eq tx-sender (get owner truck))) err-unauthorized)
        (asserts! (> starting-mileage u0) err-invalid-mileage)
        
        ;; Transfer deposit to contract
        (try! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)))
        
        ;; Create rental record
        (map-set active-rentals
            { rental-id: new-rental-id }
            {
                truck-id: truck-id,
                renter: tx-sender,
                start-mileage: starting-mileage,
                start-block: stacks-block-height,
                deposit-paid: deposit-amount,
                is-active: true
            }
        )
        
        ;; Link truck to rental
        (map-set truck-current-rental
            { truck-id: truck-id }
            { rental-id: new-rental-id }
        )
        
        ;; Update truck availability
        (map-set trucks
            { truck-id: truck-id }
            (merge truck { is-available: false })
        )
        
        ;; Update renter rental count
        (map-set renter-rental-count
            { renter: tx-sender }
            { count: (+ renter-count u1) }
        )
        
        ;; Update rental nonce
        (var-set rental-id-nonce new-rental-id)
        
        (ok new-rental-id)
    )
)

;; Complete a rental
(define-public (complete-rental (rental-id uint) (ending-mileage uint))
    (let
        (
            (rental (unwrap! (map-get? active-rentals { rental-id: rental-id }) err-not-found))
            (truck-id (get truck-id rental))
            (truck (unwrap! (map-get? trucks { truck-id: truck-id }) err-not-found))
            (miles-driven (- ending-mileage (get start-mileage rental)))
            (rental-cost (* miles-driven (get price-per-mile truck)))
            (platform-fee (/ (* rental-cost (var-get platform-fee-percentage)) u100))
            (owner-payment (- rental-cost platform-fee))
            (deposit-amount (get deposit-paid rental))
            (refund-amount (- deposit-amount rental-cost))
        )
        ;; Validations
        (asserts! (is-eq tx-sender (get renter rental)) err-unauthorized)
        (asserts! (get is-active rental) err-not-rented)
        (asserts! (>= ending-mileage (get start-mileage rental)) err-invalid-mileage)
        (asserts! (<= rental-cost deposit-amount) err-insufficient-deposit)
        
        ;; Pay truck owner
        (try! (as-contract (stx-transfer? owner-payment tx-sender (get owner truck))))
        
        ;; Refund remaining deposit to renter
        (if (> refund-amount u0)
            (try! (as-contract (stx-transfer? refund-amount tx-sender (get renter rental))))
            true
        )
        
        ;; Update rental status
        (map-set active-rentals
            { rental-id: rental-id }
            (merge rental { is-active: false })
        )
        
        ;; Add to rental history
        (map-set rental-history
            { rental-id: rental-id }
            {
                truck-id: truck-id,
                renter: (get renter rental),
                owner: (get owner truck),
                start-mileage: (get start-mileage rental),
                end-mileage: ending-mileage,
                miles-driven: miles-driven,
                total-cost: rental-cost,
                start-block: (get start-block rental),
                end-block: stacks-block-height,
                deposit-refunded: refund-amount
            }
        )
        
        ;; Update truck data
        (map-set trucks
            { truck-id: truck-id }
            (merge truck {
                is-available: true,
                total-miles-driven: (+ (get total-miles-driven truck) miles-driven),
                total-rentals: (+ (get total-rentals truck) u1)
            })
        )
        
        ;; Remove current rental link
        (map-delete truck-current-rental { truck-id: truck-id })
        
        ;; Update completed rentals counter
        (var-set total-rentals-completed (+ (var-get total-rentals-completed) u1))
        
        (ok {
            miles-driven: miles-driven,
            total-cost: rental-cost,
            refund-amount: refund-amount,
            platform-fee: platform-fee
        })
    )
)

;; Update truck pricing
(define-public (update-truck-pricing (truck-id uint) (new-price-per-mile uint) (new-deposit uint))
    (let
        (
            (truck (unwrap! (map-get? trucks { truck-id: truck-id }) err-not-found))
        )
        ;; Validations
        (asserts! (is-eq tx-sender (get owner truck)) err-unauthorized)
        (asserts! (get is-available truck) err-not-available)
        (asserts! (> new-price-per-mile u0) err-invalid-price)
        (asserts! (> new-deposit u0) err-invalid-price)
        
        ;; Update pricing
        (map-set trucks
            { truck-id: truck-id }
            (merge truck {
                price-per-mile: new-price-per-mile,
                security-deposit: new-deposit
            })
        )
        
        (ok true)
    )
)

;; Update truck availability
(define-public (update-truck-availability (truck-id uint) (available bool))
    (let
        (
            (truck (unwrap! (map-get? trucks { truck-id: truck-id }) err-not-found))
        )
        ;; Validations
        (asserts! (is-eq tx-sender (get owner truck)) err-unauthorized)
        (asserts! (is-none (map-get? truck-current-rental { truck-id: truck-id })) err-already-rented)
        
        ;; Update availability
        (map-set trucks
            { truck-id: truck-id }
            (merge truck { is-available: available })
        )
        
        (ok true)
    )
)

;; Read-only functions

;; Get truck details
(define-read-only (get-truck (truck-id uint))
    (ok (map-get? trucks { truck-id: truck-id }))
)

;; Get active rental
(define-read-only (get-active-rental (rental-id uint))
    (ok (map-get? active-rentals { rental-id: rental-id }))
)

;; Get rental history
(define-read-only (get-rental-history (rental-id uint))
    (ok (map-get? rental-history { rental-id: rental-id }))
)

;; Get truck's current rental
(define-read-only (get-truck-current-rental (truck-id uint))
    (ok (map-get? truck-current-rental { truck-id: truck-id }))
)

;; Get total trucks registered
(define-read-only (get-total-trucks)
    (ok (var-get total-trucks-registered))
)

;; Get total rentals completed
(define-read-only (get-total-rentals-completed)
    (ok (var-get total-rentals-completed))
)

;; Get owner truck count
(define-read-only (get-owner-truck-count (owner principal))
    (ok (default-to u0 (get count (map-get? owner-truck-count { owner: owner }))))
)

;; Get owner's truck by index
(define-read-only (get-owner-truck (owner principal) (index uint))
    (ok (map-get? owner-trucks { owner: owner, index: index }))
)

;; Get renter rental count
(define-read-only (get-renter-rental-count (renter principal))
    (ok (default-to u0 (get count (map-get? renter-rental-count { renter: renter }))))
)

;; Calculate rental cost estimate
(define-read-only (calculate-rental-cost (truck-id uint) (estimated-miles uint))
    (let
        (
            (truck (unwrap! (map-get? trucks { truck-id: truck-id }) err-not-found))
            (base-cost (* estimated-miles (get price-per-mile truck)))
            (platform-fee (/ (* base-cost (var-get platform-fee-percentage)) u100))
        )
        (ok {
            base-cost: base-cost,
            platform-fee: platform-fee,
            total-cost: (+ base-cost platform-fee),
            deposit-required: (get security-deposit truck)
        })
    )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
    (ok {
        total-trucks: (var-get total-trucks-registered),
        total-rentals: (var-get total-rentals-completed),
        platform-fee-percentage: (var-get platform-fee-percentage)
    })
)

;; title: truck-rental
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

