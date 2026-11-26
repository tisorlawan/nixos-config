;;; mini-ghostel.el --- Numbered project terminals with Ghostel -*- lexical-binding: t -*-

;; `mini-ghostel-slot' opens one of several Ghostel terminals per project.
;; Bound to M-1 ... M-5, it opens terminal 1 ... 5 of the current project, or
;; of `default-directory' outside a project, and fills the frame with it.
;; `mini-ghostel-toggle' switches between the windows you had before opening
;; a terminal and the project's last terminal.
;;
;; Terminal buffers get Evil through evil-ghostel.  Insert state sends keys,
;; ESC included, to the terminal; C-c C-t enters normal state.
;;
;; This file sets Ghostel's options, so load it before Ghostel loads.  It does
;; not load Ghostel itself; the first terminal does.

;;; Code:

(require 'evil)

(declare-function project-root "project")
(declare-function ghostel "ghostel")
(declare-function ghostel-paste "ghostel")
(declare-function ghostel--send-encoded "ghostel")
(defvar ghostel-buffer-name)
(defvar evil-ghostel-mode-map)

(setq ghostel-shell "/usr/bin/fish"
      ;; Ask whether to download or compile the native module on first use.
      ghostel-module-auto-install 'ask
      ghostel-module-directory (locate-user-emacs-file "var/ghostel/")
      ;; Keys the terminal leaves to Emacs.  Ghostel reads this when it loads.
      ghostel-keymap-exceptions
      '("C-c" "C-x" "C-u" "C-h" "M-x" "M-:" "C-\\"
        "M-c" "M-1" "M-2" "M-3" "M-4" "M-5")
      ;; ESC goes to the terminal app; C-c C-t enters normal state instead.
      evil-ghostel-escape 'terminal)

;; Ghostel buffers are not code buffers, so they need `evil-local-mode' here,
;; before `evil-ghostel-mode' starts.  evil-ghostel loads with Ghostel, before
;; the first terminal, so that its insert initial state is in place when
;; `evil-local-mode' picks the buffer's state.
(add-hook 'ghostel-mode-hook #'evil-local-mode -10)
(add-hook 'ghostel-mode-hook #'evil-ghostel-mode)
(with-eval-after-load 'ghostel
  (require 'evil-ghostel))

(defvar mini-ghostel--layouts nil
  "Alist from project root to the window layout saved before a terminal opened.")

(defvar mini-ghostel--last-terminals nil
  "Alist from project root to the project's most recently opened terminal.")

(defun mini-ghostel-slot (n)
  "Switch to terminal N of the current project, creating it if needed.
The terminal fills the frame, and `mini-ghostel-toggle' brings back the
windows you had before.  Interactively, N is the digit of the key that ran
the command, so M-3 opens terminal 3."
  (interactive (list (mini-ghostel--key-digit)))
  (require 'ghostel)
  (mini-ghostel--save-layout)
  (let* ((root (mini-ghostel--root))
         (default-directory root)
         (ghostel-buffer-name (format "*ghostel:%s:%d*" (directory-file-name root) n))
         (terminal (ghostel)))
    (setf (alist-get root mini-ghostel--last-terminals nil nil #'equal) terminal))
  (delete-other-windows))

(defun mini-ghostel-toggle ()
  "Switch between the project's windows and its last terminal.
In a terminal, bring back the windows saved when a terminal opened.
Elsewhere, show the project's last terminal, or terminal 1 if it has none."
  (interactive)
  (let ((root (mini-ghostel--root)))
    (if (derived-mode-p 'ghostel-mode)
        (let ((layout (alist-get root mini-ghostel--layouts nil nil #'equal)))
          (unless layout
            (user-error "No saved window layout for %s" root))
          (set-window-configuration layout))
      (let ((terminal (alist-get root mini-ghostel--last-terminals nil nil #'equal)))
        (if (buffer-live-p terminal)
            (progn
              (mini-ghostel--save-layout)
              (pop-to-buffer terminal)
              (delete-other-windows))
          (mini-ghostel-slot 1))))))

(defun mini-ghostel-history-previous ()
  "Send the up arrow to the terminal, for the shell's previous command."
  (interactive)
  (ghostel--send-encoded "up" ""))

(defun mini-ghostel-history-next ()
  "Send the down arrow to the terminal, for the shell's next command."
  (interactive)
  (ghostel--send-encoded "down" ""))

(with-eval-after-load 'evil-ghostel
  (evil-define-key* 'insert evil-ghostel-mode-map
    (kbd "C-y") #'ghostel-paste)
  (evil-define-key* '(normal insert visual) evil-ghostel-mode-map
    (kbd "C-c C-t") #'evil-force-normal-state)
  (evil-define-key* '(normal insert) evil-ghostel-mode-map
    (kbd "C-p") #'mini-fff-find-file
    (kbd "C-n") #'consult-buffer
    (kbd "M-p") #'mini-ghostel-history-previous
    (kbd "M-n") #'mini-ghostel-history-next)
  (evil-define-key* 'normal evil-ghostel-mode-map
    (kbd "s") #'mini-leap-forward
    (kbd "S") #'mini-leap-backward))

(defun mini-ghostel--key-digit ()
  "Return the digit of the key that ran this command, or ask for a number."
  (let ((key (event-basic-type last-command-event)))
    (if (and (integerp key) (<= ?1 key ?9))
        (- key ?0)
      (read-number "Terminal: " 1))))

(defun mini-ghostel--root ()
  "Return the current project's root, or `default-directory' outside a project."
  (if-let* ((project (project-current)))
      (project-root project)
    default-directory))

(defun mini-ghostel--save-layout ()
  "Save the window layout for the current project, unless in a terminal."
  (unless (derived-mode-p 'ghostel-mode)
    (setf (alist-get (mini-ghostel--root) mini-ghostel--layouts nil nil #'equal)
          (current-window-configuration))))

(provide 'mini-ghostel)
;;; mini-ghostel.el ends here
