;; title: financial-aid-coordinator
;; version: 1.0.0
;; summary: Comprehensive financial aid management system for education institutions
;; description: Process aid applications, verify enrollment, disburse funds, track refunds, and ensure federal compliance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-STUDENT-NOT-FOUND (err u101))
(define-constant ERR-APPLICATION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-INSUFFICIENT-FUNDS (err u104))
(define-constant ERR-INVALID-DATA (err u105))
(define-constant ERR-ALREADY-DISBURSED (err u106))
(define-constant ERR-NOT-ENROLLED (err u107))
(define-constant ERR-INELIGIBLE (err u108))

;; Enrollment status constants
(define-constant ENROLLMENT-FULL-TIME u1)
(define-constant ENROLLMENT-HALF-TIME u2)
(define-constant ENROLLMENT-LESS-HALF u3)
(define-constant ENROLLMENT-NOT-ENROLLED u4)

;; Application status constants
(define-constant APP-STATUS-PENDING u1)
(define-constant APP-STATUS-APPROVED u2)
(define-constant APP-STATUS-DENIED u3)
(define-constant APP-STATUS-DISBURSED u4)

;; Aid type constants
(define-constant AID-TYPE-PELL-GRANT u1)
(define-constant AID-TYPE-SEOG u2)
(define-constant AID-TYPE-STATE-GRANT u3)
(define-constant AID-TYPE-SUBSIDIZED-LOAN u4)
(define-constant AID-TYPE-UNSUBSIDIZED-LOAN u5)
(define-constant AID-TYPE-SCHOLARSHIP u6)

;; Disbursement status constants
(define-constant DISB-STATUS-PENDING u1)
(define-constant DISB-STATUS-PROCESSED u2)
(define-constant DISB-STATUS-REFUNDED u3)

;; Data Variables
(define-data-var student-id-nonce uint u0)
(define-data-var application-id-nonce uint u0)
(define-data-var disbursement-id-nonce uint u0)
(define-data-var refund-id-nonce uint u0)
(define-data-var total-aid-disbursed uint u0)

;; Data Maps

;; Student Registry
(define-map student-registry
  { student-id: uint }
  {
    student-identifier: (string-ascii 50),
    enrollment-status: uint,
    credit-hours: uint,
    expected-family-contribution: uint,
    cost-of-attendance: uint,
    academic-standing: bool,
    registration-date: uint,
    is-active: bool
  }
)

;; Financial Aid Applications
(define-map aid-applications
  { application-id: uint }
  {
    student-id: uint,
    aid-type: uint,
    academic-year: (string-ascii 20),
    academic-term: (string-ascii 20),
    requested-amount: uint,
    approved-amount: uint,
    application-date: uint,
    processed-date: uint,
    status: uint,
    processor: principal
  }
)

;; Disbursements
(define-map disbursements
  { disbursement-id: uint }
  {
    application-id: uint,
    student-id: uint,
    aid-type: uint,
    amount: uint,
    disbursement-date: uint,
    status: uint,
    processed-by: principal
  }
)

;; Refunds
(define-map refunds
  { refund-id: uint }
  {
    disbursement-id: uint,
    student-id: uint,
    refund-amount: uint,
    reason: (string-ascii 100),
    refund-date: uint,
    processed-by: principal
  }
)

;; Enrollment Verification Records
(define-map enrollment-verifications
  { student-id: uint, verification-date: uint }
  {
    enrollment-status: uint,
    credit-hours: uint,
    verified-by: principal,
    is-eligible: bool
  }
)

;; Administrator access control
(define-map authorized-admins
  { admin: principal }
  { role: (string-ascii 30), authorized: bool }
)

;; Public Functions

;; Register new student
(define-public (register-student
  (student-identifier (string-ascii 50))
  (enrollment-status uint)
  (credit-hours uint)
  (efc uint)
  (coa uint))
  (let
    (
      (new-student-id (+ (var-get student-id-nonce) u1))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len student-identifier) u0) ERR-INVALID-DATA)
    (asserts! (or (is-eq enrollment-status ENROLLMENT-FULL-TIME) 
                  (is-eq enrollment-status ENROLLMENT-HALF-TIME) 
                  (is-eq enrollment-status ENROLLMENT-LESS-HALF)) ERR-INVALID-STATUS)
    (map-set student-registry
      { student-id: new-student-id }
      {
        student-identifier: student-identifier,
        enrollment-status: enrollment-status,
        credit-hours: credit-hours,
        expected-family-contribution: efc,
        cost-of-attendance: coa,
        academic-standing: true,
        registration-date: stacks-block-height,
        is-active: true
      }
    )
    (var-set student-id-nonce new-student-id)
    (ok new-student-id)
  )
)

;; Update enrollment status
(define-public (update-enrollment-status (student-id uint) (new-status uint) (new-credit-hours uint))
  (let
    (
      (student (unwrap! (map-get? student-registry { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set student-registry
      { student-id: student-id }
      (merge student {
        enrollment-status: new-status,
        credit-hours: new-credit-hours
      })
    )
    ;; Record verification
    (map-set enrollment-verifications
      { student-id: student-id, verification-date: stacks-block-height }
      {
        enrollment-status: new-status,
        credit-hours: new-credit-hours,
        verified-by: tx-sender,
        is-eligible: (and (>= new-credit-hours u12) (get academic-standing student))
      }
    )
    (ok true)
  )
)

;; Submit financial aid application
(define-public (submit-application
  (student-id uint)
  (aid-type uint)
  (academic-year (string-ascii 20))
  (academic-term (string-ascii 20))
  (requested-amount uint))
  (let
    (
      (new-app-id (+ (var-get application-id-nonce) u1))
      (student (unwrap! (map-get? student-registry { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active student) ERR-NOT-ENROLLED)
    (asserts! (> requested-amount u0) ERR-INVALID-DATA)
    (map-set aid-applications
      { application-id: new-app-id }
      {
        student-id: student-id,
        aid-type: aid-type,
        academic-year: academic-year,
        academic-term: academic-term,
        requested-amount: requested-amount,
        approved-amount: u0,
        application-date: stacks-block-height,
        processed-date: u0,
        status: APP-STATUS-PENDING,
        processor: tx-sender
      }
    )
    (var-set application-id-nonce new-app-id)
    (ok new-app-id)
  )
)

;; Process application (approve or deny)
(define-public (process-application (application-id uint) (new-status uint) (approved-amount uint))
  (let
    (
      (application (unwrap! (map-get? aid-applications { application-id: application-id }) ERR-APPLICATION-NOT-FOUND))
      (student (unwrap! (map-get? student-registry { student-id: (get student-id application) }) ERR-STUDENT-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status application) APP-STATUS-PENDING) ERR-INVALID-STATUS)
    (asserts! (or (is-eq new-status APP-STATUS-APPROVED) (is-eq new-status APP-STATUS-DENIED)) ERR-INVALID-STATUS)
    (map-set aid-applications
      { application-id: application-id }
      (merge application {
        approved-amount: approved-amount,
        processed-date: stacks-block-height,
        status: new-status,
        processor: tx-sender
      })
    )
    (ok true)
  )
)

;; Disburse financial aid
(define-public (disburse-aid (application-id uint))
  (let
    (
      (new-disb-id (+ (var-get disbursement-id-nonce) u1))
      (application (unwrap! (map-get? aid-applications { application-id: application-id }) ERR-APPLICATION-NOT-FOUND))
      (student (unwrap! (map-get? student-registry { student-id: (get student-id application) }) ERR-STUDENT-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status application) APP-STATUS-APPROVED) ERR-INVALID-STATUS)
    (asserts! (get is-active student) ERR-NOT-ENROLLED)
    (asserts! (> (get approved-amount application) u0) ERR-INSUFFICIENT-FUNDS)
    ;; Create disbursement record
    (map-set disbursements
      { disbursement-id: new-disb-id }
      {
        application-id: application-id,
        student-id: (get student-id application),
        aid-type: (get aid-type application),
        amount: (get approved-amount application),
        disbursement-date: stacks-block-height,
        status: DISB-STATUS-PROCESSED,
        processed-by: tx-sender
      }
    )
    ;; Update application status
    (map-set aid-applications
      { application-id: application-id }
      (merge application { status: APP-STATUS-DISBURSED })
    )
    ;; Update total disbursed
    (var-set total-aid-disbursed (+ (var-get total-aid-disbursed) (get approved-amount application)))
    (var-set disbursement-id-nonce new-disb-id)
    (ok new-disb-id)
  )
)

;; Process refund
(define-public (process-refund
  (disbursement-id uint)
  (refund-amount uint)
  (reason (string-ascii 100)))
  (let
    (
      (new-refund-id (+ (var-get refund-id-nonce) u1))
      (disbursement (unwrap! (map-get? disbursements { disbursement-id: disbursement-id }) ERR-APPLICATION-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= refund-amount (get amount disbursement)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (is-eq (get status disbursement) DISB-STATUS-PROCESSED) ERR-INVALID-STATUS)
    ;; Create refund record
    (map-set refunds
      { refund-id: new-refund-id }
      {
        disbursement-id: disbursement-id,
        student-id: (get student-id disbursement),
        refund-amount: refund-amount,
        reason: reason,
        refund-date: stacks-block-height,
        processed-by: tx-sender
      }
    )
    ;; Update disbursement status
    (map-set disbursements
      { disbursement-id: disbursement-id }
      (merge disbursement { status: DISB-STATUS-REFUNDED })
    )
    (var-set refund-id-nonce new-refund-id)
    (ok new-refund-id)
  )
)

;; Verify enrollment for aid eligibility
(define-public (verify-enrollment-eligibility (student-id uint))
  (let
    (
      (student (unwrap! (map-get? student-registry { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
      (is-eligible (and 
                    (get is-active student)
                    (get academic-standing student)
                    (>= (get credit-hours student) u12)))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set enrollment-verifications
      { student-id: student-id, verification-date: stacks-block-height }
      {
        enrollment-status: (get enrollment-status student),
        credit-hours: (get credit-hours student),
        verified-by: tx-sender,
        is-eligible: is-eligible
      }
    )
    (ok is-eligible)
  )
)

;; Calculate aid eligibility
(define-public (calculate-eligibility (student-id uint))
  (let
    (
      (student (unwrap! (map-get? student-registry { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
      (financial-need (if (>= (get cost-of-attendance student) (get expected-family-contribution student))
                          (- (get cost-of-attendance student) (get expected-family-contribution student))
                          u0))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (ok financial-need)
  )
)

;; Update student academic standing
(define-public (update-academic-standing (student-id uint) (new-standing bool))
  (let
    (
      (student (unwrap! (map-get? student-registry { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (map-set student-registry
      { student-id: student-id }
      (merge student { academic-standing: new-standing })
    )
    (ok true)
  )
)

;; Authorize administrator
(define-public (authorize-admin (admin principal) (role (string-ascii 30)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-admins
      { admin: admin }
      { role: role, authorized: true }
    )
    (ok true)
  )
)

;; Revoke administrator authorization
(define-public (revoke-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-admins
      { admin: admin }
      { role: "", authorized: false }
    )
    (ok true)
  )
)

;; Read-only functions

;; Get student information
(define-read-only (get-student-info (student-id uint))
  (map-get? student-registry { student-id: student-id })
)

;; Get application details
(define-read-only (get-application-details (application-id uint))
  (map-get? aid-applications { application-id: application-id })
)

;; Get disbursement details
(define-read-only (get-disbursement-details (disbursement-id uint))
  (map-get? disbursements { disbursement-id: disbursement-id })
)

;; Get refund details
(define-read-only (get-refund-details (refund-id uint))
  (map-get? refunds { refund-id: refund-id })
)

;; Get enrollment verification
(define-read-only (get-enrollment-verification (student-id uint) (verification-date uint))
  (map-get? enrollment-verifications { student-id: student-id, verification-date: verification-date })
)

;; Check if admin is authorized
(define-read-only (is-admin-authorized (admin principal))
  (default-to false (get authorized (map-get? authorized-admins { admin: admin })))
)

;; Get student count
(define-read-only (get-student-count)
  (ok (var-get student-id-nonce))
)

;; Get application count
(define-read-only (get-application-count)
  (ok (var-get application-id-nonce))
)

;; Get disbursement count
(define-read-only (get-disbursement-count)
  (ok (var-get disbursement-id-nonce))
)

;; Get total aid disbursed
(define-read-only (get-total-aid-disbursed)
  (ok (var-get total-aid-disbursed))
)

;; Check enrollment eligibility
(define-read-only (check-enrollment-eligibility (student-id uint))
  (let
    (
      (student (unwrap! (map-get? student-registry { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
    )
    (ok (and 
      (get is-active student)
      (get academic-standing student)
      (>= (get credit-hours student) u12)))
  )
)

;; Private functions

;; Check if user is authorized admin
(define-private (is-admin (user principal))
  (or
    (is-eq user CONTRACT-OWNER)
    (default-to false (get authorized (map-get? authorized-admins { admin: user })))
  )
)

