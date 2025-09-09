;; News Validator Smart Contract
;; Handles news submission, validation, and consensus processes
;; Manages decentralized fact-checking and news verification

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MIN_VALIDATORS u3) ;; Minimum validators required for consensus
(define-constant VOTING_PERIOD u144) ;; ~24 hours in blocks (10 min per block)
(define-constant QUORUM_THRESHOLD u66) ;; 66% quorum required
(define-constant STAKE_AMOUNT u1000) ;; Minimum stake for validators

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u3001))
(define-constant ERR_INVALID_NEWS (err u3002))
(define-constant ERR_ALREADY_VOTED (err u3003))
(define-constant ERR_VOTING_ENDED (err u3004))
(define-constant ERR_INSUFFICIENT_STAKE (err u3005))
(define-constant ERR_NOT_VALIDATOR (err u3006))
(define-constant ERR_NEWS_NOT_FOUND (err u3007))
(define-constant ERR_VOTING_ACTIVE (err u3008))
(define-constant ERR_INSUFFICIENT_QUORUM (err u3009))
(define-constant ERR_ALREADY_FINALIZED (err u3010))

;; Data Variables
(define-data-var next-news-id uint u1)
(define-data-var total-news uint u0)
(define-data-var total-validators uint u0)
(define-data-var validation-reward uint u100)
(define-data-var slash-penalty uint u200)

;; News article structure
(define-map news-registry uint {
    title: (string-ascii 100),
    url: (string-ascii 200),
    description: (string-ascii 500),
    category: (string-ascii 30),
    submitter: principal,
    submission-time: uint,
    voting-end-time: uint,
    status: (string-ascii 20), ;; "pending", "verified", "false", "disputed"
    total-votes: uint,
    positive-votes: uint,
    negative-votes: uint,
    finalized: bool
})

;; Validator information
(define-map validators principal {
    stake: uint,
    reputation-score: uint,
    total-validations: uint,
    correct-validations: uint,
    registration-time: uint,
    status: (string-ascii 20), ;; "active", "suspended", "banned"
    specialties: (list 5 (string-ascii 30))
})

;; Individual votes on news articles
(define-map votes {
    news-id: uint,
    validator: principal
} {
    vote: bool, ;; true = verified, false = false news
    evidence: (string-ascii 300),
    timestamp: uint,
    weight: uint ;; Based on validator reputation
})

;; Evidence submissions for news validation
(define-map evidence-submissions uint {
    news-id: uint,
    submitter: principal,
    evidence-type: (string-ascii 20), ;; "source", "expert", "data", "witness"
    evidence-text: (string-ascii 500),
    credibility-rating: uint,
    timestamp: uint
})

;; Dispute tracking
(define-map disputes uint {
    news-id: uint,
    disputer: principal,
    reason: (string-ascii 200),
    stake: uint,
    resolution: (string-ascii 20), ;; "pending", "upheld", "dismissed"
    timestamp: uint
})

;; Consensus tracking
(define-map consensus-results uint {
    total-weight: uint,
    positive-weight: uint,
    negative-weight: uint,
    consensus-reached: bool,
    final-verdict: (string-ascii 20)
})

;; Category-specific validation requirements
(define-map category-requirements (string-ascii 30) {
    min-validators: uint,
    required-specialties: (list 3 (string-ascii 30)),
    evidence-threshold: uint
})

;; Data counters
(define-data-var evidence-counter uint u0)
(define-data-var dispute-counter uint u0)

;; Private Functions

;; Calculate validator weight based on reputation and stake
(define-private (calculate-vote-weight (validator principal))
    (match (map-get? validators validator)
        validator-data
        (let (
            (base-weight u1)
            (reputation (get reputation-score validator-data))
            (stake (get stake validator-data))
        )
            (+ base-weight (/ (+ reputation stake) u1000))
        )
        u1
    )
)

;; Check if voting period is active
(define-private (is-voting-active (news-id uint))
    (match (map-get? news-registry news-id)
        news-data
        (and 
            (not (get finalized news-data))
            (<= block-height (get voting-end-time news-data))
        )
        false
    )
)

;; Check if quorum is reached
(define-private (has-quorum (news-id uint))
    (match (map-get? news-registry news-id)
        news-data
        (let (
            (total-votes (get total-votes news-data))
            (required-votes (/ (* (var-get total-validators) QUORUM_THRESHOLD) u100))
        )
            (>= total-votes required-votes)
        )
        false
    )
)

;; Determine consensus result
(define-private (calculate-consensus (news-id uint))
    (let (
        (positive-weight u0)
        (negative-weight u0)
        (total-weight u0)
    )
        ;; This would iterate through votes and sum weights
        ;; Simplified for demonstration
        (match (map-get? news-registry news-id)
            news-data
            (let (
                (positive-votes (get positive-votes news-data))
                (negative-votes (get negative-votes news-data))
                (verdict (if (> positive-votes negative-votes) "verified" "false"))
            )
                (map-set consensus-results news-id {
                    total-weight: (+ positive-votes negative-votes),
                    positive-weight: positive-votes,
                    negative-weight: negative-votes,
                    consensus-reached: true,
                    final-verdict: verdict
                })
                verdict
            )
            "error"
        )
    )
)

;; Public Functions

;; Register as a validator
(define-public (register-validator 
    (stake uint) 
    (specialties (list 5 (string-ascii 30)))
)
    (begin
        (asserts! (>= stake STAKE_AMOUNT) ERR_INSUFFICIENT_STAKE)
        (asserts! (is-none (map-get? validators tx-sender)) ERR_UNAUTHORIZED)
        
        (map-set validators tx-sender {
            stake: stake,
            reputation-score: u1000, ;; Starting reputation
            total-validations: u0,
            correct-validations: u0,
            registration-time: block-height,
            status: "active",
            specialties: specialties
        })
        
        (var-set total-validators (+ (var-get total-validators) u1))
        (ok true)
    )
)

;; Submit news for validation
(define-public (submit-news 
    (title (string-ascii 100))
    (url (string-ascii 200))
    (description (string-ascii 500))
    (category (string-ascii 30))
)
    (let (
        (news-id (var-get next-news-id))
        (voting-end-time (+ block-height VOTING_PERIOD))
    )
        (asserts! (> (len title) u0) ERR_INVALID_NEWS)
        (asserts! (> (len url) u0) ERR_INVALID_NEWS)
        
        (map-set news-registry news-id {
            title: title,
            url: url,
            description: description,
            category: category,
            submitter: tx-sender,
            submission-time: block-height,
            voting-end-time: voting-end-time,
            status: "pending",
            total-votes: u0,
            positive-votes: u0,
            negative-votes: u0,
            finalized: false
        })
        
        (var-set next-news-id (+ news-id u1))
        (var-set total-news (+ (var-get total-news) u1))
        
        (ok news-id)
    )
)

;; Vote on news validation
(define-public (vote-on-news 
    (news-id uint)
    (vote bool)
    (evidence (string-ascii 300))
)
    (let (
        (validator-weight (calculate-vote-weight tx-sender))
        (vote-key { news-id: news-id, validator: tx-sender })
    )
        ;; Validation checks
        (asserts! (is-some (map-get? validators tx-sender)) ERR_NOT_VALIDATOR)
        (asserts! (is-voting-active news-id) ERR_VOTING_ENDED)
        (asserts! (is-none (map-get? votes vote-key)) ERR_ALREADY_VOTED)
        
        ;; Record the vote
        (map-set votes vote-key {
            vote: vote,
            evidence: evidence,
            timestamp: block-height,
            weight: validator-weight
        })
        
        ;; Update news registry vote counts
        (match (map-get? news-registry news-id)
            news-data
            (begin
                (map-set news-registry news-id
                    (merge news-data {
                        total-votes: (+ (get total-votes news-data) u1),
                        positive-votes: (if vote 
                            (+ (get positive-votes news-data) validator-weight)
                            (get positive-votes news-data)
                        ),
                        negative-votes: (if (not vote)
                            (+ (get negative-votes news-data) validator-weight)
                            (get negative-votes news-data)
                        )
                    })
                )
                (ok true)
            )
            ERR_NEWS_NOT_FOUND
        )
    )
)

;; Finalize validation after voting period
(define-public (finalize-validation (news-id uint))
    (let (
        (news-data (unwrap! (map-get? news-registry news-id) ERR_NEWS_NOT_FOUND))
    )
        (asserts! (not (get finalized news-data)) ERR_ALREADY_FINALIZED)
        (asserts! (> block-height (get voting-end-time news-data)) ERR_VOTING_ACTIVE)
        (asserts! (has-quorum news-id) ERR_INSUFFICIENT_QUORUM)
        
        (let (
            (final-verdict (calculate-consensus news-id))
        )
            ;; Update news status
            (map-set news-registry news-id
                (merge news-data {
                    status: final-verdict,
                    finalized: true
                })
            )
            
            ;; Distribute rewards/penalties would go here
            (ok final-verdict)
        )
    )
)

;; Submit evidence for news article
(define-public (submit-evidence 
    (news-id uint)
    (evidence-type (string-ascii 20))
    (evidence-text (string-ascii 500))
    (credibility-rating uint)
)
    (let (
        (evidence-id (+ (var-get evidence-counter) u1))
    )
        (asserts! (is-some (map-get? news-registry news-id)) ERR_NEWS_NOT_FOUND)
        (asserts! (<= credibility-rating u100) ERR_INVALID_NEWS)
        
        (map-set evidence-submissions evidence-id {
            news-id: news-id,
            submitter: tx-sender,
            evidence-type: evidence-type,
            evidence-text: evidence-text,
            credibility-rating: credibility-rating,
            timestamp: block-height
        })
        
        (var-set evidence-counter evidence-id)
        (ok evidence-id)
    )
)

;; File a dispute
(define-public (file-dispute 
    (news-id uint)
    (reason (string-ascii 200))
    (stake uint)
)
    (let (
        (dispute-id (+ (var-get dispute-counter) u1))
    )
        (asserts! (is-some (map-get? news-registry news-id)) ERR_NEWS_NOT_FOUND)
        (asserts! (>= stake STAKE_AMOUNT) ERR_INSUFFICIENT_STAKE)
        
        (map-set disputes dispute-id {
            news-id: news-id,
            disputer: tx-sender,
            reason: reason,
            stake: stake,
            resolution: "pending",
            timestamp: block-height
        })
        
        (var-set dispute-counter dispute-id)
        (ok dispute-id)
    )
)

;; Admin function to update validator status
(define-public (update-validator-status 
    (validator principal)
    (new-status (string-ascii 20))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? validators validator)) ERR_NOT_VALIDATOR)
        
        (match (map-get? validators validator)
            validator-data
            (begin
                (map-set validators validator 
                    (merge validator-data { status: new-status })
                )
                (ok true)
            )
            ERR_NOT_VALIDATOR
        )
    )
)

;; Read-only Functions

;; Get news information
(define-read-only (get-news-info (news-id uint))
    (map-get? news-registry news-id)
)

;; Get validator information
(define-read-only (get-validator-info (validator principal))
    (map-get? validators validator)
)

;; Get vote information
(define-read-only (get-vote-info (news-id uint) (validator principal))
    (map-get? votes { news-id: news-id, validator: validator })
)

;; Get evidence by ID
(define-read-only (get-evidence (evidence-id uint))
    (map-get? evidence-submissions evidence-id)
)

;; Get dispute information
(define-read-only (get-dispute-info (dispute-id uint))
    (map-get? disputes dispute-id)
)

;; Get consensus results
(define-read-only (get-consensus-results (news-id uint))
    (map-get? consensus-results news-id)
)

;; Get system statistics
(define-read-only (get-system-stats)
    {
        total-news: (var-get total-news),
        total-validators: (var-get total-validators),
        next-news-id: (var-get next-news-id),
        validation-reward: (var-get validation-reward)
    }
)

;; Check if user can vote on specific news
(define-read-only (can-vote (news-id uint) (validator principal))
    (let (
        (is-validator (is-some (map-get? validators validator)))
        (already-voted (is-some (map-get? votes { news-id: news-id, validator: validator })))
        (voting-active (is-voting-active news-id))
    )
        (and is-validator (not already-voted) voting-active)
    )
)

