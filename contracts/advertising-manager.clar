;; Advertising Manager Contract
;; Handles ad campaigns, sponsor relationships, and performance tracking

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-CAMPAIGN-NOT-FOUND (err u301))
(define-constant ERR-SPONSOR-NOT-FOUND (err u302))
(define-constant ERR-INSUFFICIENT-BUDGET (err u303))
(define-constant ERR-INVALID-INPUT (err u304))
(define-constant ERR-SLOT-UNAVAILABLE (err u305))

;; Data Variables
(define-data-var next-sponsor-id uint u1)
(define-data-var next-campaign-id uint u1)
(define-data-var next-ad-slot-id uint u1)

;; Data Maps
(define-map sponsors uint {
  name: (string-ascii 100),
  contact-email: (string-ascii 100),
  website: (string-ascii 200),
  industry: (string-ascii 50),
  total-spent: uint,
  campaigns-count: uint,
  is-active: bool,
  created-at: uint
})

(define-map campaigns uint {
  sponsor-id: uint,
  name: (string-ascii 100),
  description: (string-ascii 500),
  target-podcast: (optional uint),
  target-network: (optional uint),
  total-budget: uint,
  spent-budget: uint,
  start-date: uint,
  end-date: uint,
  ad-content: (string-ascii 1000),
  target-demographics: (string-ascii 200),
  placement-type: (string-ascii 50),
  is-active: bool,
  created-at: uint
})

(define-map ad-slots uint {
  campaign-id: uint,
  podcast-id: uint,
  episode-id: (optional uint),
  slot-type: (string-ascii 20),
  scheduled-time: uint,
  duration-seconds: uint,
  cost: uint,
  impressions: uint,
  clicks: uint,
  is-booked: bool
})

(define-map sponsor-balances uint uint)
(define-map campaign-performance { campaign-id: uint } { impressions: uint, clicks: uint, conversions: uint })

;; Private Functions
(define-private (is-sponsor-owner (sponsor-id uint) (caller principal))
  (is-some (map-get? sponsors sponsor-id)))

(define-private (has-sufficient-budget (campaign-id uint) (cost uint))
  (match (map-get? campaigns campaign-id)
    campaign (>= (- (get total-budget campaign) (get spent-budget campaign)) cost)
    false))

(define-private (is-valid-date-range (start-date uint) (end-date uint))
  (and (> start-date block-height) (> end-date start-date)))

;; Public Functions
(define-public (register-sponsor (name (string-ascii 100)) (contact-email (string-ascii 100)) (website (string-ascii 200)) (industry (string-ascii 50)))
  (let ((sponsor-id (var-get next-sponsor-id)))
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (<= (len name) u100) ERR-INVALID-INPUT)
    (asserts! (<= (len contact-email) u100) ERR-INVALID-INPUT)
    (asserts! (<= (len website) u200) ERR-INVALID-INPUT)
    (asserts! (<= (len industry) u50) ERR-INVALID-INPUT)

    (map-set sponsors sponsor-id {
      name: name,
      contact-email: contact-email,
      website: website,
      industry: industry,
      total-spent: u0,
      campaigns-count: u0,
      is-active: true,
      created-at: block-height
    })

    (map-set sponsor-balances sponsor-id u0)
    (var-set next-sponsor-id (+ sponsor-id u1))
    (ok sponsor-id)))

(define-public (create-campaign (sponsor-id uint) (name (string-ascii 100)) (description (string-ascii 500)) (target-podcast (optional uint)) (target-network (optional uint)) (total-budget uint) (start-date uint) (end-date uint) (ad-content (string-ascii 1000)) (target-demographics (string-ascii 200)) (placement-type (string-ascii 50)))
  (let ((campaign-id (var-get next-campaign-id)))
    (asserts! (is-some (map-get? sponsors sponsor-id)) ERR-SPONSOR-NOT-FOUND)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (<= (len name) u100) ERR-INVALID-INPUT)
    (asserts! (<= (len description) u500) ERR-INVALID-INPUT)
    (asserts! (> total-budget u0) ERR-INVALID-INPUT)
    (asserts! (is-valid-date-range start-date end-date) ERR-INVALID-INPUT)
    (asserts! (<= (len ad-content) u1000) ERR-INVALID-INPUT)
    (asserts! (<= (len target-demographics) u200) ERR-INVALID-INPUT)
    (asserts! (<= (len placement-type) u50) ERR-INVALID-INPUT)

    (map-set campaigns campaign-id {
      sponsor-id: sponsor-id,
      name: name,
      description: description,
      target-podcast: target-podcast,
      target-network: target-network,
      total-budget: total-budget,
      spent-budget: u0,
      start-date: start-date,
      end-date: end-date,
      ad-content: ad-content,
      target-demographics: target-demographics,
      placement-type: placement-type,
      is-active: true,
      created-at: block-height
    })

    ;; Update sponsor campaign count
    (match (map-get? sponsors sponsor-id)
      sponsor (map-set sponsors sponsor-id (merge sponsor { campaigns-count: (+ (get campaigns-count sponsor) u1) }))
      false)

    (var-set next-campaign-id (+ campaign-id u1))
    (ok campaign-id)))

(define-public (book-ad-slot (campaign-id uint) (podcast-id uint) (episode-id (optional uint)) (slot-type (string-ascii 20)) (scheduled-time uint) (duration-seconds uint) (cost uint))
  (let ((slot-id (var-get next-ad-slot-id)))
    (asserts! (is-some (map-get? campaigns campaign-id)) ERR-CAMPAIGN-NOT-FOUND)
    (asserts! (has-sufficient-budget campaign-id cost) ERR-INSUFFICIENT-BUDGET)
    (asserts! (> duration-seconds u0) ERR-INVALID-INPUT)
    (asserts! (<= duration-seconds u300) ERR-INVALID-INPUT)
    (asserts! (> scheduled-time block-height) ERR-INVALID-INPUT)

    (map-set ad-slots slot-id {
      campaign-id: campaign-id,
      podcast-id: podcast-id,
      episode-id: episode-id,
      slot-type: slot-type,
      scheduled-time: scheduled-time,
      duration-seconds: duration-seconds,
      cost: cost,
      impressions: u0,
      clicks: u0,
      is-booked: true
    })

    ;; Update campaign spent budget
    (match (map-get? campaigns campaign-id)
      campaign (map-set campaigns campaign-id (merge campaign { spent-budget: (+ (get spent-budget campaign) cost) }))
      false)

    (var-set next-ad-slot-id (+ slot-id u1))
    (ok slot-id)))

(define-public (track-ad-performance (slot-id uint) (impressions uint) (clicks uint))
  (begin
    (asserts! (is-some (map-get? ad-slots slot-id)) ERR-INVALID-INPUT)

    (match (map-get? ad-slots slot-id)
      slot (begin
        (map-set ad-slots slot-id (merge slot {
          impressions: (+ (get impressions slot) impressions),
          clicks: (+ (get clicks slot) clicks)
        }))
        (ok true))
      ERR-INVALID-INPUT)))

;; Read-only Functions
(define-read-only (get-sponsor-info (sponsor-id uint))
  (map-get? sponsors sponsor-id))

(define-read-only (get-campaign-info (campaign-id uint))
  (map-get? campaigns campaign-id))

(define-read-only (get-ad-slot-info (slot-id uint))
  (map-get? ad-slots slot-id))

(define-read-only (get-campaign-performance (campaign-id uint))
  (map-get? campaign-performance { campaign-id: campaign-id }))

(define-read-only (get-available-budget (campaign-id uint))
  (match (map-get? campaigns campaign-id)
    campaign (ok (- (get total-budget campaign) (get spent-budget campaign)))
    ERR-CAMPAIGN-NOT-FOUND))
