;;; init.el --- Minimal config for learning Emacs -*- lexical-binding: t -*-

;; Keep settings saved through Custom out of this file.
(setq custom-file (locate-user-emacs-file "custom.el"))
(load custom-file :no-error-if-file-is-missing)

;; Install straight.el on first start, then load it.
(defvar bootstrap-version)
(let ((bootstrap-file
       (expand-file-name "straight/repos/straight.el/bootstrap.el"
                         user-emacs-directory))
      (bootstrap-version 7))
  (unless (file-exists-p bootstrap-file)
    (with-current-buffer
        (url-retrieve-synchronously
         "https://raw.githubusercontent.com/radian-software/straight.el/develop/install.el"
         'silent
         'inhibit-cookies)
      (goto-char (point-max))
      (eval-print-last-sexp)))
  (load bootstrap-file nil 'nomessage))

(straight-use-package 'ef-themes)
(load-theme 'ef-light t)
(set-face-attribute 'default nil :family "Berkeley Mono" :height 125)

;; Reload a buffer when its file changes on disk. Buffers with unsaved edits are left alone.
(global-auto-revert-mode 1)

;; After a prefix key such as C-x, show the keys that can follow it.
(which-key-mode 1)

;; Remember minibuffer history and recently opened files across sessions.
(savehist-mode 1)
(recentf-mode 1)

;; Completion: a vertical candidate list, matching by space-separated words in
;; any order, and notes beside each candidate.
(straight-use-package 'vertico)
(straight-use-package 'orderless)
(straight-use-package 'marginalia)
(vertico-mode 1)
(marginalia-mode 1)
(setq completion-styles '(orderless basic)
      completion-category-overrides '((file (styles basic partial-completion))))

(defun mini/open-init-file ()
  "Open this config's init.el."
  (interactive)
  (find-file user-init-file))

(global-set-key (kbd "C-x C-, n c") #'mini/open-init-file)

;; Embark: act on the thing at point or the current minibuffer candidate.
(straight-use-package 'embark)
(global-set-key (kbd "C-.") #'embark-act)
(global-set-key (kbd "C-h B") #'embark-bindings)

;; Consult: search and switch commands that preview the result as you move.
;; Embark loads embark-consult by itself once Consult is loaded.
(straight-use-package 'consult)
(straight-use-package 'embark-consult)
(global-set-key (kbd "C-x b") #'consult-buffer)
(global-set-key (kbd "M-y") #'consult-yank-pop)
(global-set-key (kbd "M-g g") #'consult-goto-line)
(global-set-key (kbd "M-g i") #'consult-imenu)
(global-set-key (kbd "M-s l") #'consult-line)
(global-set-key (kbd "M-s r") #'consult-ripgrep)
(global-set-key (kbd "C-x C-r") #'consult-recent-file)

;; FFF: fast project file finder and grep, in lisp/mini-fff.el. The first use
;; downloads FFF and compiles its Emacs module into var/fff/.
(add-to-list 'load-path (locate-user-emacs-file "lisp"))
(autoload 'mini-fff-find-file "mini-fff" nil t)
(autoload 'mini-fff-grep "mini-fff" nil t)
(autoload 'mini-fff-install "mini-fff" nil t)

(with-eval-after-load 'project
  (keymap-set project-prefix-map "f" #'mini-fff-find-file)
  (keymap-set project-prefix-map "g" #'mini-fff-grep)
  (setq project-switch-commands
        '((mini-fff-find-file "Find file")
          (mini-fff-grep "Grep")
          (project-find-dir "Find directory")
          (project-vc-dir "VC-Dir")
          (project-eshell "Eshell")
          (project-any-command "Other"))))
