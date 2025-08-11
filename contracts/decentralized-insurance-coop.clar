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

(define-constant MINIMUM_PREMIUM u1000000)
(define-constant VOTING_PERIOD u144)
(define-constant QUORUM_PERCENTAGE u60)
(define-constant APPROVAL_THRESHOLD u70)

(define-data-var total-members uint u0)
(define-data-var total-pool uint u0)
(define-data-var claim-counter uint u0)
(define-data-var contract-owner principal tx-sender)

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
