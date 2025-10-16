;; External Drive Location Mystery Solver
;; Tracks the last known whereabouts of that backup drive that definitely exists somewhere
;; and maintains a comprehensive database of backup drive locations and search strategies

;; =================================
;; CONSTANTS
;; =================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_DRIVE_NOT_FOUND (err u201))
(define-constant ERR_INVALID_LOCATION (err u202))
(define-constant ERR_ALREADY_REGISTERED (err u203))
(define-constant ERR_INVALID_CAPACITY (err u204))
(define-constant ERR_SEARCH_EXHAUSTED (err u205))

(define-constant MAX_SEARCH_ATTEMPTS u50)
(define-constant RECOVERY_PROBABILITY_THRESHOLD u25)
(define-constant HIGH_CONFIDENCE_THRESHOLD u80)

;; Common backup drive locations (for search pattern suggestions)
(define-constant COMMON_LOCATIONS
  (list
    "Desk drawer (top right)"
    "Old laptop bag in closet"
    "Box labeled 'computer stuff'"
    "Between couch cushions"
    "Car glove compartment"
    "Kitchen junk drawer"
    "Bedroom nightstand"
    "Office supply closet"
    "With old cables in garage"
    "Parents house somewhere"
    "That box from last move"
    "Friend borrowed it (maybe)"
    "Safe deposit box (optimistic)"
    "Actually lost forever"))

;; Search strategies based on situation
(define-constant SEARCH_STRATEGIES
  (list
    "Retrace last 3 locations visited"
    "Check all bags and containers"
    "Ask family members one by one"
    "Look in car and travel gear"
    "Search through old photos for clues"
    "Check with friends who helped you move"
    "Examine all storage areas methodically"
    "Consider if you lent it to someone"
    "Check warranty/purchase records for serial number"
    "Accept that it might be gone forever"))

;; =================================
;; DATA MAPS AND VARIABLES
;; =================================

;; Drive registry and tracking
(define-map backup-drive-registry
  { owner: principal, drive-id: (string-ascii 50) }
  {
    drive-name: (string-ascii 100),
    capacity-gb: uint,
    last-seen-location: (string-ascii 100),
    last-seen-timestamp: uint,
    confidence-level: uint,
    total-searches: uint,
    recovery-probability: uint,
    purchase-date: uint,
    serial-number: (optional (string-ascii 50)),
    distinctive-features: (string-ascii 200)
  })

;; Location history tracking
(define-map location-history
  { drive-id: (string-ascii 50), timestamp: uint }
  {
    location: (string-ascii 100),
    confidence: uint,
    reported-by: principal,
    verification-status: (string-ascii 20),
    search-notes: (string-ascii 200)
  })

;; Search attempt logging
(define-map search-attempts
  { owner: principal, drive-id: (string-ascii 50), attempt-number: uint }
  {
    search-location: (string-ascii 100),
    search-strategy: (string-ascii 100),
    success: bool,
    time-spent-minutes: uint,
    notes: (string-ascii 200),
    next-suggested-location: (string-ascii 100)
  })

;; Drive recovery success stories (for inspiration)
(define-map recovery-success-stories
  { story-id: uint }
  {
    drive-type: (string-ascii 50),
    missing-duration-days: uint,
    found-location: (string-ascii 100),
    search-attempts-count: uint,
    recovery-method: (string-ascii 150),
    lessons-learned: (string-ascii 200)
  })

;; Global statistics
(define-data-var total-registered-drives uint u0)
(define-data-var total-successful-recoveries uint u0)
(define-data-var total-search-attempts uint u0)
(define-data-var average-recovery-time-days uint u14)
(define-data-var success-story-counter uint u0)

;; =================================
;; PRIVATE FUNCTIONS
;; =================================

;; Calculate recovery probability based on various factors
(define-private (calculate-recovery-probability (days-missing uint) (search-attempts-count uint) (confidence-level uint))
  (let ((time-factor (if (< days-missing u30) u40 u20))
        (search-factor (if (< search-attempts-count u10) u30 u10))
        (confidence-factor (/ confidence-level u2)))
    (let ((total-score (+ time-factor search-factor confidence-factor)))
      (if (> total-score u100) u100 total-score))))

;; Get suggested location based on search history
(define-private (get-suggested-location (attempt-count uint))
  (let ((index (mod attempt-count (len COMMON_LOCATIONS))))
    (unwrap-panic (element-at COMMON_LOCATIONS index))))

;; Get search strategy based on attempt number
(define-private (get-search-strategy (attempt-number uint))
  (let ((index (mod attempt-number (len SEARCH_STRATEGIES))))
    (unwrap-panic (element-at SEARCH_STRATEGIES index))))

;; Calculate confidence degradation over time
(define-private (calculate-confidence-degradation (initial-confidence uint) (days-elapsed uint))
  (let ((degradation (/ days-elapsed u7))) ;; Reduce confidence by ~14% per week
    (if (> degradation initial-confidence)
      u1 ;; Minimum confidence of 1%
      (- initial-confidence degradation))))

;; Validate drive capacity (must be reasonable)
(define-private (is-valid-capacity (capacity uint))
  (and (>= capacity u1) (<= capacity u10000))) ;; Between 1GB and 10TB

;; Calculate search efficiency score
(define-private (calculate-search-efficiency (attempts uint) (time-spent uint))
  (if (is-eq attempts u0)
    u0
    (let ((avg-time-per-attempt (/ time-spent attempts)))
      (if (< avg-time-per-attempt u30) ;; Less than 30 min per attempt = efficient
        u80
        u40))))

;; =================================
;; READ-ONLY FUNCTIONS
;; =================================

;; Get drive information
(define-read-only (get-drive-info (owner principal) (drive-id (string-ascii 50)))
  (map-get? backup-drive-registry { owner: owner, drive-id: drive-id }))

;; Get location history for a drive
(define-read-only (get-location-history (drive-id (string-ascii 50)) (timestamp uint))
  (map-get? location-history { drive-id: drive-id, timestamp: timestamp }))

;; Get recovery probability assessment
(define-read-only (assess-recovery-probability (owner principal) (drive-id (string-ascii 50)))
  (match (map-get? backup-drive-registry { owner: owner, drive-id: drive-id })
    drive-info
      (let ((days-missing (/ (- stacks-block-height (get last-seen-timestamp drive-info)) u144)) ;; ~144 blocks per day
            (attempts (get total-searches drive-info))
            (confidence (get confidence-level drive-info)))
        {
          current-probability: (calculate-recovery-probability days-missing attempts confidence),
          days-missing: days-missing,
          search-attempts: attempts,
          confidence-level: confidence,
          status: (if (> (calculate-recovery-probability days-missing attempts confidence) RECOVERY_PROBABILITY_THRESHOLD)
                   "Recoverable with effort"
                   "Consider replacement")
        })
    { current-probability: u0, days-missing: u0, search-attempts: u0, confidence-level: u0, status: "Drive not registered" }))

;; Get search statistics for a user
(define-read-only (get-user-search-stats (owner principal))
  ;; This would normally iterate through user's drives, simplified for demo
  {
    total-drives-registered: u1, ;; Simplified
    total-search-time-spent: u240, ;; 4 hours example
    success-rate: u25, ;; 25% example
    most-common-location: "Desk drawer"
  })

;; Get global recovery statistics
(define-read-only (get-global-recovery-stats)
  {
    total-registered-drives: (var-get total-registered-drives),
    total-successful-recoveries: (var-get total-successful-recoveries),
    total-search-attempts: (var-get total-search-attempts),
    average-recovery-time-days: (var-get average-recovery-time-days),
    overall-success-rate: (if (> (var-get total-registered-drives) u0)
                           (/ (* (var-get total-successful-recoveries) u100) (var-get total-registered-drives))
                           u0)
  })

;; Get success story for inspiration
(define-read-only (get-success-story (story-id uint))
  (map-get? recovery-success-stories { story-id: story-id }))

;; =================================
;; PUBLIC FUNCTIONS
;; =================================

;; Register a new backup drive
(define-public (register-backup-drive
                (drive-id (string-ascii 50))
                (drive-name (string-ascii 100))
                (capacity-gb uint)
                (last-known-location (string-ascii 100))
                (distinctive-features (string-ascii 200))
                (purchase-date uint))
  (let ((owner tx-sender))
    (asserts! (is-none (map-get? backup-drive-registry { owner: owner, drive-id: drive-id })) ERR_ALREADY_REGISTERED)
    (asserts! (is-valid-capacity capacity-gb) ERR_INVALID_CAPACITY)
    (asserts! (> (len last-known-location) u0) ERR_INVALID_LOCATION)
    
    (map-set backup-drive-registry
      { owner: owner, drive-id: drive-id }
      {
        drive-name: drive-name,
        capacity-gb: capacity-gb,
        last-seen-location: last-known-location,
        last-seen-timestamp: stacks-block-height,
        confidence-level: u90, ;; Start with high confidence
        total-searches: u0,
        recovery-probability: u75, ;; Initial optimism
        purchase-date: purchase-date,
        serial-number: none,
        distinctive-features: distinctive-features
      })
    
    ;; Log initial location
    (map-set location-history
      { drive-id: drive-id, timestamp: stacks-block-height }
      {
        location: last-known-location,
        confidence: u90,
        reported-by: owner,
        verification-status: "self-reported",
        search-notes: "Initial registration"
      })
    
    (var-set total-registered-drives (+ (var-get total-registered-drives) u1))
    (ok true)))

;; Update drive location when found or moved
(define-public (update-drive-location
                (drive-id (string-ascii 50))
                (new-location (string-ascii 100))
                (confidence uint)
                (notes (string-ascii 200)))
  (let ((owner tx-sender))
    (match (map-get? backup-drive-registry { owner: owner, drive-id: drive-id })
      drive-info
        (begin
          (asserts! (> (len new-location) u0) ERR_INVALID_LOCATION)
          (asserts! (and (>= confidence u1) (<= confidence u100)) ERR_INVALID_LOCATION)
          
          ;; Update drive registry
          (map-set backup-drive-registry
            { owner: owner, drive-id: drive-id }
            (merge drive-info {
              last-seen-location: new-location,
              last-seen-timestamp: stacks-block-height,
              confidence-level: confidence,
              recovery-probability: (calculate-recovery-probability u0 (get total-searches drive-info) confidence)
            }))
          
          ;; Log location update
          (map-set location-history
            { drive-id: drive-id, timestamp: stacks-block-height }
            {
              location: new-location,
              confidence: confidence,
              reported-by: owner,
              verification-status: "updated",
              search-notes: notes
            })
          
          (ok true))
      ERR_DRIVE_NOT_FOUND)))

;; Log a search attempt
(define-public (log-search-attempt
                (drive-id (string-ascii 50))
                (search-location (string-ascii 100))
                (success bool)
                (time-spent-minutes uint)
                (notes (string-ascii 200)))
  (let ((owner tx-sender))
    (match (map-get? backup-drive-registry { owner: owner, drive-id: drive-id })
      drive-info
        (let ((attempt-number (+ (get total-searches drive-info) u1))
              (strategy (get-search-strategy attempt-number)))
          
          ;; Log the search attempt
          (map-set search-attempts
            { owner: owner, drive-id: drive-id, attempt-number: attempt-number }
            {
              search-location: search-location,
              search-strategy: strategy,
              success: success,
              time-spent-minutes: time-spent-minutes,
              notes: notes,
              next-suggested-location: (get-suggested-location attempt-number)
            })
          
          ;; Update drive info
          (let ((new-confidence (if success u95 (calculate-confidence-degradation (get confidence-level drive-info) u1)))
                (new-recovery-prob (calculate-recovery-probability 
                                    (/ (- stacks-block-height (get last-seen-timestamp drive-info)) u144)
                                    attempt-number
                                    new-confidence)))
            
            (map-set backup-drive-registry
              { owner: owner, drive-id: drive-id }
              (merge drive-info {
                total-searches: attempt-number,
                confidence-level: new-confidence,
                recovery-probability: new-recovery-prob
              }))
            
            ;; If successful, update recovery stats
            (if success
              (var-set total-successful-recoveries (+ (var-get total-successful-recoveries) u1))
              true)
            
            (var-set total-search-attempts (+ (var-get total-search-attempts) u1))
            
            (ok {
              attempt-logged: true,
              next-strategy: strategy,
              suggested-location: (get-suggested-location attempt-number),
              updated-probability: new-recovery-prob
            })))
      ERR_DRIVE_NOT_FOUND)))

;; Get personalized search suggestions
(define-public (get-search-suggestions (drive-id (string-ascii 50)))
  (let ((owner tx-sender))
    (match (map-get? backup-drive-registry { owner: owner, drive-id: drive-id })
      drive-info
        (let ((attempts (get total-searches drive-info))
              (days-missing (/ (- stacks-block-height (get last-seen-timestamp drive-info)) u144)))
          (ok {
            primary-suggestion: (get-suggested-location attempts),
            search-strategy: (get-search-strategy attempts),
            urgency-level: (if (< (get recovery-probability drive-info) RECOVERY_PROBABILITY_THRESHOLD) "High" "Medium"),
            estimated-search-time: (if (< attempts u5) u30 u60), ;; Minutes
            motivation-message: (if (< days-missing u30) 
                                 "Don't give up, it's probably nearby!" 
                                 "Consider if you really need it back...")
          }))
      ERR_DRIVE_NOT_FOUND)))

;; Add a success story for community inspiration
(define-public (share-success-story
                (drive-type (string-ascii 50))
                (missing-duration-days uint)
                (found-location (string-ascii 100))
                (search-attempts-count uint)
                (recovery-method (string-ascii 150))
                (lessons-learned (string-ascii 200)))
  (let ((story-id (var-get success-story-counter)))
    (map-set recovery-success-stories
      { story-id: story-id }
      {
        drive-type: drive-type,
        missing-duration-days: missing-duration-days,
        found-location: found-location,
        search-attempts-count: search-attempts-count,
        recovery-method: recovery-method,
        lessons-learned: lessons-learned
      })
    
    (var-set success-story-counter (+ story-id u1))
    (ok story-id)))

