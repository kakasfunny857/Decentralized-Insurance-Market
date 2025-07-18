(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-POLICY (err u402))
(define-constant ERR-INSUFFICIENT-FUNDS (err u403))
(define-constant ERR-POLICY-NOT-FOUND (err u404))
(define-constant ERR-CLAIM-NOT-FOUND (err u405))
(define-constant ERR-CLAIM-EXPIRED (err u406))
(define-constant ERR-ALREADY-VOTED (err u407))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u408))
(define-constant ERR-INVALID-AMOUNT (err u409))
(define-constant ERR-POLICY-EXPIRED (err u410))

(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-pool-funds uint u0)
(define-data-var total-policies uint u0)

(define-map policies
  uint
  {
    owner: principal,
    coverage-amount: uint,
    premium: uint,
    created-at: uint,
    expires-at: uint,
    active: bool
  }
)

(define-map claims
  uint
  {
    policy-id: uint,
    claimant: principal,
    amount: uint,
    description: (string-utf8 256),
    created-at: uint,
    expires-at: uint,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    processed: bool,
    approved: bool
  }
)

(define-map claim-votes
  {claim-id: uint, voter: principal}
  {voted: bool, vote: bool}
)

(define-map policy-holders
  principal
  {policy-count: uint, total-premiums-paid: uint}
)

(define-map pool-contributions
  principal
  uint
)

(define-private (get-block-height)
 stacks-block-height
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies policy-id)
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims claim-id)
)

(define-read-only (get-pool-funds)
  (var-get total-pool-funds)
)

(define-read-only (get-total-policies)
  (var-get total-policies)
)

(define-read-only (get-user-contribution (user principal))
  (default-to u0 (map-get? pool-contributions user))
)

(define-read-only (get-user-policies (user principal))
  (default-to {policy-count: u0, total-premiums-paid: u0}
    (map-get? policy-holders user))
)

(define-read-only (has-voted (claim-id uint) (voter principal))
  (default-to false
    (get voted
      (map-get? claim-votes {claim-id: claim-id, voter: voter})))
)

(define-read-only (calculate-premium (coverage-amount uint))
  (/ (* coverage-amount u5) u100)
)

(define-public (create-policy (coverage-amount uint) (duration-blocks uint))
  (let (
    (policy-id (var-get next-policy-id))
    (premium (calculate-premium coverage-amount))
    (expires-at (+ (get-block-height) duration-blocks))
  )
    (asserts! (> coverage-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> duration-blocks u0) ERR-INVALID-POLICY)
    (asserts! (>= (stx-get-balance tx-sender) premium) ERR-INSUFFICIENT-FUNDS)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set policies policy-id {
      owner: tx-sender,
      coverage-amount: coverage-amount,
      premium: premium,
      created-at: (get-block-height),
      expires-at: expires-at,
      active: true
    })
    
    (var-set total-pool-funds (+ (var-get total-pool-funds) premium))
    (var-set total-policies (+ (var-get total-policies) u1))
    (var-set next-policy-id (+ policy-id u1))
    
    (map-set pool-contributions tx-sender
      (+ (get-user-contribution tx-sender) premium))
    
    (let ((current-holder (get-user-policies tx-sender)))
      (map-set policy-holders tx-sender {
        policy-count: (+ (get policy-count current-holder) u1),
        total-premiums-paid: (+ (get total-premiums-paid current-holder) premium)
      }))
    
    (ok policy-id)
  )
)

(define-public (file-claim (policy-id uint) (amount uint) (description (string-utf8 256)))
  (let (
    (policy (unwrap! (get-policy policy-id) ERR-POLICY-NOT-FOUND))
    (claim-id (var-get next-claim-id))
    (expires-at (+ (get-block-height) u1440))
  )
    (asserts! (is-eq tx-sender (get owner policy)) ERR-UNAUTHORIZED)
    (asserts! (get active policy) ERR-INVALID-POLICY)
    (asserts! (< (get-block-height) (get expires-at policy)) ERR-POLICY-EXPIRED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get coverage-amount policy)) ERR-INVALID-AMOUNT)
    
    (map-set claims claim-id {
      policy-id: policy-id,
      claimant: tx-sender,
      amount: amount,
      description: description,
      created-at: (get-block-height),
      expires-at: expires-at,
      votes-for: u0,
      votes-against: u0,
      total-voters: u0,
      processed: false,
      approved: false
    })
    
    (var-set next-claim-id (+ claim-id u1))
    (ok claim-id)
  )
)

(define-public (vote-on-claim (claim-id uint) (approve bool))
  (let (
    (claim (unwrap! (get-claim claim-id) ERR-CLAIM-NOT-FOUND))
    (voter-key {claim-id: claim-id, voter: tx-sender})
  )
    (asserts! (not (has-voted claim-id tx-sender)) ERR-ALREADY-VOTED)
    (asserts! (< (get-block-height) (get expires-at claim)) ERR-CLAIM-EXPIRED)
    (asserts! (not (get processed claim)) ERR-CLAIM-ALREADY-PROCESSED)
    (asserts! (> (get-user-contribution tx-sender) u0) ERR-UNAUTHORIZED)
    
    (map-set claim-votes voter-key {voted: true, vote: approve})
    
    (let (
      (updated-claim (merge claim {
        votes-for: (if approve (+ (get votes-for claim) u1) (get votes-for claim)),
        votes-against: (if approve (get votes-against claim) (+ (get votes-against claim) u1)),
        total-voters: (+ (get total-voters claim) u1)
      }))
    )
      (map-set claims claim-id updated-claim)
      (ok true)
    )
  )
)

(define-public (process-claim (claim-id uint))
  (let (
    (claim (unwrap! (get-claim claim-id) ERR-CLAIM-NOT-FOUND))
    (total-votes (get total-voters claim))
    (votes-for (get votes-for claim))
    (votes-against (get votes-against claim))
    (approval-threshold (/ total-votes u2))
  )
    (asserts! (>= (get-block-height) (get expires-at claim)) ERR-CLAIM-EXPIRED)
    (asserts! (not (get processed claim)) ERR-CLAIM-ALREADY-PROCESSED)
    (asserts! (> total-votes u0) ERR-INVALID-POLICY)
    
    (let (
      (approved (> votes-for approval-threshold))
      (payout-amount (get amount claim))
    )
      (map-set claims claim-id (merge claim {
        processed: true,
        approved: approved
      }))
      
      (if approved
        (begin
          (asserts! (>= (var-get total-pool-funds) payout-amount) ERR-INSUFFICIENT-FUNDS)
          (try! (as-contract (stx-transfer? payout-amount tx-sender (get claimant claim))))
          (var-set total-pool-funds (- (var-get total-pool-funds) payout-amount))
          (ok {approved: true, payout: payout-amount})
        )
        (ok {approved: false, payout: u0})
      )
    )
  )
)

(define-public (contribute-to-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (stx-get-balance tx-sender) amount) ERR-INSUFFICIENT-FUNDS)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (var-set total-pool-funds (+ (var-get total-pool-funds) amount))
    (map-set pool-contributions tx-sender
      (+ (get-user-contribution tx-sender) amount))
    
    (ok amount)
  )
)

(define-public (cancel-policy (policy-id uint))
  (let (
    (policy (unwrap! (get-policy policy-id) ERR-POLICY-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get owner policy)) ERR-UNAUTHORIZED)
    (asserts! (get active policy) ERR-INVALID-POLICY)
    
    (map-set policies policy-id (merge policy {active: false}))
    (ok true)
  )
)

(define-public (extend-policy (policy-id uint) (additional-blocks uint))
  (let (
    (policy (unwrap! (get-policy policy-id) ERR-POLICY-NOT-FOUND))
    (additional-premium (calculate-premium (get coverage-amount policy)))
  )
    (asserts! (is-eq tx-sender (get owner policy)) ERR-UNAUTHORIZED)
    (asserts! (get active policy) ERR-INVALID-POLICY)
    (asserts! (> additional-blocks u0) ERR-INVALID-POLICY)
    (asserts! (>= (stx-get-balance tx-sender) additional-premium) ERR-INSUFFICIENT-FUNDS)
    
    (try! (stx-transfer? additional-premium tx-sender (as-contract tx-sender)))
    
    (map-set policies policy-id (merge policy {
      expires-at: (+ (get expires-at policy) additional-blocks)
    }))
    
    (var-set total-pool-funds (+ (var-get total-pool-funds) additional-premium))
    (map-set pool-contributions tx-sender
      (+ (get-user-contribution tx-sender) additional-premium))
    
    (ok true)
  )
)

(define-read-only (get-claim-status (claim-id uint))
  (let (
    (claim (unwrap! (get-claim claim-id) ERR-CLAIM-NOT-FOUND))
  )
    (ok {
      processed: (get processed claim),
      approved: (get approved claim),
      votes-for: (get votes-for claim),
      votes-against: (get votes-against claim),
      total-voters: (get total-voters claim),
      expires-at: (get expires-at claim)
    })
  )
)
