;; memory-keeping-rewards
;; Token incentives for story sharing, history documentation, genealogy research assistance, and cultural preservation volunteering

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u4001))
(define-constant ERR-INSUFFICIENT-BALANCE (err u4002))
(define-constant ERR-INVALID-AMOUNT (err u4003))
(define-constant ERR-REWARD-NOT-FOUND (err u4004))
(define-constant ERR-REWARD-ALREADY-CLAIMED (err u4005))
(define-constant ERR-INVALID-ACTIVITY (err u4006))

;; Reward constants
(define-constant REWARD-STORY-SUBMISSION u10)
(define-constant REWARD-GENEALOGY-RESEARCH u5)
(define-constant REWARD-CULTURAL-DOCUMENTATION u15)
(define-constant REWARD-COMMUNITY-VERIFICATION u2)
(define-constant REWARD-MAINTENANCE-ACTIVITY u3)
(define-constant REWARD-KNOWLEDGE-ENDORSEMENT u1)

;; Activity type constants
(define-constant ACTIVITY-STORY "story")
(define-constant ACTIVITY-GENEALOGY "genealogy")
(define-constant ACTIVITY-CULTURE "culture")
(define-constant ACTIVITY-VERIFICATION "verification")
(define-constant ACTIVITY-MAINTENANCE "maintenance")
(define-constant ACTIVITY-ENDORSEMENT "endorsement")

;; Token data
(define-data-var token-name (string-ascii 32) "MemoryChain Token")
(define-data-var token-symbol (string-ascii 10) "MCT")
(define-data-var token-decimals uint u6)
(define-data-var total-supply uint u0)
(define-data-var contract-owner principal tx-sender)

;; User balances
(define-map token-balances
    { owner: principal }
    { balance: uint }
)

;; Reward tracking
(define-map user-rewards
    { user: principal }
    {
        total-earned: uint,
        stories-submitted: uint,
        genealogy-contributions: uint,
        cultural-contributions: uint,
        verifications-made: uint,
        maintenance-activities: uint,
        endorsements-made: uint,
        last-activity: uint
    }
)

;; Reward claims tracking
(define-map reward-claims
    { user: principal, activity-id: uint }
    {
        amount: uint,
        activity-type: (string-ascii 32),
        claimed-at: uint,
        claimed: bool
    }
)

;; Activity rewards pool
(define-map activity-pools
    { activity-type: (string-ascii 32) }
    {
        total-allocated: uint,
        total-claimed: uint,
        reward-per-activity: uint
    }
)

;; User activity achievements
(define-map user-achievements
    { user: principal }
    {
        story-contributor: bool,
        genealogy-expert: bool,
        culture-keeper: bool,
        community-verifier: bool,
        maintenance-volunteer: bool,
        achievement-count: uint
    }
)

;; Global variables
(define-data-var next-reward-id uint u1)
(define-data-var total-users uint u0)
(define-data-var rewards-distributed uint u0)
(define-data-var min-verification-threshold uint u10)

;; Private functions
(define-private (get-balance-uint (owner principal))
    (default-to u0 (get balance (map-get? token-balances {owner: owner})))
)

(define-private (set-balance (owner principal) (new-balance uint))
    (map-set token-balances {owner: owner} {balance: new-balance})
)

(define-private (is-valid-activity-type (activity (string-ascii 32)))
    (or (is-eq activity ACTIVITY-STORY)
        (or (is-eq activity ACTIVITY-GENEALOGY)
            (or (is-eq activity ACTIVITY-CULTURE)
                (or (is-eq activity ACTIVITY-VERIFICATION)
                    (or (is-eq activity ACTIVITY-MAINTENANCE)
                        (is-eq activity ACTIVITY-ENDORSEMENT))))))
)

(define-private (get-reward-amount (activity-type (string-ascii 32)))
    (if (is-eq activity-type ACTIVITY-STORY)
        REWARD-STORY-SUBMISSION
        (if (is-eq activity-type ACTIVITY-GENEALOGY)
            REWARD-GENEALOGY-RESEARCH
            (if (is-eq activity-type ACTIVITY-CULTURE)
                REWARD-CULTURAL-DOCUMENTATION
                (if (is-eq activity-type ACTIVITY-VERIFICATION)
                    REWARD-COMMUNITY-VERIFICATION
                    (if (is-eq activity-type ACTIVITY-MAINTENANCE)
                        REWARD-MAINTENANCE-ACTIVITY
                        REWARD-KNOWLEDGE-ENDORSEMENT)))))
)

(define-private (update-user-achievements (user principal) (activity-type (string-ascii 32)))
    (let ((current-achievements (default-to
                                {story-contributor: false, genealogy-expert: false, culture-keeper: false,
                                 community-verifier: false, maintenance-volunteer: false, achievement-count: u0}
                                (map-get? user-achievements {user: user})))
          (user-stats (default-to
                      {total-earned: u0, stories-submitted: u0, genealogy-contributions: u0,
                       cultural-contributions: u0, verifications-made: u0, maintenance-activities: u0,
                       endorsements-made: u0, last-activity: u0}
                      (map-get? user-rewards {user: user}))))
        
        (let ((new-story-contributor (or (get story-contributor current-achievements)
                                        (>= (get stories-submitted user-stats) u5)))
              (new-genealogy-expert (or (get genealogy-expert current-achievements)
                                       (>= (get genealogy-contributions user-stats) u10)))
              (new-culture-keeper (or (get culture-keeper current-achievements)
                                     (>= (get cultural-contributions user-stats) u3)))
              (new-community-verifier (or (get community-verifier current-achievements)
                                         (>= (get verifications-made user-stats) u20)))
              (new-maintenance-volunteer (or (get maintenance-volunteer current-achievements)
                                            (>= (get maintenance-activities user-stats) u15))))
            
            (let ((achievement-count (+ (if new-story-contributor u1 u0)
                                       (+ (if new-genealogy-expert u1 u0)
                                          (+ (if new-culture-keeper u1 u0)
                                             (+ (if new-community-verifier u1 u0)
                                                (if new-maintenance-volunteer u1 u0)))))))
                
                (map-set user-achievements
                    {user: user}
                    {
                        story-contributor: new-story-contributor,
                        genealogy-expert: new-genealogy-expert,
                        culture-keeper: new-culture-keeper,
                        community-verifier: new-community-verifier,
                        maintenance-volunteer: new-maintenance-volunteer,
                        achievement-count: achievement-count
                    }
                )
            )
        )
    )
)

;; Read-only functions
(define-read-only (get-token-info)
    {
        name: (var-get token-name),
        symbol: (var-get token-symbol),
        decimals: (var-get token-decimals),
        total-supply: (var-get total-supply)
    }
)

(define-read-only (get-balance (owner principal))
    (ok (get-balance-uint owner))
)

(define-read-only (get-total-supply)
    (ok (var-get total-supply))
)

(define-read-only (get-user-rewards (user principal))
    (default-to
        {total-earned: u0, stories-submitted: u0, genealogy-contributions: u0,
         cultural-contributions: u0, verifications-made: u0, maintenance-activities: u0,
         endorsements-made: u0, last-activity: u0}
        (map-get? user-rewards {user: user})
    )
)

(define-read-only (get-user-achievements (user principal))
    (default-to
        {story-contributor: false, genealogy-expert: false, culture-keeper: false,
         community-verifier: false, maintenance-volunteer: false, achievement-count: u0}
        (map-get? user-achievements {user: user})
    )
)

(define-read-only (get-activity-pool (activity-type (string-ascii 32)))
    (map-get? activity-pools {activity-type: activity-type})
)

(define-read-only (get-rewards-distributed)
    (var-get rewards-distributed)
)

(define-read-only (get-total-users)
    (var-get total-users)
)

;; Public functions
(define-public (award-activity-tokens (recipient principal) (activity-type (string-ascii 32)))
    (let ((reward-amount (get-reward-amount activity-type))
          (reward-id (var-get next-reward-id)))
        
        ;; Validate activity type
        (asserts! (is-valid-activity-type activity-type) ERR-INVALID-ACTIVITY)
        (asserts! (> reward-amount u0) ERR-INVALID-AMOUNT)
        
        ;; Mint tokens to recipient
        (let ((current-balance (get-balance-uint recipient))
              (new-balance (+ current-balance reward-amount)))
            
            (set-balance recipient new-balance)
            (var-set total-supply (+ (var-get total-supply) reward-amount))
        )
        
        ;; Update user rewards tracking
        (let ((current-rewards (default-to
                               {total-earned: u0, stories-submitted: u0, genealogy-contributions: u0,
                                cultural-contributions: u0, verifications-made: u0, maintenance-activities: u0,
                                endorsements-made: u0, last-activity: u0}
                               (map-get? user-rewards {user: recipient}))))
            
            (map-set user-rewards
                {user: recipient}
                (merge current-rewards {
                    total-earned: (+ (get total-earned current-rewards) reward-amount),
                    stories-submitted: (if (is-eq activity-type ACTIVITY-STORY)
                                        (+ (get stories-submitted current-rewards) u1)
                                        (get stories-submitted current-rewards)),
                    genealogy-contributions: (if (is-eq activity-type ACTIVITY-GENEALOGY)
                                               (+ (get genealogy-contributions current-rewards) u1)
                                               (get genealogy-contributions current-rewards)),
                    cultural-contributions: (if (is-eq activity-type ACTIVITY-CULTURE)
                                              (+ (get cultural-contributions current-rewards) u1)
                                              (get cultural-contributions current-rewards)),
                    verifications-made: (if (is-eq activity-type ACTIVITY-VERIFICATION)
                                          (+ (get verifications-made current-rewards) u1)
                                          (get verifications-made current-rewards)),
                    maintenance-activities: (if (is-eq activity-type ACTIVITY-MAINTENANCE)
                                              (+ (get maintenance-activities current-rewards) u1)
                                              (get maintenance-activities current-rewards)),
                    endorsements-made: (if (is-eq activity-type ACTIVITY-ENDORSEMENT)
                                         (+ (get endorsements-made current-rewards) u1)
                                         (get endorsements-made current-rewards)),
                    last-activity: stacks-block-height
                })
            )
        )
        
        ;; Create reward claim record
        (map-set reward-claims
            {user: recipient, activity-id: reward-id}
            {
                amount: reward-amount,
                activity-type: activity-type,
                claimed-at: stacks-block-height,
                claimed: true
            }
        )
        
        ;; Update achievements
        (update-user-achievements recipient activity-type)
        
        ;; Update global counters
        (var-set next-reward-id (+ reward-id u1))
        (var-set rewards-distributed (+ (var-get rewards-distributed) reward-amount))
        
        (ok reward-amount)
    )
)

(define-public (transfer (amount uint) (sender principal) (recipient principal))
    (let ((sender-balance (get-balance-uint sender))
          (recipient-balance (get-balance-uint recipient)))
        
        (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        
        (set-balance sender (- sender-balance amount))
        (set-balance recipient (+ recipient-balance amount))
        
        (ok true)
    )
)

(define-public (set-activity-pool (activity-type (string-ascii 32)) (total-allocated uint) (reward-per-activity uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (asserts! (is-valid-activity-type activity-type) ERR-INVALID-ACTIVITY)
        
        (map-set activity-pools
            {activity-type: activity-type}
            {
                total-allocated: total-allocated,
                total-claimed: u0,
                reward-per-activity: reward-per-activity
            }
        )
        
        (ok true)
    )
)

(define-public (mint-tokens (recipient principal) (amount uint))
    (let ((current-balance (get-balance-uint recipient))
          (new-balance (+ current-balance amount)))
        
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        
        (set-balance recipient new-balance)
        (var-set total-supply (+ (var-get total-supply) amount))
        
        (ok amount)
    )
)

