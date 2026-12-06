#!/usr/bin/env python3
"""Compatibility shim delegating legacy ~/.config/hypr/UserScripts/Weather.py to scripts/Weather.py."""
import os
import sys

TARGET = os.path.abspath(
    os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "scripts", "Weather.py")
)
os.execv(sys.executable, [sys.executable, TARGET, *sys.argv[1:]])
