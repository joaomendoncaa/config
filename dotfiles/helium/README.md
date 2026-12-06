# Helium runbook (2026-10-09)

## Camera: `grabFrame NotReadableError`, 0fps, app stuck in USB power-cycle loop

- Hardware is fine — verify with the tab closed: `timeout 15 ffmpeg -y -f v4l2
  -input_format mjpeg -video_size 1280x720 -i /dev/video0 -frames:v 3 /tmp/camtest-%d.jpg`
- Cause was stale GPU/media caches in the Helium profile after the 0.17 → 0.18
  (Chromium 154) update. Fresh profile worked, main profile didn't.
- Fix (quit Helium first; bookmarks/history/logins untouched):
  ```bash
  pkill -f helium; sleep 2
  rm -rf ~/.config/net.imput.helium/Default/GPUCache ~/.config/net.imput.helium/GPUPersistentCache ~/.config/net.imput.helium/ShaderCache ~/.config/net.imput.helium/GrShaderCache ~/.config/net.imput.helium/GraphiteDawnCache
  ```
- Ruled out along the way: Krom Kam firmware hang (ffmpeg grabs fine),
  wrong v4l2 format (MJPG 1280x720@30 negotiates correctly), dead BlurredCam
  loopback `/dev/video10` (uninvolved — remove its autoload only if blur is abandoned),
  `--disable-accelerated-video-decode` (removing it didn't help).

## Menus: blurred halo around all browser popups/menus

- Cause: `--ozone-platform=x11` put Helium on XWayland; Hyprland blurs every
  menu window's transparent padding. Native Wayland menus are subsurfaces, no blur.
- Fix: line removed from `helium-browser-flags.conf` (kept commented with rollback note).
- Rollback if NVIDIA Xid-32 hangs return: uncomment `--ozone-platform=x11`
  and instead add a Hyprland `noblur` rule for the menu windows.

## WebGPU: "No GPU adapter discovered", Figma "Shader having issues" (2026-11-17)

- Cause: `chrome://gpu` reported `Vulkan: Disabled`. On Linux Chromium exposes
  WebGPU only through Dawn's Vulkan backend, so `requestAdapter()` resolved
  null (and there is no SwiftShader fallback without `--enable-unsafe-webgpu`).
- Fix: `--enable-features=Vulkan` in `helium-browser-flags.conf`; `chrome://gpu`
  then shows `Vulkan: Enabled` and Dawn lists the NVIDIA Vulkan adapter.
- Side effect: `Skia Backend` moves to `GaneshVulkanPassthrough`. This also
  fixed the fullscreen paint gap below; the rest of compositing (`Skia
  Graphite`, `DRDC`, `TreesInViz`) stays disabled. Measured under X11 only.
- Check without touching the main profile:
  ```bash
  helium-browser --user-data-dir=/tmp/gputest --no-first-run --remote-debugging-port=9333 about:blank
  # chrome://gpu, or: await navigator.gpu.requestAdapter()
  ```
- Keep Vulkan unless the GPU process crashes or `journalctl -k | grep -iE
  'NVRM|Xid'` shows new driver errors; the flag is the intended config.

## Fullscreen paint gap: Vulkan, not XWayland (2026-11-20)

- Symptom: a top strip stayed unpainted after toggling fullscreen until a
  repaint. It happened on XWayland too, so XWayland was a false lead.
- Cause: the GL/ANGLE present path reused stale geometry after the resize.
  Vulkan recreates its swapchain, so whole images are presented.
- A/B with two throwaway profiles (`--disable-features=Vulkan` reproduces it):
  ```bash
  helium-browser --user-data-dir=/tmp/gapA --no-first-run --remote-debugging-port=9444 about:blank
  helium-browser --user-data-dir=/tmp/gapB --no-first-run --remote-debugging-port=9445 --disable-features=Vulkan about:blank
  ```
  `GaneshVulkanPassthrough` = no gap; `GaneshGLPassthrough` = gap back.

## Native Wayland (unresolved, 2026-11-20)

- Not retested since Chromium 157 + Vulkan: 0.19.x on native Wayland froze on
  video (GL) or drew a blank viewport (Vulkan). The current X11 + Vulkan setup
  is stable.
- No kernel evidence for the "GPU decodes video and freezes the machine" story:
  zero NVRM/Xid lines in the journal 2026-09-09 → 2026-11-20. A browser flag
  cannot fix a compositor/driver freeze anyway.
- Cost of X11: menus are X windows, so Hyprland blurs their transparent padding
  (the halo); native Wayland menus are subsurfaces.
- Retest (later CLI flags win over the flags file):
  ```bash
  helium-browser --ozone-platform=wayland --disable-features=Vulkan \
    --user-data-dir=/tmp/wltest --no-first-run about:blank
  helium-browser --ozone-platform=wayland \
    --user-data-dir=/tmp/wltest2 --no-first-run about:blank
  journalctl -kf | grep -iE 'NVRM|Xid'
  ```
  Then toggle fullscreen, play the video that used to freeze, and check
  Figma/WebGPU. A driver hang takes the session down, so retest when a reboot
  is cheap.
