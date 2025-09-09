;; Credibility Scorer Smart Contract
;; Manages reputation scoring and credibility tracking for news sources and validators
;; Implements dynamic scoring algorithms and historical performance analytics

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_SCORE u10000) ;; Maximum credibility score
(define-constant MIN_SCORE u1) ;; Minimum credibility score
(define-constant BASE_SCORE u5000) ;; Starting credibility score
(define-constant DECAY_RATE u5) ;; Score decay rate per period
(define-constant ACCURACY_BONUS u200) ;; Bonus for accurate validations
(define-constant PENALTY_AMOUNT u500) ;; Penalty for incorrect validations
(define-constant STREAK_MULTIPLIER u150) ;; Multiplier for consecutive accuracy

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u4001))
(define-constant ERR_USER_NOT_FOUND (err u4002))
(define-constant ERR_INVALID_SCORE (err u4003))
(define-constant ERR_INSUFFICIENT_HISTORY (err u4004))
(define-constant ERR_ALREADY_EXISTS (err u4005))
(define-constant ERR_INVALID_PARAMETERS (err u4006))
(define-constant ERR_SCORE_CALCULATION_FAILED (err u4007))

;; Data Variables
(define-data-var total-participants uint u0)
(define-data-var scoring-period uint u1008) ;; ~7 days in blocks
(define-data-var current-period uint u1)
(define-data-var reputation-threshold uint u7000) ;; Threshold for trusted status

;; Credibility scores and user data
(define-map credibility-scores principal {
    current-score: uint,
    peak-score: uint,
    lowest-score: uint,
    last-updated: uint,
    status: (string-ascii 20), ;; "trusted", "probation", "banned", "new"
    category-specialization: (string-ascii 30),
    participation-level: uint
})

;; Historical performance tracking
(define-map performance-history principal {
    total-validations: uint,
    correct-predictions: uint,
    incorrect-predictions: uint,
    streak-count: uint, ;; Current streak of correct validations
    max-streak: uint,
    recent-accuracy: uint, ;; Accuracy in last N validations
    avg-response-time: uint
})

;; Period-based score snapshots
(define-map score-snapshots {
    user: principal,
    period: uint
} {
    score: uint,
    validations-count: uint,
    accuracy-rate: uint,
    category-performance: (string-ascii 100)
})

;; Validation outcomes tracking
(define-map validation-outcomes uint {
    validator: principal,
    news-id: uint,
    predicted-outcome: bool,
    actual-outcome: (optional bool),
    confidence-level: uint,
    timestamp: uint,
    score-impact: int ;; Can be positive or negative
})

;; Category-specific performance
(define-map category-performance {
    user: principal,
    category: (string-ascii 30)
} {
    validations: uint,
    accuracy: uint,
    specialization-score: uint,
    last-activity: uint
})

;; Peer comparison metrics
(define-map peer-rankings uint {
    user: principal,
    rank: uint,
    percentile: uint,
    category: (string-ascii 30),
    period: uint
})

;; Reputation milestones and achievements
(define-map achievements principal {
    accuracy-awards: uint,
    consistency-awards: uint,
    specialization-awards: uint,
    community-awards: uint,
    milestone-reached: (list 10 (string-ascii 30))
})

;; Score adjustment factors
(define-map adjustment-factors (string-ascii 30) {
    base-multiplier: uint,
    difficulty-factor: uint,
    time-sensitivity: uint,
    consensus-weight: uint
})

;; Data counters
(define-data-var validation-counter uint u0)
(define-data-var score-updates uint u0)

;; Private Functions

;; Calculate accuracy rate from historical data
(define-private (calculate-accuracy-rate (user principal))
    (match (map-get? performance-history user)
        history
        (let (
            (total (get total-validations history))
            (correct (get correct-predictions history))
        )
            (if (> total u0)
                (/ (* correct u100) total)
                u0
            )
        )
        u0
    )
)

;; Apply time-based decay to scores
(define-private (apply-score-decay (current-score uint) (periods-elapsed uint))
    (let (
        (decay-amount (* periods-elapsed DECAY_RATE))
        (decayed-score (if (> current-score decay-amount)
            (- current-score decay-amount)
            MIN_SCORE
        ))
    )
        (if (< decayed-score MIN_SCORE) MIN_SCORE decayed-score)
    )
)

;; Calculate streak bonus
(define-private (calculate-streak-bonus (streak-count uint))
    (let (
        (base-bonus u100)
        (streak-multiplier (if (> streak-count u10) u3
                          (if (> streak-count u5) u2 u1)))
    )
        (* base-bonus streak-multiplier)
    )
)

;; Determine user status based on score
(define-private (determine-user-status (score uint))
    (if (>= score (var-get reputation-threshold))
        "trusted"
        (if (>= score u3000)
            "active"
            (if (>= score u1000)
                "probation"
                "new"
            )
        )
    )
)

;; Calculate weighted score based on category performance
(define-private (calculate-weighted-score (user principal) (base-score uint))
    (let (
        (accuracy-rate (calculate-accuracy-rate user))
        (accuracy-multiplier (/ (+ accuracy-rate u50) u100)) ;; 0.5 to 1.5 multiplier
        (weighted-score (* base-score accuracy-multiplier))
    )
        (if (> weighted-score MAX_SCORE) MAX_SCORE weighted-score)
    )
)

;; Public Functions

;; Initialize credibility score for new user
(define-public (initialize-user-score 
    (user principal)
    (category (string-ascii 30))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? credibility-scores user)) ERR_ALREADY_EXISTS)
        
        ;; Initialize credibility score
        (map-set credibility-scores user {
            current-score: BASE_SCORE,
            peak-score: BASE_SCORE,
            lowest-score: BASE_SCORE,
            last-updated: block-height,
            status: "new",
            category-specialization: category,
            participation-level: u1
        })
        
        ;; Initialize performance history
        (map-set performance-history user {
            total-validations: u0,
            correct-predictions: u0,
            incorrect-predictions: u0,
            streak-count: u0,
            max-streak: u0,
            recent-accuracy: u0,
            avg-response-time: u0
        })
        
        ;; Initialize achievements
        (map-set achievements user {
            accuracy-awards: u0,
            consistency-awards: u0,
            specialization-awards: u0,
            community-awards: u0,
            milestone-reached: (list)
        })
        
        (var-set total-participants (+ (var-get total-participants) u1))
        (ok true)
    )
)

;; Record validation outcome and update scores
(define-public (record-validation-outcome 
    (validator principal)
    (news-id uint)
    (predicted-outcome bool)
    (actual-outcome bool)
    (confidence-level uint)
)
    (let (
        (validation-id (+ (var-get validation-counter) u1))
        (is-correct (is-eq predicted-outcome actual-outcome))
        (current-scores (unwrap! (map-get? credibility-scores validator) ERR_USER_NOT_FOUND))
        (current-history (unwrap! (map-get? performance-history validator) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= confidence-level u100) ERR_INVALID_PARAMETERS)
        
        ;; Calculate score impact
        (let (
            (base-impact (if is-correct (to-int ACCURACY_BONUS) (- 0 (to-int PENALTY_AMOUNT))))
            (confidence-multiplier (/ (+ confidence-level u50) u100))
            (final-impact (to-int (* (to-uint base-impact) confidence-multiplier)))
            (new-score (if (> final-impact 0)
                (+ (get current-score current-scores) (to-uint final-impact))
                (let ((penalty (to-uint (- 0 final-impact))))
                    (if (> (get current-score current-scores) penalty)
                        (- (get current-score current-scores) penalty)
                        MIN_SCORE
                    )
                )
            ))
            (capped-score (if (> new-score MAX_SCORE) MAX_SCORE new-score))
        )
            ;; Record validation outcome
            (map-set validation-outcomes validation-id {
                validator: validator,
                news-id: news-id,
                predicted-outcome: predicted-outcome,
                actual-outcome: (some actual-outcome),
                confidence-level: confidence-level,
                timestamp: block-height,
                score-impact: final-impact
            })
            
            ;; Update credibility scores
            (map-set credibility-scores validator 
                (merge current-scores {
                    current-score: capped-score,
                    peak-score: (if (> capped-score (get peak-score current-scores))
                        capped-score
                        (get peak-score current-scores)
                    ),
                    lowest-score: (if (< capped-score (get lowest-score current-scores))
                        capped-score
                        (get lowest-score current-scores)
                    ),
                    last-updated: block-height,
                    status: (determine-user-status capped-score)
                })
            )
            
            ;; Update performance history
            (let (
                (new-streak (if is-correct 
                    (+ (get streak-count current-history) u1)
                    u0
                ))
            )
                (map-set performance-history validator
                    (merge current-history {
                        total-validations: (+ (get total-validations current-history) u1),
                        correct-predictions: (if is-correct 
                            (+ (get correct-predictions current-history) u1)
                            (get correct-predictions current-history)
                        ),
                        incorrect-predictions: (if (not is-correct)
                            (+ (get incorrect-predictions current-history) u1)
                            (get incorrect-predictions current-history)
                        ),
                        streak-count: new-streak,
                        max-streak: (if (> new-streak (get max-streak current-history))
                            new-streak
                            (get max-streak current-history)
                        ),
                        recent-accuracy: (calculate-accuracy-rate validator)
                    })
                )
            )
            
            ;; Update counters
            (var-set validation-counter validation-id)
            (var-set score-updates (+ (var-get score-updates) u1))
            
            (ok validation-id)
        )
    )
)

;; Update category-specific performance
(define-public (update-category-performance 
    (user principal)
    (category (string-ascii 30))
    (validation-correct bool)
)
    (let (
        (category-key { user: user, category: category })
        (current-performance (default-to 
            { validations: u0, accuracy: u0, specialization-score: u0, last-activity: u0 }
            (map-get? category-performance category-key)
        ))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (let (
            (new-validations (+ (get validations current-performance) u1))
            (correct-count (if validation-correct u1 u0))
            (new-accuracy (if (> new-validations u0)
                (/ (* (+ (* (get accuracy current-performance) (get validations current-performance)) correct-count) u100) new-validations)
                u0
            ))
        )
            (map-set category-performance category-key {
                validations: new-validations,
                accuracy: new-accuracy,
                specialization-score: (+ (get specialization-score current-performance) (if validation-correct u10 u0)),
                last-activity: block-height
            })
            
            (ok true)
        )
    )
)

;; Apply periodic score decay
(define-public (apply-periodic-decay (user principal))
    (let (
        (current-scores (unwrap! (map-get? credibility-scores user) ERR_USER_NOT_FOUND))
        (periods-elapsed (/ (- block-height (get last-updated current-scores)) (var-get scoring-period)))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (if (> periods-elapsed u0)
            (let (
                (decayed-score (apply-score-decay (get current-score current-scores) periods-elapsed))
            )
                (map-set credibility-scores user 
                    (merge current-scores {
                        current-score: decayed-score,
                        last-updated: block-height,
                        status: (determine-user-status decayed-score)
                    })
                )
                (ok decayed-score)
            )
            (ok (get current-score current-scores))
        )
    )
)

;; Award achievement badges
(define-public (award-achievement 
    (user principal)
    (achievement-type (string-ascii 20))
    (milestone (string-ascii 30))
)
    (let (
        (current-achievements (unwrap! (map-get? achievements user) ERR_USER_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (map-set achievements user 
            (merge current-achievements {
                accuracy-awards: (if (is-eq achievement-type "accuracy")
                    (+ (get accuracy-awards current-achievements) u1)
                    (get accuracy-awards current-achievements)
                ),
                consistency-awards: (if (is-eq achievement-type "consistency")
                    (+ (get consistency-awards current-achievements) u1)
                    (get consistency-awards current-achievements)
                ),
                specialization-awards: (if (is-eq achievement-type "specialization")
                    (+ (get specialization-awards current-achievements) u1)
                    (get specialization-awards current-achievements)
                ),
                milestone-reached: (unwrap-panic (as-max-len? 
                    (append (get milestone-reached current-achievements) milestone) u10
                ))
            })
        )
        
        (ok true)
    )
)

;; Read-only Functions

;; Get credibility score for user
(define-read-only (get-credibility-score (user principal))
    (map-get? credibility-scores user)
)

;; Get performance history
(define-read-only (get-performance-history (user principal))
    (map-get? performance-history user)
)

;; Get category-specific performance
(define-read-only (get-category-performance (user principal) (category (string-ascii 30)))
    (map-get? category-performance { user: user, category: category })
)

;; Get validation outcome by ID
(define-read-only (get-validation-outcome (validation-id uint))
    (map-get? validation-outcomes validation-id)
)

;; Get user achievements
(define-read-only (get-user-achievements (user principal))
    (map-get? achievements user)
)

;; Calculate user percentile rank
(define-read-only (calculate-percentile-rank (user principal))
    (match (map-get? credibility-scores user)
        user-score
        (let (
            (user-current-score (get current-score user-score))
            ;; This would need iteration through all users in production
            (estimated-rank (/ (* user-current-score u100) MAX_SCORE))
        )
            estimated-rank
        )
        u0
    )
)

;; Get system-wide statistics
(define-read-only (get-system-statistics)
    {
        total-participants: (var-get total-participants),
        total-validations: (var-get validation-counter),
        current-period: (var-get current-period),
        reputation-threshold: (var-get reputation-threshold),
        score-updates: (var-get score-updates)
    }
)

;; Check if user is trusted based on score
(define-read-only (is-trusted-user (user principal))
    (match (map-get? credibility-scores user)
        user-data
        (>= (get current-score user-data) (var-get reputation-threshold))
        false
    )
)

