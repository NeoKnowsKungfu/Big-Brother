# Builds Lil Brother's font sheet (bigbrother/lilfont.txt) and its glyph table (bigbrother/lilfont.lua) for the
# drawn Lil Brother: Pyreal gives a plugin's own windows no fonts, so the letters are pictures in a texture.
# Fonts: Inter (SIL Open Font License 1.1), DejaVu Sans and DejaVu Sans Mono (Bitstream Vera licence). Drawn at twice
# their size (sharp on a screen of scale 2, and smooth at 1).
from PIL import Image, ImageFont, ImageDraw
import sys
OUT = sys.argv[1]
SCALE = 2
FONTS = [
	("title", "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", 11),
	("mono", "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf", 10),
	("body", "/usr/share/fonts/opentype/inter/Inter-Medium.otf", 12),
	("bold", "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf", 12),
	("icon", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 15),
	# (Figures: the Home screen's, and Lil Brother's At a Glance.)
	("head", "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf", 16),
	("figure", "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf", 22),
	("huge", "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf", 40),
]
TEXT = [chr(c) for c in range(32, 127)] + list("●■▶✕⟳⌂☰…·—–°•’‘“”éèêàáâöüñç×±→←↑↓")
ICONS = list("●■▶✕⟳⚔⌂☰✚⚙↻⇄⏸◆◇✦⚑☗⛨⊕⊘⇢⇆♺♥◉−▾▴▸✓") + list("+-?!")
W, H = 1024, 1024
sheet = Image.new("L", (W, H), 0)
x, y, row = 2, 2, 0
# A white block for solid shapes.
for i in range(4):
	for j in range(4):
		sheet.putpixel((x + i, y + j), 255)
WHITE = (x + 2, y + 2)
x += 8
out = ["-- Made by tools/make_lilfont.py: Lil Brother's font sheet (lilfont.txt, %dx%d, drawn at %dx)." % (W, H, SCALE),
	"-- Fonts: Inter (SIL OFL 1.1), DejaVu Sans and DejaVu Sans Mono (Bitstream Vera licence).",
	"return { width = %d, height = %d, scale = %d, white = { %d, %d }, fonts = {" % (W, H, SCALE, WHITE[0], WHITE[1])]
for name, path, size in FONTS:
	f = ImageFont.truetype(path, size * SCALE)
	asc, desc = f.getmetrics()
	chars = ICONS if name == "icon" else list("?0123456789.,:%+-/ BMKThmds") if name in ("figure", "huge") else TEXT
	out.append("\t%s = { size = %d, ascent = %.2f, descent = %.2f, glyphs = {" % (name, size, asc / SCALE, desc / SCALE))
	for ch in chars:
		adv = f.getlength(ch)
		bb = f.getbbox(ch, anchor="ls")
		gw, gh = max(0, bb[2] - bb[0]), max(0, bb[3] - bb[1])
		if x + gw + 3 >= W:
			x, y, row = 2, y + row + 3, 0
		if gw > 0 and gh > 0:
			img = Image.new("L", (gw + 2, gh + 2), 0)
			ImageDraw.Draw(img).text((1 - bb[0], 1 - bb[1]), ch, font=f, fill=255, anchor="ls")
			sheet.paste(img, (x, y))
			gx, gy = x, y
			x += gw + 2 + 3
			row = max(row, gh + 2)
			out.append("\t\t[%d] = { %d, %d, %d, %d, %.2f, %.2f, %.2f }," % (ord(ch), gx, gy, gw + 2, gh + 2, (bb[0] - 1) / SCALE, (bb[1] - 1) / SCALE, adv / SCALE))
		else:
			out.append("\t\t[%d] = { 0, 0, 0, 0, 0, 0, %.2f }," % (ord(ch), adv / SCALE))
	out.append("\t} },")
	x, y, row = 2, y + row + 4, 0
out.append("} }")
used = y + row + 4
H2 = 1
while H2 < used:
	H2 *= 2
sheet = sheet.crop((0, 0, W, H2))
out[2] = out[2].replace("height = %d" % H, "height = %d" % H2)
out[0] = out[0].replace("%dx%d" % (W, H), "%dx%d" % (W, H2))
# The sheet's alpha as text (Pyreal reads a package's files as text): 63 levels, one character a pixel
# ("!" is level 1 to "_" level 63), and a run of clear pixels as one character ("`" is 1 to "}" 30), or "~" and
# its length in two characters (each "!" + 0..89). Every pixel's color is white.
alpha = sheet.tobytes()
enc = []
i, n = 0, len(alpha)
while i < n:
	a = alpha[i]
	lvl = (a * 63 + 127) // 255
	if lvl > 0:
		enc.append(chr(32 + lvl))
		i += 1
		continue
	j = i
	while j < n and (alpha[j] * 63 + 127) // 255 == 0 and j - i < 8099:
		j += 1
	run = j - i
	if run <= 30:
		enc.append(chr(95 + run))
	else:
		enc.append("~" + chr(33 + run // 90) + chr(33 + run % 90))
	i = j
open(OUT + "/lilfont.txt", "w").write("".join(enc))
open(OUT + "/lilfont.lua", "w").write("\n".join(out) + "\n")
print("sheet", W, H2, len(enc))
