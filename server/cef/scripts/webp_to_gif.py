from PIL import Image
from pathlib import Path

desktop = Path(r"C:\Users\omarv\Desktop\CALLING CARDS")
dist = Path(r"c:\Users\omarv\Documents\SAMP\Server\cef\webviews\ui\dist\calling-cards\banners")
out = Path(r"c:\Users\omarv\Documents\SAMP\Server\cef\webviews\ui\public\calling-cards\banners")
out.mkdir(parents=True, exist_ok=True)

for pat in ("*.png", "*.webp", "*.gif"):
    for f in out.glob(pat):
        f.unlink()

by_name = {}
for folder in (dist, desktop):
    if not folder.exists():
        continue
    for p in folder.glob("*.webp"):
        by_name[p.name] = p

ok = fail = 0
for name, webp in sorted(by_name.items()):
    gif_path = out / f"{webp.stem}.gif"
    try:
        im = Image.open(webp)
        frames = []
        durations = []
        n = getattr(im, "n_frames", 1)
        for i in range(n):
            im.seek(i)
            frame = im.convert("RGBA")
            alpha = frame.split()[-1]
            frame_p = frame.convert("RGB").convert("P", palette=Image.ADAPTIVE, colors=255)
            mask = Image.eval(alpha, lambda a: 255 if a <= 128 else 0)
            frame_p.paste(255, mask=mask)
            frame_p.info["transparency"] = 255
            frames.append(frame_p)
            durations.append(max(im.info.get("duration", 80), 20))

        if len(frames) == 1:
            frames[0].save(gif_path, save_all=False, optimize=False)
        else:
            frames[0].save(
                gif_path,
                save_all=True,
                append_images=frames[1:],
                duration=durations,
                loop=0,
                optimize=False,
                disposal=2,
            )
        print(f"ok {webp.name} frames={n} -> {gif_path.name} ({gif_path.stat().st_size} bytes)")
        ok += 1
    except Exception as e:
        print(f"fail {webp.name}: {e}")
        fail += 1

print(f"done ok={ok} fail={fail} gif_count={len(list(out.glob('*.gif')))}")
