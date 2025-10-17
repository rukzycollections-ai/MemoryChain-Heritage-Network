;; genealogy-connection-system
;; Help residents trace family histories, connect with relatives, and document community lineages and migrations

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u2001))
(define-constant ERR-PERSON-NOT-FOUND (err u2002))
(define-constant ERR-INVALID-BIRTH-YEAR (err u2003))
(define-constant ERR-RELATIONSHIP-EXISTS (err u2004))
(define-constant ERR-INVALID-RELATIONSHIP (err u2005))
(define-constant ERR-SAME-PERSON (err u2006))

;; Valid relationship types
(define-constant RELATIONSHIP-PARENT "parent")
(define-constant RELATIONSHIP-CHILD "child")
(define-constant RELATIONSHIP-SPOUSE "spouse")
(define-constant RELATIONSHIP-SIBLING "sibling")
(define-constant RELATIONSHIP-GRANDPARENT "grandparent")
(define-constant RELATIONSHIP-GRANDCHILD "grandchild")

;; Data maps for storing family information
(define-map family-members
    { person-id: uint }
    {
        name: (string-ascii 128),
        birth-year: uint,
        death-year: (optional uint),
        birthplace: (string-ascii 256),
        occupation: (string-ascii 128),
        notes: (string-utf8 512),
        added-by: principal,
        created-at: uint,
        verified: bool
    }
)

;; Map for family relationships
(define-map family-relationships
    { person1-id: uint, person2-id: uint }
    {
        relationship-type: (string-ascii 32),
        verified: bool,
        added-by: principal,
        created-at: uint
    }
)

;; Track family trees by founder
(define-map family-trees
    { tree-id: uint }
    {
        founder-id: uint,
        tree-name: (string-ascii 128),
        created-by: principal,
        member-count: uint,
        created-at: uint
    }
)

;; Map persons to their family trees
(define-map person-trees
    { person-id: uint, tree-id: uint }
    { added-at: uint }
)

;; Track user contributions
(define-map user-contributions
    { user: principal }
    {
        members-added: uint,
        relationships-added: uint,
        verifications-made: uint
    }
)

;; Global variables
(define-data-var next-person-id uint u1)
(define-data-var next-tree-id uint u1)
(define-data-var contract-owner principal tx-sender)
(define-data-var total-members uint u0)
(define-data-var total-relationships uint u0)

;; Private functions
(define-private (is-valid-birth-year (year uint))
    (and (>= year u1500) (<= year u2030))
)

(define-private (is-valid-relationship-type (rel-type (string-ascii 32)))
    (or (is-eq rel-type RELATIONSHIP-PARENT)
        (or (is-eq rel-type RELATIONSHIP-CHILD)
            (or (is-eq rel-type RELATIONSHIP-SPOUSE)
                (or (is-eq rel-type RELATIONSHIP-SIBLING)
                    (or (is-eq rel-type RELATIONSHIP-GRANDPARENT)
                        (is-eq rel-type RELATIONSHIP-GRANDCHILD))))))
)

(define-private (relationship-exists (p1 uint) (p2 uint))
    (or (is-some (map-get? family-relationships {person1-id: p1, person2-id: p2}))
        (is-some (map-get? family-relationships {person1-id: p2, person2-id: p1})))
)

(define-private (update-user-contributions (user principal) (members uint) (relationships uint) (verifications uint))
    (let ((current (default-to {members-added: u0, relationships-added: u0, verifications-made: u0}
                               (map-get? user-contributions {user: user}))))
        (map-set user-contributions
            {user: user}
            {
                members-added: (+ (get members-added current) members),
                relationships-added: (+ (get relationships-added current) relationships),
                verifications-made: (+ (get verifications-made current) verifications)
            }
        )
    )
)

;; Read-only functions
(define-read-only (get-family-member (person-id uint))
    (map-get? family-members {person-id: person-id})
)

(define-read-only (get-relationship (person1-id uint) (person2-id uint))
    (match (map-get? family-relationships {person1-id: person1-id, person2-id: person2-id})
        relationship (some relationship)
        (map-get? family-relationships {person1-id: person2-id, person2-id: person1-id})
    )
)

(define-read-only (get-family-tree (tree-id uint))
    (map-get? family-trees {tree-id: tree-id})
)

(define-read-only (get-user-contributions (user principal))
    (default-to {members-added: u0, relationships-added: u0, verifications-made: u0}
                (map-get? user-contributions {user: user}))
)

(define-read-only (get-total-members)
    (var-get total-members)
)

(define-read-only (get-total-relationships)
    (var-get total-relationships)
)

(define-read-only (is-person-in-tree (person-id uint) (tree-id uint))
    (is-some (map-get? person-trees {person-id: person-id, tree-id: tree-id}))
)

;; Public functions
(define-public (add-family-member (name (string-ascii 128))
                                 (birth-year uint)
                                 (death-year (optional uint))
                                 (birthplace (string-ascii 256))
                                 (occupation (string-ascii 128))
                                 (notes (string-utf8 512)))
    (let ((person-id (var-get next-person-id))
          (caller tx-sender))
        ;; Validate inputs
        (asserts! (> (len name) u0) ERR-INVALID-RELATIONSHIP)
        (asserts! (is-valid-birth-year birth-year) ERR-INVALID-BIRTH-YEAR)
        
        ;; Validate death year if provided
        (match death-year
            death-yr (asserts! (>= death-yr birth-year) ERR-INVALID-BIRTH-YEAR)
            true
        )
        
        ;; Create family member entry
        (map-set family-members
            {person-id: person-id}
            {
                name: name,
                birth-year: birth-year,
                death-year: death-year,
                birthplace: birthplace,
                occupation: occupation,
                notes: notes,
                added-by: caller,
                created-at: stacks-block-height,
                verified: false
            }
        )
        
        ;; Update counters
        (var-set next-person-id (+ person-id u1))
        (var-set total-members (+ (var-get total-members) u1))
        (update-user-contributions caller u1 u0 u0)
        
        (ok person-id)
    )
)

(define-public (add-relationship (person1-id uint)
                                (person2-id uint)
                                (relationship-type (string-ascii 32)))
    (let ((caller tx-sender))
        ;; Validate inputs
        (asserts! (not (is-eq person1-id person2-id)) ERR-SAME-PERSON)
        (asserts! (is-valid-relationship-type relationship-type) ERR-INVALID-RELATIONSHIP)
        (asserts! (is-some (get-family-member person1-id)) ERR-PERSON-NOT-FOUND)
        (asserts! (is-some (get-family-member person2-id)) ERR-PERSON-NOT-FOUND)
        (asserts! (not (relationship-exists person1-id person2-id)) ERR-RELATIONSHIP-EXISTS)
        
        ;; Add relationship
        (map-set family-relationships
            {person1-id: person1-id, person2-id: person2-id}
            {
                relationship-type: relationship-type,
                verified: false,
                added-by: caller,
                created-at: stacks-block-height
            }
        )
        
        ;; Update counters
        (var-set total-relationships (+ (var-get total-relationships) u1))
        (update-user-contributions caller u0 u1 u0)
        
        (ok true)
    )
)

(define-public (create-family-tree (founder-id uint) (tree-name (string-ascii 128)))
    (let ((tree-id (var-get next-tree-id))
          (caller tx-sender))
        ;; Validate inputs
        (asserts! (is-some (get-family-member founder-id)) ERR-PERSON-NOT-FOUND)
        (asserts! (> (len tree-name) u0) ERR-INVALID-RELATIONSHIP)
        
        ;; Create family tree
        (map-set family-trees
            {tree-id: tree-id}
            {
                founder-id: founder-id,
                tree-name: tree-name,
                created-by: caller,
                member-count: u1,
                created-at: stacks-block-height
            }
        )
        
        ;; Add founder to tree
        (map-set person-trees
            {person-id: founder-id, tree-id: tree-id}
            {added-at: stacks-block-height}
        )
        
        ;; Update counter
        (var-set next-tree-id (+ tree-id u1))
        
        (ok tree-id)
    )
)

(define-public (verify-family-member (person-id uint))
    (let ((caller tx-sender)
          (member-data (unwrap! (get-family-member person-id) ERR-PERSON-NOT-FOUND)))
        
        ;; User cannot verify their own additions
        (asserts! (not (is-eq caller (get added-by member-data))) ERR-NOT-AUTHORIZED)
        
        ;; Update verification status
        (map-set family-members
            {person-id: person-id}
            (merge member-data {verified: true})
        )
        
        ;; Update user contributions
        (update-user-contributions caller u0 u0 u1)
        
        (ok true)
    )
)

(define-public (update-member-notes (person-id uint) (new-notes (string-utf8 512)))
    (let ((caller tx-sender)
          (member-data (unwrap! (get-family-member person-id) ERR-PERSON-NOT-FOUND)))
        
        ;; Only the person who added the member can update notes
        (asserts! (is-eq caller (get added-by member-data)) ERR-NOT-AUTHORIZED)
        
        (map-set family-members
            {person-id: person-id}
            (merge member-data {notes: new-notes})
        )
        (ok true)
    )
)

