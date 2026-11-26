;;; mini-leap.el --- Two-character jumps in the style of leap.nvim -*- lexical-binding: t -*-

;; `mini-leap-forward' and `mini-leap-backward' read two characters and jump
;; to the nearest match below or above point in the selected window.  The
;; other matches get avy labels: press one to jump there, or any other key to
;; stay and run that key.

;;; Code:

(require 'avy)
(require 'evil)

(defun mini-leap-forward (char1 char2)
  "Leap to a CHAR1 CHAR2 match below point."
  (interactive (list (read-char "Leap: " t) (read-char nil t)))
  (mini-leap--jump char1 char2
                   (min (1+ (point)) (point-max))
                   (window-end (selected-window) t)))

(defun mini-leap-backward (char1 char2)
  "Leap to a CHAR1 CHAR2 match above point."
  (interactive (list (read-char "Leap: " t) (read-char nil t)))
  (mini-leap--jump char1 char2 (window-start (selected-window)) (point)))

(defun mini-leap--jump (char1 char2 beg end)
  "Jump to the CHAR1 CHAR2 match between BEG and END nearest point."
  (let* ((regexp (regexp-quote (string char1 char2)))
         (candidates (let ((avy-all-windows nil))
                       (avy--regex-candidates regexp beg end))))
    (if (null candidates)
        (message "Leap: no match for %c%c" char1 char2)
      (let* ((origin (point))
             (sorted (sort candidates
                           (lambda (left right)
                             (< (abs (- (caar left) origin))
                                (abs (- (caar right) origin))))))
             (nearest (car sorted))
             (remaining (cdr sorted)))
        (evil-set-jump)
        (avy-push-mark)
        (goto-char (caar nearest))

        (when remaining
          (let ((avy-handler-function #'mini-leap--avy-handler)
                (avy-single-candidate-jump nil))
            (avy-process remaining)))))))

(defun mini-leap--avy-handler (char)
  "Handle CHAR, a key that is not an avy label, while leap labels are shown."
  (if (memq char avy-escape-chars)
      (throw 'done 'abort)
    (setq unread-command-events
          (nconc (listify-key-sequence (vector char)) unread-command-events))
    (throw 'done 'exit)))

(provide 'mini-leap)
;;; mini-leap.el ends here
