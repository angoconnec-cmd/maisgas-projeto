from io import BytesIO
from pathlib import Path
import subprocess
import tempfile
import unittest

from PIL import Image, PngImagePlugin
from reportlab.pdfgen.canvas import Canvas
from render_document import render, MAX_BYTES


class PreviewTest(unittest.TestCase):
    def pdf(self, pages):
        data = BytesIO()
        doc = Canvas(data)
        for i in range(pages):
            doc.drawString(40, 50, f"Documento ficticio - pagina {i+1}")
            doc.showPage()
        doc.save()
        return data.getvalue()

    def photo(self, format):
        data = BytesIO()
        opts = {}
        if format == "PNG":
            meta = PngImagePlugin.PngInfo()
            meta.add_text("description", "metadado que não deve sair")
            opts["pnginfo"] = meta
        Image.new("RGB", (30, 20), "blue").save(data, format, **opts)
        return data.getvalue()

    def test_pdf_multi_page(self):
        with tempfile.TemporaryDirectory() as d:
            render(self.pdf(2), d)
            files = sorted(Path(d).iterdir())
            self.assertEqual([f.name for f in files], ["preview-01.png","preview-02.png"])
            for f in files:
                with Image.open(f) as image:
                    self.assertEqual(image.format, "PNG")
                    self.assertLessEqual(max(image.size), 1800)
                    self.assertEqual(image.info, {})

    def test_jpeg_and_png_are_rebuilt(self):
        for format in ("PNG","JPEG"):
            with tempfile.TemporaryDirectory() as d:
                render(self.photo(format), d)
                with Image.open(Path(d)/"preview-01.png") as image:
                    self.assertEqual(image.getpixel((4,4)), (0,0,255) if format=="PNG" else (0,0,254))
                    self.assertEqual(image.info, {})

    def test_reject_excess_pages(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaises(ValueError):
                render(self.pdf(9), d)
            self.assertEqual(list(Path(d).iterdir()), [])

    def test_reject_plain_text_and_big_file(self):
        for blob in (b"",b"nao e imagem",b"z"*(MAX_BYTES+1)):
            with tempfile.TemporaryDirectory() as d:
                with self.assertRaises(ValueError):
                    render(blob, d)
                self.assertEqual(list(Path(d).iterdir()), [])

    def test_invalid_pdf_never_publishes_pages(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaises(subprocess.CalledProcessError):
                render(b"%PDF-1.4\nFicheiro ficticio incompleto\n", d)
            self.assertEqual(list(Path(d).iterdir()), [])

if __name__ == "__main__":
    unittest.main()
