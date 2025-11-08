;; vuln-scanner.clar
;; Flags CVEs and risky licenses in dependency chains
;; Tracks vulnerabilities with severity levels and provides risk assessment

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-severity (err u103))
(define-constant err-invalid-license (err u104))

;; Severity levels: 0=none, 1=low, 2=medium, 3=high, 4=critical
(define-constant severity-none u0)
(define-constant severity-low u1)
(define-constant severity-medium u2)
(define-constant severity-high u3)
(define-constant severity-critical u4)

;; License risk levels: 0=safe, 1=caution, 2=risky, 3=prohibited
(define-constant license-safe u0)
(define-constant license-caution u1)
(define-constant license-risky u2)
(define-constant license-prohibited u3)

;; Data Variables
(define-data-var total-dependencies uint u0)
(define-data-var total-vulnerabilities uint u0)
(define-data-var total-scans uint u0)

;; Data Maps
(define-map dependencies
  { package-name: (string-ascii 100) }
  {
    version: (string-ascii 50),
    license: (string-ascii 50),
    license-risk: uint,
    registered-at: uint,
    registered-by: principal,
    active: bool
  }
)

(define-map vulnerabilities
  { cve-id: (string-ascii 50) }
  {
    package-name: (string-ascii 100),
    severity: uint,
    description: (string-utf8 500),
    affected-version: (string-ascii 50),
    reported-at: uint,
    reported-by: principal,
    patched: bool
  }
)

(define-map package-vulnerability-count
  { package-name: (string-ascii 100) }
  { count: uint }
)

(define-map scan-history
  { scan-id: uint }
  {
    package-name: (string-ascii 100),
    scan-date: uint,
    vulnerabilities-found: uint,
    scanner: principal
  }
)

;; Private Functions
(define-private (is-valid-severity (severity uint))
  (and (>= severity severity-none) (<= severity severity-critical))
)

(define-private (is-valid-license-risk (risk uint))
  (and (>= risk license-safe) (<= risk license-prohibited))
)

;; Public Functions

;; Register a new dependency
(define-public (register-dependency (package-name (string-ascii 100)) (version (string-ascii 50)) (license (string-ascii 50)) (license-risk uint))
  (begin
    (asserts! (is-valid-license-risk license-risk) err-invalid-license)
    (asserts! (is-none (map-get? dependencies { package-name: package-name })) err-already-exists)
    (map-set dependencies
      { package-name: package-name }
      {
        version: version,
        license: license,
        license-risk: license-risk,
        registered-at: stacks-block-height,
        registered-by: tx-sender,
        active: true
      }
    )
    (var-set total-dependencies (+ (var-get total-dependencies) u1))
    (ok true)
  )
)

;; Update dependency version
(define-public (update-dependency-version (package-name (string-ascii 100)) (new-version (string-ascii 50)))
  (let
    (
      (dependency (unwrap! (map-get? dependencies { package-name: package-name }) err-not-found))
    )
    (map-set dependencies
      { package-name: package-name }
      (merge dependency { version: new-version })
    )
    (ok true)
  )
)

;; Report a vulnerability
(define-public (report-vulnerability 
  (cve-id (string-ascii 50)) 
  (package-name (string-ascii 100)) 
  (severity uint) 
  (description (string-utf8 500))
  (affected-version (string-ascii 50))
)
  (begin
    (asserts! (is-valid-severity severity) err-invalid-severity)
    (asserts! (is-some (map-get? dependencies { package-name: package-name })) err-not-found)
    (asserts! (is-none (map-get? vulnerabilities { cve-id: cve-id })) err-already-exists)
    
    (map-set vulnerabilities
      { cve-id: cve-id }
      {
        package-name: package-name,
        severity: severity,
        description: description,
        affected-version: affected-version,
        reported-at: stacks-block-height,
        reported-by: tx-sender,
        patched: false
      }
    )
    
    (let
      (
        (current-count (default-to { count: u0 } (map-get? package-vulnerability-count { package-name: package-name })))
      )
      (map-set package-vulnerability-count
        { package-name: package-name }
        { count: (+ (get count current-count) u1) }
      )
    )
    
    (var-set total-vulnerabilities (+ (var-get total-vulnerabilities) u1))
    (ok true)
  )
)

;; Mark vulnerability as patched
(define-public (mark-vulnerability-patched (cve-id (string-ascii 50)))
  (let
    (
      (vulnerability (unwrap! (map-get? vulnerabilities { cve-id: cve-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set vulnerabilities
      { cve-id: cve-id }
      (merge vulnerability { patched: true })
    )
    (ok true)
  )
)

;; Perform a scan
(define-public (perform-scan (package-name (string-ascii 100)))
  (let
    (
      (scan-id (var-get total-scans))
      (vuln-count (default-to { count: u0 } (map-get? package-vulnerability-count { package-name: package-name })))
    )
    (asserts! (is-some (map-get? dependencies { package-name: package-name })) err-not-found)
    
    (map-set scan-history
      { scan-id: scan-id }
      {
        package-name: package-name,
        scan-date: stacks-block-height,
        vulnerabilities-found: (get count vuln-count),
        scanner: tx-sender
      }
    )
    
    (var-set total-scans (+ scan-id u1))
    (ok { scan-id: scan-id, vulnerabilities-found: (get count vuln-count) })
  )
)

;; Deactivate a dependency
(define-public (deactivate-dependency (package-name (string-ascii 100)))
  (let
    (
      (dependency (unwrap! (map-get? dependencies { package-name: package-name }) err-not-found))
    )
    (map-set dependencies
      { package-name: package-name }
      (merge dependency { active: false })
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-dependency (package-name (string-ascii 100)))
  (map-get? dependencies { package-name: package-name })
)

(define-read-only (get-vulnerability (cve-id (string-ascii 50)))
  (map-get? vulnerabilities { cve-id: cve-id })
)

(define-read-only (get-vulnerability-count (package-name (string-ascii 100)))
  (default-to { count: u0 } (map-get? package-vulnerability-count { package-name: package-name }))
)

(define-read-only (get-scan (scan-id uint))
  (map-get? scan-history { scan-id: scan-id })
)

(define-read-only (get-total-dependencies)
  (ok (var-get total-dependencies))
)

(define-read-only (get-total-vulnerabilities)
  (ok (var-get total-vulnerabilities))
)

(define-read-only (get-total-scans)
  (ok (var-get total-scans))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: vuln-scanner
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

