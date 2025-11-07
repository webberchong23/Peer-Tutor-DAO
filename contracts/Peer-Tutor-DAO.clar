(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-session-not-active (err u104))
(define-constant err-session-already-started (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-already-registered (err u107))

(define-constant badge-first-session u1)
(define-constant badge-veteran-tutor u2) 
(define-constant badge-elite-rating u3)
(define-constant badge-session-master u4)
(define-constant badge-top-earner u5)

(define-constant err-slot-taken (err u300))
(define-constant err-invalid-time-slot (err u301))
(define-constant err-slot-not-found (err u302))

(define-constant referral-bonus-rate u200)
(define-constant err-self-referral (err u400))
(define-constant err-referrer-not-found (err u401))

(define-data-var next-slot-id uint u1)

(define-constant err-badge-not-found (err u200))

(define-data-var next-session-id uint u1)
(define-data-var platform-fee uint u500)

(define-map tutors principal
  { 
    name: (string-ascii 50),
    hourly-rate: uint,
    rating: uint,
    total-sessions: uint,
    earnings: uint,
    active: bool
  }
)

(define-map sessions uint
  {
    tutor: principal,
    student: principal,
    start-time: uint,
    end-time: (optional uint),
    hourly-rate: uint,
    total-cost: uint,
    status: (string-ascii 20),
    subject: (string-ascii 100)
  }
)

(define-map student-balances principal uint)

(define-read-only (get-tutor (tutor principal))
  (map-get? tutors tutor)
)

(define-read-only (get-session (session-id uint))
  (map-get? sessions session-id)
)

(define-read-only (get-student-balance (student principal))
  (default-to u0 (map-get? student-balances student))
)

(define-read-only (get-platform-fee)
  (var-get platform-fee)
)

(define-read-only (calculate-session-cost (session-id uint))
  (match (map-get? sessions session-id)
    session-data
    (match (get end-time session-data)
      end-time
      (let
        (
          (duration-blocks (- end-time (get start-time session-data)))
          (duration-hours (/ duration-blocks u144))
          (base-cost (* duration-hours (get hourly-rate session-data)))
          (fee-amount (/ (* base-cost (var-get platform-fee)) u10000))
        )
        (+ base-cost fee-amount)
      )
      u0
    )
    u0
  )
)

(define-public (register-tutor (name (string-ascii 50)) (hourly-rate uint))
  (let
    (
      (tutor-data (map-get? tutors tx-sender))
    )
    (asserts! (is-none tutor-data) err-already-registered)
    (asserts! (> hourly-rate u0) err-invalid-amount)
    (map-set tutors tx-sender
      {
        name: name,
        hourly-rate: hourly-rate,
        rating: u5000,
        total-sessions: u0,
        earnings: u0,
        active: true
      }
    )
    (ok true)
  )
)

(define-public (update-tutor-rate (new-rate uint))
  (let
    (
      (tutor-data (unwrap! (map-get? tutors tx-sender) err-not-found))
    )
    (asserts! (> new-rate u0) err-invalid-amount)
    (map-set tutors tx-sender
      (merge tutor-data { hourly-rate: new-rate })
    )
    (ok true)
  )
)

(define-public (deposit-funds)
  (let
    (
      (amount (stx-get-balance tx-sender))
      (current-balance (get-student-balance tx-sender))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set student-balances tx-sender (+ current-balance amount))
    (ok true)
  )
)

(define-public (start-session (tutor principal) (subject (string-ascii 100)))
  (let
    (
      (session-id (var-get next-session-id))
      (tutor-data (unwrap! (map-get? tutors tutor) err-not-found))
      (student-balance (get-student-balance tx-sender))
    )
    (asserts! (get active tutor-data) err-unauthorized)
    (asserts! (>= student-balance (* (get hourly-rate tutor-data) u2)) err-insufficient-funds)
    (map-set sessions session-id
      {
        tutor: tutor,
        student: tx-sender,
        start-time: stacks-block-height,
        end-time: none,
        hourly-rate: (get hourly-rate tutor-data),
        total-cost: u0,
        status: "active",
        subject: subject
      }
    )
    (var-set next-session-id (+ session-id u1))
    (ok session-id)
  )
)

(define-public (end-session (session-id uint))
  (let
    (
      (session-data (unwrap! (map-get? sessions session-id) err-not-found))
      (tutor-data (unwrap! (map-get? tutors (get tutor session-data)) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get tutor session-data)) (is-eq tx-sender (get student session-data))) err-unauthorized)
    (asserts! (is-eq (get status session-data) "active") err-session-not-active)
    (let
      (
        (end-time stacks-block-height)
        (duration-blocks (- end-time (get start-time session-data)))
        (duration-hours (if (> (/ duration-blocks u144) u1) (/ duration-blocks u144) u1))
        (base-cost (* duration-hours (get hourly-rate session-data)))
        (fee-amount (/ (* base-cost (var-get platform-fee)) u10000))
        (total-cost (+ base-cost fee-amount))
        (student-balance (get-student-balance (get student session-data)))
      )
      (asserts! (>= student-balance total-cost) err-insufficient-funds)
      (map-set sessions session-id
        (merge session-data 
          {
            end-time: (some end-time),
            total-cost: total-cost,
            status: "completed"
          }
        )
      )
      (map-set student-balances (get student session-data) (- student-balance total-cost))
      (try! (as-contract (stx-transfer? base-cost tx-sender (get tutor session-data))))
      (map-set tutors (get tutor session-data)
        (merge tutor-data
          {
            total-sessions: (+ (get total-sessions tutor-data) u1),
            earnings: (+ (get earnings tutor-data) base-cost)
          }
        )
      )
      (ok total-cost)
    )
  )
)

(define-public (rate-tutor (tutor principal) (rating uint))
  (let
    (
      (tutor-data (unwrap! (map-get? tutors tutor) err-not-found))
    )
    (asserts! (and (>= rating u1) (<= rating u10000)) err-invalid-amount)
    (map-set tutors tutor
      (merge tutor-data
        {
          rating: (/ (+ (* (get rating tutor-data) (get total-sessions tutor-data)) rating) (+ (get total-sessions tutor-data) u1))
        }
      )
    )
    (ok true)
  )
)

(define-public (withdraw-student-funds (amount uint))
  (let
    (
      (balance (get-student-balance tx-sender))
    )
    (asserts! (<= amount balance) err-insufficient-funds)
    (map-set student-balances tx-sender (- balance amount))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (ok true)
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-amount)
    (var-set platform-fee new-fee)
    (ok true)
  )
)

(define-public (toggle-tutor-status)
  (let
    (
      (tutor-data (unwrap! (map-get? tutors tx-sender) err-not-found))
    )
    (map-set tutors tx-sender
      (merge tutor-data { active: (not (get active tutor-data)) })
    )
    (ok (not (get active tutor-data)))
  )
)

(define-map tutor-badges principal (list 10 uint))
(define-map badge-metadata uint { name: (string-ascii 30), description: (string-ascii 100), requirement: uint })

(define-data-var badges-initialized bool false)

(define-private (initialize-badges)
  (begin
    (map-set badge-metadata badge-first-session { name: "First Steps", description: "Completed your first tutoring session", requirement: u1 })
    (map-set badge-metadata badge-veteran-tutor { name: "Veteran Tutor", description: "Completed 25+ tutoring sessions", requirement: u25 })
    (map-set badge-metadata badge-elite-rating { name: "Elite Rating", description: "Maintained 8500+ average rating", requirement: u8500 })
    (map-set badge-metadata badge-session-master { name: "Session Master", description: "Completed 100+ tutoring sessions", requirement: u100 })
    (map-set badge-metadata badge-top-earner { name: "Top Earner", description: "Earned 1,000,000+ STX total", requirement: u1000000 })
    (var-set badges-initialized true)
  )
)

(define-read-only (get-tutor-badges (tutor principal))
  (default-to (list) (map-get? tutor-badges tutor))
)

(define-read-only (get-badge-info (badge-id uint))
  (map-get? badge-metadata badge-id)
)

(define-read-only (has-badge (tutor principal) (badge-id uint))
  (is-some (index-of (get-tutor-badges tutor) badge-id))
)

(define-private (award-badge (tutor principal) (badge-id uint))
  (let
    (
      (current-badges (get-tutor-badges tutor))
    )
    (if (has-badge tutor badge-id)
      false
      (begin
        (map-set tutor-badges tutor (unwrap-panic (as-max-len? (append current-badges badge-id) u10)))
        true
      )
    )
  )
)

(define-private (check-and-award-badges (tutor principal))
  (let
    (
      (tutor-data (unwrap-panic (map-get? tutors tutor)))
      (total-sessions (get total-sessions tutor-data))
      (rating (get rating tutor-data))
      (earnings (get earnings tutor-data))
    )
    (begin
      (if (not (var-get badges-initialized)) (initialize-badges) true)
      (if (>= total-sessions u1) (award-badge tutor badge-first-session) false)
      (if (>= total-sessions u25) (award-badge tutor badge-veteran-tutor) false)
      (if (>= rating u8500) (award-badge tutor badge-elite-rating) false)
      (if (>= total-sessions u100) (award-badge tutor badge-session-master) false)
      (if (>= earnings u1000000) (award-badge tutor badge-top-earner) false)
      true
    )
  )
)

(define-public (update-badges (tutor principal))
  (begin
    (asserts! (is-some (map-get? tutors tutor)) err-not-found)
    (check-and-award-badges tutor)
    (ok (get-tutor-badges tutor))
  )
)


(define-map availability-slots uint
  {
    tutor: principal,
    start-block: uint,
    duration-hours: uint,
    reserved: bool,
    student: (optional principal)
  }
)

(define-map tutor-availability principal (list 50 uint))

(define-read-only (get-availability-slot (slot-id uint))
  (map-get? availability-slots slot-id)
)

(define-read-only (get-tutor-slots (tutor principal))
  (default-to (list) (map-get? tutor-availability tutor))
)

(define-public (create-availability (start-block uint) (duration-hours uint))
  (let
    (
      (slot-id (var-get next-slot-id))
      (tutor-data (unwrap! (map-get? tutors tx-sender) err-not-found))
      (current-slots (get-tutor-slots tx-sender))
    )
    (asserts! (get active tutor-data) err-unauthorized)
    (asserts! (> start-block stacks-block-height) err-invalid-time-slot)
    (asserts! (and (> duration-hours u0) (<= duration-hours u8)) err-invalid-amount)
    (map-set availability-slots slot-id
      {
        tutor: tx-sender,
        start-block: start-block,
        duration-hours: duration-hours,
        reserved: false,
        student: none
      }
    )
    (map-set tutor-availability tx-sender 
      (unwrap-panic (as-max-len? (append current-slots slot-id) u50))
    )
    (var-set next-slot-id (+ slot-id u1))
    (ok slot-id)
  )
)

(define-public (book-slot (slot-id uint))
  (let
    (
      (slot-data (unwrap! (map-get? availability-slots slot-id) err-slot-not-found))
      (tutor-data (unwrap! (map-get? tutors (get tutor slot-data)) err-not-found))
      (student-balance (get-student-balance tx-sender))
      (required-balance (* (get hourly-rate tutor-data) (get duration-hours slot-data)))
    )
    (asserts! (not (get reserved slot-data)) err-slot-taken)
    (asserts! (> (get start-block slot-data) stacks-block-height) err-invalid-time-slot)
    (asserts! (>= student-balance required-balance) err-insufficient-funds)
    (map-set availability-slots slot-id
      (merge slot-data { reserved: true, student: (some tx-sender) })
    )
    (ok true)
  )
)

(define-public (start-scheduled-session (slot-id uint) (subject (string-ascii 100)))
  (let
    (
      (slot-data (unwrap! (map-get? availability-slots slot-id) err-slot-not-found))
      (session-id (var-get next-session-id))
    )
    (asserts! (get reserved slot-data) err-unauthorized)
    (asserts! (is-eq (some tx-sender) (get student slot-data)) err-unauthorized)
    (asserts! (<= (get start-block slot-data) stacks-block-height) err-invalid-time-slot)
    (try! (start-session (get tutor slot-data) subject))
    (ok session-id)
  )
)

(define-map tutor-referrals principal
  {
    referrer: (optional principal),
    referral-count: uint,
    referral-earnings: uint
  }
)

(define-map referrer-network principal (list 100 principal))

(define-read-only (get-referral-info (tutor principal))
  (map-get? tutor-referrals tutor)
)

(define-read-only (get-referrer-network (referrer principal))
  (default-to (list) (map-get? referrer-network referrer))
)

(define-public (register-tutor-with-referral 
  (name (string-ascii 50)) 
  (hourly-rate uint) 
  (referrer (optional principal)))
  (let
    (
      (tutor-data (map-get? tutors tx-sender))
    )
    (asserts! (is-none tutor-data) err-already-registered)
    (asserts! (> hourly-rate u0) err-invalid-amount)
    (match referrer
      ref-principal
      (begin
        (asserts! (not (is-eq tx-sender ref-principal)) err-self-referral)
        (asserts! (is-some (map-get? tutors ref-principal)) err-referrer-not-found)
        (let
          (
            (ref-data (default-to 
              { referrer: none, referral-count: u0, referral-earnings: u0 }
              (map-get? tutor-referrals ref-principal)))
            (ref-network (get-referrer-network ref-principal))
          )
          (map-set tutor-referrals ref-principal
            (merge ref-data { referral-count: (+ (get referral-count ref-data) u1) })
          )
          (map-set referrer-network ref-principal
            (unwrap-panic (as-max-len? (append ref-network tx-sender) u100))
          )
        )
      )
      true
    )
    (map-set tutors tx-sender
      {
        name: name,
        hourly-rate: hourly-rate,
        rating: u5000,
        total-sessions: u0,
        earnings: u0,
        active: true
      }
    )
    (map-set tutor-referrals tx-sender
      { referrer: referrer, referral-count: u0, referral-earnings: u0 }
    )
    (ok true)
  )
)

(define-private (process-referral-bonus (tutor principal) (session-earnings uint))
  (match (map-get? tutor-referrals tutor)
    referral-data
    (match (get referrer referral-data)
      referrer-principal
      (let
        (
          (bonus-amount (/ (* session-earnings referral-bonus-rate) u10000))
          (referrer-data (unwrap-panic (map-get? tutor-referrals referrer-principal)))
        )
        (try! (as-contract (stx-transfer? bonus-amount tx-sender referrer-principal)))
        (map-set tutor-referrals referrer-principal
          (merge referrer-data 
            { referral-earnings: (+ (get referral-earnings referrer-data) bonus-amount) }
          )
        )
        (ok true)
      )
      (ok false)
    )
    (ok false)
  )
)


(define-map bundle-templates uint
  {
    tutor: principal,
    name: (string-ascii 50),
    session-count: uint,
    price-per-bundle: uint,
    discount-rate: uint,
    active: bool,
    sold-count: uint
  }
)

(define-map student-bundles { student: principal, bundle-id: uint }
  {
    sessions-remaining: uint,
    purchased-at: uint,
    expiry-block: uint
  }
)

(define-data-var next-bundle-id uint u1)

(define-constant err-bundle-not-found (err u500))
(define-constant err-bundle-inactive (err u501))
(define-constant err-no-sessions-remaining (err u502))
(define-constant err-bundle-expired (err u503))

(define-public (create-bundle 
  (name (string-ascii 50))
  (session-count uint)
  (discount-rate uint))
  (let
    (
      (bundle-id (var-get next-bundle-id))
      (tutor-data (unwrap! (map-get? tutors tx-sender) err-not-found))
      (price-per-bundle (/ (* (* (get hourly-rate tutor-data) session-count) (- u10000 discount-rate)) u10000))
    )
    (asserts! (get active tutor-data) err-unauthorized)
    (asserts! (and (>= session-count u3) (<= session-count u50)) err-invalid-amount)
    (asserts! (<= discount-rate u5000) err-invalid-amount)
    (map-set bundle-templates bundle-id
      {
        tutor: tx-sender,
        name: name,
        session-count: session-count,
        price-per-bundle: price-per-bundle,
        discount-rate: discount-rate,
        active: true,
        sold-count: u0
      }
    )
    (var-set next-bundle-id (+ bundle-id u1))
    (ok bundle-id)
  )
)

(define-public (toggle-bundle-status (bundle-id uint))
  (let
    (
      (bundle-data (unwrap! (map-get? bundle-templates bundle-id) err-bundle-not-found))
    )
    (asserts! (is-eq tx-sender (get tutor bundle-data)) err-unauthorized)
    (map-set bundle-templates bundle-id
      (merge bundle-data { active: (not (get active bundle-data)) })
    )
    (ok (not (get active bundle-data)))
  )
)

(define-public (purchase-bundle (bundle-id uint) (expiry-blocks uint))
  (let
    (
      (bundle-data (unwrap! (map-get? bundle-templates bundle-id) err-bundle-not-found))
      (student-balance (get-student-balance tx-sender))
      (bundle-key { student: tx-sender, bundle-id: bundle-id })
    )
    (asserts! (get active bundle-data) err-bundle-inactive)
    (asserts! (>= student-balance (get price-per-bundle bundle-data)) err-insufficient-funds)
    (map-set student-balances tx-sender (- student-balance (get price-per-bundle bundle-data)))
    (try! (as-contract (stx-transfer? (get price-per-bundle bundle-data) tx-sender (get tutor bundle-data))))
    (map-set student-bundles bundle-key
      {
        sessions-remaining: (get session-count bundle-data),
        purchased-at: stacks-block-height,
        expiry-block: (+ stacks-block-height expiry-blocks)
      }
    )
    (map-set bundle-templates bundle-id
      (merge bundle-data { sold-count: (+ (get sold-count bundle-data) u1) })
    )
    (ok true)
  )
)

(define-public (redeem-bundle-session (bundle-id uint) (tutor principal) (subject (string-ascii 100)))
  (let
    (
      (bundle-key { student: tx-sender, bundle-id: bundle-id })
      (student-bundle (unwrap! (map-get? student-bundles bundle-key) err-bundle-not-found))
      (bundle-data (unwrap! (map-get? bundle-templates bundle-id) err-bundle-not-found))
    )
    (asserts! (is-eq tutor (get tutor bundle-data)) err-unauthorized)
    (asserts! (> (get sessions-remaining student-bundle) u0) err-no-sessions-remaining)
    (asserts! (<= stacks-block-height (get expiry-block student-bundle)) err-bundle-expired)
    (map-set student-bundles bundle-key
      (merge student-bundle { sessions-remaining: (- (get sessions-remaining student-bundle) u1) })
    )
    (try! (start-session tutor subject))
    (ok true)
  )
)

(define-read-only (get-bundle (bundle-id uint))
  (map-get? bundle-templates bundle-id)
)

(define-read-only (get-student-bundle (student principal) (bundle-id uint))
  (map-get? student-bundles { student: student, bundle-id: bundle-id })
)