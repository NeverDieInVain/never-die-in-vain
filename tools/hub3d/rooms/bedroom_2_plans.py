"""Bedroom 2's shape (rooms/bedroom_shapes.py)."""
import os, runpy
MEDIA = "bedroom_2"
PLANS = {"shape": runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bedroom_shapes.py"))["plan_for"](2)}
