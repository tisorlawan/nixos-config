;;; mini-lsp.el --- Language servers with Eglot -*- lexical-binding: t -*-

;; Each language has its own plugin, lisp/mini-lang-LANGUAGE.el, which adds
;; its server to `eglot-server-programs' and calls `mini-lsp-autostart' with
;; its major modes.  While `mini-lsp-mode' is on, which it is by default,
;; every file buffer in those modes starts its server.  Turning the mode off
;; shuts down all servers; turning it on starts them again in open buffers.
;;
;; In buffers a server manages:
;; - Diagnostics show only while the buffer is saved and not in insert state.
;; - Inlay hints are off unless `mini-lsp-inlay-hints-mode' is on.
;; - K in normal state shows the documentation for the thing at point.

;;; Code:

(declare-function eglot-shutdown-all "eglot")
(declare-function eglot-managed-p "eglot")
(declare-function eglot-inlay-hints-mode "eglot")
(declare-function evil-insert-state-p "evil-states" (&optional state))
(defvar evil-lookup-func)

(defvar mini-lsp--modes nil
  "Major modes whose file buffers start a language server.")

;; Close a server when its last buffer is killed.
(setq eglot-autoshutdown t)

(define-minor-mode mini-lsp-mode
  "Start language servers in file buffers of the languages set up for them.
Turning the mode off shuts down every running server."
  :global t
  :init-value t
  :group 'eglot
  (if mini-lsp-mode
      (dolist (buffer (buffer-list))
        (with-current-buffer buffer
          (when (apply #'derived-mode-p mini-lsp--modes)
            (mini-lsp--start))))
    (when (featurep 'eglot)
      (eglot-shutdown-all))))

(define-minor-mode mini-lsp-inlay-hints-mode
  "Show the language server's inlay hints, such as inferred types."
  :global t
  :group 'eglot
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (featurep 'eglot) (eglot-managed-p))
        (eglot-inlay-hints-mode (if mini-lsp-inlay-hints-mode 1 -1))))))

(defun mini-lsp-autostart (&rest modes)
  "Start a language server in file buffers of MODES and modes derived from them."
  (dolist (mode modes)
    (add-to-list 'mini-lsp--modes mode)
    (add-hook (intern (format "%s-hook" mode)) #'mini-lsp--start)))

(defun mini-lsp--start ()
  "Start this buffer's language server while `mini-lsp-mode' is on.
`eglot-ensure' connects when the current command finishes, and skips
buffers without a file, such as the hidden buffers Markdown and Org use to
color code blocks."
  (when mini-lsp-mode
    (eglot-ensure)))

(defun mini-lsp--setup-buffer ()
  "Set up, or undo, the per-buffer behavior when Eglot manages a buffer.
`eglot-managed-mode-hook' runs both when Eglot starts and stops managing."
  (if (eglot-managed-p)
      (progn
        ;; Eglot turns inlay hints on before running this hook.
        (eglot-inlay-hints-mode (if mini-lsp-inlay-hints-mode 1 -1))
        (setq-local evil-lookup-func #'mini-lsp-show-docs)
        (add-hook 'first-change-hook #'mini-lsp--hide-diagnostics nil t)
        (add-hook 'evil-insert-state-entry-hook #'mini-lsp--hide-diagnostics nil t))
    (kill-local-variable 'evil-lookup-func)
    (kill-local-variable 'flymake-no-changes-timeout)
    (remove-hook 'first-change-hook #'mini-lsp--hide-diagnostics t)
    (remove-hook 'evil-insert-state-entry-hook #'mini-lsp--hide-diagnostics t)
    (remove-hook 'post-command-hook #'mini-lsp--maybe-show-diagnostics t)))

(add-hook 'eglot-managed-mode-hook #'mini-lsp--setup-buffer)

(defun mini-lsp-show-docs ()
  "Show the documentation for the thing at point in the *eldoc* buffer.
With Eglot, it holds the server's hover text, the signature of the call
around point, and any diagnostic at point."
  (interactive)
  (eldoc t))

(defun mini-lsp--hide-diagnostics ()
  "Hide diagnostics until the buffer is saved and out of insert state.
Turning `flymake-mode' off removes the drawn diagnostics.  Eglot keeps
storing new diagnostics from the server, but forwards them to Flymake only
while `flymake-no-changes-timeout' is non-nil.  After each command,
`mini-lsp--maybe-show-diagnostics' checks whether to show them again."
  (setq-local flymake-no-changes-timeout nil)
  (flymake-mode -1)
  (add-hook 'post-command-hook #'mini-lsp--maybe-show-diagnostics nil t))

(defun mini-lsp--maybe-show-diagnostics ()
  "Show diagnostics again once the buffer is saved and not in insert state.
This covers saving, leaving insert state, and undoing back to the saved
text.  Turning `flymake-mode' on asks Eglot for its stored diagnostics."
  (unless (or (buffer-modified-p) (evil-insert-state-p))
    (remove-hook 'post-command-hook #'mini-lsp--maybe-show-diagnostics t)
    (kill-local-variable 'flymake-no-changes-timeout)
    (flymake-mode 1)))

(provide 'mini-lsp)
;;; mini-lsp.el ends here
