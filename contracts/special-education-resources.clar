;; Special Education Resource Allocation Contract
;; Ensures students with disabilities receive appropriate support

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-STUDENT-NOT-FOUND (err u401))
(define-constant ERR-IEP-NOT-FOUND (err u402))
(define-constant ERR-RESOURCE-NOT-AVAILABLE (err u403))
(define-constant ERR-ACCOMMODATION-NOT-FOUND (err u404))
(define-constant ERR-INVALID-DISABILITY-TYPE (err u405))
(define-constant ERR-RESOURCE-ALREADY-ALLOCATED (err u406))

;; Data Variables
(define-data-var next-iep-id uint u1)
(define-data-var next-resource-id uint u1)
(define-data-var next-accommodation-id uint u1)

;; Data Maps
(define-map special-education-students
  { student-id: principal }
  {
    name: (string-ascii 50),
    grade: uint,
    disability-type: (string-ascii 50),
    severity-level: uint,
    enrollment-date: uint,
    case-manager: (string-ascii 50),
    parent-contact: (string-ascii 100),
    active-status: bool
  }
)

(define-map individualized-education-plans
  { iep-id: uint }
  {
    student-id: principal,
    creation-date: uint,
    review-date: uint,
    goals: (string-ascii 500),
    accommodations: (string-ascii 300),
    modifications: (string-ascii 300),
    service-hours: uint,
    status: (string-ascii 20)
  }
)

(define-map special-education-resources
  { resource-id: uint }
  {
    resource-type: (string-ascii 50), ;; assistive-tech, therapy, aide, etc.
    name: (string-ascii 100),
    description: (string-ascii 200),
    availability: uint,
    allocated: uint,
    cost-per-unit: uint,
    provider: (string-ascii 50)
  }
)

(define-map resource-allocations
  { student-id: principal, resource-id: uint }
  {
    allocation-date: uint,
    quantity-allocated: uint,
    start-date: uint,
    end-date: uint,
    status: (string-ascii 20),
    effectiveness-rating: (optional uint)
  }
)

(define-map accommodations
  { accommodation-id: uint }
  {
    student-id: principal,
    accommodation-type: (string-ascii 50),
    description: (string-ascii 200),
    implementation-date: uint,
    review-frequency: uint,
    responsible-staff: (string-ascii 50),
    active: bool
  }
)

(define-map progress-tracking
  { student-id: principal, tracking-date: uint }
  {
    academic-progress: uint, ;; 1-10 scale
    behavioral-progress: uint,
    social-progress: uint,
    goal-completion-rate: uint,
    notes: (string-ascii 300),
    evaluator: (string-ascii 50)
  }
)

(define-map therapy-sessions
  { student-id: principal, session-date: uint }
  {
    therapy-type: (string-ascii 30), ;; speech, occupational, physical, etc.
    therapist: (string-ascii 50),
    duration: uint,
    goals-addressed: (string-ascii 200),
    progress-notes: (string-ascii 300),
    next-session-date: uint
  }
)

;; Read-only functions
(define-read-only (get-student-profile (student-id principal))
  (map-get? special-education-students { student-id: student-id })
)

(define-read-only (get-iep (iep-id uint))
  (map-get? individualized-education-plans { iep-id: iep-id })
)

(define-read-only (get-resource (resource-id uint))
  (map-get? special-education-resources { resource-id: resource-id })
)

(define-read-only (get-accommodation (accommodation-id uint))
  (map-get? accommodations { accommodation-id: accommodation-id })
)

(define-read-only (get-resource-allocation (student-id principal) (resource-id uint))
  (map-get? resource-allocations { student-id: student-id, resource-id: resource-id })
)

(define-read-only (get-progress-report (student-id principal) (tracking-date uint))
  (map-get? progress-tracking { student-id: student-id, tracking-date: tracking-date })
)

(define-read-only (check-resource-availability (resource-id uint))
  (match (map-get? special-education-resources { resource-id: resource-id })
    resource (ok (> (- (get availability resource) (get allocated resource)) u0))
    ERR-RESOURCE-NOT-AVAILABLE
  )
)

;; Public functions
(define-public (register-special-education-student
  (name (string-ascii 50))
  (grade uint)
  (disability-type (string-ascii 50))
  (severity-level uint)
  (case-manager (string-ascii 50))
  (parent-contact (string-ascii 100))
)
  (let ((student-id tx-sender))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED) ;; Only admin can register
    (asserts! (<= severity-level u5) ERR-INVALID-DISABILITY-TYPE)

    (map-set special-education-students
      { student-id: student-id }
      {
        name: name,
        grade: grade,
        disability-type: disability-type,
        severity-level: severity-level,
        enrollment-date: block-height,
        case-manager: case-manager,
        parent-contact: parent-contact,
        active-status: true
      }
    )
    (ok student-id)
  )
)

(define-public (create-iep
  (student-id principal)
  (goals (string-ascii 500))
  (iep-accommodations (string-ascii 300))
  (modifications (string-ascii 300))
  (service-hours uint)
)
  (let ((iep-id (var-get next-iep-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? special-education-students { student-id: student-id })
      student (begin
        (map-set individualized-education-plans
          { iep-id: iep-id }
          {
            student-id: student-id,
            creation-date: block-height,
            review-date: (+ block-height u365),
            goals: goals,
            accommodations: iep-accommodations,
            modifications: modifications,
            service-hours: service-hours,
            status: "active"
          }
        )
        (var-set next-iep-id (+ iep-id u1))
        (ok iep-id)
      )
      ERR-STUDENT-NOT-FOUND
    )
  )
)

(define-public (add-special-education-resource
  (resource-type (string-ascii 50))
  (name (string-ascii 100))
  (description (string-ascii 200))
  (availability uint)
  (cost-per-unit uint)
  (provider (string-ascii 50))
)
  (let ((resource-id (var-get next-resource-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set special-education-resources
      { resource-id: resource-id }
      {
        resource-type: resource-type,
        name: name,
        description: description,
        availability: availability,
        allocated: u0,
        cost-per-unit: cost-per-unit,
        provider: provider
      }
    )
    (var-set next-resource-id (+ resource-id u1))
    (ok resource-id)
  )
)

(define-public (allocate-resource
  (student-id principal)
  (resource-id uint)
  (quantity-requested uint)
  (start-date uint)
  (end-date uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? special-education-resources { resource-id: resource-id })
      resource (begin
        (asserts! (>= (- (get availability resource) (get allocated resource)) quantity-requested)
                  ERR-RESOURCE-NOT-AVAILABLE)

        (match (map-get? special-education-students { student-id: student-id })
          student (begin
            ;; Check if resource already allocated to this student
            (asserts! (is-none (map-get? resource-allocations { student-id: student-id, resource-id: resource-id }))
                      ERR-RESOURCE-ALREADY-ALLOCATED)

            ;; Create allocation record
            (map-set resource-allocations
              { student-id: student-id, resource-id: resource-id }
              {
                allocation-date: block-height,
                quantity-allocated: quantity-requested,
                start-date: start-date,
                end-date: end-date,
                status: "active",
                effectiveness-rating: none
              }
            )

            ;; Update resource allocation count
            (map-set special-education-resources
              { resource-id: resource-id }
              (merge resource { allocated: (+ (get allocated resource) quantity-requested) })
            )

            (ok true)
          )
          ERR-STUDENT-NOT-FOUND
        )
      )
      ERR-RESOURCE-NOT-AVAILABLE
    )
  )
)

(define-public (create-accommodation
  (student-id principal)
  (accommodation-type (string-ascii 50))
  (description (string-ascii 200))
  (review-frequency uint)
  (responsible-staff (string-ascii 50))
)
  (let ((accommodation-id (var-get next-accommodation-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? special-education-students { student-id: student-id })
      student (begin
        (map-set accommodations
          { accommodation-id: accommodation-id }
          {
            student-id: student-id,
            accommodation-type: accommodation-type,
            description: description,
            implementation-date: block-height,
            review-frequency: review-frequency,
            responsible-staff: responsible-staff,
            active: true
          }
        )
        (var-set next-accommodation-id (+ accommodation-id u1))
        (ok accommodation-id)
      )
      ERR-STUDENT-NOT-FOUND
    )
  )
)

(define-public (record-progress
  (student-id principal)
  (academic-progress uint)
  (behavioral-progress uint)
  (social-progress uint)
  (goal-completion-rate uint)
  (notes (string-ascii 300))
  (evaluator (string-ascii 50))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= academic-progress u10) ERR-NOT-AUTHORIZED)
    (asserts! (<= behavioral-progress u10) ERR-NOT-AUTHORIZED)
    (asserts! (<= social-progress u10) ERR-NOT-AUTHORIZED)
    (asserts! (<= goal-completion-rate u100) ERR-NOT-AUTHORIZED)

    (match (map-get? special-education-students { student-id: student-id })
      student (begin
        (map-set progress-tracking
          { student-id: student-id, tracking-date: block-height }
          {
            academic-progress: academic-progress,
            behavioral-progress: behavioral-progress,
            social-progress: social-progress,
            goal-completion-rate: goal-completion-rate,
            notes: notes,
            evaluator: evaluator
          }
        )
        (ok true)
      )
      ERR-STUDENT-NOT-FOUND
    )
  )
)

(define-public (schedule-therapy-session
  (student-id principal)
  (therapy-type (string-ascii 30))
  (therapist (string-ascii 50))
  (duration uint)
  (goals-addressed (string-ascii 200))
  (progress-notes (string-ascii 300))
  (next-session-date uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? special-education-students { student-id: student-id })
      student (begin
        (map-set therapy-sessions
          { student-id: student-id, session-date: block-height }
          {
            therapy-type: therapy-type,
            therapist: therapist,
            duration: duration,
            goals-addressed: goals-addressed,
            progress-notes: progress-notes,
            next-session-date: next-session-date
          }
        )
        (ok true)
      )
      ERR-STUDENT-NOT-FOUND
    )
  )
)

(define-public (update-iep-review
  (iep-id uint)
  (new-goals (string-ascii 500))
  (new-iep-accommodations (string-ascii 300))
  (new-service-hours uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? individualized-education-plans { iep-id: iep-id })
      iep (begin
        (map-set individualized-education-plans
          { iep-id: iep-id }
          (merge iep {
            goals: new-goals,
            accommodations: new-iep-accommodations,
            service-hours: new-service-hours,
            review-date: (+ block-height u365) ;; Next review in 1 year
          })
        )
        (ok true)
      )
      ERR-IEP-NOT-FOUND
    )
  )
)

(define-public (rate-resource-effectiveness
  (student-id principal)
  (resource-id uint)
  (effectiveness-rating uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= effectiveness-rating u10) ERR-NOT-AUTHORIZED)

    (match (map-get? resource-allocations { student-id: student-id, resource-id: resource-id })
      allocation (begin
        (map-set resource-allocations
          { student-id: student-id, resource-id: resource-id }
          (merge allocation { effectiveness-rating: (some effectiveness-rating) })
        )
        (ok true)
      )
      ERR-RESOURCE-NOT-AVAILABLE
    )
  )
)

;; Admin functions
(define-public (deactivate-student (student-id principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (match (map-get? special-education-students { student-id: student-id })
      student (begin
        (map-set special-education-students
          { student-id: student-id }
          (merge student { active-status: false })
        )
        (ok true)
      )
      ERR-STUDENT-NOT-FOUND
    )
  )
)
