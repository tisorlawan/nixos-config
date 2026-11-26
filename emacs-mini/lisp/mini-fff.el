;;; mini-fff.el --- Project file search and grep with FFF -*- lexical-binding: t -*-

;; FFF (https://github.com/dmtrKovalenko/fff) indexes a project once, then
;; answers file-name and content searches from memory.  This file loads a
;; small C module, mini-fff-module.c, that calls FFF's C library, and wraps
;; its results in Consult commands.
;;
;; `mini-fff-install' downloads the FFF library and header for
;; `mini-fff-version' and compiles the module into var/fff/.  The commands
;; run it on first use.

;;; Code:

(require 'consult)
(require 'project)

(defconst mini-fff-version "0.11.0"
  "FFF release the module is built against.")

(defconst mini-fff--source-file
  (expand-file-name "mini-fff-module.c"
                    (file-name-directory (or load-file-name buffer-file-name)))
  "C source of the Emacs module.")

(defconst mini-fff--build-directory (locate-user-emacs-file "var/fff/")
  "Directory that holds the FFF library and the compiled module.")

(defconst mini-fff--module-file
  (expand-file-name "mini-fff-module.so" mini-fff--build-directory))

(defconst mini-fff--version-file
  (expand-file-name "version" mini-fff--build-directory)
  "File recording which FFF release is installed.  Written last by the install.")

(defconst mini-fff--grep-modes '(("Plain" . 0) ("Regex" . 1) ("Fuzzy" . 2))
  "Grep modes understood by the module.")

(defvar mini-fff--grep-history nil)

(declare-function mini-fff-module-search "mini-fff-module" (root query current-file))
(declare-function mini-fff-module-grep "mini-fff-module" (root query mode))

(defun mini-fff-find-file ()
  "Find a file in the current project with FFF."
  (interactive)
  (mini-fff--load-module)
  (let* ((root (mini-fff--project-root))
         (current-file (or buffer-file-name ""))
         (default-directory root))
    (find-file
     (consult--read
      (consult--dynamic-collection
          (lambda (input) (mini-fff-module-search root input current-file))
        :min-input 0 :throttle 0.01 :debounce 0.01)
      :prompt "Find file: "
      :category 'file
      :require-match t
      :sort nil
      :state (consult--file-preview)
      :history 'file-name-history))))

(defun mini-fff-grep (&optional mode)
  "Search the contents of the current project with FFF.
MODE is 0 for plain text, 1 for regex, or 2 for fuzzy.  Interactively, it
is plain text, and a prefix argument asks for the mode.  An active region
becomes the initial input."
  (interactive
   (list (if current-prefix-arg
             (cdr (assoc (completing-read "Grep mode: " mini-fff--grep-modes nil t)
                         mini-fff--grep-modes))
           0)))
  (mini-fff--load-module)
  (let* ((root (mini-fff--project-root))
         (initial (when (use-region-p)
                    (buffer-substring-no-properties (region-beginning) (region-end))))
         (default-directory root))
    (consult--read
     (consult--dynamic-collection
         (lambda (input)
           (mapcar #'mini-fff--grep-candidate (mini-fff-module-grep root input mode)))
       :min-input 1 :throttle 0.01 :debounce 0.01)
     :prompt (format "Grep [%s]: " (car (rassq mode mini-fff--grep-modes)))
     :category 'consult-grep
     :require-match t
     :sort nil
     :lookup #'consult--lookup-member
     :group #'consult--prefix-group
     :state (consult--grep-state)
     :initial initial
     :history '(:input mini-fff--grep-history))))

(defun mini-fff-install ()
  "Download the FFF library and header, then compile the Emacs module.
Run this again after changing `mini-fff-version' or the module source.  An
already loaded module keeps running until Emacs restarts."
  (interactive)
  (make-directory mini-fff--build-directory t)
  (let ((staging (make-temp-file (expand-file-name "install-" mini-fff--build-directory) t)))
    (unwind-protect
        (progn
          (message "FFF: downloading %s..." mini-fff-version)
          (mini-fff--download-library staging)
          (mini-fff--download-header staging)
          (message "FFF: compiling the Emacs module...")
          (mini-fff--compile-module staging)
          ;; Renaming replaces each file atomically, so a module that is
          ;; already loaded keeps its old copy.
          (dolist (file '("libfff_c.so" "mini-fff-module.so"))
            (rename-file (expand-file-name file staging)
                         (expand-file-name file mini-fff--build-directory)
                         t))
          (with-temp-file mini-fff--version-file
            (insert mini-fff-version)))
      (delete-directory staging t)))
  (message "FFF %s is installed%s" mini-fff-version
           (if (featurep 'mini-fff-module) "; restart Emacs to load it" "")))

(defun mini-fff--installed-p ()
  "Return non-nil when the module matches `mini-fff-version' and its source."
  (and (file-exists-p mini-fff--version-file)
       (file-exists-p mini-fff--module-file)
       (not (file-newer-than-file-p mini-fff--source-file mini-fff--module-file))
       (string= mini-fff-version
                (with-temp-buffer
                  (insert-file-contents mini-fff--version-file)
                  (buffer-string)))))

(defun mini-fff--load-module ()
  "Load the module, installing it first when it is missing or out of date."
  (unless (featurep 'mini-fff-module)
    (unless (mini-fff--installed-p)
      (mini-fff-install))
    (module-load mini-fff--module-file)))

(defun mini-fff--project-root ()
  "Return the current project's root, without a trailing slash."
  (directory-file-name (expand-file-name (project-root (project-current t)))))

(defun mini-fff--grep-candidate (match)
  "Format MATCH, a (PATH LINE TEXT RANGES) list, like a `consult-grep' line.
The faces let `consult--grep-state' find the file, the line, and the match."
  (pcase-let* ((`(,path ,line ,text ,ranges) match)
               (line (number-to-string line))
               (line-start (1+ (length path)))
               (text-start (+ line-start (length line) 1))
               (candidate (concat path ":" line ":" text)))
    (add-text-properties 0 (length path) `(face consult-file consult--group ,path) candidate)
    (put-text-property line-start (+ line-start (length line)) 'face 'consult-line-number candidate)
    (pcase-dolist (`(,start . ,end) ranges)
      (add-face-text-property (+ text-start start) (+ text-start end)
                              'consult-highlight-match nil candidate))
    candidate))

(defun mini-fff--download-library (directory)
  "Download libfff_c.so for `mini-fff-version' into DIRECTORY."
  (let ((archive (expand-file-name "fff.tgz" directory)))
    (mini-fff--run directory "curl" "-fsSL" "-o" archive
                   (format "https://registry.npmjs.org/@ff-labs/fff-bin-linux-x64-gnu/-/fff-bin-linux-x64-gnu-%s.tgz"
                           mini-fff-version))
    (mini-fff--run directory "tar" "-xzf" archive "--strip-components=1" "package/libfff_c.so")))

(defun mini-fff--download-header (directory)
  "Download fff.h for `mini-fff-version' into DIRECTORY."
  (mini-fff--run directory "curl" "-fsSL" "-o" (expand-file-name "fff.h" directory)
                 (format "https://raw.githubusercontent.com/dmtrKovalenko/fff/v%s/crates/fff-c/include/fff.h"
                         mini-fff-version)))

(defun mini-fff--compile-module (directory)
  "Compile the module in DIRECTORY against the fff.h and libfff_c.so there."
  (let ((emacs-include (expand-file-name "../include" invocation-directory)))
    (unless (file-exists-p (expand-file-name "emacs-module.h" emacs-include))
      (user-error "FFF: emacs-module.h not found in %s" emacs-include))
    (mini-fff--run directory "gcc" "-O2" "-Wall" "-Wextra" "-fPIC" "-shared"
                   (concat "-I" emacs-include) "-I."
                   "-o" "mini-fff-module.so" mini-fff--source-file
                   "-L." "-lfff_c" "-Wl,-rpath,$ORIGIN")))

(defun mini-fff--run (directory program &rest args)
  "Run PROGRAM with ARGS in DIRECTORY.  Signal an error with its output on failure."
  (let ((default-directory (file-name-as-directory directory)))
    (with-temp-buffer
      (unless (eq 0 (apply #'call-process program nil t nil args))
        (error "FFF: `%s %s' failed:\n%s" program (string-join args " ") (buffer-string))))))

(provide 'mini-fff)
;;; mini-fff.el ends here
