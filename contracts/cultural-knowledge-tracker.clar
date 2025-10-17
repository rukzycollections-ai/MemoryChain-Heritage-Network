;; cultural-knowledge-tracker
;; Preserve traditional recipes, customs, languages, and practices with multimedia documentation and cultural context

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u3001))
(define-constant ERR-KNOWLEDGE-NOT-FOUND (err u3002))
(define-constant ERR-INVALID-CATEGORY (err u3003))
(define-constant ERR-EMPTY-TITLE (err u3004))
(define-constant ERR-ALREADY-ENDORSED (err u3005))
(define-constant ERR-CANNOT-ENDORSE-OWN (err u3006))

;; Valid knowledge categories
(define-constant CATEGORY-RECIPE "recipe")
(define-constant CATEGORY-CUSTOM "custom")
(define-constant CATEGORY-LANGUAGE "language")
(define-constant CATEGORY-CRAFT "craft")
(define-constant CATEGORY-MUSIC "music")
(define-constant CATEGORY-DANCE "dance")
(define-constant CATEGORY-STORY "story")
(define-constant CATEGORY-MEDICINE "medicine")

;; Data maps for storing cultural knowledge
(define-map cultural-knowledge
    { knowledge-id: uint }
    {
        title: (string-ascii 256),
        description: (string-utf8 1024),
        category: (string-ascii 32),
        origin-community: (string-ascii 128),
        cultural-context: (string-utf8 512),
        instructions: (string-utf8 2048),
        tags: (string-ascii 256),
        contributor: principal,
        endorsement-count: uint,
        created-at: uint,
        last-updated: uint,
        is-verified: bool
    }
)

;; Map for knowledge endorsements
(define-map knowledge-endorsements
    { knowledge-id: uint, endorser: principal }
    { endorsed-at: uint, endorsement-note: (string-ascii 256) }
)

;; Track knowledge by category
(define-map category-knowledge
    { category: (string-ascii 32), knowledge-index: uint }
    { knowledge-id: uint }
)

;; Track category knowledge count
(define-map category-counts
    { category: (string-ascii 32) }
    { count: uint }
)

;; Track contributor knowledge
(define-map contributor-knowledge
    { contributor: principal, knowledge-index: uint }
    { knowledge-id: uint }
)

;; Track contributor knowledge count
(define-map contributor-counts
    { contributor: principal }
    { count: uint }
)

;; Track knowledge preservation efforts
(define-map preservation-efforts
    { knowledge-id: uint }
    {
        preservation-notes: (string-utf8 512),
        media-references: (string-ascii 512),
        community-validation: uint,
        preservation-status: (string-ascii 64)
    }
)

;; Global variables
(define-data-var next-knowledge-id uint u1)
(define-data-var contract-owner principal tx-sender)
(define-data-var total-knowledge uint u0)
(define-data-var endorsement-threshold uint u5)
(define-data-var total-contributors uint u0)

;; Private functions
(define-private (is-valid-category (category (string-ascii 32)))
    (or (is-eq category CATEGORY-RECIPE)
        (or (is-eq category CATEGORY-CUSTOM)
            (or (is-eq category CATEGORY-LANGUAGE)
                (or (is-eq category CATEGORY-CRAFT)
                    (or (is-eq category CATEGORY-MUSIC)
                        (or (is-eq category CATEGORY-DANCE)
                            (or (is-eq category CATEGORY-STORY)
                                (is-eq category CATEGORY-MEDICINE))))))))
)

(define-private (increment-category-knowledge (category (string-ascii 32)) (knowledge-id uint))
    (let ((current-count (default-to u0 (get count (map-get? category-counts {category: category})))))
        (map-set category-counts
            {category: category}
            {count: (+ current-count u1)}
        )
        (map-set category-knowledge
            {category: category, knowledge-index: current-count}
            {knowledge-id: knowledge-id}
        )
    )
)

(define-private (increment-contributor-knowledge (contributor principal) (knowledge-id uint))
    (let ((current-count (default-to u0 (get count (map-get? contributor-counts {contributor: contributor})))))
        (map-set contributor-counts
            {contributor: contributor}
            {count: (+ current-count u1)}
        )
        (map-set contributor-knowledge
            {contributor: contributor, knowledge-index: current-count}
            {knowledge-id: knowledge-id}
        )
    )
)

(define-private (has-user-endorsed (knowledge-id uint) (user principal))
    (is-some (map-get? knowledge-endorsements {knowledge-id: knowledge-id, endorser: user}))
)

(define-private (is-knowledge-owner (knowledge-id uint) (caller principal))
    (match (map-get? cultural-knowledge {knowledge-id: knowledge-id})
        knowledge-data (is-eq caller (get contributor knowledge-data))
        false
    )
)

;; Read-only functions
(define-read-only (get-cultural-knowledge (knowledge-id uint))
    (map-get? cultural-knowledge {knowledge-id: knowledge-id})
)

(define-read-only (get-preservation-efforts (knowledge-id uint))
    (map-get? preservation-efforts {knowledge-id: knowledge-id})
)

(define-read-only (get-total-knowledge)
    (var-get total-knowledge)
)

(define-read-only (get-category-count (category (string-ascii 32)))
    (default-to u0 (get count (map-get? category-counts {category: category})))
)

(define-read-only (get-contributor-count (contributor principal))
    (default-to u0 (get count (map-get? contributor-counts {contributor: contributor})))
)

(define-read-only (get-category-knowledge (category (string-ascii 32)) (index uint))
    (match (map-get? category-knowledge {category: category, knowledge-index: index})
        knowledge-ref (get-cultural-knowledge (get knowledge-id knowledge-ref))
        none
    )
)

(define-read-only (get-contributor-knowledge (contributor principal) (index uint))
    (match (map-get? contributor-knowledge {contributor: contributor, knowledge-index: index})
        knowledge-ref (get-cultural-knowledge (get knowledge-id knowledge-ref))
        none
    )
)

(define-read-only (get-endorsement-threshold)
    (var-get endorsement-threshold)
)

(define-read-only (has-endorsed (knowledge-id uint) (user principal))
    (has-user-endorsed knowledge-id user)
)

;; Public functions
(define-public (preserve-tradition (title (string-ascii 256))
                                  (description (string-utf8 1024))
                                  (category (string-ascii 32))
                                  (origin-community (string-ascii 128))
                                  (cultural-context (string-utf8 512))
                                  (instructions (string-utf8 2048))
                                  (tags (string-ascii 256)))
    (let ((knowledge-id (var-get next-knowledge-id))
          (caller tx-sender))
        ;; Validate inputs
        (asserts! (> (len title) u0) ERR-EMPTY-TITLE)
        (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
        
        ;; Create cultural knowledge entry
        (map-set cultural-knowledge
            {knowledge-id: knowledge-id}
            {
                title: title,
                description: description,
                category: category,
                origin-community: origin-community,
                cultural-context: cultural-context,
                instructions: instructions,
                tags: tags,
                contributor: caller,
                endorsement-count: u0,
                created-at: stacks-block-height,
                last-updated: stacks-block-height,
                is-verified: false
            }
        )
        
        ;; Initialize preservation efforts
        (map-set preservation-efforts
            {knowledge-id: knowledge-id}
            {
                preservation-notes: u"",
                media-references: "",
                community-validation: u0,
                preservation-status: "pending"
            }
        )
        
        ;; Update indexes and counters
        (increment-category-knowledge category knowledge-id)
        (increment-contributor-knowledge caller knowledge-id)
        (var-set next-knowledge-id (+ knowledge-id u1))
        (var-set total-knowledge (+ (var-get total-knowledge) u1))
        
        (ok knowledge-id)
    )
)

(define-public (endorse-knowledge (knowledge-id uint) (endorsement-note (string-ascii 256)))
    (let ((caller tx-sender)
          (knowledge-data (unwrap! (get-cultural-knowledge knowledge-id) ERR-KNOWLEDGE-NOT-FOUND)))
        
        ;; Check if user hasn't already endorsed this knowledge
        (asserts! (not (has-user-endorsed knowledge-id caller)) ERR-ALREADY-ENDORSED)
        
        ;; Contributor cannot endorse their own knowledge
        (asserts! (not (is-eq caller (get contributor knowledge-data))) ERR-CANNOT-ENDORSE-OWN)
        
        ;; Add endorsement
        (map-set knowledge-endorsements
            {knowledge-id: knowledge-id, endorser: caller}
            {endorsed-at: stacks-block-height, endorsement-note: endorsement-note}
        )
        
        ;; Update endorsement count
        (let ((new-count (+ (get endorsement-count knowledge-data) u1)))
            (map-set cultural-knowledge
                {knowledge-id: knowledge-id}
                (merge knowledge-data {
                    endorsement-count: new-count,
                    is-verified: (>= new-count (var-get endorsement-threshold))
                })
            )
            (ok new-count)
        )
    )
)

(define-public (update-knowledge-instructions (knowledge-id uint) (new-instructions (string-utf8 2048)))
    (let ((caller tx-sender)
          (knowledge-data (unwrap! (get-cultural-knowledge knowledge-id) ERR-KNOWLEDGE-NOT-FOUND)))
        
        ;; Only knowledge contributor can update instructions
        (asserts! (is-knowledge-owner knowledge-id caller) ERR-NOT-AUTHORIZED)
        
        (map-set cultural-knowledge
            {knowledge-id: knowledge-id}
            (merge knowledge-data {
                instructions: new-instructions,
                last-updated: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (add-media-reference (knowledge-id uint) (media-ref (string-ascii 512)))
    (let ((caller tx-sender)
          (knowledge-data (unwrap! (get-cultural-knowledge knowledge-id) ERR-KNOWLEDGE-NOT-FOUND))
          (preservation-data (unwrap! (get-preservation-efforts knowledge-id) ERR-KNOWLEDGE-NOT-FOUND)))
        
        ;; Only knowledge contributor can add media references
        (asserts! (is-knowledge-owner knowledge-id caller) ERR-NOT-AUTHORIZED)
        
        (map-set preservation-efforts
            {knowledge-id: knowledge-id}
            (merge preservation-data {media-references: media-ref})
        )
        (ok true)
    )
)

(define-public (update-preservation-status (knowledge-id uint) (new-status (string-ascii 64)))
    (let ((caller tx-sender)
          (preservation-data (unwrap! (get-preservation-efforts knowledge-id) ERR-KNOWLEDGE-NOT-FOUND)))
        
        ;; Only contract owner can update preservation status
        (asserts! (is-eq caller (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        
        (map-set preservation-efforts
            {knowledge-id: knowledge-id}
            (merge preservation-data {preservation-status: new-status})
        )
        (ok true)
    )
)

(define-public (set-endorsement-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (var-set endorsement-threshold new-threshold)
        (ok new-threshold)
    )
)

