;; Cloud Storage Subscription Procrastination Engine
;; Generates compelling reasons why 15GB of free storage is definitely sufficient for life's memories
;; and helps users rationalize their current storage limitations while delaying upgrade decisions

;; =================================
;; CONSTANTS
;; =================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_STORAGE (err u101))
(define-constant ERR_INVALID_IMPORTANCE (err u102))
(define-constant ERR_USER_NOT_FOUND (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))

(define-constant FREE_STORAGE_LIMIT u15000000000) ;; 15GB in bytes
(define-constant PREMIUM_THRESHOLD u50000000000) ;; 50GB threshold for premium suggestions

;; Procrastination reasons
(define-constant PROCRASTINATION_REASONS 
  (list 
    "15GB is plenty for now"
    "Old photos aren't that important"
    "You can delete things later"
    "Prices might drop soon"
    "You have duplicates anyway"
    "Phone backs up automatically"
    "Free works fine so far"
    "Just compress the videos"
    "You never look at old files"
    "Being fiscally responsible"))

;; =================================
;; DATA MAPS AND VARIABLES
;; =================================

;; User storage tracking
(define-map user-storage-data
  { user: principal }
  {
    current-usage: uint,
    storage-limit: uint,
    last-updated: uint,
    upgrade-resistance-score: uint,
    procrastination-streak: uint
  })

;; Memory importance scoring
(define-map memory-importance-scores
  { user: principal, memory-id: (string-ascii 50) }
  {
    importance-score: uint,
    deletion-probability: uint,
    last-accessed: uint,
    file-size: uint,
    memory-type: (string-ascii 20)
  })

;; Upgrade resistance tracking
(define-map upgrade-resistance-history
  { user: principal, timestamp: uint }
  {
    reason-given: (string-ascii 60),
    resistance-strength: uint,
    user-response: (string-ascii 100)
  })

;; Global statistics
(define-data-var total-procrastination-events uint u0)
(define-data-var total-users-served uint u0)
(define-data-var average-resistance-score uint u75)

;; =================================
;; PRIVATE FUNCTIONS
;; =================================

;; Calculate storage sufficiency percentage
(define-private (calculate-sufficiency-percentage (current-usage uint) (storage-limit uint))
  (if (is-eq storage-limit u0)
    u0
    (/ (* current-usage u100) storage-limit)))

;; Generate resistance score based on usage patterns
(define-private (generate-resistance-score (usage-percent uint) (streak uint))
  (let ((base-score (if (< usage-percent u80) u90 u60))
        (streak-bonus (* streak u5)))
    (if (> (+ base-score streak-bonus) u100)
      u100
      (+ base-score streak-bonus))))

;; Get random procrastination reason (simplified random selection)
(define-private (get-procrastination-reason (seed uint))
  (let ((index (mod seed (len PROCRASTINATION_REASONS))))
    (unwrap-panic (element-at PROCRASTINATION_REASONS index))))

;; Calculate memory deletion probability
(define-private (calculate-deletion-probability (importance uint) (last-access uint) (current-block uint))
  (let ((access-gap (- current-block last-access))
        (base-prob (if (< importance u30) u80 u20)))
    (if (> access-gap u1000) ;; If not accessed in ~1000 blocks
      (+ base-prob u15)
      base-prob)))

;; Validate importance score
(define-private (is-valid-importance (score uint))
  (and (>= score u1) (<= score u100)))

;; =================================
;; READ-ONLY FUNCTIONS
;; =================================

;; Get user storage information
(define-read-only (get-user-storage-info (user principal))
  (map-get? user-storage-data { user: user }))

;; Check if storage upgrade is "needed"
(define-read-only (check-upgrade-necessity (user principal))
  (match (map-get? user-storage-data { user: user })
    storage-info (let ((usage-percent (calculate-sufficiency-percentage 
                                      (get current-usage storage-info)
                                      (get storage-limit storage-info))))
                      { 
                        upgrade-needed: (> usage-percent u90),
                        usage-percent: usage-percent,
                        resistance-score: (get upgrade-resistance-score storage-info)
                      })
    { upgrade-needed: false, usage-percent: u0, resistance-score: u0 }))

;; Get memory importance assessment
(define-read-only (get-memory-assessment (user principal) (memory-id (string-ascii 50)))
  (map-get? memory-importance-scores { user: user, memory-id: memory-id }))

;; Calculate total storage optimization potential
(define-read-only (calculate-storage-optimization (user principal))
  (match (map-get? user-storage-data { user: user })
    storage-info 
      (let ((current (get current-usage storage-info))
            (limit (get storage-limit storage-info)))
        {
          potential-savings: (/ current u4), ;; Assume 25% can be optimized
          compression-estimate: (/ current u8), ;; ~12.5% through compression
          duplicate-estimate: (/ current u10), ;; ~10% duplicates
          unnecessary-files: (/ current u6) ;; ~16% unnecessary
        })
    { potential-savings: u0, compression-estimate: u0, duplicate-estimate: u0, unnecessary-files: u0 }))

;; Get global statistics
(define-read-only (get-global-stats)
  {
    total-procrastination-events: (var-get total-procrastination-events),
    total-users-served: (var-get total-users-served),
    average-resistance-score: (var-get average-resistance-score)
  })

;; =================================
;; PUBLIC FUNCTIONS
;; =================================

;; Register new user storage profile
(define-public (register-user-storage (current-usage uint) (storage-limit uint))
  (let ((user tx-sender)
        (existing-data (map-get? user-storage-data { user: user })))
    (asserts! (is-none existing-data) ERR_ALREADY_EXISTS)
    (asserts! (<= current-usage storage-limit) ERR_INVALID_STORAGE)
    (asserts! (> storage-limit u0) ERR_INVALID_STORAGE)
    
    (let ((usage-percent (calculate-sufficiency-percentage current-usage storage-limit))
          (resistance-score (generate-resistance-score usage-percent u0)))
      
      (map-set user-storage-data
        { user: user }
        {
          current-usage: current-usage,
          storage-limit: storage-limit,
          last-updated: stacks-block-height,
          upgrade-resistance-score: resistance-score,
          procrastination-streak: u0
        })
      
      (var-set total-users-served (+ (var-get total-users-served) u1))
      (ok true))))

;; Update storage usage
(define-public (update-storage-usage (new-usage uint))
  (let ((user tx-sender))
    (match (map-get? user-storage-data { user: user })
      storage-info
        (begin
          (asserts! (<= new-usage (get storage-limit storage-info)) ERR_INVALID_STORAGE)
          
          (let ((usage-percent (calculate-sufficiency-percentage new-usage (get storage-limit storage-info)))
                (new-streak (if (> new-usage (get current-usage storage-info))
                              (+ (get procrastination-streak storage-info) u1)
                              (get procrastination-streak storage-info)))
                (resistance-score (generate-resistance-score usage-percent new-streak)))
            
            (map-set user-storage-data
              { user: user }
              (merge storage-info {
                current-usage: new-usage,
                last-updated: stacks-block-height,
                upgrade-resistance-score: resistance-score,
                procrastination-streak: new-streak
              }))
            (ok true)))
      ERR_USER_NOT_FOUND)))

;; Generate upgrade resistance advice
(define-public (generate-upgrade-resistance (user-submitted-reason (optional (string-ascii 100))))
  (let ((user tx-sender)
        (seed (mod stacks-block-height u10)))
    (match (map-get? user-storage-data { user: user })
      storage-info
        (let ((reason (get-procrastination-reason seed))
              (resistance-strength (get upgrade-resistance-score storage-info)))
          
          (map-set upgrade-resistance-history
            { user: user, timestamp: stacks-block-height }
            {
              reason-given: reason,
              resistance-strength: resistance-strength,
              user-response: (match user-submitted-reason 
                              response response 
                              "accepted")
            })
          
          (var-set total-procrastination-events (+ (var-get total-procrastination-events) u1))
          
          (ok {
            resistance-reason: reason,
            confidence-level: resistance-strength,
            suggested-action: "Continue using free storage",
            next-review-date: (+ stacks-block-height u1440) ;; ~1 day later
          }))
      ERR_USER_NOT_FOUND)))

;; Assess memory importance and deletion probability
(define-public (assess-memory-importance 
                (memory-id (string-ascii 50))
                (file-size uint)
                (memory-type (string-ascii 20))
                (personal-importance uint))
  (let ((user tx-sender))
    (asserts! (is-valid-importance personal-importance) ERR_INVALID_IMPORTANCE)
    (asserts! (> file-size u0) ERR_INVALID_STORAGE)
    
    (let ((deletion-prob (calculate-deletion-probability 
                          personal-importance 
                          stacks-block-height 
                          stacks-block-height)))
      
      (map-set memory-importance-scores
        { user: user, memory-id: memory-id }
        {
          importance-score: personal-importance,
          deletion-probability: deletion-prob,
          last-accessed: stacks-block-height,
          file-size: file-size,
          memory-type: memory-type
        })
      
      (ok {
        assessment: {
          keep-probability: (- u100 deletion-prob),
          deletion-probability: deletion-prob,
          importance-rating: personal-importance,
          recommendation: (if (> deletion-prob u60) "Consider deleting" "Keep for now")
        }
      }))))

;; Track storage usage patterns
(define-public (track-storage-usage (usage-type (string-ascii 30)) (amount uint))
  (let ((user tx-sender))
    (match (map-get? user-storage-data { user: user })
      storage-info
        (let ((new-usage (+ (get current-usage storage-info) amount)))
          (if (<= new-usage (get storage-limit storage-info))
            (update-storage-usage new-usage)
            (ok false))) ;; Storage would exceed limit
      ERR_USER_NOT_FOUND)))

