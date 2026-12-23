(require-builtin steel/process)
(require-builtin steel/ports)
(require-builtin steel/filesystem)
(require "steel/result")
(require "helix/misc.scm")
(require (prefix-in helix.static. "helix/static.scm"))
(require "gh.hx/cogs/gh-core.scm")

(provide github_browse_repo
         github_browse_file
         github_browse_file_at_line
         github_browse_file_blame
         github_view_repo
         github_view_current_pr
         github_create_pr
         github_browse_prs
         github_browse_issues
         github_browse_actions_runs
         github_browse_releases
         github_browse_wiki
         github_browse_settings
         github_open_current_pr_checks)

(define (current-file)
  (helix.static.cx->current-file))

(define (file-dir file)
  ;; parent-name returns "" for a bare filename; gh needs a real dir.
  (let ([dir (parent-name file)])
    (if (string=? dir "")
        "."
        dir)))

(define (current-dir)
  (let ([file (current-file)])
    (if file
        (file-dir file)
        ".")))

;; Run gh detached, reporting non-zero exits instead of claiming success.
;; stdio goes to /dev/null: inherited stdio leaks browser logs into the
;; editor, and gh waits for the browser process to exit, so waiting on the
;; main thread froze the editor until the browser closed. Wait in a
;; background thread instead and report back via callback.
(define (run-gh-in args label dir)
  (spawn-native-thread
   (lambda ()
     (define spawned (~> (command "gh" args)
                         (with-current-dir dir)
                         (with-stdout (open-output-file "/dev/null" #:exists 'truncate))
                         (with-stderr (open-output-file "/dev/null" #:exists 'truncate))
                         (with-stdin (open-input-file "/dev/null"))
                         spawn-process))
     (if (Ok? spawned)
         (let ([code (unwrap-ok (wait (unwrap-ok spawned)))])
           (enqueue-thread-local-callback
            (lambda ()
              (if (and (integer? code) (not (zero? code)))
                  (set-warning! (string-append "gh.hx: gh exited with code " (number->string code)))
                  (set-status! (string-append "gh.hx: " label))))))
         (enqueue-thread-local-callback
          (lambda ()
            (set-warning! "gh.hx: failed to spawn gh")))))))

(define (run-gh args label)
  (run-gh-in args label (current-dir)))

;; gh browse resolves a relative path against the cwd's repo-relative
;; location, so pass the basename and run from the file's directory.
;; Passing the absolute path from cx->current-file breaks the URL.
(define (run-gh-file args label file)
  (run-gh-in args label (file-dir file)))

;;@doc
;; Open the current repository on GitHub.
(define (github_browse_repo)
  (run-gh (list "browse") "opened repository"))

;;@doc
;; Open the focused file on GitHub.
(define (github_browse_file)
  (let ([file (current-file)])
    (if file
        (run-gh-file (list "browse" (github-file-target (file-name file))) "opened file" file)
        (set-warning! "gh.hx: focused buffer has no file"))))

;;@doc
;; Open the focused file at the cursor line on GitHub.
;; get-current-line-number is 0-based; gh browse file:line is 1-based.
(define (github_browse_file_at_line)
  (let ([file (current-file)])
    (if file
        (run-gh-file (list "browse"
                            (github-file-line-target (file-name file)
                                                     (+ (helix.static.get-current-line-number) 1)))
                     "opened file at line"
                     file)
        (set-warning! "gh.hx: focused buffer has no file"))))

;;@doc
;; Open the focused file's blame view on GitHub.
(define (github_browse_file_blame)
  (let ([file (current-file)])
    (if file
        (run-gh-file (list "browse" (github-file-target (file-name file)) "--blame") "opened file blame" file)
        (set-warning! "gh.hx: focused buffer has no file"))))

;;@doc
;; Open the current repository summary on GitHub.
(define (github_view_repo)
  (run-gh (list "repo" "view" "--web") "opened repository summary"))

;;@doc
;; Open the pull request for the current branch on GitHub.
(define (github_view_current_pr)
  (run-gh (list "pr" "view" "--web") "opened current pull request"))

;;@doc
;; Create a pull request for the current branch.
(define (github_create_pr)
  (run-gh (list "pr" "create" "--web") "opened pull request creation"))

;;@doc
;; Open the current repository's pull requests on GitHub.
(define (github_browse_prs)
  (run-gh (list "pr" "list" "--web") "opened pull requests"))

;;@doc
;; Open the current repository's issues on GitHub.
(define (github_browse_issues)
  (run-gh (list "issue" "list" "--web") "opened issues"))

;;@doc
;; Open the current repository's GitHub Actions runs on GitHub.
(define (github_browse_actions_runs)
  (run-gh (list "browse" "--actions") "opened workflow runs"))

;;@doc
;; Open the current repository's releases on GitHub.
(define (github_browse_releases)
  (run-gh (list "browse" "--releases") "opened releases"))

;;@doc
;; Open the current repository's wiki on GitHub.
(define (github_browse_wiki)
  (run-gh (list "browse" "--wiki") "opened wiki"))

;;@doc
;; Open the current repository's settings on GitHub.
(define (github_browse_settings)
  (run-gh (list "browse" "--settings") "opened settings"))

;;@doc
;; Open the current pull request checks in the browser.
(define (github_open_current_pr_checks)
  (run-gh (list "pr" "checks" "--web") "opened pull request checks"))
