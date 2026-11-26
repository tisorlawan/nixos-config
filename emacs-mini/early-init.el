;;; early-init.el --- Minimal config: early startup -*- lexical-binding: t -*-

;; straight.el installs and loads packages, so stop package.el from starting.
(setq package-enable-at-startup nil)

;; Turn off the tool bar before the first frame appears.
(tool-bar-mode -1)
