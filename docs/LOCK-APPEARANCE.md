# Lock screen appearance

The locker follows the active Glass, Material UI or Classic style and the selected light/dark palette. Its background is opaque in every style: it doesn't need a wallpaper capture, a lock-screen screenshot or a compositor blur patch. The clock updates once a minute. Small displays use a compact, scrollable form. The interface animation switch also covers the password field and button feedback.

If available, the UPower display battery supplies its charge level. MPRIS contributes only a generic “Media playing” label while a player is playing. Missing providers, an unknown battery reading or stopped media don't produce placeholder information. Track titles, cover art, notifications and the login name aren't shown. There are no media controls on the lock screen.

`qs ipc call thememenu toggle` opens the three interface styles. Use the arrow keys to select, Enter to apply and Esc to dismiss. The chosen **style** does not change the wallpaper, color scheme or light/dark setting; those remain in **Control Center → Theme → Colors**.

For the visual regression test, run `python3 -B -m unittest discover -s tests -p test_lock_visual.py -v`. It renders a normal offscreen window with synthetic readings. It never acquires the session lock, submits credentials or talks to the user's desktop buses. To save the six PNG frames, set `FENESTRA_TEST_LOCK_FRAMES` to an output directory. This is not a PAM or real-hardware test.
