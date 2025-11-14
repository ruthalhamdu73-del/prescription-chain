;; Prescription Chain - Token-Powered Digital Drug Prescription System
;; A blockchain-based system for secure prescription issuance and verification

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-prescription-expired (err u105))
(define-constant err-already-dispensed (err u106))
(define-constant err-doctor-not-active (err u107))
(define-constant err-pharmacy-not-active (err u108))
(define-constant err-invalid-expiration (err u109))
(define-constant err-invalid-quantity (err u110))
(define-constant err-patient-mismatch (err u111))

;; Drug classification constants
(define-constant drug-class-standard u1)
(define-constant drug-class-controlled u2)
(define-constant drug-class-narcotic u3)

;; Data Variables
(define-data-var prescription-counter uint u0)
(define-data-var total-doctors uint u0)
(define-data-var total-pharmacies uint u0)
(define-data-var total-prescriptions-issued uint u0)
(define-data-var total-prescriptions-dispensed uint u0)

;; Data Maps

;; Doctor registration and management
(define-map doctors
  principal
  {
    license-number: (string-ascii 50),
    specialization: (string-ascii 100),
    is-active: bool,
    registration-height: uint,
    prescriptions-issued: uint,
    approved-by-admin: bool
  }
)

;; Pharmacy registration and management
(define-map pharmacies
  principal
  {
    license-number: (string-ascii 50),
    location: (string-ascii 200),
    is-active: bool,
    registration-height: uint,
    prescriptions-filled: uint
  }
)

;; Prescription records
(define-map prescriptions
  uint
  {
    patient: principal,
    doctor: principal,
    drug-name: (string-ascii 100),
    drug-classification: uint,
    dosage: (string-ascii 50),
    quantity: uint,
    issue-height: uint,
    expiration-height: uint,
    is-dispensed: bool,
    dispensed-at-height: (optional uint),
    dispensing-pharmacy: (optional principal),
    notes: (string-ascii 500)
  }
)

;; Patient prescription history tracking
(define-map patient-prescriptions
  { patient: principal, prescription-id: uint }
  bool
)

;; Doctor prescription tracking
(define-map doctor-prescriptions
  { doctor: principal, prescription-id: uint }
  bool
)

;; Administrative Functions

;; Register a new doctor (requires admin approval)
(define-public (register-doctor (doctor principal) (license-number (string-ascii 50)) (specialization (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? doctors doctor)) err-already-exists)
    (map-set doctors doctor {
      license-number: license-number,
      specialization: specialization,
      is-active: true,
      registration-height: stacks-block-height,
      prescriptions-issued: u0,
      approved-by-admin: true
    })
    (var-set total-doctors (+ (var-get total-doctors) u1))
    (ok true)
  )
)

;; Deactivate a doctor
(define-public (deactivate-doctor (doctor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let ((doctor-data (unwrap! (map-get? doctors doctor) err-not-found)))
      (map-set doctors doctor (merge doctor-data { is-active: false }))
      (ok true)
    )
  )
)

;; Reactivate a doctor
(define-public (reactivate-doctor (doctor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let ((doctor-data (unwrap! (map-get? doctors doctor) err-not-found)))
      (map-set doctors doctor (merge doctor-data { is-active: true }))
      (ok true)
    )
  )
)

;; Register a pharmacy
(define-public (register-pharmacy (pharmacy principal) (license-number (string-ascii 50)) (location (string-ascii 200)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? pharmacies pharmacy)) err-already-exists)
    (map-set pharmacies pharmacy {
      license-number: license-number,
      location: location,
      is-active: true,
      registration-height: stacks-block-height,
      prescriptions-filled: u0
    })
    (var-set total-pharmacies (+ (var-get total-pharmacies) u1))
    (ok true)
  )
)

;; Deactivate a pharmacy
(define-public (deactivate-pharmacy (pharmacy principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let ((pharmacy-data (unwrap! (map-get? pharmacies pharmacy) err-not-found)))
      (map-set pharmacies pharmacy (merge pharmacy-data { is-active: false }))
      (ok true)
    )
  )
)

;; Core Prescription Functions

;; Issue a new prescription
(define-public (issue-prescription
    (patient principal)
    (drug-name (string-ascii 100))
    (drug-classification uint)
    (dosage (string-ascii 50))
    (quantity uint)
    (validity-blocks uint)
    (notes (string-ascii 500))
  )
  (let
    (
      (doctor-data (unwrap! (map-get? doctors tx-sender) err-unauthorized))
      (prescription-id (+ (var-get prescription-counter) u1))
      (expiration-height (+ stacks-block-height validity-blocks))
    )
    ;; Validate doctor is active and approved
    (asserts! (get is-active doctor-data) err-doctor-not-active)
    (asserts! (get approved-by-admin doctor-data) err-unauthorized)
    
    ;; Validate prescription parameters
    (asserts! (> quantity u0) err-invalid-quantity)
    (asserts! (> validity-blocks u0) err-invalid-expiration)
    (asserts! (<= drug-classification drug-class-narcotic) err-invalid-status)
    
    ;; Create prescription record
    (map-set prescriptions prescription-id {
      patient: patient,
      doctor: tx-sender,
      drug-name: drug-name,
      drug-classification: drug-classification,
      dosage: dosage,
      quantity: quantity,
      issue-height: stacks-block-height,
      expiration-height: expiration-height,
      is-dispensed: false,
      dispensed-at-height: none,
      dispensing-pharmacy: none,
      notes: notes
    })
    
    ;; Update tracking maps
    (map-set patient-prescriptions { patient: patient, prescription-id: prescription-id } true)
    (map-set doctor-prescriptions { doctor: tx-sender, prescription-id: prescription-id } true)
    
    ;; Update doctor statistics
    (map-set doctors tx-sender
      (merge doctor-data { prescriptions-issued: (+ (get prescriptions-issued doctor-data) u1) })
    )
    
    ;; Update counters
    (var-set prescription-counter prescription-id)
    (var-set total-prescriptions-issued (+ (var-get total-prescriptions-issued) u1))
    
    (ok prescription-id)
  )
)

;; Dispense prescription at pharmacy
(define-public (dispense-prescription (prescription-id uint) (patient principal))
  (let
    (
      (pharmacy-data (unwrap! (map-get? pharmacies tx-sender) err-unauthorized))
      (prescription-data (unwrap! (map-get? prescriptions prescription-id) err-not-found))
      (doctor-data (unwrap! (map-get? doctors (get doctor prescription-data)) err-not-found))
    )
    ;; Validate pharmacy is active
    (asserts! (get is-active pharmacy-data) err-pharmacy-not-active)
    
    ;; Validate prescription hasn't been dispensed
    (asserts! (not (get is-dispensed prescription-data)) err-already-dispensed)
    
    ;; Validate prescription hasn't expired
    (asserts! (<= stacks-block-height (get expiration-height prescription-data)) err-prescription-expired)
    
    ;; Validate patient matches
    (asserts! (is-eq patient (get patient prescription-data)) err-patient-mismatch)
    
    ;; Validate doctor is still active
    (asserts! (get is-active doctor-data) err-doctor-not-active)
    
    ;; Update prescription as dispensed
    (map-set prescriptions prescription-id
      (merge prescription-data {
        is-dispensed: true,
        dispensed-at-height: (some stacks-block-height),
        dispensing-pharmacy: (some tx-sender)
      })
    )
    
    ;; Update pharmacy statistics
    (map-set pharmacies tx-sender
      (merge pharmacy-data { prescriptions-filled: (+ (get prescriptions-filled pharmacy-data) u1) })
    )
    
    ;; Update global counter
    (var-set total-prescriptions-dispensed (+ (var-get total-prescriptions-dispensed) u1))
    
    (ok true)
  )
)

;; Revoke a prescription (admin or issuing doctor only)
(define-public (revoke-prescription (prescription-id uint))
  (let
    (
      (prescription-data (unwrap! (map-get? prescriptions prescription-id) err-not-found))
    )
    ;; Only contract owner or issuing doctor can revoke
    (asserts! 
      (or 
        (is-eq tx-sender contract-owner)
        (is-eq tx-sender (get doctor prescription-data))
      )
      err-unauthorized
    )
    
    ;; Cannot revoke already dispensed prescriptions
    (asserts! (not (get is-dispensed prescription-data)) err-already-dispensed)
    
    ;; Mark as expired by setting expiration to past block
    (map-set prescriptions prescription-id
      (merge prescription-data { expiration-height: (- stacks-block-height u1) })
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get doctor information
(define-read-only (get-doctor-info (doctor principal))
  (ok (map-get? doctors doctor))
)

;; Get pharmacy information
(define-read-only (get-pharmacy-info (pharmacy principal))
  (ok (map-get? pharmacies pharmacy))
)

;; Get prescription details
(define-read-only (get-prescription (prescription-id uint))
  (ok (map-get? prescriptions prescription-id))
)

;; Check if prescription is valid for dispensing
(define-read-only (is-prescription-valid (prescription-id uint))
  (match (map-get? prescriptions prescription-id)
    prescription
      (ok (and
        (not (get is-dispensed prescription))
        (<= stacks-block-height (get expiration-height prescription))
      ))
    (err err-not-found)
  )
)

;; Get prescription counter
(define-read-only (get-prescription-counter)
  (ok (var-get prescription-counter))
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-doctors: (var-get total-doctors),
    total-pharmacies: (var-get total-pharmacies),
    total-prescriptions-issued: (var-get total-prescriptions-issued),
    total-prescriptions-dispensed: (var-get total-prescriptions-dispensed),
    current-block: stacks-block-height
  })
)

;; Check if address is registered doctor
(define-read-only (is-registered-doctor (doctor principal))
  (ok (is-some (map-get? doctors doctor)))
)

;; Check if address is registered pharmacy
(define-read-only (is-registered-pharmacy (pharmacy principal))
  (ok (is-some (map-get? pharmacies pharmacy)))
)

;; Check if patient has specific prescription
(define-read-only (has-patient-prescription (patient principal) (prescription-id uint))
  (ok (default-to false (map-get? patient-prescriptions { patient: patient, prescription-id: prescription-id })))
)

;; Check if doctor issued specific prescription
(define-read-only (has-doctor-prescription (doctor principal) (prescription-id uint))
  (ok (default-to false (map-get? doctor-prescriptions { doctor: doctor, prescription-id: prescription-id })))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; Verify prescription authenticity and get full details
(define-read-only (verify-prescription-details (prescription-id uint))
  (let
    (
      (prescription (unwrap! (map-get? prescriptions prescription-id) err-not-found))
      (doctor-info (unwrap! (map-get? doctors (get doctor prescription)) err-not-found))
    )
    (ok {
      prescription: prescription,
      doctor-license: (get license-number doctor-info),
      doctor-specialization: (get specialization doctor-info),
      is-valid: (and
        (not (get is-dispensed prescription))
        (<= stacks-block-height (get expiration-height prescription))
        (get is-active doctor-info)
      )
    })
  )
)

;; title: prescription-system
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

