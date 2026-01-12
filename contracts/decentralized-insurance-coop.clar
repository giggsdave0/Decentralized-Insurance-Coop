(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_FUNDS (err u101))
(define-constant ERR_ALREADY_MEMBER (err u102))
(define-constant ERR_NOT_MEMBER (err u103))
(define-constant ERR_CLAIM_NOT_FOUND (err u104))
(define-constant ERR_ALREADY_VOTED (err u105))
(define-constant ERR_CLAIM_EXPIRED (err u106))
(define-constant ERR_CLAIM_NOT_ACTIVE (err u107))
(define-constant ERR_INVALID_AMOUNT (err u108))
(define-constant ERR_VOTING_PERIOD_ENDED (err u109))
(define-constant ERR_WITHDRAWAL_TOO_EARLY (err u110))
(define-constant ERR_ALREADY_WITHDRAWN (err u111))
(define-constant ERR_NO_DIVIDEND_AVAILABLE (err u112))
(define-constant ERR_DIVIDEND_ALREADY_CLAIMED (err u113))
(define-constant ERR_DISTRIBUTION_NOT_ACTIVE (err u114))
(define-constant ERR_NO_PENDING_OWNER (err u115))
(define-constant ERR_NOT_PENDING_OWNER (err u116))
(define-constant ERR_CONTRACT_PAUSED (err u117))

(define-constant MINIMUM_PREMIUM u1000000)
(define-constant VOTING_PERIOD u144)
(define-constant QUORUM_PERCENTAGE u60)
(define-constant APPROVAL_THRESHOLD u70)
(define-constant MINIMUM_MEMBERSHIP_PERIOD u1008)
(define-constant BASE_REFUND_PERCENTAGE u60)
(define-constant LOYALTY_BONUS_PER_YEAR u5)
(define-constant SURPLUS_THRESHOLD_MULTIPLIER u3)
(define-constant DIVIDEND_POOL_PERCENTAGE u20)
(define-constant MAX_CLAIMS_FOR_DIVIDEND u2)

(define-data-var total-members uint u0)
(define-data-var total-pool uint u0)
(define-data-var claim-counter uint u0)
(define-data-var contract-owner principal tx-sender)
(define-data-var pending-owner (optional principal) none)
(define-data-var dividend-round uint u0)
(define-data-var current-dividend-pool uint u0)
(define-data-var dividend-distribution-active bool false)
(define-data-var is-paused bool false)

(define-map members
  { member: principal }
  {
    premium-paid: uint,
    join-block: uint,
    is-active: bool,
    claims-filed: uint
  }
)

(define-map claims
  { claim-id: uint }
  {
    claimant: principal,
    amount: uint,
    description: (string-ascii 256),
    created-at: uint,
    status: (string-ascii 20),
    votes-for: uint,
    votes-against: uint,
    total-votes: uint
  }
)

(define-map claim-votes
  { claim-id: uint, voter: principal }
  { vote: bool, block-height: uint }
)

(define-map dividend-claims
  { member: principal, round: uint }
  { claimed: bool, amount: uint }
)

(define-private (is-member (member principal))
  (match (map-get? members { member: member })
    member-data (get is-active member-data)
    false
  )
)

(define-private (get-member-premium (member principal))
  (match (map-get? members { member: member })
    member-data (get premium-paid member-data)
    u0
  )
)

(define-private (calculate-voting-weight (member principal))
  (let ((premium (get-member-premium member)))
    (if (>= premium MINIMUM_PREMIUM)
      (/ premium MINIMUM_PREMIUM)
      u0
    )
  )
)

(define-private (has-voted (claim-id uint) (voter principal))
  (is-some (map-get? claim-votes { claim-id: claim-id, voter: voter }))
)

(define-private (is-voting-active (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim-data
      (let ((created-at (get created-at claim-data))
            (current-block stacks-block-height))
        (and 
          (is-eq (get status claim-data) "active")
          (<= current-block (+ created-at VOTING_PERIOD))
        )
      )
    false
  )
)

(define-private (calculate-quorum-requirement)
  (let ((total (var-get total-members)))
    (/ (* total QUORUM_PERCENTAGE) u100)
  )
)

(define-private (meets-approval-threshold (votes-for uint) (total-votes uint))
  (if (> total-votes u0)
    (>= (/ (* votes-for u100) total-votes) APPROVAL_THRESHOLD)
    false
  )
)

(define-public (join-coop (premium uint))
  (let ((sender tx-sender))
    (asserts! (>= premium MINIMUM_PREMIUM) ERR_INVALID_AMOUNT)
    (asserts! (not (is-member sender)) ERR_ALREADY_MEMBER)
    (asserts! (>= (stx-get-balance sender) premium) ERR_INSUFFICIENT_FUNDS)
    (asserts! (or (not (var-get is-paused)) (is-eq sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (try! (stx-transfer? premium sender (as-contract tx-sender)))
    
    (map-set members
      { member: sender }
      {
        premium-paid: premium,
        join-block: burn-block-height,
        is-active: true,
        claims-filed: u0
      }
    )
    
    (var-set total-members (+ (var-get total-members) u1))
    (var-set total-pool (+ (var-get total-pool) premium))
    
    (ok true)
  )
)

(define-public (file-claim (amount uint) (description (string-ascii 256)))
  (let ((sender tx-sender)
        (new-claim-id (+ (var-get claim-counter) u1)))
    
    (asserts! (is-member sender) ERR_NOT_MEMBER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount (var-get total-pool)) ERR_INSUFFICIENT_FUNDS)
    (asserts! (or (not (var-get is-paused)) (is-eq sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (map-set claims
      { claim-id: new-claim-id }
      {
        claimant: sender,
        amount: amount,
        description: description,
        created-at: burn-block-height,
        status: "active",
        votes-for: u0,
        votes-against: u0,
        total-votes: u0
      }
    )
    
    (map-set members
      { member: sender }
      (merge 
        (unwrap-panic (map-get? members { member: sender }))
        { claims-filed: (+ (unwrap-panic (get claims-filed (map-get? members { member: sender }))) u1) }
      )
    )
    
    (var-set claim-counter new-claim-id)
    
    (ok new-claim-id)
  )
)

(define-public (vote-on-claim (claim-id uint) (vote bool))
  (let ((sender tx-sender)
        (voting-weight (calculate-voting-weight sender)))
    
    (asserts! (is-member sender) ERR_NOT_MEMBER)
    (asserts! (> voting-weight u0) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (map-get? claims { claim-id: claim-id })) ERR_CLAIM_NOT_FOUND)
    (asserts! (is-voting-active claim-id) ERR_VOTING_PERIOD_ENDED)
    (asserts! (not (has-voted claim-id sender)) ERR_ALREADY_VOTED)
    (asserts! (or (not (var-get is-paused)) (is-eq sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (let ((claim-data (unwrap-panic (map-get? claims { claim-id: claim-id }))))
      (map-set claim-votes
        { claim-id: claim-id, voter: sender }
        { vote: vote, block-height: burn-block-height }
      )
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim-data
          {
            votes-for: (if vote 
              (+ (get votes-for claim-data) voting-weight) 
              (get votes-for claim-data)),
            votes-against: (if vote 
              (get votes-against claim-data) 
              (+ (get votes-against claim-data) voting-weight)),
            total-votes: (+ (get total-votes claim-data) voting-weight)
          }
        )
      )
      
      (ok true)
    )
  )
)

(define-public (process-claim (claim-id uint))
  (let ((claim-data-opt (map-get? claims { claim-id: claim-id })))
    (asserts! (is-some claim-data-opt) ERR_CLAIM_NOT_FOUND)
    (asserts! (or (not (var-get is-paused)) (is-eq tx-sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (let ((claim-data (unwrap-panic claim-data-opt))
          (created-at (get created-at claim-data))
          (current-block burn-block-height)
          (votes-for (get votes-for claim-data))
          (total-votes (get total-votes claim-data))
          (amount (get amount claim-data))
          (claimant (get claimant claim-data)))
      
      (asserts! (is-eq (get status claim-data) "active") ERR_CLAIM_NOT_ACTIVE)
      (asserts! (> current-block (+ created-at VOTING_PERIOD)) ERR_VOTING_PERIOD_ENDED)
      (asserts! (>= total-votes (calculate-quorum-requirement)) ERR_NOT_AUTHORIZED)
      
      (if (meets-approval-threshold votes-for total-votes)
        (begin
          (asserts! (>= (var-get total-pool) amount) ERR_INSUFFICIENT_FUNDS)
          (try! (as-contract (stx-transfer? amount tx-sender claimant)))
          (var-set total-pool (- (var-get total-pool) amount))
          (map-set claims
            { claim-id: claim-id }
            (merge claim-data { status: "approved" })
          )
          (ok "approved")
        )
        (begin
          (map-set claims
            { claim-id: claim-id }
            (merge claim-data { status: "rejected" })
          )
          (ok "rejected")
        )
      )
    )
  )
)

(define-public (boost-premium (additional-premium uint))
  (let ((sender tx-sender))
    (asserts! (is-member sender) ERR_NOT_MEMBER)
    (asserts! (>= additional-premium MINIMUM_PREMIUM) ERR_INVALID_AMOUNT)
    (asserts! (>= (stx-get-balance sender) additional-premium) ERR_INSUFFICIENT_FUNDS)
    (asserts! (or (not (var-get is-paused)) (is-eq sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (try! (stx-transfer? additional-premium sender (as-contract tx-sender)))
    
    (let ((current-member-data (unwrap-panic (map-get? members { member: sender })))
          (current-premium (get premium-paid current-member-data))
          (new-premium (+ current-premium additional-premium)))
      
      (map-set members
        { member: sender }
        (merge current-member-data { premium-paid: new-premium })
      )
      
      (var-set total-pool (+ (var-get total-pool) additional-premium))
      
      (ok new-premium)
    )
  )
)

(define-private (calculate-membership-years (join-block uint) (current-block uint))
  (let ((blocks-elapsed (- current-block join-block))
        (blocks-per-year u52560))
    (/ blocks-elapsed blocks-per-year)
  )
)

(define-private (calculate-refund-amount (member principal))
  (match (map-get? members { member: member })
    member-data
      (let ((premium-paid (get premium-paid member-data))
            (join-block (get join-block member-data))
            (claims-filed (get claims-filed member-data))
            (current-block burn-block-height)
            (membership-years (calculate-membership-years join-block current-block))
            (loyalty-bonus (if (<= (* membership-years LOYALTY_BONUS_PER_YEAR) u25) 
                         (* membership-years LOYALTY_BONUS_PER_YEAR) 
                         u25))
            (refund-percentage (+ BASE_REFUND_PERCENTAGE loyalty-bonus))
            (base-refund (/ (* premium-paid refund-percentage) u100))
            (claim-penalty (/ (* claims-filed u50000) u1)))
        (if (>= base-refund claim-penalty)
          (- base-refund claim-penalty)
          u0))
    u0
  )
)

(define-private (can-withdraw (member principal))
  (match (map-get? members { member: member })
    member-data
      (let ((join-block (get join-block member-data))
            (current-block burn-block-height)
            (membership-period (- current-block join-block)))
        (and 
          (get is-active member-data)
          (>= membership-period MINIMUM_MEMBERSHIP_PERIOD)))
    false
  )
)

(define-public (withdraw-from-coop)
  (let ((sender tx-sender))
    (asserts! (is-member sender) ERR_NOT_MEMBER)
    (asserts! (can-withdraw sender) ERR_WITHDRAWAL_TOO_EARLY)
    (asserts! (or (not (var-get is-paused)) (is-eq sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (let ((refund-amount (calculate-refund-amount sender)))
      (asserts! (> refund-amount u0) ERR_INVALID_AMOUNT)
      (asserts! (>= (var-get total-pool) refund-amount) ERR_INSUFFICIENT_FUNDS)
      
      (try! (as-contract (stx-transfer? refund-amount tx-sender sender)))
      
      (map-set members
        { member: sender }
        (merge 
          (unwrap-panic (map-get? members { member: sender }))
          { is-active: false }
        )
      )
      
      (var-set total-members (- (var-get total-members) u1))
      (var-set total-pool (- (var-get total-pool) refund-amount))
      
      (ok refund-amount)
    )
  )
)

(define-private (calculate-total-contributed-premiums)
  (let ((total-premiums u0))
    (var-get total-pool)
  )
)

(define-private (is-eligible-for-dividend (member principal))
  (match (map-get? members { member: member })
    member-data
      (and 
        (get is-active member-data)
        (<= (get claims-filed member-data) MAX_CLAIMS_FOR_DIVIDEND))
    false
  )
)

(define-private (calculate-member-dividend-share (member principal) (total-dividend-pool uint))
  (match (map-get? members { member: member })
    member-data
      (let ((member-premium (get premium-paid member-data))
            (total-pool-amount (var-get total-pool)))
        (if (> total-pool-amount u0)
          (/ (* member-premium total-dividend-pool) total-pool-amount)
          u0))
    u0
  )
)

(define-public (trigger-dividend-distribution)
  (let ((current-pool (var-get total-pool))
        (total-members-count (var-get total-members))
        (minimum-threshold (* (* total-members-count MINIMUM_PREMIUM) SURPLUS_THRESHOLD_MULTIPLIER)))
    
    (asserts! (not (var-get dividend-distribution-active)) ERR_DISTRIBUTION_NOT_ACTIVE)
    (asserts! (>= current-pool minimum-threshold) ERR_INSUFFICIENT_FUNDS)
    (asserts! (or (not (var-get is-paused)) (is-eq tx-sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (let ((surplus-amount (- current-pool minimum-threshold))
          (dividend-pool (/ (* surplus-amount DIVIDEND_POOL_PERCENTAGE) u100)))
      
      (asserts! (> dividend-pool u0) ERR_INVALID_AMOUNT)
      
      (var-set dividend-round (+ (var-get dividend-round) u1))
      (var-set current-dividend-pool dividend-pool)
      (var-set dividend-distribution-active true)
      (var-set total-pool (- current-pool dividend-pool))
      
      (ok dividend-pool)
    )
  )
)

(define-public (claim-dividend)
  (let ((sender tx-sender)
        (current-round (var-get dividend-round)))
    
    (asserts! (var-get dividend-distribution-active) ERR_DISTRIBUTION_NOT_ACTIVE)
    (asserts! (is-member sender) ERR_NOT_MEMBER)
    (asserts! (is-eligible-for-dividend sender) ERR_NOT_AUTHORIZED)
    (asserts! (or (not (var-get is-paused)) (is-eq sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (let ((already-claimed (map-get? dividend-claims { member: sender, round: current-round })))
      (asserts! (is-none already-claimed) ERR_DIVIDEND_ALREADY_CLAIMED)
      
      (let ((dividend-share (calculate-member-dividend-share sender (var-get current-dividend-pool))))
        (asserts! (> dividend-share u0) ERR_NO_DIVIDEND_AVAILABLE)
        (asserts! (>= (var-get current-dividend-pool) dividend-share) ERR_INSUFFICIENT_FUNDS)
        
        (try! (as-contract (stx-transfer? dividend-share tx-sender sender)))
        
        (map-set dividend-claims
          { member: sender, round: current-round }
          { claimed: true, amount: dividend-share }
        )
        
        (var-set current-dividend-pool (- (var-get current-dividend-pool) dividend-share))
        
        (ok dividend-share)
      )
    )
  )
)

(define-public (finalize-dividend-distribution)
  (begin
    (asserts! (var-get dividend-distribution-active) ERR_DISTRIBUTION_NOT_ACTIVE)
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_NOT_AUTHORIZED)
    (asserts! (or (not (var-get is-paused)) (is-eq tx-sender (var-get contract-owner))) ERR_CONTRACT_PAUSED)
    
    (let ((remaining-pool (var-get current-dividend-pool)))
      (var-set total-pool (+ (var-get total-pool) remaining-pool))
      (var-set current-dividend-pool u0)
      (var-set dividend-distribution-active false)
      
      (ok remaining-pool)
    )
  )
)

(define-read-only (get-member-info (member principal))
  (map-get? members { member: member })
)

(define-read-only (get-claim-info (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-vote-info (claim-id uint) (voter principal))
  (map-get? claim-votes { claim-id: claim-id, voter: voter })
)

(define-read-only (get-pool-info)
  {
    total-members: (var-get total-members),
    total-pool: (var-get total-pool),
    total-claims: (var-get claim-counter)
  }
)

(define-read-only (check-member-status (member principal))
  (is-member member)
)

(define-read-only (get-voting-weight (member principal))
  (calculate-voting-weight member)
)

(define-read-only (check-voting-status (claim-id uint))
  (is-voting-active claim-id)
)

(define-read-only (get-quorum-requirement)
  (calculate-quorum-requirement)
)

(define-read-only (check-withdrawal-eligibility (member principal))
  (can-withdraw member)
)

(define-read-only (get-potential-refund (member principal))
  (calculate-refund-amount member)
)

(define-read-only (get-membership-duration (member principal))
  (match (map-get? members { member: member })
    member-data
      (let ((join-block (get join-block member-data))
            (current-block burn-block-height))
        (- current-block join-block))
    u0
  )
)

(define-read-only (get-dividend-info)
  {
    current-round: (var-get dividend-round),
    dividend-pool: (var-get current-dividend-pool),
    distribution-active: (var-get dividend-distribution-active)
  }
)

(define-read-only (check-dividend-eligibility (member principal))
  (is-eligible-for-dividend member)
)

(define-read-only (get-potential-dividend (member principal))
  (if (var-get dividend-distribution-active)
    (calculate-member-dividend-share member (var-get current-dividend-pool))
    u0
  )
)

(define-read-only (check-dividend-claimed (member principal) (round uint))
  (map-get? dividend-claims { member: member, round: round })
)

(define-public (propose-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_NOT_AUTHORIZED)
    (var-set pending-owner (some new-owner))
    (ok true)
  )
)

(define-public (accept-ownership)
  (let ((p (var-get pending-owner)))
    (asserts! (is-some p) ERR_NO_PENDING_OWNER)
    (asserts! (is-eq tx-sender (unwrap-panic p)) ERR_NOT_PENDING_OWNER)
    (var-set contract-owner tx-sender)
    (var-set pending-owner none)
    (ok true)
  )
)

(define-public (cancel-ownership-proposal)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_NOT_AUTHORIZED)
    (var-set pending-owner none)
    (ok true)
  )
)

(define-read-only (get-owner-info)
  {
    owner: (var-get contract-owner),
    pending: (var-get pending-owner)
  }
)

(define-read-only (get-pause-status)
  (var-get is-paused)
)

(define-public (pause)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_NOT_AUTHORIZED)
    (var-set is-paused true)
    (ok true)
  )
)

(define-public (resume)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_NOT_AUTHORIZED)
    (var-set is-paused false)
    (ok true)
  )
)
