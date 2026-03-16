;; LinguaNet - On-Chain Language Learning Marketplace
;; Contract: lingua-market
;; Description: A minimal marketplace for tokenized language lessons.
;; Each purchase mints a non-transferable enrollment token recorded on-chain.
;; No cross-contract calls or trait usage.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and Error Codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-AUTHORIZED u100)
(define-constant ERR-ALREADY-EXISTS u101)
(define-constant ERR-NOT-FOUND u102)
(define-constant ERR-INVALID-INPUT u103)
(define-constant ERR-PAUSED u104)
(define-constant ERR-NOT-ACTIVE u105)
(define-constant ERR-SOLD-OUT u106)
(define-constant ERR-ALREADY-ENROLLED u107)
(define-constant ERR-TRANSFER-FAILED u108)

(define-constant MAX-TITLE-LEN u64)
(define-constant MAX-DESC-LEN u64)
(define-constant MAX-FEE-BIPS u10000) ;; 100% = 10000 bips

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Variables
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var contract-owner principal tx-sender)
(define-data-var fee-recipient principal tx-sender)
(define-data-var fee-bips uint u250) ;; default 2.50%
(define-data-var paused bool false)
(define-data-var token-id-counter uint u0)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; lessons: lesson-id -> lesson record
(define-map lessons
  { lesson-id: uint }
  {
    teacher: principal,
    title: (string-utf8 64),
    description-hash: (string-utf8 64),
    price: uint,
    max-seats: uint,        ;; u0 means unlimited
    seats-sold: uint,
    active: bool
  }
)

;; enrollments: token-id -> enrollment record
(define-map enrollments
  { token-id: uint }
  {
    owner: principal,
    lesson-id: uint,
    issued-at: uint
  }
)

;; student-index: (owner, lesson-id) -> token-id
(define-map student-index
  { owner: principal, lesson-id: uint }
  { token-id: uint }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-owner)
  (ok (var-get contract-owner))
)

(define-read-only (get-fee)
  (ok { recipient: (var-get fee-recipient), bips: (var-get fee-bips) })
)

(define-read-only (get-paused)
  (ok (var-get paused))
)

(define-read-only (is-owner (who principal))
  (ok (is-eq who (var-get contract-owner)))
)

(define-private (assert-owner)
  (if (is-eq tx-sender (var-get contract-owner))
      (ok true)
      (err ERR-NOT-AUTHORIZED)))


(define-private (bool->unit (b bool) (e uint))
  (if b (ok true) (err e)))

(define-private (lte (a uint) (b uint)) (ok (or (is-eq a b) (< a b))))

(define-private (lt (a uint) (b uint)) (ok (< a b)))

(define-private (compute-fee (price uint))
  (let ((bips (var-get fee-bips)))
    (ok (/ (* price bips) u10000))
  )
)

(define-private (can-sell-seat (max-seats uint) (sold uint))
  (if (is-eq max-seats u0)
      (ok true)
      (ok (< sold max-seats))))

(define-private (next-token-id)
  (let ((curr (var-get token-id-counter)))
    (var-set token-id-counter (+ curr u1))
    (ok (+ curr u1))
  )
)

(define-private (mint-enrollment
  (lesson-id uint)
  (teacher principal)
  (title (string-utf8 64))
  (description-hash (string-utf8 64))
  (price uint)
  (cap uint)
  (sold uint)
  (active bool))
  (let ((new-id (+ (var-get token-id-counter) u1)))
    (var-set token-id-counter new-id)
    (map-set enrollments { token-id: new-id }
      { owner: tx-sender, lesson-id: lesson-id, issued-at: new-id })
    (map-set student-index { owner: tx-sender, lesson-id: lesson-id } { token-id: new-id })
    (map-set lessons { lesson-id: lesson-id }
      {
        teacher: teacher,
        title: title,
        description-hash: description-hash,
        price: price,
        max-seats: cap,
        seats-sold: (+ sold u1),
        active: active
      })
    (ok new-id)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Admin Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (transfer-ownership (new-owner principal))
  (if (is-eq tx-sender (var-get contract-owner))
      (begin
        (var-set contract-owner new-owner)
        (ok true)
      )
      (err ERR-NOT-AUTHORIZED))
)

(define-public (set-fee (recipient principal) (bips uint))
  (if (is-eq tx-sender (var-get contract-owner))
      (if (<= bips MAX-FEE-BIPS)
          (begin
            (var-set fee-recipient recipient)
            (var-set fee-bips bips)
            (ok true)
          )
          (err ERR-INVALID-INPUT))
      (err ERR-NOT-AUTHORIZED))
)

(define-public (set-paused (flag bool))
  (if (is-eq tx-sender (var-get contract-owner))
      (begin
        (var-set paused flag)
        (ok true)
      )
      (err ERR-NOT-AUTHORIZED))
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Teacher Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (add-lesson
  (lesson-id uint)
  (title (string-utf8 64))
  (description-hash (string-utf8 64))
  (price uint)
  (max-seats uint))
  (if (> price u0)
      (match (map-get? lessons { lesson-id: lesson-id })
        lesson-exists (err ERR-ALREADY-EXISTS)
        (begin
          (map-set lessons { lesson-id: lesson-id }
            {
              teacher: tx-sender,
              title: title,
              description-hash: description-hash,
              price: price,
              max-seats: max-seats,
              seats-sold: u0,
              active: true
            })
          (ok true)
        )
      )
      (err ERR-INVALID-INPUT))
)

(define-public (update-lesson
  (lesson-id uint)
  (title (string-utf8 64))
  (description-hash (string-utf8 64))
  (price uint)
  (max-seats uint)
  (active bool))
  (if (> price u0)
      (match (map-get? lessons { lesson-id: lesson-id })
        lesson
        (if (is-eq (get teacher lesson) tx-sender)
            (let ((sold (get seats-sold lesson)))
              (if (or (is-eq max-seats u0) (>= max-seats sold))
                  (begin
                    (map-set lessons { lesson-id: lesson-id }
                      {
                        teacher: (get teacher lesson),
                        title: title,
                        description-hash: description-hash,
                        price: price,
                        max-seats: max-seats,
                        seats-sold: (get seats-sold lesson),
                        active: active
                      })
                    (ok true)
                  )
                  (err ERR-INVALID-INPUT)))
            (err ERR-NOT-AUTHORIZED))
        (err ERR-NOT-FOUND)
      )
      (err ERR-INVALID-INPUT))
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Purchase Function
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (purchase (lesson-id uint))
  (if (not (var-get paused))
      (match (map-get? lessons { lesson-id: lesson-id })
        lesson
        (if (get active lesson)
            (let ((sold (get seats-sold lesson))
                  (cap (get max-seats lesson))
                  (price (get price lesson))
                  (teacher (get teacher lesson)))
              (if (or (is-eq cap u0) (< sold cap))
                  (match (map-get? student-index { owner: tx-sender, lesson-id: lesson-id })
                    existing (err ERR-ALREADY-ENROLLED)
                    (let ((bips (var-get fee-bips))
                          (recipient (var-get fee-recipient)))
                      (let ((fee (/ (* price bips) u10000))
                            (to-teacher (- price (/ (* price bips) u10000))))
                        (match (stx-transfer? to-teacher tx-sender teacher)
                          ok1
                          (if (> fee u0)
                              (match (stx-transfer? fee tx-sender recipient)
                                ok2 (mint-enrollment lesson-id teacher (get title lesson) (get description-hash lesson) price cap sold (get active lesson))
                                err2 (err ERR-TRANSFER-FAILED))
                              (mint-enrollment lesson-id teacher (get title lesson) (get description-hash lesson) price cap sold (get active lesson)))
                          err1 (err ERR-TRANSFER-FAILED))
                      )
                    )
                  )
                  (err ERR-SOLD-OUT)))
            (err ERR-NOT-ACTIVE))
        (err ERR-NOT-FOUND))
      (err ERR-PAUSED))
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-Only Queries
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-lesson (lesson-id uint))
  (ok (map-get? lessons { lesson-id: lesson-id }))
)

(define-read-only (get-enrollment (token-id uint))
  (ok (map-get? enrollments { token-id: token-id }))
)

(define-read-only (get-enrollment-by (owner principal) (lesson-id uint))
  (ok (map-get? student-index { owner: owner, lesson-id: lesson-id }))
)

(define-read-only (has-access (owner principal) (lesson-id uint))
  (match (map-get? student-index { owner: owner, lesson-id: lesson-id })
    idx (ok true)
    (ok false))
)

(define-read-only (get-total-supply)
  (ok (var-get token-id-counter))
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Non-Transferable Tokens (No transfer function)
;; Access tokens are deliberately non-transferable to reflect course access.
;; To enable transfers, add appropriate logic and checks in the future.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; End of contract
