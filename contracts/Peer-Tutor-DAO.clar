(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-session-not-active (err u104))
(define-constant err-session-already-started (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-already-registered (err u107))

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
