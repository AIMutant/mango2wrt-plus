#!/usr/bin/env python3
# The tour of the README (docs/images/tour.gif) from the screenshots: every page of the menu TravelWrt
# in the wide format, each with a caption that says what it does for you, 960x600, 3.5 s each.
# usage: tour.py <screens dir> <out.gif>
import os, sys
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1:3]
W, H = 1280, 800          # the part of each screenshot that is shown
OW, OH = 960, 600         # size of the GIF
BAR = 92                  # height of the caption bar at the bottom
BG, LINE, TEXT, DIM, ORANGE = (11, 13, 12), (47, 58, 52), (223, 230, 225), (139, 151, 143), (255, 138, 31)

# page, headline, line below: what it does for you, not what it is called
PAGES = [
	('start', 'Everything at a glance', 'Internet, VPN, your Wi-Fi with QR code, devices, updates: one screen'),
	('uplink', 'Hotel Wi-Fi in two taps', 'Scan, tap, password. Saved networks come back on their own'),
	('tunnels-profile', 'Your own VPN, one file', 'Paste or pick a WireGuard .conf: checked before it is used'),
	('tunnels-switch', 'A real switch for the VPN', 'Slide it on the device: tunnel and kill switch, no leaks'),
	('devices', 'Every device, your rules', 'Names, block, internet times, past the VPN, traffic per device'),
	('network', 'See where your traffic goes', 'Uplink, VPN and every device\'s way out; trace route on a button'),
	('guest', 'Guest Wi-Fi with QR code', 'Guests get the internet, never your devices'),
	('wifi', 'Your Wi-Fi, your way', 'Name, password, WPA3, a random address: applied with a safety net'),
	('more', 'Travel extras built in', 'Random MAC, schedule, LEDs, VPN exceptions, WireGuard server, DDNS'),
	('diagnose', 'Something wrong? One click', 'Checks the way to the internet step by step, says where it hangs'),
	('capture', 'Look into your own traffic', 'Capture to RAM or USB, download as pcap for Wireshark'),
	('updates', 'Updates from GitHub', 'One click, checksum verified, settings kept'),
]

def font(bold, size):
	for f in (('DejaVuSansMono-Bold.ttf' if bold else 'DejaVuSansMono.ttf'),):
		for d in ('/usr/share/fonts/truetype/dejavu', '/usr/share/fonts/dejavu', '/usr/share/fonts/TTF'):
			p = os.path.join(d, f)
			if os.path.exists(p):
				return ImageFont.truetype(p, size)
	return ImageFont.load_default(size)

HEAD, SUB, TAG = font(True, 30), font(False, 19), font(True, 15)

def page(name):
	im = Image.open(os.path.join(src, name + '.png')).convert('RGB')
	canvas = Image.new('RGB', (W, H), im.getpixel((2, im.height - 2)))
	canvas.paste(im.crop((0, 0, W, min(im.height, H))), (0, 0))
	return canvas.resize((OW, OH), Image.LANCZOS)

frames = []
for i, (name, head, sub) in enumerate(PAGES):
	if not os.path.exists(os.path.join(src, name + '.png')):
		continue
	im = page(name)
	d = ImageDraw.Draw(im)
	# the caption bar in the colours of the Control Room theme: panel, orange line, mono type
	d.rectangle((0, OH - BAR, OW, OH), fill=BG)
	d.rectangle((0, OH - BAR, OW, OH - BAR + 3), fill=ORANGE)
	d.text((28, OH - BAR + 16), head, font=HEAD, fill=TEXT)
	d.text((28, OH - BAR + 56), sub, font=SUB, fill=DIM)
	tag = 'TRAVELWRT  %d/%d' % (i + 1, len(PAGES))
	tw = d.textlength(tag, font=TAG)
	d.text((OW - 28 - tw, OH - BAR + 24), tag, font=TAG, fill=ORANGE)
	frames.append(im.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
frames[0].save(out, save_all=True, append_images=frames[1:], duration=3500, loop=0, optimize=True)
