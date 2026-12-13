"""Runs the approved V1.1 build_velite_grip_curl.py unchanged, with the scene held at 30 fps.

The factory scene is 24 fps, so a 30 fps clip re-exported there is resampled and loses its last fraction of a frame
(the walk loop seam). usage: python grip_30fps.py <build_velite_grip_curl.py> <in.glb> <out.glb>"""
import runpy
import sys

import bpy

script, src, dst = sys.argv[1:4]


@bpy.app.handlers.persistent
def fps30(*_):
    bpy.context.scene.render.fps, bpy.context.scene.render.fps_base = 30, 1.0


bpy.app.handlers.load_factory_startup_post.append(fps30)
sys.argv = [script, "--", src, dst]
runpy.run_path(script, run_name="__main__")
