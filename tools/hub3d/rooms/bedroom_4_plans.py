"""Bedroom 4's shape (rooms/bedroom_shapes.py)."""
import os, runpy
MEDIA = "bedroom_4"
PLANS = {"shape": runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bedroom_shapes.py"))["plan_for"](4)}
