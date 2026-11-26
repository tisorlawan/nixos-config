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
(require 'ef-themes)
;; Larger headings in Markdown, Org, Info, and other documents. The theme
;; reads this when it loads.
(setq ef-themes-headings '((1 . (1.5)) (2 . (1.3)) (3 . (1.2)) (4 . (1.1))))
(load-theme 'ef-elea-dark t)
(set-face-attribute 'default nil :family "Berkeley Mono" :height 125)

;; Doom's mode line: file icon, buffer name, Git branch, Evil state, LSP and
;; diagnostics, in place of the default mode line. Its icons come from
;; nerd-icons and need the Symbols Nerd Font, which Home Manager installs.
(straight-use-package 'doom-modeline)
(doom-modeline-mode 1)

;; Reload a buffer when its file changes on disk. Buffers with unsaved edits are left alone.
(global-auto-revert-mode 1)

;; Write backups (file~), auto-saves (#file#), and lock files (.#file) under
;; var/ instead of next to the file. Each name encodes the file's full path,
;; with ! for /, so files with the same name in different projects don't clash.
(let ((backup-directory (locate-user-emacs-file "var/backup/"))
      (auto-save-directory (locate-user-emacs-file "var/auto-save/"))
      (lock-directory (locate-user-emacs-file "var/lock/")))
  (dolist (directory (list backup-directory auto-save-directory lock-directory))
    (make-directory directory t))

  (setq backup-directory-alist `(("." . ,backup-directory))
        auto-save-file-name-transforms `((".*" ,auto-save-directory t))
        lock-file-name-transforms `((".*" ,lock-directory t))))

;; After a prefix key such as C-x, show the keys that can follow it.
(which-key-mode 1)

;; With two Dired windows open, copy (C) and rename (R) offer the other
;; window's directory as the destination.
(setq dired-dwim-target t)

;; Tree-sitter: open files in the tree-sitter version of their major mode when
;; Emacs has one, such as `python-ts-mode' for Python. The first file in a new
;; language asks to download and compile its grammar into tree-sitter/.
(setopt treesit-enabled-modes t
        treesit-auto-install-grammar 'ask)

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

;; In a file or buffer picker, such as C-p or C-n, C-s opens the selection in
;; a new window below and C-v in a new window to the right, like Vim's :split
;; and :vsplit. C-v no longer scrolls the list; PageDown still does.
(defun mini/minibuffer-open-below ()
  "Open the current candidate in a new window below."
  (interactive)
  (mini--minibuffer-open-in-split 'below))

(defun mini/minibuffer-open-right ()
  "Open the current candidate in a new window to the right."
  (interactive)
  (mini--minibuffer-open-in-split 'right))

(defun mini--minibuffer-open-in-split (side)
  "Exit the minibuffer and show the buffer it opens in a new window on SIDE.
`display-buffer-override-next-command' sends the next buffer shown to the
new window.  It is armed on `minibuffer-exit-hook', local to this minibuffer,
because Consult's preview shows the original buffer again as the minibuffer
closes, and that would take the split instead."
  (add-hook 'minibuffer-exit-hook
            (lambda ()
              (display-buffer-override-next-command
               (lambda (_buffer _alist)
                 (cons (split-window nil nil side) 'window))))
            90 t)
  (vertico-exit))

(keymap-set vertico-map "C-s" #'mini/minibuffer-open-below)
(keymap-set vertico-map "C-v" #'mini/minibuffer-open-right)

(defun mini/open-init-file ()
  "Open this config's init.el."
  (interactive)
  (find-file user-init-file))

(defun mini/open-todo-file ()
  "Open the TODO list in ~/.rice/notes."
  (interactive)
  (find-file "~/.rice/notes/TODO.org"))

(defun mini/copy-relative-path ()
  "Copy this buffer's path relative to the project root.
Outside a project, copy it relative to `default-directory'."
  (interactive)
  (let* ((project (project-current))
         (base (if project (project-root project) default-directory)))
    (mini--copy-path (file-relative-name (mini--buffer-path) base))))

(defun mini/copy-absolute-path ()
  "Copy this buffer's absolute path."
  (interactive)
  (mini--copy-path (mini--buffer-path)))

(defun mini--buffer-path ()
  "Return the absolute path of this buffer's file.
In Dired, that is the file at point.  In a buffer without a file, such as a
terminal, it is the buffer's directory."
  (expand-file-name (or (and (derived-mode-p 'dired-mode) (dired-get-filename nil t))
                        buffer-file-name
                        default-directory)))

(defun mini--copy-path (path)
  "Put PATH in the kill ring and the clipboard, and show it."
  (kill-new path)
  (message "Copied %s" path))

(global-set-key (kbd "C-x C-, n c") #'mini/open-init-file)
(global-set-key (kbd "C-x C-, n n") #'mini/open-todo-file)
(global-set-key (kbd "C-x C-, y p") #'mini/copy-relative-path)
(global-set-key (kbd "C-x C-, y P") #'mini/copy-absolute-path)
(global-set-key (kbd "C-c k") #'kill-current-buffer)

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

;; C-. g greps the project for the thing at point, the region, or the current
;; candidate. Like Embark's Consult searches, the target stays in the prompt
;; for editing instead of jumping straight to the first match.
(with-eval-after-load 'embark
  (keymap-set embark-general-map "g" #'mini-fff-grep)
  (cl-pushnew #'embark--unmark-target (alist-get 'mini-fff-grep embark-pre-action-hooks))
  (cl-pushnew #'embark--allow-edit (alist-get 'mini-fff-grep embark-target-injection-hooks)))

;; Evil: Vim keys in code, config, Markdown, and Org buffers. Every other buffer keeps
;; Emacs keys, and C-z switches the current buffer between the two. Insert
;; state keeps Emacs's own keys (C-a, C-e, C-k, C-w, ...) instead of Vim's.
;; These settings must be set before Evil loads. Evil loads at startup because
;; *scratch* is a code buffer.
(setq evil-undo-system 'undo-redo
      evil-want-C-u-scroll t
      evil-disable-insert-state-bindings t
      ;; C-w s and :split open the new window below, C-w v and :vsplit to the
      ;; right, like Vim's splitbelow and splitright.
      evil-split-window-below t
      evil-vsplit-window-right t
      ;; evil-collection, used below for Magit, sets up Evil keys for other
      ;; packages and needs Evil's own versions of those keys turned off.
      evil-want-keybinding nil)
(straight-use-package 'evil)
(require 'evil)
;; In a terminal, ESC arrives as the start of a Meta key. Global `evil-mode'
;; would turn a lone ESC into an escape key; per-buffer Evil does not, so
;; without this ESC could not leave insert state in a terminal frame.
(evil-esc-mode 1)
(add-hook 'prog-mode-hook #'evil-local-mode)
(add-hook 'conf-mode-hook #'evil-local-mode)
(add-hook 'org-mode-hook #'evil-local-mode)

;; Evil's normal state binds TAB, which is also C-i, to jump forward. In a GUI
;; frame the Tab key sends <tab>, so binding it keeps Tab folding Org headings
;; while C-i still jumps.
(with-eval-after-load 'org
  (evil-define-key* 'normal org-mode-map (kbd "<tab>") #'org-cycle))

;; Magit: C-x g opens the status buffer. Magit buffers use Vim keys from
;; evil-collection, the successor of evil-magit: j and k move, s and u stage
;; and unstage, and ? lists the rest. Commit messages are edited with Vim keys
;; too, starting in insert state.
;; Emacs ships the seq version Magit needs, so straight should not clone it.
(add-to-list 'straight-built-in-pseudo-packages 'seq)
(straight-use-package 'magit)
(straight-use-package 'evil-collection)
(evil-collection-init '(magit))
(add-hook 'magit-mode-hook #'evil-local-mode)
(add-hook 'git-commit-setup-hook #'evil-local-mode)
(add-hook 'git-commit-setup-hook #'evil-insert-state 90)

;; Markdown files get their own mode, and Vim keys like code buffers. They open
;; in the read-only GitHub-flavored `gfm-view-mode', which hides the markup,
;; and C-c RET switches to `gfm-mode' for editing and back. Both modes run
;; `markdown-mode-hook'.
(straight-use-package 'markdown-mode)
(add-hook 'markdown-mode-hook #'evil-local-mode)
(add-to-list 'major-mode-remap-alist '(markdown-mode . gfm-view-mode))

(defun mini/markdown-toggle-view ()
  "Switch this buffer between editing in `gfm-mode' and reading in `gfm-view-mode'."
  (interactive)
  (if (derived-mode-p 'gfm-view-mode) (gfm-mode) (gfm-view-mode))
  (message "%s" major-mode))

(with-eval-after-load 'markdown-mode
  (keymap-set markdown-mode-map "C-c RET" #'mini/markdown-toggle-view))

;; Org styling. Org itself is built in; telling straight so stops it from
;; cloning Org's source as a dependency of the packages below.
;; - `org-indent-mode' indents each level and hides the leading stars.
;; - org-modern draws TODO keywords as labels and styles bullets, tags,
;;   checkboxes, tables, and blocks.
;; - Emphasis markers such as *bold* are hidden, and org-appear shows them
;;   while point is on them.
(add-to-list 'straight-built-in-pseudo-packages 'org)
(straight-use-package 'org-modern)
(straight-use-package 'org-appear)
(setq org-startup-indented t
      org-hide-emphasis-markers t
      org-ellipsis " ▾"
      org-appear-autolinks t)
(add-hook 'org-mode-hook #'org-modern-mode)
(add-hook 'org-mode-hook #'org-appear-mode)

;; Org headings get smaller size steps than `ef-themes-headings' gives other
;; documents. Levels not listed are normal size.
(defconst mini/org-heading-heights '((1 . 1.15) (2 . 1.1) (3 . 1.05))
  "Height of each Org heading level, relative to normal text.")

(defun mini/org-apply-heading-heights ()
  "Give this buffer's Org headings the heights in `mini/org-heading-heights'.
A relative height multiplies the one the heading inherits from the theme, so
each level is scaled by the wanted height divided by the theme's."
  (dotimes (i 8)
    (let* ((level (1+ i))
           (theme (or (seq-find #'floatp (alist-get level ef-themes-headings)) 1.0))
           (wanted (alist-get level mini/org-heading-heights 1.0)))
      (unless (= theme wanted)
        (face-remap-add-relative (intern (format "org-level-%d" level))
                                 :height (/ wanted theme))))))

(add-hook 'org-mode-hook #'mini/org-apply-heading-heights)

;; Evil binds C-. to `evil-repeat-pop', which would hide `embark-act'.
(keymap-unset evil-normal-state-map "C-." t)

;; The one Vim key in insert state: C-w deletes the word before point.
(keymap-set evil-insert-state-map "C-w" #'evil-delete-backward-word)

;; Normal state: C-p finds a project file and C-n switches buffers. These
;; replace Evil's paste cycling after `p'; M-y still picks from the kill ring.
(keymap-set evil-normal-state-map "C-p" #'mini-fff-find-file)
(keymap-set evil-normal-state-map "C-n" #'consult-buffer)

;; Leap, in lisp/mini-leap.el: in normal state, s and S read two characters
;; and jump to the nearest match below or above point. The other matches get
;; avy labels; press one to jump there, or any other key to stay and run that
;; key. These replace Evil's s (substitute character) and S (change line); cl
;; and cc do the same.
(straight-use-package 'avy)
(autoload 'mini-leap-forward "mini-leap" nil t)
(autoload 'mini-leap-backward "mini-leap" nil t)
(keymap-set evil-normal-state-map "s" #'mini-leap-forward)
(keymap-set evil-normal-state-map "S" #'mini-leap-backward)

;; Ghostel terminals, in lisp/mini-ghostel.el. M-1 to M-5 open the project's
;; terminal 1 to 5, and M-c switches between your windows and the last
;; terminal. These replace M-1 to M-5 as prefix arguments (C-u 3 still works)
;; and M-c (capitalize-word). The plugin sets Ghostel's options, so it loads now.
(straight-use-package
 '(ghostel :type git :host github :repo "dakra/ghostel"
           :files ("lisp/*.el" "etc" "src" "vendor" "build.zig" "build.zig.zon" "symbols.map")))
(straight-use-package 'evil-ghostel)
(require 'mini-ghostel)
(dotimes (i 5)
  (keymap-global-set (format "M-%d" (1+ i)) #'mini-ghostel-slot))
(keymap-global-set "M-c" #'mini-ghostel-toggle)

;; LSP with Eglot, in lisp/mini-lsp.el. Each language is a plugin,
;; lisp/mini-lang-LANGUAGE.el, and its server starts in every file of that
;; language. C-x C-, t l turns language servers off and on everywhere, and
;; C-x C-, t i turns inlay hints on and off. K in normal state shows docs.
(require 'mini-lsp)
(require 'mini-lang-python)
(global-set-key (kbd "C-x C-, t l") #'mini-lsp-mode)
(global-set-key (kbd "C-x C-, t i") #'mini-lsp-inlay-hints-mode)
