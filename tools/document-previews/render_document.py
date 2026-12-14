"""Render a document to fresh PNG pages. Run only in an isolated, offline worker."""
from pathlib import Path
import os
import re
import subprocess
import sys
import tempfile
import warnings

from PIL import Image, ImageOps, UnidentifiedImageError

MAX_BYTES = 5 * 1024 * 1024
MAX_PIXELS = 16_000_000
MAX_SIDE = 1800
MAX_PAGES = 8
Image.MAX_IMAGE_PIXELS = MAX_PIXELS


def clean_image(source, destination):
    with warnings.catch_warnings():
        warnings.simplefilter("error", Image.DecompressionBombWarning)
        with Image.open(source, formats=("JPEG", "PNG")) as image:
            if image.width * image.height > MAX_PIXELS or getattr(image, "n_frames", 1) != 1:
                raise ValueError("Dimensões ou número de fotogramas não permitidos.")
            image = ImageOps.exif_transpose(image).convert("RGBA")
            image.thumbnail((MAX_SIDE, MAX_SIDE))
            pixels = Image.new("RGB", image.size, "white")
            pixels.paste(image, mask=image.getchannel("A"))
            pixels.info.clear()
            pixels.save(destination, format="PNG")


def poppler(program, *args, timeout=6):
    return subprocess.run(
        [f"/usr/bin/{program}", *map(str, args)],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        check=True, timeout=timeout, env={"LC_ALL":"C", "PATH":"/usr/bin:/bin", "HOME":"/tmp"}
    ).stdout


def render(data, directory):
    if not 1 <= len(data) <= MAX_BYTES:
        raise ValueError("Ficheiro vazio ou acima de 5 MiB.")
    directory = Path(directory)
    if not directory.is_dir() or any(directory.iterdir()):
        raise ValueError("A pasta de saída deve estar vazia.")
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        source = work / "original"
        source.write_bytes(data)
        pages = []
        if data.startswith(b"%PDF-"):
            info = poppler("pdfinfo", source)
            count = re.search(rb"^Pages:\s*(\d+)\s*$", info, re.MULTILINE)
            if not count or not 1 <= int(count[1]) <= MAX_PAGES:
                raise ValueError("Só são permitidos PDFs com uma a oito páginas.")
            total = int(count[1])
            poppler("pdftoppm", "-f", 1, "-l", total, "-scale-to", MAX_SIDE, "-png", source, work/"page", timeout=15)
            pages = sorted(work.glob("page-*.png"), key=lambda x: int(x.stem.rsplit("-", 1)[1]))
            if len(pages) != total:
                raise ValueError("Nem todas as páginas foram convertidas.")
        elif data.startswith((b"\xff\xd8\xff", b"\x89PNG\r\n\x1a\n")):
            pages = [source]
        else:
            raise ValueError("Só são aceites JPEG, PNG ou PDF.")
        outputs = []
        for index, page in enumerate(pages, 1):
            result = work / f"preview-{index:02}.png"
            clean_image(page, result)
            outputs.append(result)
        for output in outputs:
            (directory / output.name).write_bytes(output.read_bytes())


if __name__ == "__main__":
    try:
        if len(sys.argv) != 2:
            raise ValueError("Indique a pasta de saída e envie o ficheiro por stdin.")
        render(sys.stdin.buffer.read(MAX_BYTES + 1), sys.argv[1])
    except (ValueError, UnidentifiedImageError, Image.DecompressionBombError, Image.DecompressionBombWarning,
            subprocess.SubprocessError, OSError):
        print("Documento não convertido. Nenhuma pré-visualização aprovada.", file=sys.stderr)
        raise SystemExit(1)
