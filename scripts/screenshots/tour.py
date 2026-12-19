#!/usr/bin/env python3
# The tour of the README (docs/images/tour.gif) from the screenshots: start page, the menu Travel,
# the phone, the advanced view, the Wi-Fi uplink and the VPN setup, 720x450, 2.5 s each.
# usage: tour.py <screens dir> <out.gif>
import os, sys
from PIL import Image

src, out = sys.argv[1:3]
W, H = 1280, 800
frames = []
for name in ['start', 'menu', 'start-phone', 'advanced', 'uplink', 'vpn']:
	im = Image.open(os.path.join(src, name + '.png')).convert('RGB')
	if im.width < W:
		# the phone, scaled to the height and centred on the page colour
		canvas = Image.new('RGB', (W, H), im.getpixel((2, im.height - 2)))
		ph = im.crop((0, 0, im.width, min(im.height, 844)))
		ph = ph.resize((round(ph.width * H / ph.height), H))
		canvas.paste(ph, ((W - ph.width) // 2, 0))
		im = canvas
	if im.height < H:
		# a short picture (the open menus): the rest in the page colour, not black
		canvas = Image.new('RGB', (W, H), im.getpixel((2, im.height - 2)))
		canvas.paste(im, (0, 0))
		im = canvas
	frames.append(im.crop((0, 0, W, H)).resize((720, 450), Image.LANCZOS)
		.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
frames[0].save(out, save_all=True, append_images=frames[1:], duration=2500, loop=0, optimize=True)
