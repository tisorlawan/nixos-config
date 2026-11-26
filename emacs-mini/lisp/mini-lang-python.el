;;; mini-lang-python.el --- Python: basedpyright language server -*- lexical-binding: t -*-

;; Python files use basedpyright (https://docs.basedpyright.com) as their
;; language server, started by `mini-lsp-mode'.  `python-base-mode' covers
;; both `python-mode' and `python-ts-mode'.
;;
;; Documentation does not appear in the echo area as point moves; K shows it
;; in the *eldoc* buffer instead.

;;; Code:

(require 'mini-lsp)

(defvar eglot-server-programs)
(declare-function eglot-managed-p "eglot")

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((python-mode python-ts-mode) . ("basedpyright-langserver" "--stdio"))))

(mini-lsp-autostart 'python-base-mode)

(defun mini-lang-python--quiet-eldoc ()
  "Keep server documentation out of the echo area in Python buffers.
Turning `eldoc-mode' off stops the documentation requests made as point
moves, and K then shows its result only in the *eldoc* buffer.  Both are
undone when Eglot stops managing the buffer."
  (when (derived-mode-p 'python-base-mode)
    (if (eglot-managed-p)
        (progn
          (eldoc-mode -1)
          (setq-local eldoc-display-functions '(mini-lang-python--display-docs)))
      (kill-local-variable 'eldoc-display-functions)
      (eldoc-mode 1))))

(defun mini-lang-python--display-docs (docs interactive)
  "Show DOCS in the *eldoc* buffer like `eldoc-display-in-buffer'.
basedpyright indents parameter descriptions with HTML &nbsp; entities,
which Markdown rendering leaves as text, so they become spaces first.
INTERACTIVE is passed on."
  (eldoc-display-in-buffer
   (mapcar (lambda (doc)
             (cons (string-replace "&nbsp;" " " (car doc)) (cdr doc)))
           docs)
   interactive))

(add-hook 'eglot-managed-mode-hook #'mini-lang-python--quiet-eldoc)

(provide 'mini-lang-python)
;;; mini-lang-python.el ends here
