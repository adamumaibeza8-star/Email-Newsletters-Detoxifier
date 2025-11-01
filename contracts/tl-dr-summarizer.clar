;; TL;DR Summarizer
;; Condenses 5,000 words of hustle advice into 3 actionable bullets

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-CONTENT-NOT-FOUND (err u201))
(define-constant ERR-SUMMARY-NOT-FOUND (err u202))
(define-constant ERR-INVALID-RATING (err u203))
(define-constant ERR-ALREADY-RATED (err u204))
(define-constant ERR-BULLET-COUNT-INVALID (err u205))
(define-constant MAX-BULLETS u5)
(define-constant MIN-BULLETS u1)

;; Data Variables
(define-data-var content-counter uint u0)
(define-data-var summary-counter uint u0)
(define-data-var total-ratings uint u0)

;; Data Maps
(define-map content-submissions
  { content-id: uint }
  {
    title: (string-ascii 200),
    source: (string-ascii 200),
    word-count: uint,
    submitted-by: principal,
    submitted-at: uint,
    category: (string-ascii 50),
    processed: bool
  }
)

(define-map summaries
  { summary-id: uint }
  {
    content-id: uint,
    bullet-count: uint,
    created-by: principal,
    created-at: uint,
    total-ratings: uint,
    average-rating: uint,
    view-count: uint
  }
)

(define-map summary-bullets
  { summary-id: uint, bullet-index: uint }
  {
    text: (string-ascii 500),
    priority: uint
  }
)

(define-map user-ratings
  { user: principal, summary-id: uint }
  {
    rating: uint,
    rated-at: uint,
    helpful: bool
  }
)

(define-map content-stats
  { content-id: uint }
  {
    summary-count: uint,
    view-count: uint,
    bookmark-count: uint
  }
)

(define-map user-bookmarks
  { user: principal, summary-id: uint }
  {
    bookmarked: bool,
    bookmarked-at: uint
  }
)

(define-map user-activity
  { user: principal }
  {
    summaries-created: uint,
    ratings-given: uint,
    bookmarks-count: uint
  }
)

;; Private Functions
(define-private (increment-content-counter)
  (begin
    (var-set content-counter (+ (var-get content-counter) u1))
    (var-get content-counter)
  )
)

(define-private (increment-summary-counter)
  (begin
    (var-set summary-counter (+ (var-get summary-counter) u1))
    (var-get summary-counter)
  )
)

(define-private (update-user-activity (user principal) (activity-type (string-ascii 20)))
  (let
    (
      (current (default-to 
                 { summaries-created: u0, ratings-given: u0, bookmarks-count: u0 }
                 (map-get? user-activity { user: user })))
    )
    (if (is-eq activity-type "summary")
      (map-set user-activity
        { user: user }
        (merge current { summaries-created: (+ (get summaries-created current) u1) })
      )
      (if (is-eq activity-type "rating")
        (map-set user-activity
          { user: user }
          (merge current { ratings-given: (+ (get ratings-given current) u1) })
        )
        (map-set user-activity
          { user: user }
          (merge current { bookmarks-count: (+ (get bookmarks-count current) u1) })
        )
      )
    )
  )
)

(define-private (calculate-average-rating (total-rating-sum uint) (rating-count uint))
  (if (is-eq rating-count u0)
    u0
    (/ total-rating-sum rating-count)
  )
)

;; Public Functions
(define-public (submit-content (title (string-ascii 200)) (source (string-ascii 200)) (word-count uint) (category (string-ascii 50)))
  (let
    (
      (new-id (increment-content-counter))
    )
    (map-set content-submissions
      { content-id: new-id }
      {
        title: title,
        source: source,
        word-count: word-count,
        submitted-by: tx-sender,
        submitted-at: stacks-block-height,
        category: category,
        processed: false
      }
    )
    (map-set content-stats
      { content-id: new-id }
      { summary-count: u0, view-count: u0, bookmark-count: u0 }
    )
    (ok new-id)
  )
)

(define-public (create-summary (content-id uint) (bullet-count uint))
  (let
    (
      (content (map-get? content-submissions { content-id: content-id }))
      (new-summary-id (increment-summary-counter))
    )
    (asserts! (is-some content) ERR-CONTENT-NOT-FOUND)
    (asserts! (and (>= bullet-count MIN-BULLETS) (<= bullet-count MAX-BULLETS)) ERR-BULLET-COUNT-INVALID)
    (map-set summaries
      { summary-id: new-summary-id }
      {
        content-id: content-id,
        bullet-count: bullet-count,
        created-by: tx-sender,
        created-at: stacks-block-height,
        total-ratings: u0,
        average-rating: u0,
        view-count: u0
      }
    )
    (update-user-activity tx-sender "summary")
    (ok new-summary-id)
  )
)

(define-public (add-bullet (summary-id uint) (bullet-index uint) (text (string-ascii 500)) (priority uint))
  (let
    (
      (summary (map-get? summaries { summary-id: summary-id }))
    )
    (asserts! (is-some summary) ERR-SUMMARY-NOT-FOUND)
    (asserts! (is-eq tx-sender (get created-by (unwrap-panic summary))) ERR-NOT-AUTHORIZED)
    (asserts! (< bullet-index (get bullet-count (unwrap-panic summary))) ERR-BULLET-COUNT-INVALID)
    (map-set summary-bullets
      { summary-id: summary-id, bullet-index: bullet-index }
      {
        text: text,
        priority: priority
      }
    )
    (ok true)
  )
)

(define-public (rate-summary (summary-id uint) (rating uint) (helpful bool))
  (let
    (
      (summary (map-get? summaries { summary-id: summary-id }))
      (existing-rating (map-get? user-ratings { user: tx-sender, summary-id: summary-id }))
    )
    (asserts! (is-some summary) ERR-SUMMARY-NOT-FOUND)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)
    (asserts! (is-none existing-rating) ERR-ALREADY-RATED)
    (let
      (
        (summary-data (unwrap-panic summary))
        (new-total-ratings (+ (get total-ratings summary-data) u1))
        (new-rating-sum (+ (* (get average-rating summary-data) (get total-ratings summary-data)) rating))
      )
      (map-set user-ratings
        { user: tx-sender, summary-id: summary-id }
        {
          rating: rating,
          rated-at: stacks-block-height,
          helpful: helpful
        }
      )
      (map-set summaries
        { summary-id: summary-id }
        (merge summary-data {
          total-ratings: new-total-ratings,
          average-rating: (calculate-average-rating new-rating-sum new-total-ratings)
        })
      )
      (update-user-activity tx-sender "rating")
      (var-set total-ratings (+ (var-get total-ratings) u1))
      (ok true)
    )
  )
)

(define-public (bookmark-summary (summary-id uint))
  (let
    (
      (summary (map-get? summaries { summary-id: summary-id }))
      (existing-bookmark (map-get? user-bookmarks { user: tx-sender, summary-id: summary-id }))
    )
    (asserts! (is-some summary) ERR-SUMMARY-NOT-FOUND)
    (map-set user-bookmarks
      { user: tx-sender, summary-id: summary-id }
      {
        bookmarked: true,
        bookmarked-at: stacks-block-height
      }
    )
    (update-user-activity tx-sender "bookmark")
    (ok true)
  )
)

(define-public (increment-view-count (summary-id uint))
  (let
    (
      (summary (map-get? summaries { summary-id: summary-id }))
    )
    (asserts! (is-some summary) ERR-SUMMARY-NOT-FOUND)
    (map-set summaries
      { summary-id: summary-id }
      (merge (unwrap-panic summary) {
        view-count: (+ (get view-count (unwrap-panic summary)) u1)
      })
    )
    (ok true)
  )
)

(define-public (mark-content-processed (content-id uint))
  (let
    (
      (content (map-get? content-submissions { content-id: content-id }))
    )
    (asserts! (is-some content) ERR-CONTENT-NOT-FOUND)
    (asserts! (is-eq tx-sender (get submitted-by (unwrap-panic content))) ERR-NOT-AUTHORIZED)
    (map-set content-submissions
      { content-id: content-id }
      (merge (unwrap-panic content) { processed: true })
    )
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-content (content-id uint))
  (map-get? content-submissions { content-id: content-id })
)

(define-read-only (get-summary (summary-id uint))
  (map-get? summaries { summary-id: summary-id })
)

(define-read-only (get-bullet (summary-id uint) (bullet-index uint))
  (map-get? summary-bullets { summary-id: summary-id, bullet-index: bullet-index })
)

(define-read-only (get-user-rating (user principal) (summary-id uint))
  (map-get? user-ratings { user: user, summary-id: summary-id })
)

(define-read-only (get-content-stats (content-id uint))
  (default-to { summary-count: u0, view-count: u0, bookmark-count: u0 }
              (map-get? content-stats { content-id: content-id }))
)

(define-read-only (get-user-bookmark (user principal) (summary-id uint))
  (map-get? user-bookmarks { user: user, summary-id: summary-id })
)

(define-read-only (get-user-activity (user principal))
  (default-to { summaries-created: u0, ratings-given: u0, bookmarks-count: u0 }
              (map-get? user-activity { user: user }))
)

(define-read-only (get-total-content)
  (var-get content-counter)
)

(define-read-only (get-total-summaries)
  (var-get summary-counter)
)

(define-read-only (get-total-ratings)
  (var-get total-ratings)
)

(define-read-only (get-contract-stats)
  {
    total-content: (var-get content-counter),
    total-summaries: (var-get summary-counter),
    total-ratings: (var-get total-ratings)
  }
)

;; title: tl-dr-summarizer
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

