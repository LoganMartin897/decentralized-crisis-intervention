;; Crisis Response Coordinator Smart Contract
;; Manages crisis intervention volunteers, crisis calls, resources, and follow-up care

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-available (err u105))
(define-constant err-invalid-input (err u106))

;; Data Variables
(define-data-var next-volunteer-id uint u1)
(define-data-var next-crisis-id uint u1)
(define-data-var next-resource-id uint u1)
(define-data-var next-followup-id uint u1)
(define-data-var next-training-id uint u1)
(define-data-var total-volunteers uint u0)
(define-data-var active-crises uint u0)
(define-data-var resolved-crises uint u0)

;; Volunteer Data Structure
(define-map volunteers
  uint
  {
    address: principal,
    name: (string-ascii 100),
    certifications: (list 10 (string-ascii 50)),
    total-responses: uint,
    availability-status: bool,
    training-completed: bool,
    join-timestamp: uint,
    last-active: uint
  }
)

;; Volunteer address to ID mapping
(define-map volunteer-addresses principal uint)

;; Crisis Call Data Structure
(define-map crisis-calls
  uint
  {
    caller: principal,
    crisis-type: (string-ascii 50),
    severity: uint,
    status: (string-ascii 20),
    assigned-volunteer: (optional uint),
    created-at: uint,
    resolved-at: (optional uint),
    response-time: (optional uint),
    location-hash: (string-ascii 64),
    notes: (string-ascii 500)
  }
)

;; Resource Management
(define-map resources
  uint
  {
    resource-type: (string-ascii 50),
    quantity: uint,
    deployed: uint,
    available: uint,
    last-updated: uint,
    coordinator: principal
  }
)

;; Resource Deployments
(define-map resource-deployments
  uint
  {
    resource-id: uint,
    crisis-id: uint,
    quantity: uint,
    deployed-at: uint,
    deployed-by: principal,
    status: (string-ascii 20)
  }
)

;; Follow-up Care Tracking
(define-map followup-care
  uint
  {
    crisis-id: uint,
    beneficiary: principal,
    scheduled-date: uint,
    completed: bool,
    volunteer-id: uint,
    progress-notes: (string-ascii 500),
    next-followup: (optional uint),
    recovery-stage: uint
  }
)

;; Training Programs
(define-map training-programs
  uint
  {
    program-name: (string-ascii 100),
    description: (string-ascii 300),
    duration-hours: uint,
    created-by: principal,
    active: bool,
    total-participants: uint
  }
)

;; Training Completions
(define-map volunteer-training
  { volunteer-id: uint, training-id: uint }
  {
    completed: bool,
    completion-date: uint,
    score: uint
  }
)

;; Prevention Education Programs
(define-map prevention-programs
  uint
  {
    program-name: (string-ascii 100),
    target-audience: (string-ascii 100),
    sessions-conducted: uint,
    participants-reached: uint,
    coordinator: principal,
    active: bool
  }
)

;; Read-only functions

(define-read-only (get-volunteer (volunteer-id uint))
  (map-get? volunteers volunteer-id)
)

(define-read-only (get-volunteer-by-address (address principal))
  (match (map-get? volunteer-addresses address)
    volunteer-id (map-get? volunteers volunteer-id)
    none
  )
)

(define-read-only (get-crisis (crisis-id uint))
  (map-get? crisis-calls crisis-id)
)

(define-read-only (get-resource (resource-id uint))
  (map-get? resources resource-id)
)

(define-read-only (get-followup (followup-id uint))
  (map-get? followup-care followup-id)
)

(define-read-only (get-training-program (training-id uint))
  (map-get? training-programs training-id)
)

(define-read-only (get-volunteer-training-status (volunteer-id uint) (training-id uint))
  (map-get? volunteer-training { volunteer-id: volunteer-id, training-id: training-id })
)

(define-read-only (get-statistics)
  {
    total-volunteers: (var-get total-volunteers),
    active-crises: (var-get active-crises),
    resolved-crises: (var-get resolved-crises),
    next-crisis-id: (var-get next-crisis-id)
  }
)

(define-read-only (is-volunteer-available (volunteer-id uint))
  (match (map-get? volunteers volunteer-id)
    volunteer (get availability-status volunteer)
    false
  )
)

;; Public functions

;; Volunteer Management
(define-public (register-volunteer (name (string-ascii 100)))
  (let
    (
      (volunteer-id (var-get next-volunteer-id))
      (existing-id (map-get? volunteer-addresses tx-sender))
    )
    (asserts! (is-none existing-id) err-already-exists)
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set volunteers volunteer-id
      {
        address: tx-sender,
        name: name,
        certifications: (list),
        total-responses: u0,
        availability-status: true,
        training-completed: false,
        join-timestamp: burn-block-height,
        last-active: burn-block-height
      }
    )
    
    (map-set volunteer-addresses tx-sender volunteer-id)
    (var-set next-volunteer-id (+ volunteer-id u1))
    (var-set total-volunteers (+ (var-get total-volunteers) u1))
    
    (ok volunteer-id)
  )
)

(define-public (update-volunteer-availability (available bool))
  (let
    (
      (volunteer-id (unwrap! (map-get? volunteer-addresses tx-sender) err-not-found))
      (volunteer (unwrap! (map-get? volunteers volunteer-id) err-not-found))
    )
    (map-set volunteers volunteer-id
      (merge volunteer { availability-status: available, last-active: burn-block-height })
    )
    (ok true)
  )
)

;; Crisis Management
(define-public (report-crisis 
  (crisis-type (string-ascii 50))
  (severity uint)
  (location-hash (string-ascii 64))
  (notes (string-ascii 500))
)
  (let
    (
      (crisis-id (var-get next-crisis-id))
    )
    (asserts! (and (> severity u0) (<= severity u10)) err-invalid-input)
    (asserts! (> (len crisis-type) u0) err-invalid-input)
    
    (map-set crisis-calls crisis-id
      {
        caller: tx-sender,
        crisis-type: crisis-type,
        severity: severity,
        status: "pending",
        assigned-volunteer: none,
        created-at: burn-block-height,
        resolved-at: none,
        response-time: none,
        location-hash: location-hash,
        notes: notes
      }
    )
    
    (var-set next-crisis-id (+ crisis-id u1))
    (var-set active-crises (+ (var-get active-crises) u1))
    
    (ok crisis-id)
  )
)

(define-public (assign-volunteer-to-crisis (crisis-id uint) (volunteer-id uint))
  (let
    (
      (crisis (unwrap! (map-get? crisis-calls crisis-id) err-not-found))
      (volunteer (unwrap! (map-get? volunteers volunteer-id) err-not-found))
    )
    (asserts! (get availability-status volunteer) err-not-available)
    (asserts! (get training-completed volunteer) err-unauthorized)
    (asserts! (is-eq (get status crisis) "pending") err-invalid-status)
    
    (map-set crisis-calls crisis-id
      (merge crisis {
        assigned-volunteer: (some volunteer-id),
        status: "assigned"
      })
    )
    
    (map-set volunteers volunteer-id
      (merge volunteer {
        total-responses: (+ (get total-responses volunteer) u1),
        last-active: burn-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (resolve-crisis (crisis-id uint))
  (let
    (
      (crisis (unwrap! (map-get? crisis-calls crisis-id) err-not-found))
      (volunteer-id (unwrap! (map-get? volunteer-addresses tx-sender) err-unauthorized))
    )
    (asserts! 
      (is-eq (get assigned-volunteer crisis) (some volunteer-id))
      err-unauthorized
    )
    
    (map-set crisis-calls crisis-id
      (merge crisis {
        status: "resolved",
        resolved-at: (some burn-block-height),
        response-time: (some (- burn-block-height (get created-at crisis)))
      })
    )
    
    (var-set active-crises (- (var-get active-crises) u1))
    (var-set resolved-crises (+ (var-get resolved-crises) u1))
    
    (ok true)
  )
)

;; Resource Management
(define-public (add-resource 
  (resource-type (string-ascii 50))
  (quantity uint)
)
  (let
    (
      (resource-id (var-get next-resource-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> quantity u0) err-invalid-input)
    
    (map-set resources resource-id
      {
        resource-type: resource-type,
        quantity: quantity,
        deployed: u0,
        available: quantity,
        last-updated: burn-block-height,
        coordinator: tx-sender
      }
    )
    
    (var-set next-resource-id (+ resource-id u1))
    (ok resource-id)
  )
)

(define-public (deploy-resource (resource-id uint) (crisis-id uint) (quantity uint))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
      (crisis (unwrap! (map-get? crisis-calls crisis-id) err-not-found))
    )
    (asserts! (<= quantity (get available resource)) err-not-available)
    
    (map-set resources resource-id
      (merge resource {
        deployed: (+ (get deployed resource) quantity),
        available: (- (get available resource) quantity),
        last-updated: burn-block-height
      })
    )
    
    (ok true)
  )
)

;; Follow-up Care Management
(define-public (schedule-followup
  (crisis-id uint)
  (beneficiary principal)
  (scheduled-date uint)
  (volunteer-id uint)
)
  (let
    (
      (followup-id (var-get next-followup-id))
      (crisis (unwrap! (map-get? crisis-calls crisis-id) err-not-found))
    )
    (asserts! (is-eq (get status crisis) "resolved") err-invalid-status)
    
    (map-set followup-care followup-id
      {
        crisis-id: crisis-id,
        beneficiary: beneficiary,
        scheduled-date: scheduled-date,
        completed: false,
        volunteer-id: volunteer-id,
        progress-notes: "",
        next-followup: none,
        recovery-stage: u1
      }
    )
    
    (var-set next-followup-id (+ followup-id u1))
    (ok followup-id)
  )
)

(define-public (complete-followup (followup-id uint) (notes (string-ascii 500)))
  (let
    (
      (followup (unwrap! (map-get? followup-care followup-id) err-not-found))
      (volunteer-id (unwrap! (map-get? volunteer-addresses tx-sender) err-unauthorized))
    )
    (asserts! (is-eq (get volunteer-id followup) volunteer-id) err-unauthorized)
    
    (map-set followup-care followup-id
      (merge followup {
        completed: true,
        progress-notes: notes
      })
    )
    
    (ok true)
  )
)

;; Training Program Management
(define-public (create-training-program
  (name (string-ascii 100))
  (description (string-ascii 300))
  (duration uint)
)
  (let
    (
      (training-id (var-get next-training-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set training-programs training-id
      {
        program-name: name,
        description: description,
        duration-hours: duration,
        created-by: tx-sender,
        active: true,
        total-participants: u0
      }
    )
    
    (var-set next-training-id (+ training-id u1))
    (ok training-id)
  )
)

(define-public (complete-training (training-id uint) (score uint))
  (let
    (
      (volunteer-id (unwrap! (map-get? volunteer-addresses tx-sender) err-not-found))
      (volunteer (unwrap! (map-get? volunteers volunteer-id) err-not-found))
      (program (unwrap! (map-get? training-programs training-id) err-not-found))
    )
    (asserts! (get active program) err-invalid-status)
    
    (map-set volunteer-training
      { volunteer-id: volunteer-id, training-id: training-id }
      {
        completed: true,
        completion-date: burn-block-height,
        score: score
      }
    )
    
    (map-set volunteers volunteer-id
      (merge volunteer { training-completed: true })
    )
    
    (ok true)
  )
)

