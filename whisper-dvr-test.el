;;; whisper-dvr-test.el --- Tests for whisper-dvr.el -*- lexical-binding: t; -*-

;; Author: Blaine Mooers
;; Keywords: test

;;; Commentary:
;; ERT test suite for whisper-dvr.el providing unit and integration tests.

;;; Code:

(require 'ert)
(require 'cl-lib)

;; Load the package under test
(require 'whisper-dvr)

;;; ============================================================
;;; Test Fixtures and Helpers
;;; ============================================================

(defvar whisper-dvr-test--mock-files nil
  "Mock file list for testing.")

(defvar whisper-dvr-test--mock-attrs nil
  "Mock file attributes for testing.")

(defvar whisper-dvr-test--whisper-run-called nil
  "Track whether whisper-run was called.")

(defvar whisper-dvr-test--whisper-run-arg nil
  "Track the argument passed to whisper-run.")

(defun whisper-dvr-test--reset-state ()
  "Reset all test state variables."
  (setq whisper-dvr-test--mock-files nil
        whisper-dvr-test--mock-attrs nil
        whisper-dvr-test--whisper-run-called nil
        whisper-dvr-test--whisper-run-arg nil))

(defun whisper-dvr-test--make-mock-attrs (size mtime)
  "Create mock file attributes with SIZE and MTIME."
  (list nil 1 0 0 nil mtime nil size nil nil nil nil))

;;; ============================================================
;;; Unit Tests: Custom Variables
;;; ============================================================

(ert-deftest whisper-dvr-test-default-directory ()
  "Test that the default directory is set correctly."
  (should (stringp whisper-dvr-directory))
  (should (string-match-p "FOLDER01" whisper-dvr-directory)))

(ert-deftest whisper-dvr-test-default-extensions ()
  "Test that default file extensions include common audio formats."
  (should (listp whisper-dvr-file-extensions))
  (should (member "mp3" whisper-dvr-file-extensions))
  (should (member "wav" whisper-dvr-file-extensions))
  (should (member "m4a" whisper-dvr-file-extensions)))

;;; ============================================================
;;; Unit Tests: whisper-dvr--list-audio-files
;;; ============================================================

(ert-deftest whisper-dvr-test-list-audio-files-nonexistent-dir ()
  "Test error when directory does not exist."
  (let ((whisper-dvr-directory "/nonexistent/path/to/dvr"))
    (cl-letf (((symbol-function 'file-directory-p) (lambda (_) nil)))
      (should-error (whisper-dvr--list-audio-files) :type 'user-error))))

(ert-deftest whisper-dvr-test-list-audio-files-filters-by-extension ()
  "Test that only files with correct extensions are returned."
  (let ((whisper-dvr-directory "/test/dir")
        (whisper-dvr-file-extensions '("mp3" "wav")))
    (cl-letf (((symbol-function 'file-directory-p) (lambda (_) t))
              ((symbol-function 'directory-files)
               (lambda (_dir _full pattern)
                 ;; Simulate filtering
                 (let ((all-files '("/test/dir/recording1.mp3"
                                    "/test/dir/recording2.wav"
                                    "/test/dir/document.pdf"
                                    "/test/dir/notes.txt")))
                   (cl-remove-if-not
                    (lambda (f) (string-match-p pattern f))
                    all-files)))))
      (let ((result (whisper-dvr--list-audio-files)))
        (should (= 2 (length result)))
        (should (member "/test/dir/recording1.mp3" result))
        (should (member "/test/dir/recording2.wav" result))))))

(ert-deftest whisper-dvr-test-list-audio-files-upper-case-extension ()
  "Test that upper-case extensions such as .MP3 are found.
Also check that AppleDouble files and a space in the path cause no harm."
  (let* ((dir (make-temp-file "whisper dvr " t))
         (whisper-dvr-directory dir)
         (whisper-dvr-file-extensions '("mp3" "wav")))
    (unwind-protect
        (progn
          (dolist (name '("20261104192614.MP3" "._20261104192614.MP3"
                          "lower.mp3" "Mixed.Wav" "notes.txt"))
            (write-region "" nil (expand-file-name name dir)))
          (let ((result (mapcar #'file-name-nondirectory
                                (whisper-dvr--list-audio-files))))
            (should (= 3 (length result)))
            (should (member "20261104192614.MP3" result))
            (should (member "lower.mp3" result))
            (should (member "Mixed.Wav" result))
            (should-not (member "._20261104192614.MP3" result))
            (should-not (member "notes.txt" result))))
      (delete-directory dir t))))

(ert-deftest whisper-dvr-test-audio-extension-regexp ()
  "Test the case-insensitive extension regexp."
  (let ((case-fold-search nil)
        (re (whisper-dvr--audio-extension-regexp '("mp3" "m4a"))))
    (should (string-match-p re "a.MP3"))
    (should (string-match-p re "a.mp3"))
    (should (string-match-p re "a.M4A"))
    (should-not (string-match-p re "a.mp3.txt"))
    (should-not (string-match-p re "amp3"))))

(ert-deftest whisper-dvr-test-apple-double-p ()
  "Test detection of macOS AppleDouble files."
  (should (whisper-dvr--apple-double-p "/Volumes/USBDISK/A/._x.MP3"))
  (should-not (whisper-dvr--apple-double-p "/Volumes/USBDISK/A/x.MP3"))
  (should-not (whisper-dvr--apple-double-p "/a/b._x.MP3")))

(ert-deftest whisper-dvr-test-list-audio-files-empty-directory ()
  "Test behavior with directory containing no audio files."
  (let ((whisper-dvr-directory "/test/empty"))
    (cl-letf (((symbol-function 'file-directory-p) (lambda (_) t))
              ((symbol-function 'directory-files) (lambda (&rest _) nil)))
      (should (null (whisper-dvr--list-audio-files))))))

(ert-deftest whisper-dvr-test-list-audio-files-expands-path ()
  "Test that directory path is expanded."
  (let ((whisper-dvr-directory "~/test/dir")
        (expanded-path-used nil))
    (cl-letf (((symbol-function 'file-directory-p)
               (lambda (path)
                 (setq expanded-path-used (not (string-prefix-p "~" path)))
                 t))
              ((symbol-function 'directory-files) (lambda (&rest _) nil)))
      (whisper-dvr--list-audio-files)
      (should expanded-path-used))))

;;; ============================================================
;;; Unit Tests: whisper-dvr--format-file-entry
;;; ============================================================

(ert-deftest whisper-dvr-test-format-file-entry-basic ()
  "Test basic file entry formatting."
  (cl-letf (((symbol-function 'file-attributes)
             (lambda (_)
               (whisper-dvr-test--make-mock-attrs
                1048576  ; 1 MB
                (encode-time 0 30 14 15 6 2024)))))
    (let ((result (whisper-dvr--format-file-entry "/path/to/recording.mp3")))
      (should (stringp result))
      (should (string-match-p "recording\\.mp3" result))
      (should (string-match-p "2024-06-15" result))
      (should (string-match-p "14:30" result)))))

(ert-deftest whisper-dvr-test-format-file-entry-human-readable-size ()
  "Test that file sizes are formatted in human-readable form."
  (cl-letf (((symbol-function 'file-attributes)
             (lambda (_)
               (whisper-dvr-test--make-mock-attrs
                5242880  ; 5 MB
                (encode-time 0 0 12 1 1 2024)))))
    (let ((result (whisper-dvr--format-file-entry "/path/to/large.mp3")))
      ;; Should contain "5" and "M" for megabytes
      (should (string-match-p "5.*M" result)))))

(ert-deftest whisper-dvr-test-format-file-entry-extracts-filename ()
  "Test that only the filename (not full path) is shown."
  (cl-letf (((symbol-function 'file-attributes)
             (lambda (_)
               (whisper-dvr-test--make-mock-attrs 1024 (current-time)))))
    (let ((result (whisper-dvr--format-file-entry
                   "/very/long/path/to/file.mp3")))
      (should (string-match-p "file\\.mp3" result))
      (should-not (string-match-p "/very/long/path" result)))))

;;; ============================================================
;;; Unit Tests: whisper-dvr-set-directory
;;; ============================================================

(ert-deftest whisper-dvr-test-set-directory-updates-variable ()
  "Test that set-directory updates the custom variable."
  (let ((whisper-dvr-directory "/original/path"))
    (cl-letf (((symbol-function 'message) #'ignore))
      (whisper-dvr-set-directory "/new/path"))
    (should (string= (expand-file-name "/new/path")
                     whisper-dvr-directory))))

(ert-deftest whisper-dvr-test-set-directory-expands-path ()
  "Test that set-directory expands the path."
  (let ((whisper-dvr-directory "/original"))
    (cl-letf (((symbol-function 'message) #'ignore))
      (whisper-dvr-set-directory "~/test"))
    (should-not (string-prefix-p "~" whisper-dvr-directory))))

;;; ============================================================
;;; Unit Tests: SD card and internal memory shortcuts
;;; ============================================================

(ert-deftest whisper-dvr-test-sd-card-directory-default ()
  "Test that the SD card default names the Sony folder layout."
  (should (stringp whisper-dvr-sd-card-directory))
  (should (string-match-p "MEMORY CARD" whisper-dvr-sd-card-directory))
  (should (string-match-p "private/SONY/REC_FILE/FOLDER01"
                          whisper-dvr-sd-card-directory)))

(ert-deftest whisper-dvr-test-internal-memory-directory-default ()
  "Test that the internal memory default names the recorder folder."
  (should (stringp whisper-dvr-internal-memory-directory))
  (should (string-match-p "FOLDER01" whisper-dvr-internal-memory-directory)))

(ert-deftest whisper-dvr-test-sd-card-shortcut-sets-directory ()
  "Test that the SD card command copies the SD card path."
  (let ((whisper-dvr-directory "/original/path")
        (whisper-dvr-sd-card-directory "/Volumes/CARD/REC"))
    (cl-letf (((symbol-function 'message) #'ignore))
      (whisper-dvr-set-directory-to-sd-card))
    (should (string= (expand-file-name "/Volumes/CARD/REC")
                     whisper-dvr-directory))))

(ert-deftest whisper-dvr-test-internal-memory-shortcut-sets-directory ()
  "Test that the internal memory command copies the recorder path."
  (let ((whisper-dvr-directory "/original/path")
        (whisper-dvr-internal-memory-directory "/Volumes/IC/REC"))
    (cl-letf (((symbol-function 'message) #'ignore))
      (whisper-dvr-set-directory-to-internal-memory))
    (should (string= (expand-file-name "/Volumes/IC/REC")
                     whisper-dvr-directory))))

(ert-deftest whisper-dvr-test-sd-card-shortcut-expands-path ()
  "Test that the SD card command expands a path that starts with a tilde."
  (let ((whisper-dvr-directory "/original")
        (whisper-dvr-sd-card-directory "~/card/REC"))
    (cl-letf (((symbol-function 'message) #'ignore))
      (whisper-dvr-set-directory-to-sd-card))
    (should-not (string-prefix-p "~" whisper-dvr-directory))))

(ert-deftest whisper-dvr-test-sd-card-shortcut-without-prefix-does-not-save ()
  "Test that the plain command leaves the saved value untouched."
  (let ((whisper-dvr-directory "/original")
        (whisper-dvr-sd-card-directory "/Volumes/CARD/REC")
        (saved nil))
    (cl-letf (((symbol-function 'message) #'ignore)
              ((symbol-function 'customize-save-variable)
               (lambda (&rest _args) (setq saved t))))
      (whisper-dvr-set-directory-to-sd-card))
    (should-not saved)
    (should (string= (expand-file-name "/Volumes/CARD/REC")
                     whisper-dvr-directory))))

(ert-deftest whisper-dvr-test-sd-card-shortcut-with-prefix-saves ()
  "Test that a prefix argument routes the value through customize."
  (let ((whisper-dvr-directory "/original")
        (whisper-dvr-sd-card-directory "/Volumes/CARD/REC")
        (saved nil))
    (cl-letf (((symbol-function 'message) #'ignore)
              ((symbol-function 'customize-save-variable)
               (lambda (symbol value)
                 (setq saved (cons symbol value))
                 (set symbol value))))
      (whisper-dvr-set-directory-to-sd-card t))
    (should (eq (car saved) 'whisper-dvr-directory))
    (should (string= (cdr saved) (expand-file-name "/Volumes/CARD/REC")))))

(ert-deftest whisper-dvr-test-set-directory-to-reports-unmounted-volume ()
  "Test that an absent directory is reported as an unmounted volume."
  (let ((whisper-dvr-directory "/original")
        (reported ""))
    (cl-letf (((symbol-function 'message)
               (lambda (fmt &rest args)
                 (setq reported (apply #'format fmt args)))))
      (whisper-dvr--set-directory-to "/Volumes/absent/REC" "SD card"))
    (should (string-match-p "not mounted" reported))))

(ert-deftest whisper-dvr-test-set-directory-to-returns-expanded-path ()
  "Test that the helper returns the expanded path it stored."
  (let ((whisper-dvr-directory "/original"))
    (cl-letf (((symbol-function 'message) #'ignore))
      (should (string= (whisper-dvr--set-directory-to "~/card" "SD card")
                       (expand-file-name "~/card"))))))

;;; ============================================================
;;; Unit Tests: device detection and notification helpers
;;; ============================================================

(ert-deftest whisper-dvr-test-volume-name-from-volumes-path ()
  "Test that a /Volumes path yields the volume label."
  (should (string= (whisper-dvr--volume-name
                    "/Volumes/MEMORY CARD/private/SONY/REC_FILE/FOLDER01")
                   "MEMORY CARD")))

(ert-deftest whisper-dvr-test-volume-name-from-plain-path ()
  "Test that a path outside /Volumes yields its last component."
  (should (string= (whisper-dvr--volume-name "/media/blaine/IC_RECORDER")
                   "IC_RECORDER")))

(ert-deftest whisper-dvr-test-invalidate-cache-entry-removes-key ()
  "Test that invalidating an entry drops it from the mount cache."
  (let ((whisper-dvr--mount-cache (make-hash-table :test 'equal)))
    (puthash "/Volumes/CARD" '(:directory "/Volumes/CARD")
             whisper-dvr--mount-cache)
    (whisper-dvr--invalidate-cache-entry "/Volumes/CARD")
    (should-not (gethash "/Volumes/CARD" whisper-dvr--mount-cache))))

(ert-deftest whisper-dvr-test-invalidate-cache-entry-tolerates-nil ()
  "Test that invalidating a nil directory is harmless."
  (let ((whisper-dvr--mount-cache (make-hash-table :test 'equal)))
    (should-not (whisper-dvr--invalidate-cache-entry nil))))

(ert-deftest whisper-dvr-test-detect-connected-devices-skips-absent-paths ()
  "Test that unmounted candidates are left out of the device list."
  (let ((whisper-dvr--mount-cache (make-hash-table :test 'equal))
        (whisper-dvr-directory "/nonexistent/dvr")
        (whisper-dvr-sd-card-directory "/nonexistent/card")
        (whisper-dvr-internal-memory-directory "/nonexistent/internal")
        (whisper-dvr-volume-mount-points '("/nonexistent/volume")))
    (should (null (whisper-dvr--detect-connected-devices)))))

(ert-deftest whisper-dvr-test-detect-connected-devices-reports-mounted-path ()
  "Test that a real directory is reported and cached."
  (let ((temp-dir (make-temp-file "whisper-dvr-test" t)))
    (unwind-protect
        (let ((whisper-dvr--mount-cache (make-hash-table :test 'equal))
              (whisper-dvr-directory temp-dir)
              (whisper-dvr-sd-card-directory "/nonexistent/card")
              (whisper-dvr-internal-memory-directory "/nonexistent/internal")
              (whisper-dvr-volume-mount-points '("/nonexistent/volume")))
          (let ((devices (whisper-dvr--detect-connected-devices)))
            (should (= 1 (length devices)))
            (should (string= (plist-get (car devices) :directory)
                             (expand-file-name temp-dir)))
            (should (gethash (expand-file-name temp-dir)
                             whisper-dvr--mount-cache))))
      (delete-directory temp-dir t))))

(ert-deftest whisper-dvr-test-detect-connected-devices-deduplicates ()
  "Test that a path listed twice is reported once."
  (let ((temp-dir (make-temp-file "whisper-dvr-test" t)))
    (unwind-protect
        (let ((whisper-dvr--mount-cache (make-hash-table :test 'equal))
              (whisper-dvr-directory temp-dir)
              (whisper-dvr-sd-card-directory temp-dir)
              (whisper-dvr-internal-memory-directory temp-dir)
              (whisper-dvr-volume-mount-points (list temp-dir)))
          (should (= 1 (length (whisper-dvr--detect-connected-devices)))))
      (delete-directory temp-dir t))))

(ert-deftest whisper-dvr-test-notify-falls-back-to-message ()
  "Test that an unsupported platform reports through the echo area."
  (let ((reported ""))
    (cl-letf (((symbol-function 'whisper-dvr--detect-os) (lambda () 'windows))
              ((symbol-function 'message)
               (lambda (fmt &rest args)
                 (setq reported (apply #'format fmt args)))))
      (whisper-dvr--notify "Title" "Body"))
    (should (string= reported "Title: Body"))))

;;; ============================================================
;;; Unit Tests: whisper-dvr-transcribe-file
;;; ============================================================

(ert-deftest whisper-dvr-test-transcribe-file-rejects-unreadable-file ()
  "Test that an absent audio file raises a user error."
  (should-error (whisper-dvr-transcribe-file "/nonexistent/audio.mp3")
                :type 'user-error))

(ert-deftest whisper-dvr-test-transcribe-file-calls-whisper-run ()
  "Test that the file is handed to whisper-run and the hook is run."
  (let ((temp-file (make-temp-file "whisper-dvr-test" nil ".mp3"))
        (run-arg nil)
        (hook-args nil))
    (unwind-protect
        (let ((whisper-dvr-transcribe-complete-hook
               (list (lambda (&rest args) (setq hook-args args)))))
          (cl-letf (((symbol-function 'whisper-run)
                     (lambda (file) (setq run-arg file))))
            (whisper-dvr-transcribe-file temp-file))
          (should (string= run-arg (expand-file-name temp-file)))
          (should (string= (car hook-args) (expand-file-name temp-file)))
          (should (string-suffix-p ".txt" (cadr hook-args))))
      (delete-file temp-file))))

;;; ============================================================
;;; Unit Tests: whisper-dvr (main function)
;;; ============================================================

(ert-deftest whisper-dvr-test-rejects-read-only-buffer ()
  "Test that read-only buffers are rejected."
  (with-temp-buffer
    (setq buffer-read-only t)
    (should-error (whisper-dvr) :type 'user-error)))

(ert-deftest whisper-dvr-test-prompts-for-non-file-buffer ()
  "Test that non-file buffers prompt for confirmation."
  (with-temp-buffer
    (let ((prompted nil))
      (cl-letf (((symbol-function 'y-or-n-p)
                 (lambda (_)
                   (setq prompted t)
                   nil)))  ; User says no
        (should-error (whisper-dvr) :type 'user-error)
        (should prompted)))))

(ert-deftest whisper-dvr-test-errors-when-no-files ()
  "Test error when no audio files are found."
  (let ((temp-file (make-temp-file "whisper-dvr-test" nil ".org")))
    (unwind-protect
        (with-current-buffer (find-file-noselect temp-file)
          (let ((whisper-dvr-directory "/test/dir"))
            (cl-letf (((symbol-function 'file-directory-p) (lambda (_) t))
                      ((symbol-function 'directory-files) (lambda (&rest _) nil)))
              (should-error (whisper-dvr) :type 'user-error)))
          (kill-buffer))
      (delete-file temp-file))))

(ert-deftest whisper-dvr-test-calls-whisper-run-with-selection ()
  "Test that whisper-run is called with the selected file."
  (whisper-dvr-test--reset-state)
  (let ((temp-file (make-temp-file "whisper-dvr-test" nil ".org")))
    (unwind-protect
        (with-current-buffer (find-file-noselect temp-file)
          (let ((whisper-dvr-directory "/test/dir")
                (test-file "/test/dir/selected.mp3"))
            (cl-letf (((symbol-function 'file-directory-p) (lambda (_) t))
                      ((symbol-function 'directory-files)
                       (lambda (&rest _) (list test-file)))
                      ((symbol-function 'file-attributes)
                       (lambda (_)
                         (whisper-dvr-test--make-mock-attrs 1024 (current-time))))
                      ((symbol-function 'completing-read)
                       (lambda (_prompt collection &rest _)
                         (caar collection)))  ; Return first entry
                      ((symbol-function 'whisper-run)
                       (lambda (file)
                         (setq whisper-dvr-test--whisper-run-called t
                               whisper-dvr-test--whisper-run-arg file)))
                      ((symbol-function 'message) #'ignore))
              (whisper-dvr)
              (should whisper-dvr-test--whisper-run-called)
              (should (string= test-file whisper-dvr-test--whisper-run-arg))))
          (kill-buffer))
      (delete-file temp-file))))

(ert-deftest whisper-dvr-test-displays-file-count-in-prompt ()
  "Test that the prompt shows the number of available files."
  (let ((temp-file (make-temp-file "whisper-dvr-test" nil ".org")))
    (unwind-protect
        (with-current-buffer (find-file-noselect temp-file)
          (let ((whisper-dvr-directory "/test/dir")
                (captured-prompt nil))
            (cl-letf (((symbol-function 'file-directory-p) (lambda (_) t))
                      ((symbol-function 'directory-files)
                       (lambda (&rest _)
                         '("/test/dir/a.mp3" "/test/dir/b.mp3" "/test/dir/c.mp3")))
                      ((symbol-function 'file-attributes)
                       (lambda (_)
                         (whisper-dvr-test--make-mock-attrs 1024 (current-time))))
                      ((symbol-function 'completing-read)
                       (lambda (prompt collection &rest _)
                         (setq captured-prompt prompt)
                         (caar collection)))
                      ((symbol-function 'whisper-run) #'ignore)
                      ((symbol-function 'message) #'ignore))
              (whisper-dvr)
              (should (string-match-p "3 available" captured-prompt))))
          (kill-buffer))
      (delete-file temp-file))))

;;; ============================================================
;;; Unit Tests: whisper-dvr-clear-all-files
;;; ============================================================

(ert-deftest whisper-dvr-test-clear-all-files-no-files ()
  "Test that clear-all-files reports nothing to do when directory is empty."
  (let ((whisper-dvr-directory "/test/empty")
        (deleted-files '())
        (last-message nil))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () nil))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (f) (push f deleted-files) t))
              ((symbol-function 'yes-or-no-p)
               (lambda (&rest _)
                 (error "Should not prompt for an empty directory")))
              ((symbol-function 'message)
               (lambda (fmt &rest args)
                 (setq last-message (apply #'format fmt args)))))
      (whisper-dvr-clear-all-files)
      (should (null deleted-files))
      (should (string-match-p "No audio files found" last-message)))))

(ert-deftest whisper-dvr-test-clear-all-files-aborts-on-no ()
  "Test that no files are deleted when the user declines the prompt."
  (let ((whisper-dvr-directory "/test/dvr")
        (deleted-files '()))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3" "/test/dvr/b.mp3")))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (f) (push f deleted-files) t))
              ((symbol-function 'yes-or-no-p) (lambda (&rest _) nil))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files)
      (should (null deleted-files)))))

(ert-deftest whisper-dvr-test-clear-all-files-deletes-all ()
  "Test that every listed audio file is processed when confirmed."
  (let ((whisper-dvr-directory "/test/dvr")
        (deleted-files '())
        (mock-files '("/test/dvr/a.mp3" "/test/dvr/b.wav" "/test/dvr/c.m4a")))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () mock-files))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (f) (push f deleted-files) t))
              ((symbol-function 'yes-or-no-p) (lambda (&rest _) t))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files)
      (should (= 3 (length deleted-files)))
      (should (member "/test/dvr/a.mp3" deleted-files))
      (should (member "/test/dvr/b.wav" deleted-files))
      (should (member "/test/dvr/c.m4a" deleted-files)))))

(ert-deftest whisper-dvr-test-clear-all-files-no-confirm-skips-prompt ()
  "Test that the no-confirm argument skips the yes-or-no-p prompt."
  (let ((whisper-dvr-directory "/test/dvr")
        (deleted-files '())
        (prompted nil))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3" "/test/dvr/b.mp3")))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (f) (push f deleted-files) t))
              ((symbol-function 'yes-or-no-p)
               (lambda (&rest _) (setq prompted t) nil))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files t)
      (should-not prompted)
      (should (= 2 (length deleted-files))))))

(ert-deftest whisper-dvr-test-clear-all-files-prompt-shows-count ()
  "Test that the confirmation prompt mentions the file count and directory."
  (let ((whisper-dvr-directory "/test/dvr")
        (whisper-dvr-use-trash t)
        (captured-prompt nil))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3"
                            "/test/dvr/b.mp3"
                            "/test/dvr/c.mp3"
                            "/test/dvr/d.mp3")))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (_f) t))
              ((symbol-function 'yes-or-no-p)
               (lambda (prompt) (setq captured-prompt prompt) nil))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files)
      (should (string-match-p "4 file" captured-prompt))
      (should (string-match-p "/test/dvr" captured-prompt))
      (should (string-match-p "Move to trash" captured-prompt)))))

(ert-deftest whisper-dvr-test-clear-all-files-prompt-respects-use-trash ()
  "Test that the prompt wording reflects `whisper-dvr-use-trash'."
  (let ((whisper-dvr-directory "/test/dvr")
        (whisper-dvr-use-trash nil)
        (captured-prompt nil))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3")))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (_f) t))
              ((symbol-function 'yes-or-no-p)
               (lambda (prompt) (setq captured-prompt prompt) nil))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files)
      (should (string-match-p "Permanently delete" captured-prompt))
      (should-not (string-match-p "Move to trash" captured-prompt)))))

(ert-deftest whisper-dvr-test-clear-all-files-uses-trash-when-enabled ()
  "Test that move-file-to-trash is called when whisper-dvr-use-trash is t."
  (let ((whisper-dvr-directory "/test/dvr")
        (whisper-dvr-use-trash t)
        (trash-calls 0)
        (delete-calls 0))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3" "/test/dvr/b.mp3")))
              ((symbol-function 'move-file-to-trash)
               (lambda (_f) (setq trash-calls (1+ trash-calls))))
              ((symbol-function 'delete-file)
               (lambda (&rest _) (setq delete-calls (1+ delete-calls))))
              ((symbol-function 'yes-or-no-p) (lambda (&rest _) t))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files)
      (should (= 2 trash-calls))
      (should (= 0 delete-calls)))))

(ert-deftest whisper-dvr-test-clear-all-files-uses-delete-when-trash-disabled ()
  "Test that delete-file is called when whisper-dvr-use-trash is nil."
  (let ((whisper-dvr-directory "/test/dvr")
        (whisper-dvr-use-trash nil)
        (trash-calls 0)
        (delete-calls 0))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3" "/test/dvr/b.mp3")))
              ((symbol-function 'move-file-to-trash)
               (lambda (_f) (setq trash-calls (1+ trash-calls))))
              ((symbol-function 'delete-file)
               (lambda (&rest _) (setq delete-calls (1+ delete-calls))))
              ((symbol-function 'yes-or-no-p) (lambda (&rest _) t))
              ((symbol-function 'message) #'ignore))
      (whisper-dvr-clear-all-files)
      (should (= 0 trash-calls))
      (should (= 2 delete-calls)))))

(ert-deftest whisper-dvr-test-clear-all-files-counts-only-successes ()
  "Test that the summary message reports only successful removals."
  (let ((whisper-dvr-directory "/test/dvr")
        (call-count 0)
        (last-message nil))
    (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
               (lambda () '("/test/dvr/a.mp3"
                            "/test/dvr/b.mp3"
                            "/test/dvr/c.mp3")))
              ((symbol-function 'whisper-dvr--delete-file-safely)
               (lambda (_f)
                 (setq call-count (1+ call-count))
                 ;; Second call simulates a failure.
                 (not (= call-count 2))))
              ((symbol-function 'yes-or-no-p) (lambda (&rest _) t))
              ((symbol-function 'message)
               (lambda (fmt &rest args)
                 (setq last-message (apply #'format fmt args)))))
      (whisper-dvr-clear-all-files t)
      (should (= 3 call-count))
      (should (string-match-p "2 of 3 file" last-message)))))

;;; ============================================================
;;; Integration Tests
;;; ============================================================

(ert-deftest whisper-dvr-test-integration-full-workflow ()
  "Integration test for complete workflow from selection to transcription."
  (whisper-dvr-test--reset-state)
  (let ((temp-file (make-temp-file "whisper-dvr-test" nil ".org")))
    (unwind-protect
        (with-current-buffer (find-file-noselect temp-file)
          (let* ((whisper-dvr-directory "/test/dvr")
                 (whisper-dvr-file-extensions '("mp3"))
                 (mock-files '("/test/dvr/meeting-2024-01-15.mp3"
                               "/test/dvr/notes-2024-01-16.mp3"))
                 (selected-file (cadr mock-files)))  ; Select second file
            (cl-letf (((symbol-function 'file-directory-p) (lambda (_) t))
                      ((symbol-function 'directory-files)
                       (lambda (_dir _full _pattern) mock-files))
                      ((symbol-function 'file-attributes)
                       (lambda (file)
                         (cond
                          ((string-match-p "2024-01-15" file)
                           (whisper-dvr-test--make-mock-attrs
                            2097152 (encode-time 0 0 10 15 1 2024)))
                          ((string-match-p "2024-01-16" file)
                           (whisper-dvr-test--make-mock-attrs
                            3145728 (encode-time 0 30 14 16 1 2024))))))
                      ((symbol-function 'completing-read)
                       (lambda (_prompt collection &rest _)
                         ;; Find and return the entry for the second file
                         (car (cl-find-if
                               (lambda (entry)
                                 (string= (cdr entry) selected-file))
                               collection))))
                      ((symbol-function 'whisper-run)
                       (lambda (file)
                         (setq whisper-dvr-test--whisper-run-called t
                               whisper-dvr-test--whisper-run-arg file)))
                      ((symbol-function 'message) #'ignore))
              (whisper-dvr)
              (should whisper-dvr-test--whisper-run-called)
              (should (string= selected-file whisper-dvr-test--whisper-run-arg))))
          (kill-buffer))
      (delete-file temp-file))))

(ert-deftest whisper-dvr-test-integration-multiple-extensions ()
  "Integration test verifying multiple file extensions are handled."
  (with-temp-buffer
    (let* ((whisper-dvr-directory "/test/dvr")
           (whisper-dvr-file-extensions '("mp3" "wav" "m4a"))
           (collected-pattern nil))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) t))
                ((symbol-function 'file-directory-p) (lambda (_) t))
                ((symbol-function 'directory-files)
                 (lambda (_dir _full pattern)
                   (setq collected-pattern pattern)
                   nil)))
        (ignore-errors (whisper-dvr))
        ;; Verify the pattern matches all expected extensions
        (should (string-match-p collected-pattern "test.mp3"))
        (should (string-match-p collected-pattern "test.wav"))
        (should (string-match-p collected-pattern "test.m4a"))
        ;; Verify it does not match other extensions
        (should-not (string-match-p collected-pattern "test.pdf"))
        (should-not (string-match-p collected-pattern "test.txt"))))))

(ert-deftest whisper-dvr-test-integration-directory-change-persists ()
  "Integration test verifying directory changes affect subsequent calls."
  (let ((original-dir whisper-dvr-directory))
    (unwind-protect
        (progn
          (cl-letf (((symbol-function 'message) #'ignore))
            (whisper-dvr-set-directory "/new/dvr/path"))
          (let ((dir-checked nil))
            (cl-letf (((symbol-function 'file-directory-p)
                       (lambda (dir)
                         (setq dir-checked dir)
                         nil)))
              (ignore-errors (whisper-dvr--list-audio-files))
              (should (string= (expand-file-name "/new/dvr/path")
                               dir-checked)))))
      ;; Restore original directory
      (setq whisper-dvr-directory original-dir))))

;;; ============================================================
;;; Edge Case Tests
;;; ============================================================

(ert-deftest whisper-dvr-test-edge-case-special-characters-in-filename ()
  "Test handling of filenames with special characters."
  (cl-letf (((symbol-function 'file-attributes)
             (lambda (_)
               (whisper-dvr-test--make-mock-attrs 1024 (current-time)))))
    (let ((result (whisper-dvr--format-file-entry
                   "/path/to/meeting (2024-01-15) [draft].mp3")))
      (should (string-match-p "meeting (2024-01-15) \\[draft\\]\\.mp3" result)))))

(ert-deftest whisper-dvr-test-edge-case-very-large-file ()
  "Test formatting of very large files."
  (cl-letf (((symbol-function 'file-attributes)
             (lambda (_)
               (whisper-dvr-test--make-mock-attrs
                10737418240  ; 10 GB
                (current-time)))))
    (let ((result (whisper-dvr--format-file-entry "/path/to/huge.mp3")))
      ;; Should show size in gigabytes
      (should (string-match-p "G" result)))))

(ert-deftest whisper-dvr-test-edge-case-zero-size-file ()
  "Test formatting of zero-size files."
  (cl-letf (((symbol-function 'file-attributes)
             (lambda (_)
               (whisper-dvr-test--make-mock-attrs 0 (current-time)))))
    (let ((result (whisper-dvr--format-file-entry "/path/to/empty.mp3")))
      (should (stringp result))
      (should (string-match-p "empty\\.mp3" result)))))

;;; ============================================================
;;; Unit Tests: LLM post-processing
;;; ============================================================

;; whisper.el internals that the hook integration reads.  The Makefile
;; replaces whisper.el with a stub, so the tests define them here.
(defvar whisper--ffmpeg-input-file nil)
(defvar whisper--marker (make-marker))
(defvar whisper-insert-text-at-point t)

(defmacro whisper-dvr-test--with-llm-defaults (&rest body)
  "Run BODY with LLM settings bound to predictable test values."
  (declare (indent 0) (debug t))
  `(let ((whisper-dvr-llm-postprocess nil)
         (whisper-dvr-llm-backend 'claude-code)
         (whisper-dvr-llm-model nil)
         (whisper-dvr-llm-api-url nil)
         (whisper-dvr-llm-api-key nil)
         (whisper-dvr-llm-skill-name "transcript-parser")
         (whisper-dvr-llm-skill-file "/nonexistent/SKILL.md")
         (whisper-dvr-llm-region-skill-name "latex-parse-only")
         (whisper-dvr-llm-region-skill-file "/nonexistent/SKILL.md")
         (whisper-dvr-llm-region-verify t)
         ;; The tests written before version 0.10.0 expect the rewriting
         ;; skill in the DVR workflow.
         (whisper-dvr-llm-keep-prose nil)
         (whisper-dvr-llm-claude-program "claude")
         (whisper-dvr-llm-claude-args '("--output-format" "text"))
         (whisper-dvr-llm-claude-embed-skill nil)
         (whisper-dvr-llm-claude-unset-env '("ANTHROPIC_API_KEY"))
         (whisper-dvr-llm-claude-set-env '("CLAUDE_CODE_DISABLE_AUTO_MEMORY=1"))
         (whisper-dvr-llm-insert-method 'replace)
         (whisper-dvr-llm-timeout 30)
         (whisper-dvr-llm-temperature nil)
         (whisper-dvr-llm-after-process-hook nil)
         (whisper-dvr--llm-jobs nil)
         (whisper-dvr--llm-armed-file nil)
         (whisper-dvr--llm-captured nil)
         ;; The progress bar is off here, so these tests start no
         ;; display timer and write no timing file.  The progress
         ;; tests turn it on again.
         (whisper-dvr-llm-progress nil)
         (whisper-dvr-llm-progress-history-file nil)
         (whisper-dvr--llm-progress-history nil)
         (whisper-dvr--llm-progress-items nil)
         (whisper-dvr--llm-progress-timer nil)
         (global-mode-string nil)
         (inhibit-message t))
     (unwind-protect (progn ,@body)
       (when whisper-dvr--llm-progress-timer
         (cancel-timer whisper-dvr--llm-progress-timer))
       (whisper-dvr--llm-progress-window-hide)
       (whisper-dvr--llm-disarm))))

(defun whisper-dvr-test--sync-function-backend (transform)
  "Return a `function' backend that applies TRANSFORM synchronously."
  (lambda (_instructions text callback _errback)
    (funcall callback (funcall transform text))))

(defun whisper-dvr-test--wait-for-jobs (&optional seconds)
  "Wait up to SECONDS for every LLM job to finish."
  (let ((deadline (+ (float-time) (or seconds 10))))
    (while (and whisper-dvr--llm-jobs (< (float-time) deadline))
      (accept-process-output nil 0.05))))

(ert-deftest whisper-dvr-test-llm-defaults ()
  "Test that LLM post-processing is opt-in with sensible defaults."
  (should (memq (default-value 'whisper-dvr-llm-postprocess) '(nil t)))
  (should (eq (eval (car (get 'whisper-dvr-llm-postprocess 'standard-value))) nil))
  (should (eq (eval (car (get 'whisper-dvr-llm-backend 'standard-value))) 'claude-code))
  (should (eq (eval (car (get 'whisper-dvr-llm-insert-method 'standard-value))) 'replace))
  (should (equal (eval (car (get 'whisper-dvr-llm-skill-name 'standard-value)))
                 "transcript-parser")))

(ert-deftest whisper-dvr-test-llm-model-falls-back-to-backend-default ()
  "Test model resolution for each backend."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'anthropic))
      (should (equal (whisper-dvr--llm-model) "claude-sonnet-5-5"))
      (let ((whisper-dvr-llm-model "claude-opus-5-5"))
        (should (equal (whisper-dvr--llm-model) "claude-opus-5-5"))))
    (let ((whisper-dvr-llm-backend 'claude-code))
      (should-not (whisper-dvr--llm-model)))))

(ert-deftest whisper-dvr-test-llm-api-url-defaults ()
  "Test default endpoints for the HTTP backends."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'anthropic))
      (should (string-match-p "api\\.anthropic\\.com/v1/messages"
                              (whisper-dvr--llm-api-url))))
    (let ((whisper-dvr-llm-backend 'openai-compatible))
      (should (string-match-p "localhost:11434/v1/chat/completions"
                              (whisper-dvr--llm-api-url))))
    (let ((whisper-dvr-llm-api-url "http://localhost:8080/v1/chat/completions"))
      (should (string-match-p "8080" (whisper-dvr--llm-api-url))))))

(ert-deftest whisper-dvr-test-llm-api-key-sources ()
  "Test that the API key comes from a string, a function, or the environment."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'anthropic))
      (let ((whisper-dvr-llm-api-key "sk-string"))
        (should (equal (whisper-dvr--llm-api-key) "sk-string")))
      (let ((whisper-dvr-llm-api-key (lambda () "sk-func")))
        (should (equal (whisper-dvr--llm-api-key) "sk-func")))
      (let ((process-environment (cons "ANTHROPIC_API_KEY=sk-env"
                                       process-environment)))
        (should (equal (whisper-dvr--llm-api-key) "sk-env"))))))

(ert-deftest whisper-dvr-test-llm-strip-front-matter ()
  "Test removal of YAML front matter from a skill file."
  (should (equal (whisper-dvr--llm-strip-front-matter
                  "---\nname: x\ndescription: y\n---\n# Body\n")
                 "# Body\n"))
  (should (equal (whisper-dvr--llm-strip-front-matter "# No front matter\n")
                 "# No front matter\n")))

(ert-deftest whisper-dvr-test-llm-instructions-prefer-skill-file ()
  "Test that the skill file body becomes the instructions."
  (let ((file (make-temp-file "skill" nil ".md"
                              "---\nname: transcript-parser\n---\nSKILL BODY TEXT\n")))
    (unwind-protect
        (whisper-dvr-test--with-llm-defaults
          (let ((whisper-dvr-llm-skill-file file))
            (let ((text (whisper-dvr--llm-instructions)))
              (should (string-prefix-p "SKILL BODY TEXT" text))
              (should-not (string-match-p "name: transcript-parser" text))
              (should (string-match-p "no code fences" text)))))
      (delete-file file))))

(ert-deftest whisper-dvr-test-llm-instructions-fallback ()
  "Test the built-in instructions when the skill file is missing."
  (whisper-dvr-test--with-llm-defaults
    (let ((text (whisper-dvr--llm-instructions)))
      (should (string-match-p "subsubsection" text))
      (should (string-match-p "TODO Items" text)))))

(ert-deftest whisper-dvr-test-llm-clean-response-strips-fences ()
  "Test that a code fence around the whole response is removed."
  (should (equal (whisper-dvr--llm-clean-response
                  "```latex\n\\subsubsection{A}\nText.\n```\n")
                 "\\subsubsection{A}\nText."))
  (should (equal (whisper-dvr--llm-clean-response "  plain text \n")
                 "plain text")))

(ert-deftest whisper-dvr-test-llm-split-http-status ()
  "Test splitting the curl status line from the body."
  (should (equal (whisper-dvr--llm-split-http-status "{\"a\":1}\n200")
                 '(200 . "{\"a\":1}")))
  (should (equal (car (whisper-dvr--llm-split-http-status "no status")) 0)))

(ert-deftest whisper-dvr-test-llm-parse-anthropic ()
  "Test parsing a successful and a failed Anthropic response."
  (should (equal (whisper-dvr--llm-parse-anthropic
                  (concat "{\"type\":\"message\",\"content\":["
                          "{\"type\":\"text\",\"text\":\"Hello \"},"
                          "{\"type\":\"text\",\"text\":\"world\"}]}\n200"))
                 "Hello world"))
  (let ((err (should-error
              (whisper-dvr--llm-parse-anthropic
               (concat "{\"type\":\"error\",\"error\":{\"type\":\"authentication_error\","
                       "\"message\":\"invalid x-api-key\"}}\n401")))))
    (should (string-match-p "invalid x-api-key" (error-message-string err)))))

(ert-deftest whisper-dvr-test-llm-parse-openai ()
  "Test parsing a successful and a failed chat completions response."
  (should (equal (whisper-dvr--llm-parse-openai
                  (concat "{\"choices\":[{\"message\":{\"role\":\"assistant\","
                          "\"content\":\"Parsed\"}}]}\n200"))
                 "Parsed"))
  (let ((err (should-error
              (whisper-dvr--llm-parse-openai
               "{\"error\":{\"message\":\"model not found\"}}\n404"))))
    (should (string-match-p "model not found" (error-message-string err)))))

(ert-deftest whisper-dvr-test-llm-spec-claude-code ()
  "Test the command line for the Claude Code harness."
  (whisper-dvr-test--with-llm-defaults
    (let* ((whisper-dvr-llm-model "sonnet")
           (spec (whisper-dvr--llm-request-spec "raw words"))
           (cmd (plist-get spec :command)))
      (should (equal (car cmd) "claude"))
      (should (member "-p" cmd))
      (should (string-match-p "transcript-parser" (nth 2 cmd)))
      (should (equal (cadr (member "--model" cmd)) "sonnet"))
      (should (member "--output-format" cmd))
      (should-not (member "--append-system-prompt" cmd))
      (should (equal (plist-get spec :stdin) "raw words")))))

(ert-deftest whisper-dvr-test-llm-spec-claude-code-embed-skill ()
  "Test that the skill text can be embedded for the harness."
  (whisper-dvr-test--with-llm-defaults
    (let* ((whisper-dvr-llm-claude-embed-skill t)
           (cmd (plist-get (whisper-dvr--llm-request-spec "x") :command)))
      (should (member "--append-system-prompt" cmd))
      (should-not (member "--model" cmd)))))

(ert-deftest whisper-dvr-test-llm-spec-command-substitutes-model ()
  "Test the generic command backend for local models."
  (whisper-dvr-test--with-llm-defaults
    (let* ((whisper-dvr-llm-backend 'command)
           (whisper-dvr-llm-model "qwen2.5:14b")
           (whisper-dvr-llm-command '("ollama" "run" "%m"))
           (spec (whisper-dvr--llm-request-spec "raw words")))
      (should (equal (plist-get spec :command) '("ollama" "run" "qwen2.5:14b")))
      (should (string-match-p "subsubsection" (plist-get spec :stdin)))
      (should (string-match-p "<transcript>\nraw words\n</transcript>"
                              (plist-get spec :stdin))))))

(ert-deftest whisper-dvr-test-llm-spec-anthropic-keeps-key-off-command-line ()
  "Test that the Anthropic request hides the key in a private file."
  (whisper-dvr-test--with-llm-defaults
    (let* ((whisper-dvr-llm-backend 'anthropic)
           (whisper-dvr-llm-api-key "sk-secret")
           (spec (whisper-dvr--llm-request-spec "raw words"))
           (cmd (plist-get spec :command))
           (files (plist-get spec :temp-files)))
      (unwind-protect
          (progn
            (should (equal (car cmd) "curl"))
            (should-not (cl-some (lambda (a) (string-match-p "sk-secret" a)) cmd))
            (should (eq (plist-get spec :parser) #'whisper-dvr--llm-parse-anthropic))
            (let ((headers (with-temp-buffer
                             (insert-file-contents (nth 0 files)) (buffer-string)))
                  (body (whisper-dvr--llm-json-read
                         (with-temp-buffer
                           (insert-file-contents (nth 1 files)) (buffer-string)))))
              (should (string-match-p "x-api-key: sk-secret" headers))
              (should (string-match-p "anthropic-version" headers))
              (should (= (file-modes (nth 0 files)) #o600))
              (should (equal (alist-get 'model body) "claude-sonnet-5-5"))
              (should (stringp (alist-get 'system body)))
              (should-not (assq 'temperature body))
              (should (string-match-p "raw words"
                                      (alist-get 'content
                                                 (aref (alist-get 'messages body) 0))))))
        (mapc #'delete-file files)))))

(ert-deftest whisper-dvr-test-llm-spec-anthropic-requires-key ()
  "Test the error when no Anthropic key is available."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'anthropic)
          (process-environment (cons "ANTHROPIC_API_KEY" process-environment)))
      (cl-letf (((symbol-function 'auth-source-pick-first-password) #'ignore))
        (should-error (whisper-dvr--llm-request-spec "x") :type 'user-error)))))

(ert-deftest whisper-dvr-test-llm-spec-openai-compatible-local ()
  "Test a local OpenAI-compatible request without an API key."
  (whisper-dvr-test--with-llm-defaults
    (let* ((whisper-dvr-llm-backend 'openai-compatible)
           (whisper-dvr-llm-model "llama3.1:8b")
           (whisper-dvr-llm-temperature 0.2)
           (process-environment (cons "OPENAI_API_KEY" process-environment)))
      (cl-letf (((symbol-function 'auth-source-pick-first-password) #'ignore))
        (let* ((spec (whisper-dvr--llm-request-spec "raw words"))
               (files (plist-get spec :temp-files)))
          (unwind-protect
              (let ((headers (with-temp-buffer
                               (insert-file-contents (nth 0 files)) (buffer-string)))
                    (body (whisper-dvr--llm-json-read
                           (with-temp-buffer
                             (insert-file-contents (nth 1 files)) (buffer-string)))))
                (should-not (string-match-p "Authorization" headers))
                (should (equal (alist-get 'model body) "llama3.1:8b"))
                (should (= (alist-get 'temperature body) 0.2))
                (should (equal (alist-get 'role (aref (alist-get 'messages body) 0))
                               "system"))
                (should (string-match-p "localhost:11434"
                                        (car (last (plist-get spec :command))))))
            (mapc #'delete-file files)))))))

(ert-deftest whisper-dvr-test-llm-backend-problem-missing-program ()
  "Test that a missing executable is reported before transcription."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-claude-program "no-such-claude-program-xyz"))
      (should (string-match-p "Cannot find" (whisper-dvr--llm-backend-problem))))
    (let ((whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function nil))
      (should (whisper-dvr--llm-backend-problem)))
    (let ((whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function #'ignore))
      (should-not (whisper-dvr--llm-backend-problem)))))

(ert-deftest whisper-dvr-test-llm-arm-skips-when-backend-unavailable ()
  "Test that arming warns and leaves the hooks alone on a broken backend."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-claude-program "no-such-claude-program-xyz"))
      (cl-letf (((symbol-function 'display-warning) #'ignore))
        (should-not (whisper-dvr--llm-arm "/tmp/a.mp3"))
        (should-not (memq #'whisper-dvr--llm-after-insert
                          (default-value 'whisper-after-insert-hook)))))))

(ert-deftest whisper-dvr-test-llm-deliver-replace ()
  "Test that the processed text replaces the raw transcript."
  (whisper-dvr-test--with-llm-defaults
    (with-temp-buffer
      (insert "Before. raw text After.")
      (let ((beg (copy-marker 9 t)) (end (copy-marker 17)))
        (whisper-dvr--llm-deliver (current-buffer) beg end "raw text" "PARSED")
        (should (equal (buffer-string) "Before. PARSED After."))
        (should-not (marker-buffer beg))))))

(ert-deftest whisper-dvr-test-llm-deliver-falls-back-to-append-after-edit ()
  "Test that an edited raw transcript is never overwritten."
  (whisper-dvr-test--with-llm-defaults
    (with-temp-buffer
      (insert "raw text")
      (let ((beg (copy-marker 1 t)) (end (copy-marker 9)))
        (goto-char 5) (insert "EDIT ")
        (whisper-dvr--llm-deliver (current-buffer) beg end "raw text" "PARSED")
        (should (equal (buffer-string) "raw EDIT text\n\nPARSED"))))))

(ert-deftest whisper-dvr-test-llm-deliver-append ()
  "Test the append insert method."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-insert-method 'append))
      (with-temp-buffer
        (insert "raw text")
        (whisper-dvr--llm-deliver (current-buffer) (copy-marker 1 t)
                                  (copy-marker 9) "raw text" "PARSED")
        (should (equal (buffer-string) "raw text\n\nPARSED"))))))

(ert-deftest whisper-dvr-test-llm-deliver-buffer ()
  "Test the separate buffer insert method."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-insert-method 'buffer)
          (whisper-dvr-llm-output-buffer-name " *whisper-dvr-llm-test*"))
      (cl-letf (((symbol-function 'display-buffer) #'ignore))
        (unwind-protect
            (with-temp-buffer
              (insert "raw text")
              (whisper-dvr--llm-deliver (current-buffer) (copy-marker 1 t)
                                        (copy-marker 9) "raw text" "PARSED")
              (should (equal (buffer-string) "raw text"))
              (should (string-match-p "PARSED"
                                      (with-current-buffer
                                          whisper-dvr-llm-output-buffer-name
                                        (buffer-string)))))
          (kill-buffer whisper-dvr-llm-output-buffer-name))))))

(ert-deftest whisper-dvr-test-llm-after-process-hook-receives-bounds ()
  "Test that the hook sees the bounds of the inserted result."
  (whisper-dvr-test--with-llm-defaults
    (let* ((seen nil)
           (whisper-dvr-llm-after-process-hook
            (list (lambda (b e) (setq seen (buffer-substring b e))))))
      (with-temp-buffer
        (insert "raw text")
        (whisper-dvr--llm-deliver (current-buffer) (copy-marker 1 t)
                                  (copy-marker 9) "raw text" "PARSED")
        (should (equal seen "PARSED"))))))

(ert-deftest whisper-dvr-test-llm-process-region-command-backend ()
  "Test an end-to-end asynchronous run through a real subprocess."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command
           '("sh" "-c" "sed -n '/<transcript>/,/<\\/transcript>/p' | sed '1d;$d' | tr a-z A-Z"))
          ;; Upper-casing changes the prose, so the word check is off here.
          (whisper-dvr-llm-region-verify nil))
      (with-temp-buffer
        (insert "Intro.\nhello world\nOutro.")
        (whisper-dvr-llm-process-region 8 19)
        (whisper-dvr-test--wait-for-jobs)
        (should (equal (buffer-string) "Intro.\nHELLO WORLD\nOutro."))))))

(ert-deftest whisper-dvr-test-llm-claude-code-unsets-api-key ()
  "Test that the harness runs without ANTHROPIC_API_KEY so the Max plan login is used."
  (skip-unless (executable-find "sh"))
  (let ((script (make-temp-file "fake-claude" nil ".sh"
                                (concat "#!/bin/sh\n"
                                        "cat >/dev/null\n"
                                        "echo \"key=${ANTHROPIC_API_KEY:-unset}\"\n"))))
    (unwind-protect
        (progn
          (set-file-modes script #o755)
          (whisper-dvr-test--with-llm-defaults
            (let ((whisper-dvr-llm-claude-program script)
                  (process-environment (cons "ANTHROPIC_API_KEY=sk-should-not-leak"
                                             process-environment))
                  (result nil))
              (should (equal (plist-get (whisper-dvr--llm-request-spec "x") :unset-env)
                             '("ANTHROPIC_API_KEY")))
              (whisper-dvr-llm-process-text "raw" (lambda (r) (setq result r)))
              (whisper-dvr-test--wait-for-jobs)
              (should (equal result "key=unset"))
              ;; With the option cleared, the key reaches the harness.
              (let ((whisper-dvr-llm-claude-unset-env nil))
                (whisper-dvr-llm-process-text "raw" (lambda (r) (setq result r)))
                (whisper-dvr-test--wait-for-jobs)
                (should (equal result "key=sk-should-not-leak"))))))
      (delete-file script))))

(ert-deftest whisper-dvr-test-llm-claude-code-default-args-isolate-job ()
  "Test that the default arguments keep earlier transcripts out of a job."
  (let ((args (default-value 'whisper-dvr-llm-claude-args)))
    (should (equal (cadr (member "--tools" args)) "Skill"))
    (should (equal (cadr (member "--allowedTools" args)) "Skill"))
    (should (equal (cadr (member "--output-format" args)) "text"))
    (should (member "--no-session-persistence" args))
    ;; No MCP server is loaded, so a bad tool schema cannot fail the job.
    (should (member "--strict-mcp-config" args))
    (should-not (member "--mcp-config" args)))
  (should (equal (default-value 'whisper-dvr-llm-claude-set-env)
                 '("CLAUDE_CODE_DISABLE_AUTO_MEMORY=1"))))

(ert-deftest whisper-dvr-test-llm-claude-code-command-carries-default-args ()
  "Test that the default arguments reach the harness command line."
  (whisper-dvr-test--with-llm-defaults
    ;; The macro above rebinds the option, so read its standard value.
    (let* ((whisper-dvr-llm-claude-args
            (eval (car (get 'whisper-dvr-llm-claude-args 'standard-value)) t))
           (command (plist-get (whisper-dvr--llm-request-spec "x") :command)))
      (should (equal (car command) "claude"))
      (should (equal (cadr command) "-p"))
      (should (equal (last command 6)
                     '("--tools" "Skill" "--allowedTools" "Skill"
                       "--no-session-persistence" "--strict-mcp-config"))))))

(ert-deftest whisper-dvr-test-llm-claude-code-spec-carries-set-env ()
  "Test that only the harness spec carries the environment settings."
  (whisper-dvr-test--with-llm-defaults
    (should (equal (plist-get (whisper-dvr--llm-request-spec "x") :set-env)
                   '("CLAUDE_CODE_DISABLE_AUTO_MEMORY=1")))
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command '("sh" "-c" "cat")))
      (should-not (plist-get (whisper-dvr--llm-request-spec "x") :set-env)))))

(ert-deftest whisper-dvr-test-llm-claude-code-disables-auto-memory ()
  "Test that the harness runs with Claude Code auto memory turned off."
  (skip-unless (executable-find "sh"))
  (let ((script (make-temp-file "fake-claude" nil ".sh"
                                (concat "#!/bin/sh\n"
                                        "cat >/dev/null\n"
                                        "echo \"memory=${CLAUDE_CODE_DISABLE_AUTO_MEMORY:-unset}\"\n"))))
    (unwind-protect
        (progn
          (set-file-modes script #o755)
          (whisper-dvr-test--with-llm-defaults
            (let ((whisper-dvr-llm-claude-program script)
                  ;; A bare name removes any value inherited from the
                  ;; session that runs the tests.
                  (process-environment (cons "CLAUDE_CODE_DISABLE_AUTO_MEMORY"
                                             process-environment))
                  (result nil))
              (whisper-dvr-llm-process-text "raw" (lambda (r) (setq result r)))
              (whisper-dvr-test--wait-for-jobs)
              (should (equal result "memory=1"))
              ;; The environment of Emacs itself is left alone.
              (should-not (getenv "CLAUDE_CODE_DISABLE_AUTO_MEMORY"))
              ;; With the option cleared, auto memory stays available.
              (let ((whisper-dvr-llm-claude-set-env nil))
                (whisper-dvr-llm-process-text "raw" (lambda (r) (setq result r)))
                (whisper-dvr-test--wait-for-jobs)
                (should (equal result "memory=unset"))))))
      (delete-file script))))

(ert-deftest whisper-dvr-test-llm-claude-code-fake-harness ()
  "Test the harness backend against a stand-in claude script."
  (skip-unless (executable-find "sh"))
  (let ((script (make-temp-file "fake-claude" nil ".sh"
                                (concat "#!/bin/sh\n"
                                        "cat >/dev/null\n"
                                        "printf '```latex\\n\\\\subsubsection{Topic}\\n%s\\n```\\n' \"$2\" | head -c 2000\n"))))
    (unwind-protect
        (progn
          (set-file-modes script #o755)
          (whisper-dvr-test--with-llm-defaults
            (let ((whisper-dvr-llm-claude-program script)
                  ;; The stand-in echoes its prompt, which is not prose.
                  (whisper-dvr-llm-region-verify nil))
              (with-temp-buffer
                (insert "raw transcript")
                (whisper-dvr-llm-process-region (point-min) (point-max))
                (whisper-dvr-test--wait-for-jobs)
                (should (string-prefix-p "\\subsubsection{Topic}" (buffer-string)))
                (should (string-match-p "latex-parse-only skill" (buffer-string)))
                (should-not (string-match-p "```" (buffer-string)))))))
      (delete-file script))))

(ert-deftest whisper-dvr-test-llm-failure-keeps-raw-text ()
  "Test that a failing backend leaves the raw transcript untouched."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command '("sh" "-c" "cat >/dev/null; echo boom >&2; exit 3"))
          (errors nil))
      (with-temp-buffer
        (insert "raw text")
        (whisper-dvr-llm-process-text "raw text" #'ignore
                                      (lambda (msg) (push msg errors)))
        (whisper-dvr-test--wait-for-jobs)
        (should (equal (buffer-string) "raw text"))
        (should (string-match-p "code 3: boom" (car errors)))
        (should (string-match-p "exit code: 3"
                                (with-current-buffer "*whisper-dvr-llm-log*"
                                  (buffer-string))))))))

(ert-deftest whisper-dvr-test-llm-failure-reports-stdout-when-stderr-empty ()
  "Test that an error printed on stdout, as Claude Code does, is reported."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command
           '("sh" "-c" "cat >/dev/null; echo 'Invalid API key. Please run /login'; exit 1"))
          (errors nil))
      (whisper-dvr-llm-process-text "raw" #'ignore (lambda (m) (push m errors)))
      (whisper-dvr-test--wait-for-jobs)
      (should (string-match-p "code 1: Invalid API key" (car errors))))))

(ert-deftest whisper-dvr-test-llm-failure-detail-truncates ()
  "Test the choice and truncation of the failure detail."
  (should (equal (whisper-dvr--llm-failure-detail "err" "out") "err"))
  (should (equal (whisper-dvr--llm-failure-detail "" " out ") "out"))
  (should (string-match-p "show-log" (whisper-dvr--llm-failure-detail "" "")))
  (should (= (length (whisper-dvr--llm-failure-detail (make-string 500 ?x) ""))
             303)))

(ert-deftest whisper-dvr-test-llm-timeout ()
  "Test that a stalled backend is abandoned after the timeout."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command '("sh" "-c" "sleep 10"))
          (whisper-dvr-llm-timeout 1)
          (errors nil))
      (whisper-dvr-llm-process-text "raw" #'ignore (lambda (m) (push m errors)))
      (whisper-dvr-test--wait-for-jobs 5)
      (should (string-match-p "timed out" (car errors)))
      (should-not whisper-dvr--llm-jobs))))

(ert-deftest whisper-dvr-test-llm-cancel ()
  "Test that cancel stops running jobs and reports them."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command '("sh" "-c" "sleep 10"))
          (errors nil))
      (whisper-dvr-llm-process-text "raw" #'ignore (lambda (m) (push m errors)))
      (should (= (length whisper-dvr--llm-jobs) 1))
      (whisper-dvr-llm-cancel)
      (should-not whisper-dvr--llm-jobs)
      (should (equal errors '("cancelled"))))))

(ert-deftest whisper-dvr-test-llm-whisper-hook-flow ()
  "Test capture and replacement through the whisper.el hooks."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function
           (whisper-dvr-test--sync-function-backend
            (lambda (text) (concat "\\subsubsection{Notes}\n" (upcase text))))))
      (with-temp-buffer
        (insert "Header line.\n")
        (should (whisper-dvr--llm-arm "/tmp/rec.mp3"))
        (should (memq #'whisper-dvr--llm-capture-transcript
                      (default-value 'whisper-after-transcription-hook)))
        (setq-default whisper--ffmpeg-input-file "/tmp/rec.mp3")
        (setq whisper--marker (point-marker))
        (let ((target (current-buffer)))
          ;; Simulate the whisper output buffer.
          (with-temp-buffer
            (insert "spoken words")
            (run-hooks 'whisper-after-transcription-hook))
          ;; Simulate whisper inserting the text at the marker.
          (with-current-buffer target
            (save-excursion (goto-char whisper--marker) (insert "spoken words"))
            (run-hooks 'whisper-after-insert-hook)
            (should (equal (buffer-string)
                           "Header line.\n\\subsubsection{Notes}\nSPOKEN WORDS"))))
        (should-not (memq #'whisper-dvr--llm-after-insert
                          (default-value 'whisper-after-insert-hook)))
        (should-not whisper-dvr--llm-armed-file)))
    (setq-default whisper--ffmpeg-input-file nil)))

(ert-deftest whisper-dvr-test-llm-ignores-unrelated-transcription ()
  "Test that a stale arm does not capture a different recording."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function (whisper-dvr-test--sync-function-backend #'upcase)))
      (whisper-dvr--llm-arm "/tmp/rec.mp3")
      (setq-default whisper--ffmpeg-input-file nil)
      (with-temp-buffer
        (insert "dictation")
        (run-hooks 'whisper-after-transcription-hook))
      (should-not whisper-dvr--llm-captured)
      (should-not whisper-dvr--llm-armed-file))))

(ert-deftest whisper-dvr-test-llm-whisper-dvr-prefix-toggles ()
  "Test that a prefix argument inverts the post-processing setting."
  (whisper-dvr-test--with-llm-defaults
    (let ((armed nil)
          (whisper-dvr-directory "/test/dir"))
      (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
                 (lambda () '("/test/dir/a.mp3")))
                ((symbol-function 'whisper-dvr--format-file-entry)
                 (lambda (f) (file-name-nondirectory f)))
                ((symbol-function 'completing-read) (lambda (&rest _) "a.mp3"))
                ((symbol-function 'buffer-file-name) (lambda (&rest _) "/x.tex"))
                ((symbol-function 'whisper-run) #'ignore)
                ((symbol-function 'whisper-dvr--llm-arm)
                 (lambda (f) (setq armed f))))
        (whisper-dvr)
        (should-not armed)
        (whisper-dvr '(4))
        (should (equal armed "/test/dir/a.mp3"))
        (setq armed nil)
        (let ((whisper-dvr-llm-postprocess t))
          (whisper-dvr)
          (should armed)
          (setq armed nil)
          (whisper-dvr '(4))
          (should-not armed))))))

(ert-deftest whisper-dvr-test-llm-process-file-writes-parsed-tex ()
  "Test that a transcript file yields a _parsed.tex file beside it."
  (whisper-dvr-test--with-llm-defaults
    (let* ((dir (make-temp-file "wdvr" t))
           (file (expand-file-name "notes.txt" dir))
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function (whisper-dvr-test--sync-function-backend #'upcase)))
      (unwind-protect
          (progn
            (with-temp-file file (insert "meeting notes"))
            (should (equal (whisper-dvr-llm-process-file file)
                           (expand-file-name "notes_parsed.tex" dir)))
            (should (equal (with-temp-buffer
                             (insert-file-contents
                              (expand-file-name "notes_parsed.tex" dir))
                             (buffer-string))
                           "MEETING NOTES\n")))
        (delete-directory dir t)))))

(ert-deftest whisper-dvr-test-llm-toggle-and-select-backend ()
  "Test the interactive toggle and backend selection commands."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-toggle-llm-postprocess)
    (should whisper-dvr-llm-postprocess)
    (whisper-dvr-toggle-llm-postprocess)
    (should-not whisper-dvr-llm-postprocess)
    (whisper-dvr-llm-select-backend 'openai-compatible "qwen2.5:14b")
    (should (eq whisper-dvr-llm-backend 'openai-compatible))
    (should (equal whisper-dvr-llm-model "qwen2.5:14b"))
    (whisper-dvr-llm-select-backend 'anthropic "")
    (should-not whisper-dvr-llm-model)))

(ert-deftest whisper-dvr-test-llm-wait-message-shown-while-working ()
  "Test that the wait message appears at once and again after whisper clears it."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command '("sh" "-c" "cat >/dev/null; sleep 1; echo done"))
          (shown 0))
      (cl-letf* ((orig (symbol-function 'message))
                 ((symbol-function 'message)
                  (lambda (fmt &rest args)
                    (when (and fmt (string-prefix-p "Please wait, the LLM is parsing"
                                                    (apply #'format fmt args)))
                      (setq shown (1+ shown)))
                    (apply orig fmt args))))
        (whisper-dvr-llm-process-text "raw" #'ignore)
        (should (= shown 1))
        (whisper-dvr-test--wait-for-jobs)
        (should (= shown 2))))))

(ert-deftest whisper-dvr-test-llm-wait-message-not-repeated-after-finish ()
  "Test that a fast backend does not leave a stale wait message."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function (whisper-dvr-test--sync-function-backend #'upcase))
          (shown 0))
      (cl-letf (((symbol-function 'message)
                 (lambda (fmt &rest args)
                   (when (and fmt (string-prefix-p "Please wait"
                                                   (apply #'format fmt args)))
                     (setq shown (1+ shown))))))
        (whisper-dvr-llm-process-text "raw" #'ignore)
        (sleep-for 0.7)
        (should (= shown 1))))))

(ert-deftest whisper-dvr-test-llm-wait-message-can-be-disabled ()
  "Test that a nil wait message shows nothing."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-wait-message nil)
          (whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function (whisper-dvr-test--sync-function-backend #'upcase))
          (shown 0))
      (cl-letf (((symbol-function 'message)
                 (lambda (fmt &rest args)
                   (when (and fmt (string-prefix-p "Please wait"
                                                   (apply #'format fmt args)))
                     (setq shown (1+ shown))))))
        (whisper-dvr-llm-process-text "raw" #'ignore)
        (sleep-for 0.7)
        (should (= shown 0))))))

(ert-deftest whisper-dvr-test-llm-rejects-empty-transcript ()
  "Test that blank text is refused before any process starts."
  (whisper-dvr-test--with-llm-defaults
    (should-error (whisper-dvr-llm-process-text "  \n" #'ignore) :type 'user-error)))

;;; ------------------------------------------------------------
;;; LLM progress bar
;;; ------------------------------------------------------------

(defmacro whisper-dvr-test--with-llm-progress (&rest body)
  "Run BODY with the progress bar on and its settings at the defaults."
  (declare (indent 0) (debug t))
  `(whisper-dvr-test--with-llm-defaults
     (let ((whisper-dvr-llm-progress t)
           (whisper-dvr-llm-progress-position 'right)
           (whisper-dvr-llm-progress-bar-width 12)
           (whisper-dvr-llm-progress-update-interval 1.0)
           (whisper-dvr-llm-progress-initial-overhead 20.0)
           (whisper-dvr-llm-progress-initial-rate 8.0)
           (whisper-dvr-llm-progress-history-length 12))
       ,@body)))

(defun whisper-dvr-test--progress-item (elapsed estimate)
  "Return a progress record that began ELAPSED seconds before time 1000.
ESTIMATE is the number of seconds the run is expected to take."
  (whisper-dvr--llm-progress-create
   :start (- 1000.0 elapsed) :chars 1000 :estimate (float estimate) :key "k"))

(ert-deftest whisper-dvr-test-llm-progress-defaults ()
  "Test that the progress bar is on by default and saves its timings."
  (should (eq (default-value 'whisper-dvr-llm-progress) t))
  (should (stringp (default-value 'whisper-dvr-llm-progress-history-file)))
  (should (facep 'whisper-dvr-llm-progress)))

(ert-deftest whisper-dvr-test-llm-progress-estimate-without-history ()
  "Test that the first estimate comes from the two initial options."
  (whisper-dvr-test--with-llm-progress
    (should (= (whisper-dvr--llm-progress-estimate 1000 nil) 28.0))
    (should (= (whisper-dvr--llm-progress-estimate 10000 nil) 100.0))))

(ert-deftest whisper-dvr-test-llm-progress-estimate-scales-mean-rate ()
  "Test that one or two timed runs scale with the transcript length."
  (whisper-dvr-test--with-llm-progress
    (should (= (whisper-dvr--llm-progress-estimate 2000 '((1000 . 50.0))) 100.0))
    (should (= (whisper-dvr--llm-progress-estimate
                3000 '((1000 . 40.0) (3000 . 80.0)))
               90.0))))

(ert-deftest whisper-dvr-test-llm-progress-estimate-fits-line ()
  "Test that three runs separate the start-up time from the rate."
  (whisper-dvr-test--with-llm-progress
    ;; These runs lie on seconds = 10 + 0.02 * characters.
    (let ((runs '((1000 . 30.0) (2000 . 50.0) (3000 . 70.0))))
      (should (< (abs (- (whisper-dvr--llm-progress-estimate 4000 runs) 90.0))
                 1e-6))
      (should (< (abs (- (whisper-dvr--llm-progress-estimate 500 runs) 20.0))
                 1e-6)))))

(ert-deftest whisper-dvr-test-llm-progress-estimate-rejects-bad-fit ()
  "Test that a falling line gives way to the mean rate."
  (whisper-dvr-test--with-llm-progress
    (let ((runs '((1000 . 70.0) (2000 . 50.0) (3000 . 30.0))))
      ;; 150 seconds for 6000 characters is 0.025 seconds per character.
      (should (= (whisper-dvr--llm-progress-estimate 2000 runs) 50.0)))
    ;; Equal lengths give no slope at all.
    (should (= (whisper-dvr--llm-progress-estimate
                2000 '((1000 . 10.0) (1000 . 20.0) (1000 . 30.0)))
               40.0))))

(ert-deftest whisper-dvr-test-llm-progress-estimate-ignores-damaged-runs ()
  "Test that malformed history entries do not break the estimate."
  (whisper-dvr-test--with-llm-progress
    (should (= (whisper-dvr--llm-progress-estimate
                2000 '(junk (1000 . 50.0) ("a" . 1) (0 . 5.0) (10 . -1)))
               100.0))
    (should (= (whisper-dvr--llm-progress-estimate 1000 'junk) 28.0))))

(ert-deftest whisper-dvr-test-llm-progress-estimate-has-floor ()
  "Test that an estimate is never below one second."
  (whisper-dvr-test--with-llm-progress
    (should (= (whisper-dvr--llm-progress-estimate 10 '((1000 . 1.0))) 1.0))))

(ert-deftest whisper-dvr-test-llm-progress-clock ()
  "Test the minutes and seconds format."
  (should (equal (whisper-dvr--llm-progress-clock 0) "0:00"))
  (should (equal (whisper-dvr--llm-progress-clock 65) "1:05"))
  (should (equal (whisper-dvr--llm-progress-clock 600.4) "10:00"))
  (should (equal (whisper-dvr--llm-progress-clock -3) "0:00")))

(ert-deftest whisper-dvr-test-llm-progress-string-empty-when-idle ()
  "Test that nothing is shown when no request runs."
  (whisper-dvr-test--with-llm-progress
    (should (equal (whisper-dvr--llm-progress-string 1000.0) ""))
    (should (equal (whisper-dvr--llm-progress-mode-line) ""))))

(ert-deftest whisper-dvr-test-llm-progress-string-on-schedule ()
  "Test the filling bar, the percent, and the time left."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr--llm-progress-items
           (list (whisper-dvr-test--progress-item 30 120))))
      (should (equal (whisper-dvr--llm-progress-string 1000.0)
                     "LLM - [###.........] 25% about 1:30 left")))
    (let ((whisper-dvr--llm-progress-items
           (list (whisper-dvr-test--progress-item 0 60))))
      (should (equal (whisper-dvr--llm-progress-string 1000.0)
                     "LLM | [............] 0% about 1:00 left")))))

(ert-deftest whisper-dvr-test-llm-progress-string-spinner-turns ()
  "Test that the spinner changes with each second."
  (whisper-dvr-test--with-llm-progress
    (let* ((whisper-dvr--llm-progress-items
            (list (whisper-dvr-test--progress-item 0 600)))
           (frames (mapcar (lambda (now)
                             (aref (whisper-dvr--llm-progress-string now) 4))
                           '(1000.0 1001.0 1002.0 1003.0 1004.0))))
      (should (equal frames '(?| ?/ ?- ?\\ ?|))))))

(ert-deftest whisper-dvr-test-llm-progress-string-past-estimate ()
  "Test that a late run shows the time so far and a moving block."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr--llm-progress-items
           (list (whisper-dvr-test--progress-item 200 60))))
      (let ((first (whisper-dvr--llm-progress-string 1000.0))
            (second (whisper-dvr--llm-progress-string 1001.0)))
        (should (string-match-p "3:20 so far, longer than the estimate of 1:00"
                                first))
        (should-not (string-match-p "left" first))
        ;; The bar keeps its width while the block moves.
        (should (string-match "\\[\\([.#]+\\)\\]" first))
        (should (= (length (match-string 1 first)) 12))
        (should (= (cl-count ?# (match-string 1 first)) 3))
        (should-not (equal (progn (string-match "\\[\\([.#]+\\)\\]" first)
                                  (match-string 1 first))
                           (progn (string-match "\\[\\([.#]+\\)\\]" second)
                                  (match-string 1 second))))))))

(ert-deftest whisper-dvr-test-llm-progress-string-block-stays-inside ()
  "Test that the moving block never leaves the bar at any width."
  (whisper-dvr-test--with-llm-progress
    (dolist (width '(1 4 5 12 30))
      (let ((whisper-dvr-llm-progress-bar-width width)
            (whisper-dvr--llm-progress-items
             (list (whisper-dvr-test--progress-item 100 10))))
        (dotimes (i 70)
          (let ((text (whisper-dvr--llm-progress-string (+ 1000.0 i))))
            (should (string-match "\\[\\([.#]+\\)\\]" text))
            (should (= (length (match-string 1 text)) (max 4 width)))))))))

(ert-deftest whisper-dvr-test-llm-progress-string-counts-other-requests ()
  "Test that further requests are counted after the bar."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr--llm-progress-items
           (list (whisper-dvr-test--progress-item 30 120)
                 (whisper-dvr-test--progress-item 5 120)
                 (whisper-dvr-test--progress-item 1 120))))
      (should (string-suffix-p "about 1:30 left +2"
                               (whisper-dvr--llm-progress-string 1000.0))))))

(ert-deftest whisper-dvr-test-llm-progress-mode-line-doubles-percent ()
  "Test that the mode line text cannot be read as a format code."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr--llm-progress-items
           (list (whisper-dvr--llm-progress-create
                  :start (- (float-time) 30) :chars 1000
                  :estimate 6000.0 :key "k"))))
      (let ((text (whisper-dvr--llm-progress-mode-line)))
        (should (string-match-p "0%% about" text))
        (should-not (string-match-p "[^%]%[^%]" text))
        (should (eq (get-text-property 1 'face text) 'whisper-dvr-llm-progress))))))

(ert-deftest whisper-dvr-test-llm-progress-shown-until-result ()
  "Test that the bar appears with the request and leaves with the result."
  (whisper-dvr-test--with-llm-progress
    (let* ((pending nil)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text callback _errback)
              (setq pending callback)))
           (result nil))
      (whisper-dvr-llm-process-text (make-string 500 ?a)
                                    (lambda (r) (setq result r)))
      (should (= (length whisper-dvr--llm-progress-items) 1))
      (should (member whisper-dvr--llm-progress-mode-line global-mode-string))
      (should (timerp whisper-dvr--llm-progress-timer))
      (should (string-match-p "\\`LLM . \\[" (whisper-dvr--llm-progress-string)))
      ;; 500 characters give 20 + 8 * 0.5 seconds before any timed run.
      (should (= (whisper-dvr--llm-progress-item-estimate
                  (car whisper-dvr--llm-progress-items))
                 24.0))
      (funcall pending "done")
      (should (equal result "done"))
      (should-not whisper-dvr--llm-progress-items)
      (should-not (member whisper-dvr--llm-progress-mode-line global-mode-string))
      (should-not whisper-dvr--llm-progress-timer)
      (should (equal (whisper-dvr--llm-progress-string) "")))))

(ert-deftest whisper-dvr-test-llm-progress-success-is-timed ()
  "Test that a finished run enters the history under its own key."
  (whisper-dvr-test--with-llm-progress
    (let* ((pending nil)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text callback _errback)
              (setq pending callback))))
      (whisper-dvr-llm-process-text (make-string 500 ?a) #'ignore)
      (funcall pending "done")
      (let ((cell (assoc "function/default/transcript-parser"
                         whisper-dvr--llm-progress-history)))
        (should cell)
        (should (= (length (cdr cell)) 1))
        (should (= (car (cadr cell)) 500))
        (should (numberp (cdr (cadr cell)))))
      ;; A second call of the same callback must not be timed again.
      (funcall pending "done")
      (should (= (length (cdr (assoc "function/default/transcript-parser"
                                     whisper-dvr--llm-progress-history)))
                 1)))))

(ert-deftest whisper-dvr-test-llm-progress-next-estimate-uses-history ()
  "Test that a new request is estimated from the timed runs."
  (whisper-dvr-test--with-llm-progress
    (let* ((whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function #'ignore)
           (whisper-dvr--llm-progress-history
            (list (cons "function/default/transcript-parser"
                        (list (cons 1000 50.0))))))
      (whisper-dvr-llm-process-text (make-string 2000 ?a) #'ignore)
      (should (= (whisper-dvr--llm-progress-item-estimate
                  (car whisper-dvr--llm-progress-items))
                 100.0)))))

(ert-deftest whisper-dvr-test-llm-progress-key-follows-skill-and-model ()
  "Test that runs of different skills and models are timed apart."
  (whisper-dvr-test--with-llm-progress
    (should (equal (whisper-dvr--llm-progress-key)
                   "claude-code/default/transcript-parser"))
    (let ((whisper-dvr-llm-backend 'openai-compatible)
          (whisper-dvr-llm-model "qwen2.5:14b")
          (whisper-dvr-llm-skill-name "latex-parse-only"))
      (should (equal (whisper-dvr--llm-progress-key)
                     "openai-compatible/qwen2.5:14b/latex-parse-only")))))

(ert-deftest whisper-dvr-test-llm-progress-failure-is-not-timed ()
  "Test that a failed request removes the bar and leaves the history alone."
  (whisper-dvr-test--with-llm-progress
    (let* ((fail nil)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text _callback errback)
              (setq fail errback)))
           (errors nil))
      (whisper-dvr-llm-process-text "raw text" #'ignore
                                    (lambda (m) (push m errors)))
      (should (= (length whisper-dvr--llm-progress-items) 1))
      (funcall fail "boom")
      (should (equal errors '("boom")))
      (should-not whisper-dvr--llm-progress-items)
      (should-not whisper-dvr--llm-progress-timer)
      (should-not whisper-dvr--llm-progress-history))))

(ert-deftest whisper-dvr-test-llm-progress-cleared-when-start-fails ()
  "Test that a request that cannot start leaves no bar behind."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function nil))
      (should-error (whisper-dvr-llm-process-text "raw" #'ignore)
                    :type 'user-error)
      (should-not whisper-dvr--llm-progress-items)
      (should-not whisper-dvr--llm-progress-timer)
      (should-not (member whisper-dvr--llm-progress-mode-line
                          global-mode-string)))))

(ert-deftest whisper-dvr-test-llm-progress-cleared-by-cancel ()
  "Test that cancelling a request removes its bar."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command '("sh" "-c" "sleep 10")))
      (whisper-dvr-llm-process-text "raw" #'ignore #'ignore)
      (should (= (length whisper-dvr--llm-progress-items) 1))
      (whisper-dvr-llm-cancel)
      (should-not whisper-dvr--llm-progress-items)
      (should-not whisper-dvr--llm-progress-timer)
      (should-not whisper-dvr--llm-progress-history))))

(ert-deftest whisper-dvr-test-llm-progress-subprocess-run-is-timed ()
  "Test the bar through a real subprocess from start to result."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-model "m")
          (whisper-dvr-llm-command '("sh" "-c" "cat >/dev/null; echo parsed"))
          (result nil))
      (whisper-dvr-llm-process-text "raw" (lambda (r) (setq result r)))
      (should (= (length whisper-dvr--llm-progress-items) 1))
      (whisper-dvr-test--wait-for-jobs)
      (should (equal result "parsed"))
      (should-not whisper-dvr--llm-progress-items)
      (should (assoc "command/m/transcript-parser"
                     whisper-dvr--llm-progress-history)))))

(ert-deftest whisper-dvr-test-llm-progress-two-requests-share-the-timer ()
  "Test that the bar stays until the last request has finished."
  (whisper-dvr-test--with-llm-progress
    (let* ((pending nil)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text callback _errback)
              (push callback pending))))
      (whisper-dvr-llm-process-text "one" #'ignore)
      (let ((timer whisper-dvr--llm-progress-timer))
        (whisper-dvr-llm-process-text "two" #'ignore)
        (should (eq timer whisper-dvr--llm-progress-timer)))
      (should (= (length whisper-dvr--llm-progress-items) 2))
      (should (= (cl-count whisper-dvr--llm-progress-mode-line
                           global-mode-string :test #'equal)
                 1))
      (funcall (car pending) "x")
      (should (= (length whisper-dvr--llm-progress-items) 1))
      (should (timerp whisper-dvr--llm-progress-timer))
      (funcall (cadr pending) "y")
      (should-not whisper-dvr--llm-progress-items)
      (should-not whisper-dvr--llm-progress-timer))))

(ert-deftest whisper-dvr-test-llm-progress-keeps-other-mode-line-entries ()
  "Test that the bar leaves the rest of `global-mode-string' alone."
  (whisper-dvr-test--with-llm-progress
    (let* ((pending nil)
           (global-mode-string (list "" 'display-time-string))
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text callback _errback)
              (setq pending callback))))
      (whisper-dvr-llm-process-text "raw" #'ignore)
      (should (equal (butlast global-mode-string)
                     (list "" 'display-time-string)))
      (funcall pending "done")
      (should (equal global-mode-string (list "" 'display-time-string))))))

(defmacro whisper-dvr-test--with-default-mode-line (format &rest body)
  "Run BODY with FORMAT as the default `mode-line-format', then restore it."
  (declare (indent 1) (debug t))
  (let ((saved (make-symbol "saved")))
    `(let ((,saved (default-value 'mode-line-format)))
       (unwind-protect
           (progn (setq-default mode-line-format ,format) ,@body)
         (setq-default mode-line-format ,saved)))))

(ert-deftest whisper-dvr-test-llm-progress-position-default ()
  "Test that the bar goes to the right unless asked otherwise."
  (should (eq (default-value 'whisper-dvr-llm-progress-position) 'right)))

(ert-deftest whisper-dvr-test-llm-progress-position-left ()
  "Test that the left position leads the mode line and is undone."
  (whisper-dvr-test--with-llm-progress
    (dolist (format (list '("%b" mode-line-modes) "%b" '(line-number-mode "L%l")))
      (whisper-dvr-test--with-default-mode-line format
        (let* ((pending nil)
               (whisper-dvr-llm-progress-position 'left)
               (whisper-dvr-llm-backend 'function)
               (whisper-dvr-llm-function
                (lambda (_instructions _text callback _errback)
                  (push callback pending))))
          (whisper-dvr-llm-process-text "one" #'ignore)
          (whisper-dvr-llm-process-text "two" #'ignore)
          (should (equal (default-value 'mode-line-format)
                         (list whisper-dvr--llm-progress-mode-line format)))
          (should-not global-mode-string)
          (funcall (car pending) "x")
          (should (equal (car (default-value 'mode-line-format))
                         whisper-dvr--llm-progress-mode-line))
          (funcall (cadr pending) "y")
          (should (equal (default-value 'mode-line-format) format)))))))

(ert-deftest whisper-dvr-test-llm-progress-position-left-without-mode-line ()
  "Test that a hidden mode line sends the bar to `global-mode-string'."
  (whisper-dvr-test--with-llm-progress
    (whisper-dvr-test--with-default-mode-line nil
      (let* ((pending nil)
             (whisper-dvr-llm-progress-position 'left)
             (whisper-dvr-llm-backend 'function)
             (whisper-dvr-llm-function
              (lambda (_instructions _text callback _errback)
                (setq pending callback))))
        (whisper-dvr-llm-process-text "raw" #'ignore)
        (should-not (default-value 'mode-line-format))
        (should (member whisper-dvr--llm-progress-mode-line global-mode-string))
        (funcall pending "done")
        (should-not (member whisper-dvr--llm-progress-mode-line
                            global-mode-string))))))

(ert-deftest whisper-dvr-test-llm-progress-position-left-cleared-on-failure ()
  "Test that a failed request restores the mode line."
  (whisper-dvr-test--with-llm-progress
    (whisper-dvr-test--with-default-mode-line '("%b")
      (let ((whisper-dvr-llm-progress-position 'left)
            (whisper-dvr-llm-backend 'function)
            (whisper-dvr-llm-function nil))
        (should-error (whisper-dvr-llm-process-text "raw" #'ignore)
                      :type 'user-error)
        (should (equal (default-value 'mode-line-format) '("%b")))))))

(ert-deftest whisper-dvr-test-llm-progress-position-window ()
  "Test that the window position shows a one-line buffer and removes it."
  (whisper-dvr-test--with-llm-progress
    (whisper-dvr-test--with-default-mode-line '("%b")
      (let* ((pending nil)
             (whisper-dvr-llm-progress-position 'window)
             (whisper-dvr-llm-backend 'function)
             (whisper-dvr-llm-function
              (lambda (_instructions _text callback _errback)
                (setq pending callback))))
        (whisper-dvr-llm-process-text "raw" #'ignore)
        (let* ((buffer (get-buffer whisper-dvr--llm-progress-buffer-name))
               (window (and buffer (get-buffer-window buffer))))
          (should (buffer-live-p buffer))
          (should (window-live-p window))
          (should (eq (window-parameter window 'window-side) 'bottom))
          (should (window-parameter window 'no-other-window))
          (should (string-match-p "\\` LLM . \\[[.#]+\\] 0% about"
                                  (with-current-buffer buffer (buffer-string))))
          (should-not (buffer-local-value 'mode-line-format buffer)))
        ;; The mode line is left alone.
        (should-not global-mode-string)
        (should (equal (default-value 'mode-line-format) '("%b")))
        (funcall pending "done")
        (should-not (get-buffer whisper-dvr--llm-progress-buffer-name))))))

(ert-deftest whisper-dvr-test-llm-progress-position-window-updates ()
  "Test that each tick rewrites the text in the progress window."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-progress-position 'window)
          (whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function #'ignore))
      (whisper-dvr-llm-process-text (make-string 500 ?a) #'ignore)
      ;; 500 characters are estimated at 24 seconds, so 12 seconds is half.
      (setf (whisper-dvr--llm-progress-item-start
             (car whisper-dvr--llm-progress-items))
            (- (float-time) 12.2))
      (whisper-dvr--llm-progress-tick)
      (should (string-match-p
               "50% about 0:12 left"
               (with-current-buffer whisper-dvr--llm-progress-buffer-name
                 (buffer-string)))))))

(ert-deftest whisper-dvr-test-llm-progress-position-window-falls-back ()
  "Test that the bar goes to the mode line when no window can be made."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-progress-position 'window)
          (whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function #'ignore))
      (cl-letf (((symbol-function 'display-buffer-in-side-window)
                 (lambda (&rest _) (error "No room for a side window"))))
        (whisper-dvr-llm-process-text "raw" #'ignore))
      (should (member whisper-dvr--llm-progress-mode-line global-mode-string))
      (should-not (get-buffer whisper-dvr--llm-progress-buffer-name)))))

(ert-deftest whisper-dvr-test-llm-progress-position-window-cleared-on-failure ()
  "Test that a failed or cancelled request removes the progress window."
  (whisper-dvr-test--with-llm-progress
    (let* ((fail nil)
           (whisper-dvr-llm-progress-position 'window)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text _callback errback)
              (setq fail errback))))
      (whisper-dvr-llm-process-text "raw" #'ignore #'ignore)
      (should (get-buffer whisper-dvr--llm-progress-buffer-name))
      (funcall fail "boom")
      (should-not (get-buffer whisper-dvr--llm-progress-buffer-name)))))

(ert-deftest whisper-dvr-test-llm-progress-position-window-two-requests ()
  "Test that the window stays until the last request has finished."
  (whisper-dvr-test--with-llm-progress
    (let* ((pending nil)
           (whisper-dvr-llm-progress-position 'window)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function
            (lambda (_instructions _text callback _errback)
              (push callback pending))))
      (whisper-dvr-llm-process-text "one" #'ignore)
      (whisper-dvr-llm-process-text "two" #'ignore)
      (should (= (length (get-buffer-window-list
                          whisper-dvr--llm-progress-buffer-name nil t))
                 1))
      (funcall (car pending) "x")
      (should (get-buffer whisper-dvr--llm-progress-buffer-name))
      (funcall (cadr pending) "y")
      (should-not (get-buffer whisper-dvr--llm-progress-buffer-name)))))

(ert-deftest whisper-dvr-test-llm-progress-disabled ()
  "Test that a nil option shows no bar and times no run."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-progress nil)
          (whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-function #'ignore))
      (whisper-dvr-llm-process-text "raw" #'ignore)
      (should-not whisper-dvr--llm-progress-items)
      (should-not whisper-dvr--llm-progress-timer)
      (should-not global-mode-string))))

(ert-deftest whisper-dvr-test-llm-progress-history-length-is-capped ()
  "Test that only the newest runs are kept."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-progress-history-length 3))
      (dotimes (i 5)
        (let ((item (whisper-dvr--llm-progress-create
                     :start (float-time) :chars (* 100 (1+ i))
                     :estimate 10.0 :key "k")))
          (whisper-dvr--llm-progress-record item)))
      (should (equal (mapcar #'car (cdr (assoc "k" whisper-dvr--llm-progress-history)))
                     '(500 400 300))))))

(ert-deftest whisper-dvr-test-llm-progress-history-survives-restart ()
  "Test that the timed runs are written to the file and read back."
  (whisper-dvr-test--with-llm-progress
    (let* ((dir (make-temp-file "whisper-dvr-progress-" t))
           (whisper-dvr-llm-progress-history-file
            (expand-file-name "sub/timings.eld" dir)))
      (unwind-protect
          (progn
            (whisper-dvr--llm-progress-record
             (whisper-dvr--llm-progress-create
              :start (- (float-time) 42) :chars 1234 :estimate 10.0 :key "k"))
            (should (file-exists-p whisper-dvr-llm-progress-history-file))
            ;; A new session starts with the history unread.
            (setq whisper-dvr--llm-progress-history 'unread)
            (let ((runs (cdr (assoc "k" (whisper-dvr--llm-progress-history)))))
              (should (= (length runs) 1))
              (should (= (car (car runs)) 1234))
              (should (< (abs (- (cdr (car runs)) 42.0)) 1.0))))
        (delete-directory dir t)))))

(ert-deftest whisper-dvr-test-llm-progress-damaged-history-file ()
  "Test that an unreadable timing file means an empty history."
  (whisper-dvr-test--with-llm-progress
    (let ((whisper-dvr-llm-progress-history-file
           (make-temp-file "whisper-dvr-progress-" nil ".eld" "((((")))
      (unwind-protect
          (progn
            (setq whisper-dvr--llm-progress-history 'unread)
            (should-not (whisper-dvr--llm-progress-history))
            (should (= (whisper-dvr--llm-progress-estimate
                        1000 (cdr (assoc "k" (whisper-dvr--llm-progress-history))))
                       28.0)))
        (delete-file whisper-dvr-llm-progress-history-file)))))

(ert-deftest whisper-dvr-test-llm-progress-tick-drops-lost-requests ()
  "Test that a request whose callback is lost does not keep the bar."
  (whisper-dvr-test--with-llm-progress
    (let* ((whisper-dvr-llm-timeout 30)
           (whisper-dvr-llm-backend 'function)
           (whisper-dvr-llm-function #'ignore))
      (whisper-dvr-llm-process-text "raw" #'ignore)
      (whisper-dvr--llm-progress-tick)
      (should (= (length whisper-dvr--llm-progress-items) 1))
      (setf (whisper-dvr--llm-progress-item-start
             (car whisper-dvr--llm-progress-items))
            (- (float-time) 100))
      (whisper-dvr--llm-progress-tick)
      (should-not whisper-dvr--llm-progress-items)
      (should-not whisper-dvr--llm-progress-timer)
      (should-not whisper-dvr--llm-progress-history))))

;;; ============================================================
;;; Unit Tests: Automatic deletion of processed recordings
;;; ============================================================

(defmacro whisper-dvr-test--with-dvr-recording (var &rest body)
  "Bind VAR to a recording inside a temporary DVR directory, then run BODY.
The DVR settings point at the temporary directory, deletion is
permanent, and the directory is removed afterwards."
  (declare (indent 1) (debug t))
  `(let* ((dvr (file-name-as-directory (make-temp-file "wdvr-dvr" t)))
          (,var (expand-file-name "REC001.mp3" dvr))
          (whisper-dvr-directory dvr)
          (whisper-dvr-sd-card-directory "/nonexistent/sd/")
          (whisper-dvr-internal-memory-directory "/nonexistent/internal/")
          (whisper-dvr-volume-mount-points nil)
          (whisper-dvr-auto-delete-audio 'after-processing)
          (whisper-dvr-auto-delete-method 'delete)
          (whisper-dvr-auto-delete-hook nil)
          (whisper-dvr--auto-delete-armed-file nil)
          (whisper-dvr--auto-delete-ready nil)
          (whisper-dvr--llm-auto-delete-file nil))
     (unwind-protect
         (progn
           (with-temp-file ,var (insert "fake audio"))
           ,@body)
       (whisper-dvr--auto-delete-disarm)
       (setq-default whisper--ffmpeg-input-file nil)
       (delete-directory dvr t))))

(defun whisper-dvr-test--simulate-whisper (audio text)
  "Simulate whisper.el transcribing AUDIO into TEXT at point.
Run the transcription hook in an output buffer, insert TEXT, and run
the insert hook in the current buffer."
  (setq-default whisper--ffmpeg-input-file audio)
  (setq whisper--marker (point-marker))
  (let ((target (current-buffer)))
    (with-temp-buffer
      (insert text)
      (run-hooks 'whisper-after-transcription-hook))
    (with-current-buffer target
      (save-excursion (goto-char whisper--marker) (insert text))
      (run-hooks 'whisper-after-insert-hook))))

(ert-deftest whisper-dvr-test-auto-delete-defaults ()
  "Test that automatic deletion is opt-in and follows the trash setting."
  (should (null (eval (car (get 'whisper-dvr-auto-delete-audio 'standard-value)))))
  (should (eq (eval (car (get 'whisper-dvr-auto-delete-method 'standard-value)))
              'default)))

(ert-deftest whisper-dvr-test-auto-delete-file-on-dvr-p ()
  "Test that only files inside a DVR location count as on the DVR."
  (whisper-dvr-test--with-dvr-recording rec
    (should (whisper-dvr--file-on-dvr-p rec))
    (should-not (whisper-dvr--file-on-dvr-p "/home/someone/notes/REC001.mp3"))
    (let ((whisper-dvr-volume-mount-points '("/Volumes/IC RECORDER")))
      (should (whisper-dvr--file-on-dvr-p
               "/Volumes/IC RECORDER/REC_FILE/FOLDER01/a.mp3")))
    (should-not (whisper-dvr--file-on-dvr-p
                 (concat (directory-file-name whisper-dvr-directory) "-other/a.mp3")))))

(ert-deftest whisper-dvr-test-auto-delete-removes-file-on-dvr ()
  "Test that a processed recording on the DVR is deleted and the hook runs."
  (whisper-dvr-test--with-dvr-recording rec
    (let* ((seen nil)
           (whisper-dvr-auto-delete-hook (list (lambda (f) (setq seen f))))
           (inhibit-message t))
      (should (whisper-dvr--auto-delete-audio-file rec))
      (should-not (file-exists-p rec))
      (should (equal seen rec)))))

(ert-deftest whisper-dvr-test-auto-delete-keeps-file-off-dvr ()
  "Test that a recording outside the DVR locations is never removed."
  (whisper-dvr-test--with-dvr-recording rec
    (let ((elsewhere (make-temp-file "wdvr-local" nil ".mp3"))
          (inhibit-message t))
      (unwind-protect
          (progn
            (should-not (whisper-dvr--auto-delete-audio-file elsewhere))
            (should (file-exists-p elsewhere))
            (should (file-exists-p rec)))
        (delete-file elsewhere)))))

(ert-deftest whisper-dvr-test-auto-delete-method-controls-trash ()
  "Test that the deletion method overrides `whisper-dvr-use-trash'."
  (whisper-dvr-test--with-dvr-recording rec
    (let ((trashed nil)
          (inhibit-message t))
      (cl-letf (((symbol-function 'move-file-to-trash)
                 (lambda (f) (setq trashed f) (delete-file f))))
        (let ((whisper-dvr-auto-delete-method 'trash)
              (whisper-dvr-use-trash nil))
          (whisper-dvr--auto-delete-audio-file rec)
          (should (equal trashed rec)))
        (with-temp-file rec (insert "again"))
        (setq trashed nil)
        (let ((whisper-dvr-auto-delete-method 'delete)
              (whisper-dvr-use-trash t))
          (whisper-dvr--auto-delete-audio-file rec)
          (should-not trashed)
          (should-not (file-exists-p rec)))
        (with-temp-file rec (insert "third"))
        (let ((whisper-dvr-auto-delete-method 'default)
              (whisper-dvr-use-trash t))
          (whisper-dvr--auto-delete-audio-file rec)
          (should (equal trashed rec)))))))

(ert-deftest whisper-dvr-test-auto-delete-arm-stages ()
  "Test the stage chosen by each combination of settings."
  (whisper-dvr-test--with-dvr-recording rec
    (let ((inhibit-message t))
      (let ((whisper-dvr-auto-delete-audio nil))
        (should-not (whisper-dvr--auto-delete-arm rec nil nil)))
      (should (eq (whisper-dvr--auto-delete-arm rec nil nil) 'transcription))
      (should (eq (whisper-dvr--auto-delete-arm rec t t) 'llm))
      (should (equal whisper-dvr--llm-auto-delete-file rec))
      (should-not (whisper-dvr--auto-delete-arm rec t nil))
      (should-not whisper-dvr--llm-auto-delete-file)
      (let ((whisper-dvr-auto-delete-audio 'after-transcription))
        (should (eq (whisper-dvr--auto-delete-arm rec t t) 'transcription))
        (should (eq (whisper-dvr--auto-delete-arm rec t nil) 'transcription)))
      (should-not (whisper-dvr--auto-delete-arm "/elsewhere/a.mp3" nil nil)))))

(ert-deftest whisper-dvr-test-auto-delete-after-raw-transcript ()
  "Test that the recording goes once whisper inserts the raw transcript."
  (whisper-dvr-test--with-dvr-recording rec
    (let ((inhibit-message t))
      (with-temp-buffer
        (whisper-dvr--auto-delete-arm rec nil nil)
        (whisper-dvr-test--simulate-whisper rec "spoken words")
        (should (equal (buffer-string) "spoken words")))
      (should-not (file-exists-p rec))
      (should-not (memq #'whisper-dvr--auto-delete-after-insert
                        (default-value 'whisper-after-insert-hook))))))

(ert-deftest whisper-dvr-test-auto-delete-keeps-file-on-empty-transcript ()
  "Test that an empty transcript leaves the recording on the DVR."
  (whisper-dvr-test--with-dvr-recording rec
    (with-temp-buffer
      (whisper-dvr--auto-delete-arm rec nil nil)
      (whisper-dvr-test--simulate-whisper rec "  \n"))
    (should (file-exists-p rec))))

(ert-deftest whisper-dvr-test-auto-delete-ignores-unrelated-run ()
  "Test that a transcription of another file does not remove the recording."
  (whisper-dvr-test--with-dvr-recording rec
    (with-temp-buffer
      (whisper-dvr--auto-delete-arm rec nil nil)
      (whisper-dvr-test--simulate-whisper "/tmp/other.mp3" "dictation"))
    (should (file-exists-p rec))
    (should-not whisper-dvr--auto-delete-armed-file)))

(ert-deftest whisper-dvr-test-auto-delete-after-llm-success ()
  "Test that the recording goes only after the LLM result is delivered."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-dvr-recording rec
      (let ((whisper-dvr-llm-backend 'function)
            (whisper-dvr-llm-function
             (lambda (_instructions text callback _errback)
               (should (file-exists-p rec))
               (funcall callback (upcase text)))))
        (with-temp-buffer
          (let ((armed (whisper-dvr--llm-arm rec)))
            (should (eq (whisper-dvr--auto-delete-arm rec t armed) 'llm)))
          (whisper-dvr-test--simulate-whisper rec "spoken words")
          (should (equal (buffer-string) "SPOKEN WORDS")))
        (should-not (file-exists-p rec))
        (should-not whisper-dvr--llm-auto-delete-file)))))

(ert-deftest whisper-dvr-test-auto-delete-keeps-file-after-llm-failure ()
  "Test that a failed LLM request keeps the recording on the DVR."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-dvr-recording rec
      (let ((whisper-dvr-llm-backend 'function)
            (whisper-dvr-llm-function
             (lambda (_instructions _text _callback errback)
               (funcall errback "server unavailable"))))
        (with-temp-buffer
          (whisper-dvr--auto-delete-arm rec t (whisper-dvr--llm-arm rec))
          (whisper-dvr-test--simulate-whisper rec "spoken words")
          (should (equal (buffer-string) "spoken words")))
        (should (file-exists-p rec))))))

(ert-deftest whisper-dvr-test-auto-delete-after-transcription-ignores-llm-failure ()
  "Test that the after-transcription setting removes the file despite the LLM."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-dvr-recording rec
      (let ((whisper-dvr-auto-delete-audio 'after-transcription)
            (whisper-dvr-llm-backend 'function)
            (whisper-dvr-llm-function
             (lambda (_instructions _text _callback errback)
               (funcall errback "server unavailable"))))
        (with-temp-buffer
          (whisper-dvr--auto-delete-arm rec t (whisper-dvr--llm-arm rec))
          (whisper-dvr-test--simulate-whisper rec "spoken words"))
        (should-not (file-exists-p rec))))))

(ert-deftest whisper-dvr-test-auto-delete-whisper-dvr-arms ()
  "Test that `whisper-dvr' arms deletion for the selected recording."
  (whisper-dvr-test--with-llm-defaults
    (let ((args nil)
          (whisper-dvr-directory "/test/dir"))
      (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
                 (lambda () '("/test/dir/a.mp3")))
                ((symbol-function 'whisper-dvr--format-file-entry)
                 (lambda (f) (file-name-nondirectory f)))
                ((symbol-function 'completing-read) (lambda (&rest _) "a.mp3"))
                ((symbol-function 'buffer-file-name) (lambda (&rest _) "/x.tex"))
                ((symbol-function 'whisper-run) #'ignore)
                ((symbol-function 'whisper-dvr--llm-arm) (lambda (_f) t))
                ((symbol-function 'whisper-dvr--auto-delete-arm)
                 (lambda (&rest a) (setq args a))))
        (whisper-dvr)
        (should (equal args '("/test/dir/a.mp3" nil nil)))
        (whisper-dvr '(4))
        (should (equal args '("/test/dir/a.mp3" t t)))))))

(ert-deftest whisper-dvr-test-auto-delete-toggle ()
  "Test the interactive toggle for automatic deletion."
  (let ((whisper-dvr-auto-delete-audio nil)
        (inhibit-message t))
    (whisper-dvr-toggle-auto-delete)
    (should (eq whisper-dvr-auto-delete-audio 'after-processing))
    (whisper-dvr-toggle-auto-delete)
    (should-not whisper-dvr-auto-delete-audio)
    (cl-letf (((symbol-function 'completing-read)
               (lambda (&rest _) "after-transcription")))
      (whisper-dvr-toggle-auto-delete '(4))
      (should (eq whisper-dvr-auto-delete-audio 'after-transcription)))))

;;; Parse-only region command

(defconst whisper-dvr-test--parse-only-echo
  '("sh" "-c" "printf '\\\\subsubsection{Topic}\\n\\\\index{buffer}\\n\\n'; sed -n '/<transcript>/,/<\\/transcript>/p' | sed '1d;$d'")
  "Command backend that adds a heading and returns the transcript unchanged.")

(ert-deftest whisper-dvr-test-llm-parse-only-check-accepts-structure ()
  "Test that headings, index lines, line breaks, and a TODO list pass."
  (should-not
   (whisper-dvr-llm-parse-only-check
    "okay so the buffer didn't work um. I gotta email Bob about SSRL"
    (concat "\\subsubsection{Buffer}\n\\index{buffer}\n\n"
            "okay so the buffer didn't work um.\n\n"
            "\\subsubsection*{Beamtime}\n  \\index{SSRL}\n\n"
            "I gotta email Bob about SSRL\n\n"
            "\\begin{itemize}[label=\\unchecked]\n"
            "\\item email Bob about SSRL\n"
            "\\end{itemize}\n"))))

(ert-deftest whisper-dvr-test-llm-parse-only-check-escapes ()
  "Test that escaping LaTeX special characters is allowed."
  (should-not (whisper-dvr-llm-parse-only-check
               "about 50% of R&D_x costs $5 #1"
               "\\subsubsection{Cost}\nabout 50\\% of R\\&D\\_x costs \\$5 \\#1")))

(ert-deftest whisper-dvr-test-llm-parse-only-check-rejects-edits ()
  "Test that a corrected word, an expanded contraction, or a deletion fails."
  (let ((raw "the buffer didn't work um I think"))
    (let ((msg (whisper-dvr-llm-parse-only-check
                raw "\\subsubsection{T}\nthe buffer did not work um I think")))
      (should (stringp msg))
      (should (string-match-p "word 3 of 7" msg))
      (should (string-match-p "didn't" msg)))
    ;; A filler word was dropped.
    (should (whisper-dvr-llm-parse-only-check
             raw "\\subsubsection{T}\nthe buffer didn't work I think"))
    ;; Capitalization was fixed.
    (should (whisper-dvr-llm-parse-only-check
             raw "\\subsubsection{T}\nThe buffer didn't work um I think"))
    ;; Punctuation was added.
    (should (whisper-dvr-llm-parse-only-check
             raw "\\subsubsection{T}\nthe buffer didn't work, um I think"))))

(ert-deftest whisper-dvr-test-llm-parse-only-check-rejects-additions ()
  "Test that an invented sentence or a truncated result fails."
  (let ((raw "we need new screens."))
    (should (string-match-p
             "end of text"
             (whisper-dvr-llm-parse-only-check
              raw "\\subsubsection{T}\nwe need new screens.\nThe pH was also off.")))
    (should (string-match-p
             "end of text"
             (whisper-dvr-llm-parse-only-check raw "\\subsubsection{T}\nwe need")))
    ;; An index line written inside a prose line is prose, not structure.
    (should (whisper-dvr-llm-parse-only-check
             raw "we need \\index{screens} new screens."))))

(ert-deftest whisper-dvr-test-llm-process-region-uses-parse-only-skill ()
  "Test that the region command asks for latex-parse-only without the note."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-replacements-enabled t)
          (whisper-dvr-replacements-file "/some/replacements.csv")
          (seen-prompt nil)
          (seen-instructions nil)
          (seen-check nil))
      (cl-letf (((symbol-function 'whisper-dvr--llm-process-region-async)
                 (lambda (_buf _beg _end &optional _on-success check)
                   (setq seen-prompt (whisper-dvr--llm-claude-prompt)
                         seen-instructions (whisper-dvr--llm-instructions)
                         seen-check check))))
        (with-temp-buffer
          (insert "raw text")
          (whisper-dvr-llm-process-region (point-min) (point-max))))
      (should (string-match-p "latex-parse-only skill" seen-prompt))
      (should-not (string-match-p "transcript-parser" seen-prompt))
      (should-not (string-match-p "text replacements" seen-prompt))
      ;; The skill file is missing, so the parse-only fallback is sent.
      (should (string-match-p "without editing it" seen-instructions))
      (should (eq seen-check #'whisper-dvr-llm-parse-only-check))
      ;; The bindings end with the command.
      (should (equal whisper-dvr-llm-skill-name "transcript-parser")))))

(ert-deftest whisper-dvr-test-llm-process-region-skips-replacements ()
  "Test that the region command leaves contractions and misheard words alone."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command whisper-dvr-test--parse-only-echo)
          (whisper-dvr-replacements-enabled t)
          (whisper-dvr-replacements-before-llm-commands t)
          (whisper-dvr-replacements-file
           (expand-file-name "skills/voice-in-replacements/tests/fixture-replacements.csv"))
          (whisper-dvr-replacements-extra-files nil)
          (whisper-dvr-replacements-deny-file nil)
          (whisper-dvr-replacements-log nil)
          (whisper-dvr-replacements--cache nil))
      (cl-letf (((symbol-function 'whisper-dvr-replacements-prepare-region-for-llm)
                 (lambda (&rest _) (error "Replacements must not run"))))
        (with-temp-buffer
          (insert "I can't find the buffer")
          (whisper-dvr-llm-process-region (point-min) (point-max))
          (whisper-dvr-test--wait-for-jobs)
          (should (equal (buffer-string)
                         "\\subsubsection{Topic}\n\\index{buffer}\n\nI can't find the buffer")))))))

(ert-deftest whisper-dvr-test-llm-process-region-rejects-rewrite ()
  "Test that a rewritten result is set aside and the raw text is kept."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command
           '("sh" "-c" "cat >/dev/null; printf '\\\\subsubsection{T}\\nI cannot find the buffer.\\n'"))
          (whisper-dvr-llm-output-buffer-name "*whisper-dvr-llm-test*")
          (delivered nil))
      (unwind-protect
          (let ((whisper-dvr-llm-after-process-hook
                 (list (lambda (_b _e) (setq delivered (buffer-name))))))
            (with-temp-buffer
              (insert "I can't find the buffer")
              (whisper-dvr-llm-process-region (point-min) (point-max))
              (whisper-dvr-test--wait-for-jobs)
              (should (equal (buffer-string) "I can't find the buffer")))
            (should (equal delivered "*whisper-dvr-llm-test*"))
            (should (string-match-p "I cannot find"
                                    (with-current-buffer "*whisper-dvr-llm-test*"
                                      (buffer-string)))))
        (when (get-buffer "*whisper-dvr-llm-test*")
          (kill-buffer "*whisper-dvr-llm-test*"))))))

(ert-deftest whisper-dvr-test-llm-process-region-verify-off ()
  "Test that turning the check off lets a rewritten result replace the text."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-backend 'command)
          (whisper-dvr-llm-command
           '("sh" "-c" "cat >/dev/null; printf 'I cannot find the buffer.'"))
          (whisper-dvr-llm-region-verify nil))
      (with-temp-buffer
        (insert "I can't find the buffer")
        (whisper-dvr-llm-process-region (point-min) (point-max))
        (whisper-dvr-test--wait-for-jobs)
        (should (equal (buffer-string) "I cannot find the buffer."))))))

(ert-deftest whisper-dvr-test-llm-region-defaults ()
  "Test the shipped defaults of the region command options."
  (should (equal (eval (car (get 'whisper-dvr-llm-region-skill-name 'standard-value)))
                 "latex-parse-only"))
  (should (eq (eval (car (get 'whisper-dvr-llm-region-verify 'standard-value))) t))
  (should (string-match-p "latex-parse-only/SKILL.md"
                          (eval (car (get 'whisper-dvr-llm-region-skill-file
                                          'standard-value))))))

;;; Keeping the prose: replacements, then the parse-only skill

(defvar whisper-after-transcription-hook)

(defmacro whisper-dvr-test--with-fixture-replacements (&rest body)
  "Run BODY with the text replacements pointed at the shared fixture."
  (declare (indent 0) (debug t))
  `(let ((whisper-dvr-replacements-enabled t)
         (whisper-dvr-replacements-file
          (expand-file-name
           "skills/voice-in-replacements/tests/fixture-replacements.csv"))
         (whisper-dvr-replacements-extra-files nil)
         (whisper-dvr-replacements-deny-file nil)
         (whisper-dvr-replacements-log nil)
         (whisper-dvr-replacements-log-file nil)
         (whisper-dvr-replacements-skip-ambiguous 'when-llm)
         (whisper-dvr-replacements-context t)
         (whisper-dvr-replacements--cache nil))
     ,@body))

(ert-deftest whisper-dvr-test-llm-keep-prose-defaults ()
  "Test that keeping the prose is the shipped default."
  (should (eq (eval (car (get 'whisper-dvr-llm-keep-prose 'standard-value))) t))
  (should (string-match-p
           "text replacements"
           (eval (car (get 'whisper-dvr-llm-keep-prose-note 'standard-value))))))

(ert-deftest whisper-dvr-test-llm-keep-prose-rewrites-prose-p ()
  "Test when the text replacements may leave contractions for the LLM."
  (let ((whisper-dvr-llm-keep-prose t))
    (should-not (whisper-dvr--llm-rewrites-prose-p t))
    (should-not (whisper-dvr--llm-rewrites-prose-p nil)))
  (let ((whisper-dvr-llm-keep-prose nil))
    (should (whisper-dvr--llm-rewrites-prose-p t))
    (should-not (whisper-dvr--llm-rewrites-prose-p nil))))

(ert-deftest whisper-dvr-test-llm-keep-prose-expands-ambiguous-contractions ()
  "Test that I'd is expanded by the table when the LLM may not edit."
  (whisper-dvr-test--with-fixture-replacements
    (let ((whisper-after-transcription-hook nil))
      (cl-letf (((symbol-function 'whisper-dvr--current-whisper-input-p)
                 (lambda (_f) t)))
        (let ((whisper-dvr-llm-keep-prose t))
          (whisper-dvr-replacements--arm
           "/dvr/a.mp3" (whisper-dvr--llm-rewrites-prose-p t))
          (with-temp-buffer
            (insert "I'd like emax")
            (run-hooks 'whisper-after-transcription-hook)
            (should (equal (buffer-string) "I would like Emacs"))))
        (let ((whisper-dvr-llm-keep-prose nil))
          (whisper-dvr-replacements--arm
           "/dvr/a.mp3" (whisper-dvr--llm-rewrites-prose-p t))
          (with-temp-buffer
            (insert "I'd like emax")
            (run-hooks 'whisper-after-transcription-hook)
            (should (equal (buffer-string) "I'd like Emacs"))))))))

(ert-deftest whisper-dvr-test-llm-keep-prose-dispatch-uses-parse-only ()
  "Test that the DVR workflow asks for the parse-only skill and the check."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-fixture-replacements
      (let (seen-prompt seen-instructions seen-check)
        (cl-letf (((symbol-function 'whisper-dvr--llm-process-region-async)
                   (lambda (_buf _beg _end &optional _on-success check)
                     (setq seen-prompt (whisper-dvr--llm-claude-prompt)
                           seen-instructions (whisper-dvr--llm-instructions)
                           seen-check check))))
          (with-temp-buffer
            (insert "raw text")
            (let ((whisper-dvr-llm-keep-prose t))
              (whisper-dvr--llm-dispatch-captured
               (cons (copy-marker (point-min)) "raw text")))
            (should (string-match-p "latex-parse-only skill" seen-prompt))
            (should-not (string-match-p "transcript-parser" seen-prompt))
            (should (string-match-p "Leave any contraction" seen-prompt))
            (should (string-match-p "without editing it" seen-instructions))
            (should (string-match-p "Leave any contraction" seen-instructions))
            (should (eq seen-check #'whisper-dvr-llm-parse-only-check))
            ;; The settings end with the call.
            (should (equal whisper-dvr-llm-skill-name "transcript-parser"))
            (let ((whisper-dvr-llm-keep-prose nil))
              (whisper-dvr--llm-dispatch-captured
               (cons (copy-marker (point-min)) "raw text")))
            (should (string-match-p "transcript-parser skill" seen-prompt))
            (should-not (string-match-p "Leave any contraction" seen-prompt))
            (should-not seen-check)))))))

(ert-deftest whisper-dvr-test-llm-keep-prose-dispatch-rejects-rewrite ()
  "Test that a rewrite in the DVR workflow keeps the transcript and the audio."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-llm-keep-prose t)
          (whisper-dvr-llm-backend 'function)
          (whisper-dvr-llm-output-buffer-name "*whisper-dvr-llm-test*")
          (deleted nil))
      (unwind-protect
          (with-temp-buffer
            (insert "we cannot stop")
            (let ((whisper-dvr-llm-function
                   (whisper-dvr-test--sync-function-backend
                    (lambda (_text) "\\subsubsection{T}\nWe can not stop."))))
              (whisper-dvr--llm-dispatch-captured
               (cons (copy-marker (point-min)) "we cannot stop")
               (lambda () (setq deleted t))))
            (should (equal (buffer-string) "we cannot stop"))
            (should-not deleted)
            (let ((whisper-dvr-llm-function
                   (whisper-dvr-test--sync-function-backend
                    (lambda (text) (concat "\\subsubsection{T}\n" text)))))
              (whisper-dvr--llm-dispatch-captured
               (cons (copy-marker (point-min)) "we cannot stop")
               (lambda () (setq deleted t))))
            (should (equal (buffer-string) "\\subsubsection{T}\nwe cannot stop"))
            (should deleted))
        (when (get-buffer "*whisper-dvr-llm-test*")
          (kill-buffer "*whisper-dvr-llm-test*"))))))

(ert-deftest whisper-dvr-test-llm-replace-and-parse-region ()
  "Test that the command fixes the words and then adds only structure."
  (skip-unless (executable-find "sh"))
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-fixture-replacements
      (let ((whisper-dvr-llm-backend 'command)
            (whisper-dvr-llm-command whisper-dvr-test--parse-only-echo))
        (with-temp-buffer
          (insert "keep this. I can't find the emax buffer and I'd like p21")
          (should (= 4 (whisper-dvr-llm-replace-and-parse-region
                        12 (point-max))))
          (whisper-dvr-test--wait-for-jobs)
          (should (equal (buffer-string)
                         (concat "keep this. \\subsubsection{Topic}\n\\index{buffer}\n\n"
                                 "I cannot find the Emacs buffer and "
                                 "I would like $P2_{1}$"))))))))

(ert-deftest whisper-dvr-test-llm-replace-and-parse-region-settings ()
  "Test the skill, the note, the check, and the text sent by the command."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-fixture-replacements
      (let ((whisper-dvr-replacements-enabled nil)
            seen-prompt seen-check seen-text)
        (cl-letf (((symbol-function 'whisper-dvr--llm-process-region-async)
                   (lambda (_buf beg end &optional _on-success check)
                     (setq seen-prompt (whisper-dvr--llm-claude-prompt)
                           seen-check check
                           seen-text (buffer-substring-no-properties beg end)))))
          (with-temp-buffer
            (insert "I can't stop")
            (whisper-dvr-llm-replace-and-parse-region (point-min) (point-max))))
        (should (string-match-p "latex-parse-only skill" seen-prompt))
        (should (string-match-p "Leave any contraction" seen-prompt))
        (should (eq seen-check #'whisper-dvr-llm-parse-only-check))
        (should (equal seen-text "I cannot stop"))
        (should (equal whisper-dvr-llm-skill-name "transcript-parser"))
        (should-not whisper-dvr-replacements-enabled)))))

(ert-deftest whisper-dvr-test-llm-replace-and-parse-region-rejects-rewrite ()
  "Test that a rejected result leaves the replaced text in the buffer."
  (whisper-dvr-test--with-llm-defaults
    (whisper-dvr-test--with-fixture-replacements
      (let ((whisper-dvr-llm-backend 'function)
            (whisper-dvr-llm-function
             (whisper-dvr-test--sync-function-backend
              (lambda (_text) "\\subsubsection{T}\nI could not find it.")))
            (whisper-dvr-llm-output-buffer-name "*whisper-dvr-llm-test*"))
        (unwind-protect
            (with-temp-buffer
              (insert "I can't find it")
              (whisper-dvr-llm-replace-and-parse-region (point-min) (point-max))
              (should (equal (buffer-string) "I cannot find it"))
              (should (string-match-p "could not"
                                      (with-current-buffer "*whisper-dvr-llm-test*"
                                        (buffer-string)))))
          (when (get-buffer "*whisper-dvr-llm-test*")
            (kill-buffer "*whisper-dvr-llm-test*")))))))

(ert-deftest whisper-dvr-test-llm-replace-and-parse-region-needs-rules ()
  "Test that the command stops before the LLM without a rule file."
  (whisper-dvr-test--with-llm-defaults
    (let ((whisper-dvr-replacements-file nil)
          (whisper-dvr-replacements--cache nil)
          (called nil))
      (cl-letf (((symbol-function 'whisper-dvr--llm-process-region-async)
                 (lambda (&rest _) (setq called t))))
        (with-temp-buffer
          (insert "I can't stop")
          (should-error (whisper-dvr-llm-replace-and-parse-region
                         (point-min) (point-max))
                        :type 'user-error)
          (should (equal (buffer-string) "I can't stop"))))
      (should-not called))))

;;; Raw transcript tests

(defmacro whisper-dvr-test--with-raw (mode &rest body)
  "Run BODY with raw transcript copies set to MODE in a scratch area.
The variable `raw-dir' holds the directory for the raw files."
  (declare (indent 1) (debug t))
  `(let* ((raw-dir (file-name-as-directory
                    (make-temp-file "whisper-dvr-raw" t)))
          (whisper-dvr-raw-transcript ,mode)
          (whisper-dvr-raw-transcript-directory raw-dir)
          (whisper-dvr-raw-transcript-buffer-name " *whisper-dvr-raw-test*")
          (whisper-dvr--raw-last-file nil)
          (inhibit-message t))
     (unwind-protect (progn ,@body)
       (whisper-dvr--raw-disarm)
       (when (get-buffer whisper-dvr-raw-transcript-buffer-name)
         (kill-buffer whisper-dvr-raw-transcript-buffer-name))
       (delete-directory raw-dir t))))

(ert-deftest whisper-dvr-test-raw-default ()
  "Test that the raw transcript goes to a buffer by default."
  (should (eq (eval (car (get 'whisper-dvr-raw-transcript 'standard-value)))
              'buffer)))

(ert-deftest whisper-dvr-test-raw-arm-off ()
  "Test that nothing is armed when the option is nil."
  (whisper-dvr-test--with-raw nil
    (should-not (whisper-dvr--raw-arm "/dvr/a.mp3"))
    (should-not (memq #'whisper-dvr--raw-capture
                      (default-value 'whisper-after-transcription-hook)))))

(ert-deftest whisper-dvr-test-raw-buffer-keeps-transcript ()
  "Test that the buffer receives the text and a header line."
  (whisper-dvr-test--with-raw 'buffer
    (with-temp-buffer
      (should (whisper-dvr--raw-arm "/dvr/a.mp3"))
      (whisper-dvr-test--simulate-whisper "/dvr/a.mp3" "I can't stay"))
    (with-current-buffer whisper-dvr-raw-transcript-buffer-name
      (should (string-match-p "\\`==== a\\.mp3  .*(3 words) ====\nI can't stay\\'"
                              (buffer-string))))
    (should-not (directory-files raw-dir nil "\\.raw\\.txt\\'"))
    (should-not (memq #'whisper-dvr--raw-capture
                      (default-value 'whisper-after-transcription-hook)))))

(ert-deftest whisper-dvr-test-raw-buffer-accumulates ()
  "Test that a second run adds an entry and keeps the first."
  (whisper-dvr-test--with-raw 'buffer
    (with-temp-buffer
      (whisper-dvr--raw-arm "/dvr/a.mp3")
      (whisper-dvr-test--simulate-whisper "/dvr/a.mp3" "first")
      (whisper-dvr--raw-arm "/dvr/b.mp3")
      (whisper-dvr-test--simulate-whisper "/dvr/b.mp3" "second"))
    (with-current-buffer whisper-dvr-raw-transcript-buffer-name
      (should (string-match-p "a\\.mp3[^z-a]*first[^z-a]*b\\.mp3[^z-a]*second"
                              (buffer-string))))))

(ert-deftest whisper-dvr-test-raw-file-written ()
  "Test that the file mode writes the text and makes no buffer."
  (whisper-dvr-test--with-raw 'file
    (with-temp-buffer
      (whisper-dvr--raw-arm "/dvr/a.mp3")
      (whisper-dvr-test--simulate-whisper "/dvr/a.mp3" "spoken words"))
    (let ((files (directory-files raw-dir t "\\`a-.*\\.raw\\.txt\\'")))
      (should (= (length files) 1))
      (should (equal whisper-dvr--raw-last-file (car files)))
      (should (equal (with-temp-buffer
                       (insert-file-contents (car files))
                       (buffer-string))
                     "spoken words")))
    (should-not (get-buffer whisper-dvr-raw-transcript-buffer-name))))

(ert-deftest whisper-dvr-test-raw-both ()
  "Test that the value both fills the buffer and writes the file."
  (whisper-dvr-test--with-raw 'both
    (with-temp-buffer
      (whisper-dvr--raw-arm "/dvr/a.mp3")
      (whisper-dvr-test--simulate-whisper "/dvr/a.mp3" "spoken words"))
    (should (get-buffer whisper-dvr-raw-transcript-buffer-name))
    (should (= 1 (length (directory-files raw-dir nil "\\.raw\\.txt\\'"))))))

(ert-deftest whisper-dvr-test-raw-ignores-unrelated-run ()
  "Test that a dictation of another file is not copied."
  (whisper-dvr-test--with-raw 'both
    (with-temp-buffer
      (whisper-dvr--raw-arm "/dvr/a.mp3")
      (whisper-dvr-test--simulate-whisper "/tmp/other.mp3" "dictation"))
    (should-not (get-buffer whisper-dvr-raw-transcript-buffer-name))
    (should-not (directory-files raw-dir nil "\\.raw\\.txt\\'"))
    (should-not whisper-dvr--raw-armed-file)))

(ert-deftest whisper-dvr-test-raw-copy-precedes-replacements ()
  "Test that the copy holds the text before the replacements change it."
  (whisper-dvr-test--with-raw 'buffer
    (let ((whisper-dvr-replacements-enabled t)
          (whisper-dvr-replacements-file
           (expand-file-name
            "skills/voice-in-replacements/tests/fixture-replacements.csv"))
          (whisper-dvr-replacements-extra-files nil)
          (whisper-dvr-replacements-deny-file nil)
          (whisper-dvr-replacements-log nil))
      (unwind-protect
          (with-temp-buffer
            ;; Arm in the opposite order to show that depth decides.
            (whisper-dvr-replacements--arm "/dvr/a.mp3" nil)
            (whisper-dvr--raw-arm "/dvr/a.mp3")
            (setq-default whisper--ffmpeg-input-file "/dvr/a.mp3")
            (let (seen)
              (with-temp-buffer
                (insert "I can't stay")
                (run-hooks 'whisper-after-transcription-hook)
                (setq seen (buffer-string)))
              (should (equal seen "I cannot stay"))))
        (whisper-dvr-replacements--disarm)
        (whisper-dvr-replacements-reload))
      (with-current-buffer whisper-dvr-raw-transcript-buffer-name
        (should (string-suffix-p "\nI can't stay" (buffer-string)))))))

(ert-deftest whisper-dvr-test-raw-failure-does-not-stop-run ()
  "Test that a write error is reported and the transcript survives."
  (whisper-dvr-test--with-raw 'file
    (cl-letf (((symbol-function 'write-region)
               (lambda (&rest _) (error "Disk is full"))))
      (with-temp-buffer
        (whisper-dvr--raw-arm "/dvr/a.mp3")
        (whisper-dvr-test--simulate-whisper "/dvr/a.mp3" "spoken words")
        (should (equal (buffer-string) "spoken words"))))))

(ert-deftest whisper-dvr-test-raw-whisper-dvr-arms ()
  "Test that `whisper-dvr' arms the raw copy for the selected recording."
  (whisper-dvr-test--with-llm-defaults
    (let ((armed nil)
          (whisper-dvr-directory "/test/dir"))
      (cl-letf (((symbol-function 'whisper-dvr--list-audio-files)
                 (lambda () '("/test/dir/a.mp3")))
                ((symbol-function 'whisper-dvr--format-file-entry)
                 (lambda (f) (file-name-nondirectory f)))
                ((symbol-function 'completing-read) (lambda (&rest _) "a.mp3"))
                ((symbol-function 'buffer-file-name) (lambda (&rest _) "/x.tex"))
                ((symbol-function 'whisper-run) #'ignore)
                ((symbol-function 'whisper-dvr--auto-delete-arm) #'ignore)
                ((symbol-function 'whisper-dvr-replacements--arm) #'ignore)
                ((symbol-function 'whisper-dvr--raw-arm)
                 (lambda (f) (setq armed f))))
        (whisper-dvr)
        (should (equal armed "/test/dir/a.mp3"))))))

(ert-deftest whisper-dvr-test-raw-show-without-transcript ()
  "Test that the show command explains when nothing was kept."
  (whisper-dvr-test--with-raw 'buffer
    (should-error (whisper-dvr-show-raw-transcript) :type 'user-error)))

(provide 'whisper-dvr-test)
;;; whisper-dvr-test.el ends here
