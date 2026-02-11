;; SafeHouse - On-Chain Emergency Shelter Directory
;; A decentralized emergency shelter coordination system
;; Enables shelter operators to register facilities, manage capacity, and coordinate emergency response

;; Contract Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-SHELTER-NOT-FOUND (err u102))
(define-constant ERR-SHELTER-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-CAPACITY (err u104))
(define-constant ERR-SHELTER-INACTIVE (err u105))
(define-constant ERR-INSUFFICIENT-CAPACITY (err u106))
(define-constant ERR-OPERATOR-NOT-FOUND (err u107))
(define-constant ERR-INVALID-STATUS (err u108))
(define-constant ERR-EMERGENCY-ACTIVE (err u109))

;; Shelter Status Constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-INACTIVE u2)
(define-constant STATUS-MAINTENANCE u3)
(define-constant STATUS-EMERGENCY u4)
(define-constant STATUS-FULL u5)

;; Emergency Alert Levels
(define-constant ALERT-NONE u0)
(define-constant ALERT-LOW u1)
(define-constant ALERT-MEDIUM u2)
(define-constant ALERT-HIGH u3)
(define-constant ALERT-CRITICAL u4)

;; Data Variables
(define-data-var shelter-counter uint u0)
(define-data-var operator-counter uint u0)
(define-data-var global-alert-level uint ALERT-NONE)
(define-data-var emergency-mode bool false)
(define-data-var system-active bool true)

;; Data Maps - Shelter Registry
(define-map shelters
  { shelter-id: uint }
  {
    name: (string-ascii 100),
    location: (string-ascii 200),
    contact: (string-ascii 100),
    operator-id: uint,
    total-capacity: uint,
    current-occupancy: uint,
    available-beds: uint,
    status: uint,
    services: (string-ascii 300),
    special-needs: bool,
    pet-friendly: bool,
    medical-support: bool,
    created-at: uint,
    updated-at: uint,
    alert-level: uint
  }
)

;; Shelter Operators Map
(define-map shelter-operators
  { operator-id: uint }
  {
    operator-address: principal,
    name: (string-ascii 100),
    organization: (string-ascii 100),
    contact: (string-ascii 100),
    verified: bool,
    active: bool,
    shelter-count: uint,
    created-at: uint
  }
)

;; Resource Inventory Tracking
(define-map shelter-resources
  { shelter-id: uint }
  {
    food-supplies: uint,
    water-supplies: uint,
    medical-supplies: uint,
    blankets: uint,
    emergency-kits: uint,
    hygiene-kits: uint,
    last-updated: uint
  }
)

;; Emergency Alerts and Notifications
(define-map emergency-alerts
  { alert-id: uint }
  {
    shelter-id: uint,
    alert-type: (string-ascii 50),
    message: (string-ascii 500),
    priority: uint,
    created-by: principal,
    created-at: uint,
    resolved: bool
  }
)

;; Shelter Capacity History for Analytics
(define-map capacity-history
  { shelter-id: uint, timestamp: uint }
  {
    occupancy: uint,
    available: uint,
    status: uint
  }
)

;; Authorization Maps
(define-map admin-permissions
  { admin: principal }
  { authorized: bool }
)

(define-map operator-shelters
  { operator-id: uint, shelter-id: uint }
  { authorized: bool }
)

;; Public Read-Only Functions

;; Get shelter information by ID
(define-read-only (get-shelter-info (shelter-id uint))
  (map-get? shelters { shelter-id: shelter-id })
)

;; Get shelter operator information
(define-read-only (get-operator-info (operator-id uint))
  (map-get? shelter-operators { operator-id: operator-id })
)

;; Get shelter resources
(define-read-only (get-shelter-resources (shelter-id uint))
  (map-get? shelter-resources { shelter-id: shelter-id })
)

;; Get current shelter count
(define-read-only (get-shelter-count)
  (var-get shelter-counter)
)

;; Get operator count
(define-read-only (get-operator-count)
  (var-get operator-counter)
)

;; Check if shelter is available (has capacity and is active)
(define-read-only (is-shelter-available (shelter-id uint))
  (match (map-get? shelters { shelter-id: shelter-id })
    shelter-data 
    (and 
      (is-eq (get status shelter-data) STATUS-ACTIVE)
      (> (get available-beds shelter-data) u0)
    )
    false
  )
)

;; Get global system status
(define-read-only (get-system-status)
  {
    active: (var-get system-active),
    emergency-mode: (var-get emergency-mode),
    alert-level: (var-get global-alert-level),
    total-shelters: (var-get shelter-counter),
    total-operators: (var-get operator-counter)
  }
)

;; Get shelter capacity summary
(define-read-only (get-capacity-summary (shelter-id uint))
  (match (map-get? shelters { shelter-id: shelter-id })
    shelter-data 
    (some {
      total-capacity: (get total-capacity shelter-data),
      current-occupancy: (get current-occupancy shelter-data),
      available-beds: (get available-beds shelter-data),
      occupancy-rate: (/ (* (get current-occupancy shelter-data) u100) (get total-capacity shelter-data)),
      status: (get status shelter-data)
    })
    none
  )
)

;; Private Helper Functions

;; Validate shelter status value
(define-private (is-valid-status (status uint))
  (or 
    (is-eq status STATUS-ACTIVE)
    (is-eq status STATUS-INACTIVE)
    (is-eq status STATUS-MAINTENANCE)
    (is-eq status STATUS-EMERGENCY)
    (is-eq status STATUS-FULL)
  )
)

;; Check if caller is authorized admin
(define-private (is-admin (caller principal))
  (or 
    (is-eq caller CONTRACT-OWNER)
    (default-to false (get authorized (map-get? admin-permissions { admin: caller })))
  )
)

;; Check if caller is authorized operator for shelter
(define-private (is-authorized-operator (caller principal) (shelter-id uint))
  (match (map-get? shelters { shelter-id: shelter-id })
    shelter-data
    (match (map-get? shelter-operators { operator-id: (get operator-id shelter-data) })
      operator-data
      (is-eq caller (get operator-address operator-data))
      false
    )
    false
  )
)

;; Public Functions - Administrative

;; Register a new shelter operator
(define-public (register-operator (name (string-ascii 100)) (organization (string-ascii 100)) (contact (string-ascii 100)))
  (let
    (
      (new-operator-id (+ (var-get operator-counter) u1))
    )
    (map-set shelter-operators
      { operator-id: new-operator-id }
      {
        operator-address: tx-sender,
        name: name,
        organization: organization,
        contact: contact,
        verified: false,
        active: true,
        shelter-count: u0,
        created-at: stacks-block-height
      }
    )
    (var-set operator-counter new-operator-id)
    (ok new-operator-id)
  )
)

;; Verify an operator (admin only)
(define-public (verify-operator (operator-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? shelter-operators { operator-id: operator-id })
      operator-data
      (begin
        (map-set shelter-operators
          { operator-id: operator-id }
          (merge operator-data { verified: true })
        )
        (ok true)
      )
      ERR-OPERATOR-NOT-FOUND
    )
  )
)

;; Add admin permissions
(define-public (add-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set admin-permissions { admin: admin } { authorized: true })
    (ok true)
  )
)

;; Public Functions - Shelter Management

;; Register a new emergency shelter
(define-public (register-shelter 
  (name (string-ascii 100))
  (location (string-ascii 200))
  (contact (string-ascii 100))
  (operator-id uint)
  (total-capacity uint)
  (services (string-ascii 300))
  (special-needs bool)
  (pet-friendly bool)
  (medical-support bool)
)
  (let
    (
      (new-shelter-id (+ (var-get shelter-counter) u1))
    )
    (begin
      ;; Verify operator exists and caller is authorized
      (asserts! (is-some (map-get? shelter-operators { operator-id: operator-id })) ERR-OPERATOR-NOT-FOUND)
      (let
        (
          (operator-data (unwrap! (map-get? shelter-operators { operator-id: operator-id }) ERR-OPERATOR-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get operator-address operator-data)) ERR-NOT-AUTHORIZED)
      )
      
      ;; Validate capacity
      (asserts! (> total-capacity u0) ERR-INVALID-CAPACITY)
      
      ;; Register shelter
      (map-set shelters
        { shelter-id: new-shelter-id }
        {
          name: name,
          location: location,
          contact: contact,
          operator-id: operator-id,
          total-capacity: total-capacity,
          current-occupancy: u0,
          available-beds: total-capacity,
          status: STATUS-ACTIVE,
          services: services,
          special-needs: special-needs,
          pet-friendly: pet-friendly,
          medical-support: medical-support,
          created-at: stacks-block-height,
          updated-at: stacks-block-height,
          alert-level: ALERT-NONE
        }
      )
      
      ;; Initialize resources
      (map-set shelter-resources
        { shelter-id: new-shelter-id }
        {
          food-supplies: u0,
          water-supplies: u0,
          medical-supplies: u0,
          blankets: u0,
          emergency-kits: u0,
          hygiene-kits: u0,
          last-updated: stacks-block-height
        }
      )
      
      ;; Update counters
      (var-set shelter-counter new-shelter-id)
      
      ;; Update operator shelter count
      (match (map-get? shelter-operators { operator-id: operator-id })
        operator-data
        (map-set shelter-operators
          { operator-id: operator-id }
          (merge operator-data { shelter-count: (+ (get shelter-count operator-data) u1) })
        )
        false
      )
      
      (ok new-shelter-id)
    )
  )
)

;; Update shelter capacity and occupancy
(define-public (update-capacity (shelter-id uint) (current-occupancy uint) (available-beds uint))
  (begin
    ;; Verify authorization
    (asserts! (or (is-admin tx-sender) (is-authorized-operator tx-sender shelter-id)) ERR-NOT-AUTHORIZED)
    
    (match (map-get? shelters { shelter-id: shelter-id })
      shelter-data
      (let
        (
          (total-capacity (get total-capacity shelter-data))
          (new-status (if (is-eq available-beds u0) STATUS-FULL (get status shelter-data)))
        )
        (begin
          ;; Validate occupancy doesn't exceed capacity
          (asserts! (<= current-occupancy total-capacity) ERR-INVALID-CAPACITY)
          (asserts! (<= (+ current-occupancy available-beds) total-capacity) ERR-INVALID-CAPACITY)
          
          ;; Update shelter data
          (map-set shelters
            { shelter-id: shelter-id }
            (merge shelter-data {
              current-occupancy: current-occupancy,
              available-beds: available-beds,
              status: new-status,
              updated-at: stacks-block-height
            })
          )
          
          ;; Record capacity history
          (map-set capacity-history
            { shelter-id: shelter-id, timestamp: stacks-block-height }
            {
              occupancy: current-occupancy,
              available: available-beds,
              status: new-status
            }
          )
          
          (ok true)
        )
      )
      ERR-SHELTER-NOT-FOUND
    )
  )
)

;; Update shelter status
(define-public (update-shelter-status (shelter-id uint) (new-status uint))
  (begin
    ;; Verify authorization
    (asserts! (or (is-admin tx-sender) (is-authorized-operator tx-sender shelter-id)) ERR-NOT-AUTHORIZED)
    ;; Validate status
    (asserts! (is-valid-status new-status) ERR-INVALID-STATUS)
    
    (match (map-get? shelters { shelter-id: shelter-id })
      shelter-data
      (begin
        (map-set shelters
          { shelter-id: shelter-id }
          (merge shelter-data {
            status: new-status,
            updated-at: stacks-block-height
          })
        )
        (ok true)
      )
      ERR-SHELTER-NOT-FOUND
    )
  )
)

;; Update shelter resources
(define-public (update-resources 
  (shelter-id uint)
  (food-supplies uint)
  (water-supplies uint)
  (medical-supplies uint)
  (blankets uint)
  (emergency-kits uint)
  (hygiene-kits uint)
)
  (begin
    ;; Verify authorization
    (asserts! (or (is-admin tx-sender) (is-authorized-operator tx-sender shelter-id)) ERR-NOT-AUTHORIZED)
    
    ;; Verify shelter exists
    (asserts! (is-some (map-get? shelters { shelter-id: shelter-id })) ERR-SHELTER-NOT-FOUND)
    
    (map-set shelter-resources
      { shelter-id: shelter-id }
      {
        food-supplies: food-supplies,
        water-supplies: water-supplies,
        medical-supplies: medical-supplies,
        blankets: blankets,
        emergency-kits: emergency-kits,
        hygiene-kits: hygiene-kits,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Request shelter space (for emergency responders)
(define-public (request-shelter-space (shelter-id uint) (requested-beds uint))
  (match (map-get? shelters { shelter-id: shelter-id })
    shelter-data
    (let
      (
        (current-available (get available-beds shelter-data))
        (current-occupancy (get current-occupancy shelter-data))
      )
      (begin
        ;; Check if shelter is active
        (asserts! (is-eq (get status shelter-data) STATUS-ACTIVE) ERR-SHELTER-INACTIVE)
        ;; Check if enough beds available
        (asserts! (>= current-available requested-beds) ERR-INSUFFICIENT-CAPACITY)
        
        ;; Update capacity
        (map-set shelters
          { shelter-id: shelter-id }
          (merge shelter-data {
            current-occupancy: (+ current-occupancy requested-beds),
            available-beds: (- current-available requested-beds),
            updated-at: stacks-block-height,
            status: (if (is-eq (- current-available requested-beds) u0) STATUS-FULL (get status shelter-data))
          })
        )
        
        (ok requested-beds)
      )
    )
    ERR-SHELTER-NOT-FOUND
  )
)

;; Create emergency alert
(define-public (create-emergency-alert 
  (shelter-id uint)
  (alert-type (string-ascii 50))
  (message (string-ascii 500))
  (priority uint)
)
  (begin
    ;; Verify authorization
    (asserts! (or (is-admin tx-sender) (is-authorized-operator tx-sender shelter-id)) ERR-NOT-AUTHORIZED)
    
    ;; Verify shelter exists
    (asserts! (is-some (map-get? shelters { shelter-id: shelter-id })) ERR-SHELTER-NOT-FOUND)
    
    (let
      (
        (alert-id (+ (* shelter-id u1000) stacks-block-height))
      )
      (map-set emergency-alerts
        { alert-id: alert-id }
        {
          shelter-id: shelter-id,
          alert-type: alert-type,
          message: message,
          priority: priority,
          created-by: tx-sender,
          created-at: stacks-block-height,
          resolved: false
        }
      )
      
      ;; Update shelter alert level
      (match (map-get? shelters { shelter-id: shelter-id })
        shelter-data
        (map-set shelters
          { shelter-id: shelter-id }
          (merge shelter-data { alert-level: priority })
        )
        false
      )
      
      (ok alert-id)
    )
  )
)

;; Set global emergency mode (admin only)
(define-public (set-emergency-mode (active bool))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set emergency-mode active)
    (if active
      (var-set global-alert-level ALERT-CRITICAL)
      (var-set global-alert-level ALERT-NONE)
    )
    (ok active)
  )
)

;; Deactivate shelter (emergency/admin only)
(define-public (deactivate-shelter (shelter-id uint) (reason (string-ascii 200)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    
(match (map-get? shelters { shelter-id: shelter-id })
      shelter-data
      (begin
        (map-set shelters
          { shelter-id: shelter-id }
          (merge shelter-data {
            status: STATUS-INACTIVE,
            updated-at: stacks-block-height
          })
        )
        
        ;; Create deactivation alert
        (unwrap! (create-emergency-alert shelter-id "DEACTIVATION" reason ALERT-HIGH) ERR-EMERGENCY-ACTIVE)
        (ok true)
      )
      ERR-SHELTER-NOT-FOUND
    )
  )
)

