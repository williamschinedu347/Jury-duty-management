;; Jury Coordinator Smart Contract
;; Comprehensive jury duty management system for court operations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-already-processed (err u106))
(define-constant err-trial-not-active (err u107))

;; Data Variables
(define-data-var total-jurors uint u0)
(define-data-var total-trials uint u0)
(define-data-var total-exemptions uint u0)
(define-data-var daily-compensation uint u50)
(define-data-var mileage-rate uint u1)

;; Data Maps

;; Juror registry
(define-map jurors
    { juror-id: uint }
    {
        principal-id: principal,
        name: (string-ascii 100),
        address: (string-ascii 200),
        phone: (string-ascii 20),
        eligible: bool,
        times-served: uint,
        last-service-date: uint,
        status: (string-ascii 20),
        registration-date: uint
    }
)

;; Principal to juror ID mapping
(define-map principal-to-juror
    { principal-id: principal }
    { juror-id: uint }
)

;; Exemption requests
(define-map exemption-requests
    { exemption-id: uint }
    {
        juror-id: uint,
        reason: (string-ascii 200),
        documentation: (string-ascii 500),
        request-date: uint,
        status: (string-ascii 20),
        reviewed-by: (optional principal),
        review-date: (optional uint),
        notes: (optional (string-ascii 500))
    }
)

;; Trial records
(define-map trials
    { trial-id: uint }
    {
        case-number: (string-ascii 50),
        trial-date: uint,
        required-jurors: uint,
        trial-type: (string-ascii 50),
        status: (string-ascii 20),
        created-by: principal,
        estimated-days: uint
    }
)

;; Trial juror assignments
(define-map trial-assignments
    { trial-id: uint, juror-id: uint }
    {
        assigned: bool,
        confirmed: bool,
        assignment-date: uint
    }
)

;; Attendance records
(define-map attendance-records
    { attendance-id: uint }
    {
        trial-id: uint,
        juror-id: uint,
        date: uint,
        present: bool,
        check-in-time: (optional uint),
        notes: (optional (string-ascii 200))
    }
)

;; Compensation records
(define-map compensation-records
    { compensation-id: uint }
    {
        juror-id: uint,
        trial-id: uint,
        days-served: uint,
        daily-rate: uint,
        mileage: uint,
        mileage-reimbursement: uint,
        meal-allowance: uint,
        total-amount: uint,
        paid: bool,
        payment-date: (optional uint)
    }
)

;; Counters
(define-data-var exemption-counter uint u0)
(define-data-var attendance-counter uint u0)
(define-data-var compensation-counter uint u0)

;; Read-only functions

(define-read-only (get-juror (juror-id uint))
    (map-get? jurors { juror-id: juror-id })
)

(define-read-only (get-juror-by-principal (principal-id principal))
    (match (map-get? principal-to-juror { principal-id: principal-id })
        juror-data (get-juror (get juror-id juror-data))
        none
    )
)

(define-read-only (get-exemption-request (exemption-id uint))
    (map-get? exemption-requests { exemption-id: exemption-id })
)

(define-read-only (get-trial (trial-id uint))
    (map-get? trials { trial-id: trial-id })
)

(define-read-only (get-trial-assignment (trial-id uint) (juror-id uint))
    (map-get? trial-assignments { trial-id: trial-id, juror-id: juror-id })
)

(define-read-only (get-attendance-record (attendance-id uint))
    (map-get? attendance-records { attendance-id: attendance-id })
)

(define-read-only (get-compensation-record (compensation-id uint))
    (map-get? compensation-records { compensation-id: compensation-id })
)

(define-read-only (get-total-jurors)
    (ok (var-get total-jurors))
)

(define-read-only (get-total-trials)
    (ok (var-get total-trials))
)

(define-read-only (get-daily-compensation)
    (ok (var-get daily-compensation))
)

(define-read-only (is-juror-eligible (juror-id uint))
    (match (get-juror juror-id)
        juror-data (ok (get eligible juror-data))
        err-not-found
    )
)

;; Public functions

(define-public (register-juror (name (string-ascii 100)) (address (string-ascii 200)) (phone (string-ascii 20)))
    (let
        (
            (new-juror-id (+ (var-get total-jurors) u1))
        )
        (asserts! (is-none (map-get? principal-to-juror { principal-id: tx-sender })) err-already-exists)
        (asserts! (> (len name) u0) err-invalid-amount)
        
        (map-set jurors
            { juror-id: new-juror-id }
            {
                principal-id: tx-sender,
                name: name,
                address: address,
                phone: phone,
                eligible: true,
                times-served: u0,
                last-service-date: u0,
                status: "active",
                registration-date: block-height
            }
        )
        
        (map-set principal-to-juror
            { principal-id: tx-sender }
            { juror-id: new-juror-id }
        )
        
        (var-set total-jurors new-juror-id)
        (ok new-juror-id)
    )
)

(define-public (request-exemption (reason (string-ascii 200)) (documentation (string-ascii 500)))
    (let
        (
            (juror-data (unwrap! (get-juror-by-principal tx-sender) err-not-found))
            (juror-id (get juror-id (unwrap! (map-get? principal-to-juror { principal-id: tx-sender }) err-not-found)))
            (new-exemption-id (+ (var-get exemption-counter) u1))
        )
        (asserts! (> (len reason) u0) err-invalid-amount)
        
        (map-set exemption-requests
            { exemption-id: new-exemption-id }
            {
                juror-id: juror-id,
                reason: reason,
                documentation: documentation,
                request-date: block-height,
                status: "pending",
                reviewed-by: none,
                review-date: none,
                notes: none
            }
        )
        
        (var-set exemption-counter new-exemption-id)
        (var-set total-exemptions (+ (var-get total-exemptions) u1))
        (ok new-exemption-id)
    )
)

(define-public (approve-exemption (exemption-id uint) (approved bool) (notes (string-ascii 500)))
    (let
        (
            (exemption-data (unwrap! (get-exemption-request exemption-id) err-not-found))
            (juror-id (get juror-id exemption-data))
            (juror-data (unwrap! (get-juror juror-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-eq (get status exemption-data) "pending") err-already-processed)
        
        (map-set exemption-requests
            { exemption-id: exemption-id }
            (merge exemption-data {
                status: (if approved "approved" "denied"),
                reviewed-by: (some tx-sender),
                review-date: (some block-height),
                notes: (some notes)
            })
        )
        
        (if approved
            (map-set jurors
                { juror-id: juror-id }
                (merge juror-data { eligible: false, status: "exempt" })
            )
            true
        )
        
        (ok approved)
    )
)

(define-public (schedule-trial (case-number (string-ascii 50)) (trial-date uint) (required-jurors uint) (trial-type (string-ascii 50)) (estimated-days uint))
    (let
        (
            (new-trial-id (+ (var-get total-trials) u1))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> required-jurors u0) err-invalid-amount)
        (asserts! (> estimated-days u0) err-invalid-amount)
        
        (map-set trials
            { trial-id: new-trial-id }
            {
                case-number: case-number,
                trial-date: trial-date,
                required-jurors: required-jurors,
                trial-type: trial-type,
                status: "scheduled",
                created-by: tx-sender,
                estimated-days: estimated-days
            }
        )
        
        (var-set total-trials new-trial-id)
        (ok new-trial-id)
    )
)

(define-public (assign-juror-to-trial (trial-id uint) (juror-id uint))
    (let
        (
            (trial-data (unwrap! (get-trial trial-id) err-not-found))
            (juror-data (unwrap! (get-juror juror-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get eligible juror-data) err-invalid-status)
        (asserts! (is-eq (get status trial-data) "scheduled") err-trial-not-active)
        
        (map-set trial-assignments
            { trial-id: trial-id, juror-id: juror-id }
            {
                assigned: true,
                confirmed: false,
                assignment-date: block-height
            }
        )
        
        (ok true)
    )
)

(define-public (confirm-trial-attendance (trial-id uint))
    (let
        (
            (juror-mapping (unwrap! (map-get? principal-to-juror { principal-id: tx-sender }) err-not-found))
            (juror-id (get juror-id juror-mapping))
            (assignment (unwrap! (get-trial-assignment trial-id juror-id) err-not-found))
        )
        (asserts! (get assigned assignment) err-not-found)
        
        (map-set trial-assignments
            { trial-id: trial-id, juror-id: juror-id }
            (merge assignment { confirmed: true })
        )
        
        (ok true)
    )
)

(define-public (record-attendance (trial-id uint) (juror-id uint) (present bool))
    (let
        (
            (new-attendance-id (+ (var-get attendance-counter) u1))
            (trial-data (unwrap! (get-trial trial-id) err-not-found))
            (assignment (unwrap! (get-trial-assignment trial-id juror-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get assigned assignment) err-not-found)
        
        (map-set attendance-records
            { attendance-id: new-attendance-id }
            {
                trial-id: trial-id,
                juror-id: juror-id,
                date: block-height,
                present: present,
                check-in-time: (if present (some block-height) none),
                notes: none
            }
        )
        
        (var-set attendance-counter new-attendance-id)
        (ok new-attendance-id)
    )
)

(define-public (calculate-compensation (juror-id uint) (trial-id uint) (days-served uint) (mileage uint) (meal-allowance uint))
    (let
        (
            (new-comp-id (+ (var-get compensation-counter) u1))
            (daily-rate (var-get daily-compensation))
            (mile-rate (var-get mileage-rate))
            (mileage-reimbursement (* mileage mile-rate))
            (total (* days-served daily-rate))
            (grand-total (+ (+ total mileage-reimbursement) meal-allowance))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> days-served u0) err-invalid-amount)
        
        (map-set compensation-records
            { compensation-id: new-comp-id }
            {
                juror-id: juror-id,
                trial-id: trial-id,
                days-served: days-served,
                daily-rate: daily-rate,
                mileage: mileage,
                mileage-reimbursement: mileage-reimbursement,
                meal-allowance: meal-allowance,
                total-amount: grand-total,
                paid: false,
                payment-date: none
            }
        )
        
        (var-set compensation-counter new-comp-id)
        (ok new-comp-id)
    )
)

(define-public (process-payment (compensation-id uint))
    (let
        (
            (comp-data (unwrap! (get-compensation-record compensation-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (get paid comp-data)) err-already-processed)
        
        (map-set compensation-records
            { compensation-id: compensation-id }
            (merge comp-data {
                paid: true,
                payment-date: (some block-height)
            })
        )
        
        (ok true)
    )
)

(define-public (update-juror-status (juror-id uint) (status (string-ascii 20)) (eligible bool))
    (let
        (
            (juror-data (unwrap! (get-juror juror-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set jurors
            { juror-id: juror-id }
            (merge juror-data { status: status, eligible: eligible })
        )
        
        (ok true)
    )
)

(define-public (update-trial-status (trial-id uint) (status (string-ascii 20)))
    (let
        (
            (trial-data (unwrap! (get-trial trial-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set trials
            { trial-id: trial-id }
            (merge trial-data { status: status })
        )
        
        (ok true)
    )
)

(define-public (complete-jury-service (juror-id uint))
    (let
        (
            (juror-data (unwrap! (get-juror juror-id) err-not-found))
            (times-served (get times-served juror-data))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set jurors
            { juror-id: juror-id }
            (merge juror-data {
                times-served: (+ times-served u1),
                last-service-date: block-height
            })
        )
        
        (ok true)
    )
)

