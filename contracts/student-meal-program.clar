;; Student Meal Program Management Contract
;; Ensures food-insecure students receive adequate nutrition

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-STUDENT-NOT-FOUND (err u201))
(define-constant ERR-INSUFFICIENT-CREDITS (err u202))
(define-constant ERR-MEAL-NOT-AVAILABLE (err u203))
(define-constant ERR-INVALID-MEAL-TYPE (err u204))
(define-constant ERR-PROGRAM-NOT-FOUND (err u205))

;; Data Variables
(define-data-var next-program-id uint u1)
(define-data-var next-meal-id uint u1)
(define-data-var daily-meal-limit uint u3)

;; Data Maps
(define-map meal-programs
  { program-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    eligibility-criteria: (string-ascii 100),
    daily-credit-allocation: uint,
    active: bool
  }
)

(define-map student-enrollments
  { student-id: principal, program-id: uint }
  {
    enrollment-date: uint,
    status: (string-ascii 20),
    dietary-restrictions: (string-ascii 100),
    emergency-contact: (string-ascii 50)
  }
)

(define-map student-meal-credits
  { student-id: principal }
  {
    total-credits: uint,
    used-credits: uint,
    last-refill-date: uint,
    daily-limit: uint
  }
)

(define-map available-meals
  { meal-id: uint }
  {
    name: (string-ascii 50),
    meal-type: (string-ascii 20), ;; breakfast, lunch, dinner, snack
    nutritional-value: uint,
    allergens: (string-ascii 100),
    cost-credits: uint,
    available-quantity: uint
  }
)

(define-map meal-transactions
  { transaction-id: uint }
  {
    student-id: principal,
    meal-id: uint,
    transaction-date: uint,
    credits-used: uint,
    meal-type: (string-ascii 20)
  }
)

(define-map daily-nutrition-tracking
  { student-id: principal, date: uint }
  {
    breakfast-consumed: bool,
    lunch-consumed: bool,
    dinner-consumed: bool,
    total-nutrition-value: uint,
    meals-count: uint
  }
)

;; Read-only functions
(define-read-only (get-meal-program (program-id uint))
  (map-get? meal-programs { program-id: program-id })
)

(define-read-only (get-student-credits (student-id principal))
  (map-get? student-meal-credits { student-id: student-id })
)

(define-read-only (get-available-meal (meal-id uint))
  (map-get? available-meals { meal-id: meal-id })
)

(define-read-only (check-student-enrollment (student-id principal) (program-id uint))
  (map-get? student-enrollments { student-id: student-id, program-id: program-id })
)

(define-read-only (get-daily-nutrition (student-id principal) (date uint))
  (map-get? daily-nutrition-tracking { student-id: student-id, date: date })
)

;; Public functions
(define-public (create-meal-program
  (name (string-ascii 50))
  (description (string-ascii 200))
  (eligibility-criteria (string-ascii 100))
  (daily-credit-allocation uint)
)
  (let ((program-id (var-get next-program-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set meal-programs
      { program-id: program-id }
      {
        name: name,
        description: description,
        eligibility-criteria: eligibility-criteria,
        daily-credit-allocation: daily-credit-allocation,
        active: true
      }
    )
    (var-set next-program-id (+ program-id u1))
    (ok program-id)
  )
)

(define-public (enroll-student
  (program-id uint)
  (dietary-restrictions (string-ascii 100))
  (emergency-contact (string-ascii 50))
)
  (let ((student-id tx-sender))
    (match (map-get? meal-programs { program-id: program-id })
      program (begin
        (asserts! (get active program) ERR-PROGRAM-NOT-FOUND)

        ;; Create enrollment record
        (map-set student-enrollments
          { student-id: student-id, program-id: program-id }
          {
            enrollment-date: block-height,
            status: "active",
            dietary-restrictions: dietary-restrictions,
            emergency-contact: emergency-contact
          }
        )

        ;; Initialize meal credits
        (map-set student-meal-credits
          { student-id: student-id }
          {
            total-credits: (get daily-credit-allocation program),
            used-credits: u0,
            last-refill-date: block-height,
            daily-limit: (var-get daily-meal-limit)
          }
        )

        (ok true)
      )
      ERR-PROGRAM-NOT-FOUND
    )
  )
)

(define-public (add-meal
  (name (string-ascii 50))
  (meal-type (string-ascii 20))
  (nutritional-value uint)
  (allergens (string-ascii 100))
  (cost-credits uint)
  (available-quantity uint)
)
  (let ((meal-id (var-get next-meal-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set available-meals
      { meal-id: meal-id }
      {
        name: name,
        meal-type: meal-type,
        nutritional-value: nutritional-value,
        allergens: allergens,
        cost-credits: cost-credits,
        available-quantity: available-quantity
      }
    )
    (var-set next-meal-id (+ meal-id u1))
    (ok meal-id)
  )
)

(define-public (purchase-meal (meal-id uint))
  (let (
    (student-id tx-sender)
    (current-date block-height)
  )
    (match (map-get? available-meals { meal-id: meal-id })
      meal (begin
        (asserts! (> (get available-quantity meal) u0) ERR-MEAL-NOT-AVAILABLE)

        (match (map-get? student-meal-credits { student-id: student-id })
          credits (begin
            (asserts! (>= (- (get total-credits credits) (get used-credits credits))
                         (get cost-credits meal)) ERR-INSUFFICIENT-CREDITS)

            ;; Update student credits
            (map-set student-meal-credits
              { student-id: student-id }
              (merge credits { used-credits: (+ (get used-credits credits) (get cost-credits meal)) })
            )

            ;; Update meal availability
            (map-set available-meals
              { meal-id: meal-id }
              (merge meal { available-quantity: (- (get available-quantity meal) u1) })
            )

            ;; Update daily nutrition tracking
            (let ((nutrition-key { student-id: student-id, date: current-date }))
              (match (map-get? daily-nutrition-tracking nutrition-key)
                existing-nutrition (map-set daily-nutrition-tracking
                  nutrition-key
                  (merge existing-nutrition {
                    total-nutrition-value: (+ (get total-nutrition-value existing-nutrition) (get nutritional-value meal)),
                    meals-count: (+ (get meals-count existing-nutrition) u1)
                  })
                )
                (map-set daily-nutrition-tracking
                  nutrition-key
                  {
                    breakfast-consumed: (is-eq (get meal-type meal) "breakfast"),
                    lunch-consumed: (is-eq (get meal-type meal) "lunch"),
                    dinner-consumed: (is-eq (get meal-type meal) "dinner"),
                    total-nutrition-value: (get nutritional-value meal),
                    meals-count: u1
                  }
                )
              )
            )

            (ok true)
          )
          ERR-STUDENT-NOT-FOUND
        )
      )
      ERR-MEAL-NOT-AVAILABLE
    )
  )
)

(define-public (refill-daily-credits (student-id principal) (program-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? meal-programs { program-id: program-id })
      program (begin
        (match (map-get? student-meal-credits { student-id: student-id })
          credits (begin
            (map-set student-meal-credits
              { student-id: student-id }
              (merge credits {
                total-credits: (+ (get total-credits credits) (get daily-credit-allocation program)),
                last-refill-date: block-height
              })
            )
            (ok true)
          )
          ERR-STUDENT-NOT-FOUND
        )
      )
      ERR-PROGRAM-NOT-FOUND
    )
  )
)

(define-public (update-dietary-restrictions
  (program-id uint)
  (new-restrictions (string-ascii 100))
)
  (let ((student-id tx-sender))
    (match (map-get? student-enrollments { student-id: student-id, program-id: program-id })
      enrollment (begin
        (map-set student-enrollments
          { student-id: student-id, program-id: program-id }
          (merge enrollment { dietary-restrictions: new-restrictions })
        )
        (ok true)
      )
      ERR-STUDENT-NOT-FOUND
    )
  )
)

;; Admin functions
(define-public (update-daily-meal-limit (new-limit uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set daily-meal-limit new-limit)
    (ok true)
  )
)

(define-public (deactivate-program (program-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? meal-programs { program-id: program-id })
      program (begin
        (map-set meal-programs
          { program-id: program-id }
          (merge program { active: false })
        )
        (ok true)
      )
      ERR-PROGRAM-NOT-FOUND
    )
  )
)
