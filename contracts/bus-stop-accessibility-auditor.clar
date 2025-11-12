;; Bus Stop Accessibility Auditor Contract
;; Manages ADA compliance audits, barrier tracking, and improvement coordination for transit stops

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-inspector (err u105))
(define-constant err-invalid-score (err u106))
(define-constant err-project-active (err u107))

;; Status constants
(define-constant status-compliant u1)
(define-constant status-non-compliant u2)
(define-constant status-under-improvement u3)
(define-constant status-needs-assessment u4)

;; Barrier severity levels
(define-constant severity-critical u3)
(define-constant severity-major u2)
(define-constant severity-minor u1)

;; Project status
(define-constant project-planned u1)
(define-constant project-in-progress u2)
(define-constant project-completed u3)
(define-constant project-cancelled u4)

;; Data Variables
(define-data-var stop-nonce uint u0)
(define-data-var audit-nonce uint u0)
(define-data-var barrier-nonce uint u0)
(define-data-var project-nonce uint u0)

;; Data Maps

;; Inspector registry
(define-map inspectors
  principal
  {
    certification-id: (string-ascii 50),
    registered-at: uint,
    is-active: bool,
    audits-completed: uint
  }
)

;; Bus stop inventory
(define-map bus-stops
  uint
  {
    stop-id: uint,
    route-numbers: (string-utf8 100),
    location-lat: int,
    location-lon: int,
    has-shelter: bool,
    has-bench: bool,
    has-signage: bool,
    accessibility-status: uint,
    last-audit-date: uint,
    priority-score: uint,
    daily-ridership: uint,
    registered-by: principal
  }
)

;; Accessibility audits
(define-map audits
  uint
  {
    audit-id: uint,
    stop-id: uint,
    inspector: principal,
    audit-date: uint,
    has-curb-cut: bool,
    has-accessible-path: bool,
    boarding-area-compliant: bool,
    clear-space-adequate: bool,
    signage-compliant: bool,
    lighting-adequate: bool,
    overall-compliant: bool,
    barriers-found: uint,
    notes: (string-utf8 200)
  }
)

;; Barrier documentation
(define-map barriers
  uint
  {
    barrier-id: uint,
    stop-id: uint,
    audit-id: uint,
    barrier-type: (string-utf8 100),
    severity: uint,
    location-description: (string-utf8 200),
    width-measurement: uint,
    slope-measurement: uint,
    estimated-cost: uint,
    documented-by: principal,
    resolved: bool
  }
)

;; Improvement projects
(define-map projects
  uint
  {
    project-id: uint,
    stop-id: uint,
    project-type: (string-utf8 100),
    budget-allocated: uint,
    contractor: (string-utf8 100),
    start-date: uint,
    target-completion: uint,
    actual-completion: uint,
    status: uint,
    barriers-addressed: uint,
    final-inspection-passed: bool
  }
)

;; Stop audit history count
(define-map stop-audit-count
  uint
  uint
)

;; Stop barrier count
(define-map stop-barrier-count
  uint
  uint
)

;; Project milestones
(define-map project-milestones
  { project-id: uint, milestone-index: uint }
  {
    description: (string-utf8 200),
    completed-date: uint,
    verified-by: principal
  }
)

;; Read-only functions

(define-read-only (get-bus-stop (stop-id uint))
  (map-get? bus-stops stop-id)
)

(define-read-only (get-audit (audit-id uint))
  (map-get? audits audit-id)
)

(define-read-only (get-barrier (barrier-id uint))
  (map-get? barriers barrier-id)
)

(define-read-only (get-project (project-id uint))
  (map-get? projects project-id)
)

(define-read-only (get-inspector (inspector principal))
  (map-get? inspectors inspector)
)

(define-read-only (get-stop-audit-count (stop-id uint))
  (default-to u0 (map-get? stop-audit-count stop-id))
)

(define-read-only (get-stop-barrier-count (stop-id uint))
  (default-to u0 (map-get? stop-barrier-count stop-id))
)

(define-read-only (is-stop-compliant (stop-id uint))
  (match (map-get? bus-stops stop-id)
    stop-data (ok (is-eq (get accessibility-status stop-data) status-compliant))
    err-not-found
  )
)

(define-read-only (is-inspector-certified (inspector principal))
  (match (map-get? inspectors inspector)
    inspector-data (ok (get is-active inspector-data))
    (ok false)
  )
)

(define-read-only (calculate-priority-score (ridership uint) (barrier-count uint) (severity-sum uint))
  (ok (+ (* ridership u10) (* barrier-count u100) (* severity-sum u50)))
)

;; Public functions

(define-public (register-inspector (certification-id (string-ascii 50)))
  (let
    (
      (inspector tx-sender)
    )
    (asserts! (is-none (map-get? inspectors inspector)) err-already-exists)
    (ok (map-set inspectors
      inspector
      {
        certification-id: certification-id,
        registered-at: block-height,
        is-active: true,
        audits-completed: u0
      }
    ))
  )
)

(define-public (deactivate-inspector (inspector principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (match (map-get? inspectors inspector)
      inspector-data
        (ok (map-set inspectors
          inspector
          (merge inspector-data { is-active: false })
        ))
      err-not-found
    )
  )
)

(define-public (register-bus-stop
  (route-numbers (string-utf8 100))
  (location-lat int)
  (location-lon int)
  (has-shelter bool)
  (has-bench bool)
  (has-signage bool)
  (daily-ridership uint)
)
  (let
    (
      (stop-id (+ (var-get stop-nonce) u1))
    )
    (map-set bus-stops
      stop-id
      {
        stop-id: stop-id,
        route-numbers: route-numbers,
        location-lat: location-lat,
        location-lon: location-lon,
        has-shelter: has-shelter,
        has-bench: has-bench,
        has-signage: has-signage,
        accessibility-status: status-needs-assessment,
        last-audit-date: u0,
        priority-score: u0,
        daily-ridership: daily-ridership,
        registered-by: tx-sender
      }
    )
    (var-set stop-nonce stop-id)
    (ok stop-id)
  )
)

(define-public (conduct-audit
  (stop-id uint)
  (has-curb-cut bool)
  (has-accessible-path bool)
  (boarding-area-compliant bool)
  (clear-space-adequate bool)
  (signage-compliant bool)
  (lighting-adequate bool)
  (notes (string-utf8 200))
)
  (let
    (
      (audit-id (+ (var-get audit-nonce) u1))
      (inspector tx-sender)
      (overall-compliant (and has-curb-cut has-accessible-path boarding-area-compliant 
                              clear-space-adequate signage-compliant lighting-adequate))
    )
    (asserts! (is-some (map-get? bus-stops stop-id)) err-not-found)
    (match (map-get? inspectors inspector)
      inspector-data
        (begin
          (asserts! (get is-active inspector-data) err-not-inspector)
          (map-set audits
            audit-id
            {
              audit-id: audit-id,
              stop-id: stop-id,
              inspector: inspector,
              audit-date: block-height,
              has-curb-cut: has-curb-cut,
              has-accessible-path: has-accessible-path,
              boarding-area-compliant: boarding-area-compliant,
              clear-space-adequate: clear-space-adequate,
              signage-compliant: signage-compliant,
              lighting-adequate: lighting-adequate,
              overall-compliant: overall-compliant,
              barriers-found: u0,
              notes: notes
            }
          )
          (match (map-get? bus-stops stop-id)
            stop-data
              (begin
                (map-set bus-stops
                  stop-id
                  (merge stop-data 
                    { 
                      accessibility-status: (if overall-compliant status-compliant status-non-compliant),
                      last-audit-date: block-height
                    }
                  )
                )
                (map-set inspectors
                  inspector
                  (merge inspector-data { audits-completed: (+ (get audits-completed inspector-data) u1) })
                )
                (let
                  (
                    (audit-count (default-to u0 (map-get? stop-audit-count stop-id)))
                  )
                  (map-set stop-audit-count stop-id (+ audit-count u1))
                )
                (var-set audit-nonce audit-id)
                (ok audit-id)
              )
            err-not-found
          )
        )
      err-not-inspector
    )
  )
)

(define-public (document-barrier
  (stop-id uint)
  (audit-id uint)
  (barrier-type (string-utf8 100))
  (severity uint)
  (location-description (string-utf8 200))
  (width-measurement uint)
  (slope-measurement uint)
  (estimated-cost uint)
)
  (let
    (
      (barrier-id (+ (var-get barrier-nonce) u1))
    )
    (asserts! (is-some (map-get? bus-stops stop-id)) err-not-found)
    (asserts! (is-some (map-get? audits audit-id)) err-not-found)
    (asserts! (<= severity severity-critical) err-invalid-status)
    (map-set barriers
      barrier-id
      {
        barrier-id: barrier-id,
        stop-id: stop-id,
        audit-id: audit-id,
        barrier-type: barrier-type,
        severity: severity,
        location-description: location-description,
        width-measurement: width-measurement,
        slope-measurement: slope-measurement,
        estimated-cost: estimated-cost,
        documented-by: tx-sender,
        resolved: false
      }
    )
    (match (map-get? audits audit-id)
      audit-data
        (map-set audits
          audit-id
          (merge audit-data { barriers-found: (+ (get barriers-found audit-data) u1) })
        )
      true
    )
    (let
      (
        (barrier-count (default-to u0 (map-get? stop-barrier-count stop-id)))
      )
      (map-set stop-barrier-count stop-id (+ barrier-count u1))
    )
    (var-set barrier-nonce barrier-id)
    (ok barrier-id)
  )
)

(define-public (create-improvement-project
  (stop-id uint)
  (project-type (string-utf8 100))
  (budget-allocated uint)
  (contractor (string-utf8 100))
  (target-completion uint)
)
  (let
    (
      (project-id (+ (var-get project-nonce) u1))
    )
    (asserts! (is-some (map-get? bus-stops stop-id)) err-not-found)
    (map-set projects
      project-id
      {
        project-id: project-id,
        stop-id: stop-id,
        project-type: project-type,
        budget-allocated: budget-allocated,
        contractor: contractor,
        start-date: block-height,
        target-completion: target-completion,
        actual-completion: u0,
        status: project-planned,
        barriers-addressed: u0,
        final-inspection-passed: false
      }
    )
    (match (map-get? bus-stops stop-id)
      stop-data
        (map-set bus-stops
          stop-id
          (merge stop-data { accessibility-status: status-under-improvement })
        )
      true
    )
    (var-set project-nonce project-id)
    (ok project-id)
  )
)

(define-public (update-project-status (project-id uint) (new-status uint))
  (match (map-get? projects project-id)
    project-data
      (begin
        (asserts! (<= new-status project-cancelled) err-invalid-status)
        (ok (map-set projects
          project-id
          (merge project-data { status: new-status })
        ))
      )
    err-not-found
  )
)

(define-public (complete-project (project-id uint) (inspection-passed bool))
  (match (map-get? projects project-id)
    project-data
      (begin
        (map-set projects
          project-id
          (merge project-data 
            { 
              status: project-completed,
              actual-completion: block-height,
              final-inspection-passed: inspection-passed
            }
          )
        )
        (if inspection-passed
          (match (map-get? bus-stops (get stop-id project-data))
            stop-data
              (ok (map-set bus-stops
                (get stop-id project-data)
                (merge stop-data { accessibility-status: status-compliant })
              ))
            err-not-found
          )
          (ok true)
        )
      )
    err-not-found
  )
)

(define-public (mark-barrier-resolved (barrier-id uint) (project-id uint))
  (match (map-get? barriers barrier-id)
    barrier-data
      (begin
        (asserts! (is-some (map-get? projects project-id)) err-not-found)
        (map-set barriers
          barrier-id
          (merge barrier-data { resolved: true })
        )
        (match (map-get? projects project-id)
          project-data
            (ok (map-set projects
              project-id
              (merge project-data { barriers-addressed: (+ (get barriers-addressed project-data) u1) })
            ))
          err-not-found
        )
      )
    err-not-found
  )
)

(define-public (update-priority-score (stop-id uint) (new-score uint))
  (match (map-get? bus-stops stop-id)
    stop-data
      (begin
        (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get registered-by stop-data))) err-unauthorized)
        (ok (map-set bus-stops
          stop-id
          (merge stop-data { priority-score: new-score })
        ))
      )
    err-not-found
  )
)


;; title: bus-stop-accessibility-auditor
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

