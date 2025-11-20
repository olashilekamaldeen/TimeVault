;; TimeVault - A conditional disclosure protocol where sealed content emerges when safeguards deteriorate
;; Smart Contract for Stacks Blockchain

;; Contract constants
(define-constant protocol-overseer tx-sender)
(define-constant err-overseer-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-vault-not-found (err u102))
(define-constant err-safeguards-active (err u103))
(define-constant err-already-unsealed (err u104))
(define-constant err-insufficient-warnings (err u105))
(define-constant err-invalid-parameter (err u106))
(define-constant err-duplicate-warning (err u107))

;; Data variables
(define-data-var vault-sequence uint u0)
(define-data-var minimum-warning-threshold uint u3)

;; Data maps
(define-map sealed-vaults
  { vault-id: uint }
  {
    originator: principal,
    cipher-content: (string-ascii 500),
    revealed-content: (optional (string-ascii 500)),
    safeguard-conditions: (list 5 (string-ascii 100)),
    warning-tally: uint,
    warning-sources: (list 10 principal),
    unsealed-status: bool,
    genesis-block: uint,
    unsealing-block: (optional uint)
  }
)

(define-map safeguard-warnings
  { vault-id: uint, source: principal }
  {
    breached-condition: (string-ascii 100),
    evidence: (string-ascii 300),
    warning-block: uint,
    verified: bool
  }
)

(define-map authorized-verifiers
  { verifier: principal }
  { authorized: bool }
)

;; Private functions
(define-private (is-authorized-verifier (verifier principal))
  (default-to false (get authorized (map-get? authorized-verifiers { verifier: verifier })))
)

(define-private (increment-vault-sequence)
  (let ((current-sequence (var-get vault-sequence)))
    (var-set vault-sequence (+ current-sequence u1))
    (+ current-sequence u1)
  )
)

(define-private (validate-content-parameter (parameter (string-ascii 500)))
  (and (> (len parameter) u0) (<= (len parameter) u500))
)

(define-private (validate-evidence-parameter (parameter (string-ascii 300)))
  (and (> (len parameter) u0) (<= (len parameter) u300))
)

(define-private (validate-condition-parameter (parameter (string-ascii 100)))
  (and (> (len parameter) u0) (<= (len parameter) u100))
)

(define-private (validate-conditions-collection (conditions (list 5 (string-ascii 100))))
  (and (> (len conditions) u0) (<= (len conditions) u5))
)

;; Public functions

;; Create a new sealed vault with encrypted content and safeguard conditions
(define-public (create-vault 
  (cipher-content (string-ascii 500))
  (safeguard-conditions (list 5 (string-ascii 100))))
  (let ((validated-content cipher-content)
        (validated-conditions safeguard-conditions)
        (vault-id (increment-vault-sequence)))
    (asserts! (validate-content-parameter validated-content) err-invalid-parameter)
    (asserts! (validate-conditions-collection validated-conditions) err-invalid-parameter)
    (map-set sealed-vaults
      { vault-id: vault-id }
      {
        originator: tx-sender,
        cipher-content: validated-content,
        revealed-content: none,
        safeguard-conditions: validated-conditions,
        warning-tally: u0,
        warning-sources: (list),
        unsealed-status: false,
        genesis-block: block-height,
        unsealing-block: none
      }
    )
    (ok vault-id)
  )
)

;; Send a warning about safeguard condition breach
(define-public (send-warning 
  (vault-id uint)
  (breached-condition (string-ascii 100))
  (evidence (string-ascii 300)))
  (let ((validated-id vault-id)
        (validated-condition breached-condition)
        (validated-evidence evidence)
        (vault-data (unwrap! (map-get? sealed-vaults { vault-id: validated-id }) err-vault-not-found)))
    (asserts! (> validated-id u0) err-invalid-parameter)
    (asserts! (validate-condition-parameter validated-condition) err-invalid-parameter)
    (asserts! (validate-evidence-parameter validated-evidence) err-invalid-parameter)
    (asserts! (not (get unsealed-status vault-data)) err-already-unsealed)
    (asserts! (is-none (map-get? safeguard-warnings { vault-id: validated-id, source: tx-sender })) err-duplicate-warning)
    
    ;; Record the safeguard warning
    (map-set safeguard-warnings
      { vault-id: validated-id, source: tx-sender }
      {
        breached-condition: validated-condition,
        evidence: validated-evidence,
        warning-block: block-height,
        verified: false
      }
    )
    ;; Update vault with new warning
    (map-set sealed-vaults
      { vault-id: validated-id }
      (merge vault-data {
        warning-tally: (+ (get warning-tally vault-data) u1),
        warning-sources: (unwrap-panic (as-max-len? 
          (append (get warning-sources vault-data) tx-sender) u10))
      })
    )
    (ok true)
  )
)

;; Verify a safeguard warning (only authorized verifiers)
(define-public (verify-warning 
  (vault-id uint)
  (source principal))
  (let ((validated-id vault-id)
        (validated-source source))
    (asserts! (> validated-id u0) err-invalid-parameter)
    (asserts! (is-authorized-verifier tx-sender) err-not-authorized)
    (let ((warning-data (unwrap! (map-get? safeguard-warnings { vault-id: validated-id, source: validated-source }) err-vault-not-found)))
      (map-set safeguard-warnings
        { vault-id: validated-id, source: validated-source }
        (merge warning-data { verified: true })
      )
      (ok true)
    )
  )
)

;; Unseal the vault when safeguard conditions are sufficiently breached
(define-public (unseal-vault 
  (vault-id uint)
  (decrypted-content (string-ascii 500)))
  (let ((validated-id vault-id)
        (validated-content decrypted-content)
        (vault-data (unwrap! (map-get? sealed-vaults { vault-id: validated-id }) err-vault-not-found)))
    (asserts! (> validated-id u0) err-invalid-parameter)
    (asserts! (validate-content-parameter validated-content) err-invalid-parameter)
    (asserts! (not (get unsealed-status vault-data)) err-already-unsealed)
    (asserts! (>= (get warning-tally vault-data) (var-get minimum-warning-threshold)) err-insufficient-warnings)
    (asserts! (is-eq tx-sender (get originator vault-data)) err-not-authorized)
    
    (map-set sealed-vaults
      { vault-id: validated-id }
      (merge vault-data {
        revealed-content: (some validated-content),
        unsealed-status: true,
        unsealing-block: (some block-height)
      })
    )
    (ok true)
  )
)

;; Overseer override to unseal vault
(define-public (overseer-unseal 
  (vault-id uint)
  (decrypted-content (string-ascii 500)))
  (let ((validated-id vault-id)
        (validated-content decrypted-content))
    (asserts! (is-eq tx-sender protocol-overseer) err-overseer-only)
    (asserts! (> validated-id u0) err-invalid-parameter)
    (asserts! (validate-content-parameter validated-content) err-invalid-parameter)
    (let ((vault-data (unwrap! (map-get? sealed-vaults { vault-id: validated-id }) err-vault-not-found)))
      (map-set sealed-vaults
        { vault-id: validated-id }
        (merge vault-data {
          revealed-content: (some validated-content),
          unsealed-status: true,
          unsealing-block: (some block-height)
        })
      )
      (ok true)
    )
  )
)

;; Grant verifier authorization
(define-public (grant-verifier-authorization (verifier principal))
  (let ((validated-verifier verifier))
    (asserts! (is-eq tx-sender protocol-overseer) err-overseer-only)
    (map-set authorized-verifiers
      { verifier: validated-verifier }
      { authorized: true }
    )
    (ok true)
  )
)

;; Update minimum warning requirement
(define-public (update-warning-threshold (new-minimum uint))
  (let ((validated-minimum new-minimum))
    (asserts! (is-eq tx-sender protocol-overseer) err-overseer-only)
    (asserts! (and (> validated-minimum u0) (<= validated-minimum u10)) err-invalid-parameter)
    (var-set minimum-warning-threshold validated-minimum)
    (ok true)
  )
)

;; Read-only functions

;; Get vault information (hides revealed content from unauthorized users)
(define-read-only (get-vault-info (vault-id uint))
  (let ((validated-id vault-id))
    (if (> validated-id u0)
      (let ((vault-data (map-get? sealed-vaults { vault-id: validated-id })))
        (match vault-data
          vault-info
          (if (get unsealed-status vault-info)
            (some {
              originator: (get originator vault-info),
              safeguard-conditions: (get safeguard-conditions vault-info),
              warning-tally: (get warning-tally vault-info),
              unsealed-status: (get unsealed-status vault-info),
              genesis-block: (get genesis-block vault-info),
              unsealing-block: (get unsealing-block vault-info),
              revealed-content: (get revealed-content vault-info)
            })
            (some {
              originator: (get originator vault-info),
              safeguard-conditions: (get safeguard-conditions vault-info),
              warning-tally: (get warning-tally vault-info),
              unsealed-status: (get unsealed-status vault-info),
              genesis-block: (get genesis-block vault-info),
              unsealing-block: none,
              revealed-content: none
            })
          )
          none
        )
      )
      none
    )
  )
)

;; Get safeguard warning details
(define-read-only (get-warning-details (vault-id uint) (source principal))
  (let ((validated-id vault-id)
        (validated-source source))
    (if (> validated-id u0)
      (map-get? safeguard-warnings { vault-id: validated-id, source: validated-source })
      none
    )
  )
)

;; Get current warning threshold
(define-read-only (get-warning-threshold)
  (var-get minimum-warning-threshold)
)

;; Get total number of vaults
(define-read-only (get-vault-count)
  (var-get vault-sequence)
)

;; Check if a verifier has authorization
(define-read-only (is-verifier-authorized (verifier principal))
  (is-authorized-verifier verifier)
)