(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ALREADY_REGISTERED (err u101))
(define-constant ERR_NOT_REGISTERED (err u102))
(define-constant ERR_INSUFFICIENT_STAKE (err u103))
(define-constant ERR_INVALID_PRICE (err u104))
(define-constant ERR_REPORT_TOO_OLD (err u105))
(define-constant ERR_ALREADY_REPORTED (err u106))
(define-constant ERR_NO_CONSENSUS (err u107))

(define-constant MIN_STAKE u1000000)
(define-constant SLASHING_PENALTY u500000)
(define-constant REPORT_WINDOW u144)
(define-constant MIN_REPORTERS u3)
(define-constant DEVIATION_THRESHOLD u1000)

(define-constant ACCURACY_WEIGHT u40)
(define-constant CONSISTENCY_WEIGHT u30)
(define-constant RELIABILITY_WEIGHT u30)
(define-constant MAX_SCORE u100)
(define-constant PERFECT_DEVIATION u0)

(define-constant ERR_NO_BOUNTY_AVAILABLE (err u108))
(define-constant ERR_BELOW_THRESHOLD (err u109))
(define-constant MIN_PERFORMANCE_SCORE u70)
(define-constant BOUNTY_CLAIM_COOLDOWN u1008)

(define-data-var bounty-pool uint u0)
(define-data-var total-bounties-paid uint u0)

(define-data-var contract-owner principal tx-sender)
(define-data-var round-counter uint u0)

(define-map reporters principal {
  stake: uint,
  last-report: uint,
  slash-count: uint,
  is-active: bool
})

(define-map price-reports {reporter: principal, round: uint} {
  price: uint,
  timestamp: uint,
  commodity: (string-ascii 32)
})

(define-map commodity-prices (string-ascii 32) {
  price: uint,
  last-update: uint,
  round: uint,
  report-count: uint
})

(define-map round-reports uint {
  commodity: (string-ascii 32),
  reports: (list 10 {reporter: principal, price: uint}),
  finalized: bool
})

(define-read-only (get-contract-owner)
  (var-get contract-owner))

(define-read-only (get-reporter (reporter principal))
  (map-get? reporters reporter))

(define-read-only (get-commodity-price (commodity (string-ascii 32)))
  (map-get? commodity-prices commodity))

(define-read-only (get-current-round)
  (var-get round-counter))

(define-read-only (is-reporter-active (reporter principal))
  (match (map-get? reporters reporter)
    reporter-data (get is-active reporter-data)
    false))

(define-private (calculate-average (prices (list 10 uint)))
  (let ((sum (fold + prices u0))
        (len (len prices)))
    (if (> len u0)
      (/ sum len)
      u0)))

(define-read-only (calculate-median (prices (list 10 uint)))
  (calculate-average prices))

(define-public (register-reporter)
  (let ((stake-amount (stx-get-balance tx-sender)))
    (asserts! (>= stake-amount MIN_STAKE) ERR_INSUFFICIENT_STAKE)
    (asserts! (is-none (map-get? reporters tx-sender)) ERR_ALREADY_REGISTERED)
    (try! (stx-transfer? MIN_STAKE tx-sender (as-contract tx-sender)))
    (map-set reporters tx-sender {
      stake: MIN_STAKE,
      last-report: u0,
      slash-count: u0,
      is-active: true
    })
    (ok true)))

(define-public (submit-price-report (commodity (string-ascii 32)) (price uint))
  (let ((reporter tx-sender)
        (current-round (var-get round-counter))
        (current-height burn-block-height))
    (asserts! (is-some (map-get? reporters reporter)) ERR_NOT_REGISTERED)
    (asserts! (> price u0) ERR_INVALID_PRICE)
    (asserts! (is-reporter-active reporter) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? price-reports {reporter: reporter, round: current-round})) ERR_ALREADY_REPORTED)
    
    (map-set price-reports {reporter: reporter, round: current-round} {
      price: price,
      timestamp: current-height,
      commodity: commodity
    })
    
    (map-set reporters reporter 
      (merge (unwrap-panic (map-get? reporters reporter)) {last-report: current-height}))
    
    (match (map-get? round-reports current-round)
      round-data 
        (let ((current-reports (get reports round-data)))
          (if (< (len current-reports) u10)
            (map-set round-reports current-round
              (merge round-data {reports: (unwrap-panic (as-max-len? (append current-reports {reporter: reporter, price: price}) u10))}))
            false))
      (map-set round-reports current-round {
        commodity: commodity,
        reports: (list {reporter: reporter, price: price}),
        finalized: false
      }))
    
    (ok true)))

(define-public (finalize-round (commodity (string-ascii 32)))
  (let ((current-round (var-get round-counter))
        (round-data (unwrap! (map-get? round-reports current-round) ERR_NO_CONSENSUS)))
    (asserts! (is-eq (get commodity round-data) commodity) ERR_INVALID_PRICE)
    (asserts! (not (get finalized round-data)) ERR_ALREADY_REPORTED)
    (asserts! (>= (len (get reports round-data)) MIN_REPORTERS) ERR_NO_CONSENSUS)
    
    (let ((prices (map get-price-from-report (get reports round-data)))
          (median-price (calculate-median prices)))
      
      (map-set commodity-prices commodity {
        price: median-price,
        last-update: burn-block-height,
        round: current-round,
        report-count: (len (get reports round-data))
      })
      
      (map-set round-reports current-round
        (merge round-data {finalized: true}))
      
      (var-set round-counter (+ current-round u1))
      (ok median-price))))

(define-private (get-price-from-report (report {reporter: principal, price: uint}))
  (get price report))

(define-public (withdraw-stake)
  (let ((reporter tx-sender)
        (reporter-data (unwrap! (map-get? reporters reporter) ERR_NOT_REGISTERED)))
    (asserts! (not (get is-active reporter-data)) ERR_UNAUTHORIZED)
    (try! (as-contract (stx-transfer? (get stake reporter-data) tx-sender reporter)))
    (map-delete reporters reporter)
    (ok (get stake reporter-data))))

(define-public (deactivate-reporter)
  (let ((reporter tx-sender)
        (reporter-data (unwrap! (map-get? reporters reporter) ERR_NOT_REGISTERED)))
    (map-set reporters reporter (merge reporter-data {is-active: false}))
    (ok true)))


(define-map reputation-scores principal {
  score: uint,
  total-reports: uint,
  accurate-reports: uint,
  last-calculation: uint
})

(define-read-only (get-reputation-score (reporter principal))
  (map-get? reputation-scores reporter))

(define-read-only (calculate-reputation (reporter principal))
  (match (map-get? reporters reporter)
    reporter-data
      (let (
        (total-reports (match (map-get? reputation-scores reporter)
          rep-data (get total-reports rep-data)
          u1))
        (accurate-reports (match (map-get? reputation-scores reporter)
          rep-data (get accurate-reports rep-data)
          u0))
        (slash-count (get slash-count reporter-data))
        (accuracy-score (if (> total-reports u0)
          (/ (* (/ (* accurate-reports u100) total-reports) ACCURACY_WEIGHT) u100)
          u0))
        (consistency-score (if (> total-reports u10)
          CONSISTENCY_WEIGHT
          (/ (* total-reports CONSISTENCY_WEIGHT) u10)))
        (reliability-score (if (is-eq slash-count u0)
          RELIABILITY_WEIGHT
          (if (> slash-count u5)
            u0
            (/ (* (- u5 slash-count) RELIABILITY_WEIGHT) u5))))
        (final-score (+ (+ accuracy-score consistency-score) reliability-score))
      )
      (ok final-score))
    ERR_NOT_REGISTERED))

(define-public (update-reputation-score (reporter principal) (was-accurate bool))
  (let (
    (current-data (map-get? reputation-scores reporter))
    (new-total (+ (match current-data data (get total-reports data) u0) u1))
    (new-accurate (+ (match current-data data (get accurate-reports data) u0) (if was-accurate u1 u0)))
  )
  (map-set reputation-scores reporter {
    score: (unwrap-panic (calculate-reputation reporter)),
    total-reports: new-total,
    accurate-reports: new-accurate,
    last-calculation: burn-block-height
  })
  (ok true)))

(define-read-only (get-top-reporters (reporters-list (list 10 principal)))
  (map get-reporter-with-score reporters-list))

(define-private (get-reporter-with-score (reporter principal))
  {
    reporter: reporter,
    score: (match (get-reputation-score reporter)
      rep-data (get score rep-data)
      u0)
  })


(define-map bounty-claims principal {
  total-claimed: uint,
  last-claim: uint,
  claim-count: uint
})

(define-read-only (get-bounty-pool)
  (ok (var-get bounty-pool)))

(define-read-only (get-bounty-claims (reporter principal))
  (ok (map-get? bounty-claims reporter)))

(define-read-only (calculate-bounty-amount (reporter principal))
  (match (calculate-reputation reporter)
    reputation-score
      (if (>= reputation-score MIN_PERFORMANCE_SCORE)
        (let ((pool (var-get bounty-pool))
              (performance-multiplier (- reputation-score MIN_PERFORMANCE_SCORE))
              (base-reward (/ pool u100)))
          (ok (/ (* base-reward performance-multiplier) u30)))
        (ok u0))
    error-response (err error-response)))

(define-public (fund-bounty-pool (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set bounty-pool (+ (var-get bounty-pool) amount))
    (ok (var-get bounty-pool))))

(define-public (claim-bounty-reward)
  (let ((reporter tx-sender)
        (current-height burn-block-height)
        (reward-amount (unwrap! (calculate-bounty-amount reporter) ERR_BELOW_THRESHOLD))
        (claim-data (map-get? bounty-claims reporter))
        (last-claim-height (match claim-data data (get last-claim data) u0)))
    
    (asserts! (is-some (map-get? reporters reporter)) ERR_NOT_REGISTERED)
    (asserts! (is-reporter-active reporter) ERR_UNAUTHORIZED)
    (asserts! (> reward-amount u0) ERR_BELOW_THRESHOLD)
    (asserts! (>= (- current-height last-claim-height) BOUNTY_CLAIM_COOLDOWN) ERR_REPORT_TOO_OLD)
    (asserts! (>= (var-get bounty-pool) reward-amount) ERR_NO_BOUNTY_AVAILABLE)
    
    (try! (as-contract (stx-transfer? reward-amount tx-sender reporter)))
    (var-set bounty-pool (- (var-get bounty-pool) reward-amount))
    (var-set total-bounties-paid (+ (var-get total-bounties-paid) reward-amount))
    
    (map-set bounty-claims reporter {
      total-claimed: (+ (match claim-data data (get total-claimed data) u0) reward-amount),
      last-claim: current-height,
      claim-count: (+ (match claim-data data (get claim-count data) u0) u1)
    })
    
    (ok reward-amount)))

(define-read-only (get-total-bounties-paid)
  (ok (var-get total-bounties-paid)))