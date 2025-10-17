;; oral-history-registry
;; Archive community stories, family histories, and cultural memories with searchable metadata and preservation protocols

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u1001))
(define-constant ERR-STORY-NOT-FOUND (err u1002))
(define-constant ERR-INVALID-YEAR (err u1003))
(define-constant ERR-STORY-ALREADY-EXISTS (err u1004))
(define-constant ERR-EMPTY-TITLE (err u1005))

;; Data maps for storing stories
(define-map stories
    { story-id: uint }
    {
        title: (string-ascii 256),
        description: (string-utf8 1024),
        author: principal,
        year: uint,
        category: (string-ascii 64),
        tags: (string-ascii 256),
        verification-count: uint,
        created-at: uint,
        is-verified: bool
    }
)

;; Map for story verification by users
(define-map story-verifications
    { story-id: uint, verifier: principal }
    { verified-at: uint }
)

;; Track author stories for easy retrieval
(define-map author-stories
    { author: principal, story-index: uint }
    { story-id: uint }
)

;; Track author story count
(define-map author-story-count
    { author: principal }
    { count: uint }
)

;; Global variables
(define-data-var next-story-id uint u1)
(define-data-var contract-owner principal tx-sender)
(define-data-var total-stories uint u0)
(define-data-var verification-threshold uint u3)

;; Private functions
(define-private (is-valid-year (year uint))
    (and (>= year u1800) (<= year u2030))
)

(define-private (increment-author-stories (author principal))
    (let ((current-count (default-to u0 (get count (map-get? author-story-count {author: author})))))
        (map-set author-story-count
            {author: author}
            {count: (+ current-count u1)}
        )
        (map-set author-stories
            {author: author, story-index: current-count}
            {story-id: (var-get next-story-id)}
        )
    )
)

(define-private (is-story-owner (story-id uint) (caller principal))
    (match (map-get? stories {story-id: story-id})
        story-data (is-eq caller (get author story-data))
        false
    )
)

;; Read-only functions
(define-read-only (get-story (story-id uint))
    (map-get? stories {story-id: story-id})
)

(define-read-only (get-total-stories)
    (var-get total-stories)
)

(define-read-only (get-author-story-count (author principal))
    (default-to u0 (get count (map-get? author-story-count {author: author})))
)

(define-read-only (get-author-story (author principal) (index uint))
    (match (map-get? author-stories {author: author, story-index: index})
        story-ref (get-story (get story-id story-ref))
        none
    )
)

(define-read-only (has-user-verified (story-id uint) (user principal))
    (is-some (map-get? story-verifications {story-id: story-id, verifier: user}))
)

(define-read-only (get-verification-threshold)
    (var-get verification-threshold)
)

;; Public functions
(define-public (register-story (title (string-ascii 256)) 
                              (description (string-utf8 1024)) 
                              (year uint) 
                              (category (string-ascii 64))
                              (tags (string-ascii 256)))
    (let ((story-id (var-get next-story-id))
          (caller tx-sender))
        ;; Validate inputs
        (asserts! (> (len title) u0) ERR-EMPTY-TITLE)
        (asserts! (is-valid-year year) ERR-INVALID-YEAR)
        
        ;; Create story entry
        (map-set stories
            {story-id: story-id}
            {
                title: title,
                description: description,
                author: caller,
                year: year,
                category: category,
                tags: tags,
                verification-count: u0,
                created-at: stacks-block-height,
                is-verified: false
            }
        )
        
        ;; Update counters and indexes
        (increment-author-stories caller)
        (var-set next-story-id (+ story-id u1))
        (var-set total-stories (+ (var-get total-stories) u1))
        
        (ok story-id)
    )
)

(define-public (verify-story (story-id uint))
    (let ((caller tx-sender)
          (story-data (unwrap! (map-get? stories {story-id: story-id}) ERR-STORY-NOT-FOUND)))
        
        ;; Check if user hasn't already verified this story
        (asserts! (not (has-user-verified story-id caller)) ERR-NOT-AUTHORIZED)
        
        ;; Author cannot verify their own story
        (asserts! (not (is-eq caller (get author story-data))) ERR-NOT-AUTHORIZED)
        
        ;; Add verification
        (map-set story-verifications
            {story-id: story-id, verifier: caller}
            {verified-at: stacks-block-height}
        )
        
        ;; Update verification count
        (let ((new-count (+ (get verification-count story-data) u1)))
            (map-set stories
                {story-id: story-id}
                (merge story-data {
                    verification-count: new-count,
                    is-verified: (>= new-count (var-get verification-threshold))
                })
            )
            (ok new-count)
        )
    )
)

(define-public (update-story-tags (story-id uint) (new-tags (string-ascii 256)))
    (let ((caller tx-sender)
          (story-data (unwrap! (map-get? stories {story-id: story-id}) ERR-STORY-NOT-FOUND)))
        
        ;; Only story author can update tags
        (asserts! (is-story-owner story-id caller) ERR-NOT-AUTHORIZED)
        
        (map-set stories
            {story-id: story-id}
            (merge story-data {tags: new-tags})
        )
        (ok true)
    )
)

(define-public (set-verification-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (var-set verification-threshold new-threshold)
        (ok new-threshold)
    )
)

