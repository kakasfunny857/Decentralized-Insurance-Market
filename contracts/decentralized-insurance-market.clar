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
(define-constant ERR-INSUFFICIENT-STAKE (err u411))
(define-constant ERR-STAKE-LOCKED (err u412))
(define-constant ERR-PAUSED (err u413))

(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-pool-funds uint u0)
(define-data-var total-policies uint u0)
(define-data-var total-claims-paid uint u0)
(define-data-var base-premium-rate uint u5)
(define-data-var annual-yield-rate uint u8)
(define-data-var total-staked-amount uint u0)
(define-data-var min-stake-duration uint u1440)
(define-data-var paused bool false)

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

(define-map user-risk-scores
  principal
  {
    total-claims-filed: uint,
    total-claims-approved: uint,
    total-amount-claimed: uint,
    risk-multiplier: uint
  }
)

(define-map liquidity-stakes
  principal
  {
    staked-amount: uint,
    stake-start-block: uint,
    last-claim-block: uint,
    total-yield-earned: uint,
    locked: bool
  }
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

(define-read-only (get-paused)
  (var-get paused)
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

(define-read-only (get-user-risk-score (user principal))
  (default-to 
    {total-claims-filed: u0, total-claims-approved: u0, total-amount-claimed: u0, risk-multiplier: u100}
    (map-get? user-risk-scores user))
)

(define-read-only (calculate-pool-utilization-rate)
  (let (
    (total-funds (var-get total-pool-funds))
    (total-paid (var-get total-claims-paid))
  )
    (if (is-eq total-funds u0)
      u0
      (/ (* total-paid u100) total-funds))
  )
)

(define-read-only (calculate-dynamic-premium (coverage-amount uint) (user principal))
  (let (
    (base-rate (var-get base-premium-rate))
    (pool-utilization (calculate-pool-utilization-rate))
    (user-risk (get-user-risk-score user))
    (risk-multiplier (get risk-multiplier user-risk))
    (pool-adjustment (if (> pool-utilization u50)
                      (+ u100 (- pool-utilization u50))
                      u100))
    (total-multiplier (* pool-adjustment risk-multiplier))
    (base-premium (/ (* coverage-amount base-rate) u100))
  )
    (/ (* base-premium total-multiplier) u10000)
  )
)

(define-read-only (calculate-premium (coverage-amount uint))
  (calculate-dynamic-premium coverage-amount tx-sender)
)

(define-private (update-user-risk-score (user principal) (filed uint) (approved uint) (amount uint))
  (let (
    (current-risk (get-user-risk-score user))
    (new-claims-filed (+ (get total-claims-filed current-risk) filed))
    (new-claims-approved (+ (get total-claims-approved current-risk) approved))
    (new-amount-claimed (+ (get total-amount-claimed current-risk) amount))
    (claim-ratio (if (is-eq new-claims-filed u0) 
                   u0 
                   (/ (* new-claims-approved u100) new-claims-filed)))
    (risk-multiplier (if (is-eq new-claims-filed u0) 
                       u100
                       (if (>= claim-ratio u80)
                         u150
                         (if (>= claim-ratio u60)
                           u125
                           (if (>= claim-ratio u40)
                             u110
                             (if (>= claim-ratio u20)
                               u100
                               u90))))))
  )
    (map-set user-risk-scores user {
      total-claims-filed: new-claims-filed,
      total-claims-approved: new-claims-approved,
      total-amount-claimed: new-amount-claimed,
      risk-multiplier: risk-multiplier
    })
  )
)

(define-public (create-policy (coverage-amount uint) (duration-blocks uint))
  (let (
    (policy-id (var-get next-policy-id))
    (premium (calculate-dynamic-premium coverage-amount tx-sender))
    (expires-at (+ (get-block-height) duration-blocks))
  )
    (asserts! (not (var-get paused)) ERR-PAUSED)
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
    (asserts! (not (var-get paused)) ERR-PAUSED)
    (asserts! (is-eq tx-sender (get owner policy)) ERR-UNAUTHORIZED)
    (asserts! (get active policy) ERR-INVALID-POLICY)
    (asserts! (< (get-block-height) (get expires-at policy)) ERR-POLICY-EXPIRED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get coverage-amount policy)) ERR-INVALID-AMOUNT)
    
    (update-user-risk-score tx-sender u1 u0 u0)
    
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
    (asserts! (not (var-get paused)) ERR-PAUSED)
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
    (asserts! (not (var-get paused)) ERR-PAUSED)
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
          (var-set total-claims-paid (+ (var-get total-claims-paid) payout-amount))
          (update-user-risk-score (get claimant claim) u0 u1 payout-amount)
          (ok {approved: true, payout: payout-amount})
        )
        (ok {approved: false, payout: u0})
      )
    )
  )
)

(define-public (contribute-to-pool (amount uint))
  (begin
    (asserts! (not (var-get paused)) ERR-PAUSED)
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
    (asserts! (not (var-get paused)) ERR-PAUSED)
    (asserts! (is-eq tx-sender (get owner policy)) ERR-UNAUTHORIZED)
    (asserts! (get active policy) ERR-INVALID-POLICY)
    
    (map-set policies policy-id (merge policy {active: false}))
    (ok true)
  )
)

(define-public (extend-policy (policy-id uint) (additional-blocks uint))
  (let (
    (policy (unwrap! (get-policy policy-id) ERR-POLICY-NOT-FOUND))
    (additional-premium (calculate-dynamic-premium (get coverage-amount policy) tx-sender))
  )
    (asserts! (not (var-get paused)) ERR-PAUSED)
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

(define-public (transfer-policy (policy-id uint) (new-owner principal))
  (let (
    (policy (unwrap! (get-policy policy-id) ERR-POLICY-NOT-FOUND))
    (current-owner (get owner policy))
    (current-holder (get-user-policies current-owner))
    (new-holder (get-user-policies new-owner))
  )
    (asserts! (not (var-get paused)) ERR-PAUSED)
    (asserts! (is-eq tx-sender current-owner) ERR-UNAUTHORIZED)
    (asserts! (get active policy) ERR-INVALID-POLICY)
    
    (map-set policies policy-id (merge policy {owner: new-owner}))
    
    (map-set policy-holders current-owner {
      policy-count: (if (> (get policy-count current-holder) u0) (- (get policy-count current-holder) u1) u0),
      total-premiums-paid: (get total-premiums-paid current-holder)
    })
    
    (map-set policy-holders new-owner {
      policy-count: (+ (get policy-count new-holder) u1),
      total-premiums-paid: (get total-premiums-paid new-holder)
    })
    
    (ok true)
  )
)

(define-public (update-base-premium-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (and (>= new-rate u1) (<= new-rate u20)) ERR-INVALID-AMOUNT)
    (var-set base-premium-rate new-rate)
    (ok new-rate)
  )
)

(define-read-only (get-pricing-info (coverage-amount uint) (user principal))
  (let (
    (user-risk (get-user-risk-score user))
    (pool-utilization (calculate-pool-utilization-rate))
    (dynamic-premium (calculate-dynamic-premium coverage-amount user))
    (static-premium (/ (* coverage-amount (var-get base-premium-rate)) u100))
  )
    (ok {
      static-premium: static-premium,
      dynamic-premium: dynamic-premium,
      pool-utilization-rate: pool-utilization,
      user-risk-multiplier: (get risk-multiplier user-risk),
      user-claim-history: {
        total-filed: (get total-claims-filed user-risk),
        total-approved: (get total-claims-approved user-risk),
        total-claimed: (get total-amount-claimed user-risk)
      }
    })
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

(define-read-only (get-stake-info (user principal))
  (default-to 
    {staked-amount: u0, stake-start-block: u0, last-claim-block: u0, total-yield-earned: u0, locked: false}
    (map-get? liquidity-stakes user))
)

(define-read-only (calculate-yield (user principal))
  (let (
    (stake-info (get-stake-info user))
    (staked-amount (get staked-amount stake-info))
    (last-claim (get last-claim-block stake-info))
    (current-block (get-block-height))
    (blocks-elapsed (if (> last-claim u0) (- current-block last-claim) u0))
    (annual-rate (var-get annual-yield-rate))
    (blocks-per-year u52560)
  )
    (if (is-eq staked-amount u0)
      u0
      (/ (* (* staked-amount annual-rate) blocks-elapsed) (* u100 blocks-per-year)))
  )
)

(define-read-only (get-total-staked)
  (var-get total-staked-amount)
)

(define-read-only (get-yield-rate)
  (var-get annual-yield-rate)
)

(define-read-only (calculate-apy (user principal))
  (let (
    (stake-info (get-stake-info user))
    (staked-amount (get staked-amount stake-info))
    (pool-utilization (calculate-pool-utilization-rate))
    (base-rate (var-get annual-yield-rate))
    (bonus (if (> pool-utilization u50) u0 (- u50 pool-utilization)))
    (total-rate (/ (* base-rate (+ u100 bonus)) u100))
  )
    total-rate
  )
)

(define-public (stake-liquidity (amount uint))
  (let (
    (current-stake (get-stake-info tx-sender))
    (existing-amount (get staked-amount current-stake))
    (current-block (get-block-height))
  )
    (asserts! (not (var-get paused)) ERR-PAUSED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (stx-get-balance tx-sender) amount) ERR-INSUFFICIENT-FUNDS)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (if (> existing-amount u0)
      (let (
        (pending-yield (calculate-yield tx-sender))
        (new-amount (+ existing-amount amount))
      )
        (map-set liquidity-stakes tx-sender {
          staked-amount: new-amount,
          stake-start-block: (get stake-start-block current-stake),
          last-claim-block: current-block,
          total-yield-earned: (+ (get total-yield-earned current-stake) pending-yield),
          locked: true
        })
      )
      (map-set liquidity-stakes tx-sender {
        staked-amount: amount,
        stake-start-block: current-block,
        last-claim-block: current-block,
        total-yield-earned: u0,
        locked: true
      })
    )
    
    (var-set total-pool-funds (+ (var-get total-pool-funds) amount))
    (var-set total-staked-amount (+ (var-get total-staked-amount) amount))
    (map-set pool-contributions tx-sender
      (+ (get-user-contribution tx-sender) amount))
    
    (ok amount)
  )
)

(define-public (claim-yield)
  (let (
    (stake-info (get-stake-info tx-sender))
    (staked-amount (get staked-amount stake-info))
    (yield-amount (calculate-yield tx-sender))
    (current-block (get-block-height))
  )
    (asserts! (not (var-get paused)) ERR-PAUSED)
    (asserts! (> staked-amount u0) ERR-INSUFFICIENT-STAKE)
    (asserts! (> yield-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (var-get total-pool-funds) yield-amount) ERR-INSUFFICIENT-FUNDS)
    
    (try! (as-contract (stx-transfer? yield-amount tx-sender tx-sender)))
    
    (map-set liquidity-stakes tx-sender (merge stake-info {
      last-claim-block: current-block,
      total-yield-earned: (+ (get total-yield-earned stake-info) yield-amount)
    }))
    
    (ok yield-amount)
  )
)

(define-public (unstake-liquidity (amount uint))
  (let (
    (stake-info (get-stake-info tx-sender))
    (staked-amount (get staked-amount stake-info))
    (stake-start (get stake-start-block stake-info))
    (current-block (get-block-height))
    (min-duration (var-get min-stake-duration))
    (blocks-staked (- current-block stake-start))
    (pending-yield (calculate-yield tx-sender))
  )
    (asserts! (not (var-get paused)) ERR-PAUSED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= staked-amount amount) ERR-INSUFFICIENT-STAKE)
    (asserts! (>= blocks-staked min-duration) ERR-STAKE-LOCKED)
    (asserts! (>= (var-get total-pool-funds) (+ amount pending-yield)) ERR-INSUFFICIENT-FUNDS)
    
    (let (
      (total-withdrawal (+ amount pending-yield))
      (remaining-stake (- staked-amount amount))
    )
      (try! (as-contract (stx-transfer? total-withdrawal tx-sender tx-sender)))
      
      (if (is-eq remaining-stake u0)
        (map-delete liquidity-stakes tx-sender)
        (map-set liquidity-stakes tx-sender {
          staked-amount: remaining-stake,
          stake-start-block: stake-start,
          last-claim-block: current-block,
          total-yield-earned: (+ (get total-yield-earned stake-info) pending-yield),
          locked: true
        })
      )
      
      (var-set total-pool-funds (- (var-get total-pool-funds) total-withdrawal))
      (var-set total-staked-amount (- (var-get total-staked-amount) amount))
      
      (ok {unstaked: amount, yield: pending-yield})
    )
  )
)

(define-public (update-yield-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (and (>= new-rate u1) (<= new-rate u20)) ERR-INVALID-AMOUNT)
    (var-set annual-yield-rate new-rate)
    (ok new-rate)
  )
)

(define-public (update-min-stake-duration (new-duration uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (>= new-duration u144) ERR-INVALID-AMOUNT)
    (var-set min-stake-duration new-duration)
    (ok new-duration)
  )
)

(define-public (update-paused (new-state bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set paused new-state)
    (ok new-state)
  )
)
