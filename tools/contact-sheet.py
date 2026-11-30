"""Junta imagens numa folha de contacto: python tools/contact-sheet.py saida.jpg colunas imagem1 imagem2 ... (cada imagem reduzida a 480 px de largura)."""
import sys
from PIL import Image
out, cols, files = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
ims = [Image.open(f).convert('RGB') for f in files]
w = 480; ims = [i.resize((w, int(i.height * w / i.width))) for i in ims]
rows = (len(ims) + cols - 1) // cols; h = max(i.height for i in ims)
sheet = Image.new('RGB', (cols * w, rows * h), (20, 16, 12))
for k, im in enumerate(ims): sheet.paste(im, ((k % cols) * w, (k // cols) * h))
sheet.save(out, quality=88)
