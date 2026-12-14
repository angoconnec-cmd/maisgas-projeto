import unittest
from io import BytesIO
from PIL import Image
from worker import process, SIGNATURE

DRIVER="2fc1a843-d961-4b43-afb0-45bcd2ddbd24"
ORIGINAL="9ba34271-6362-4d16-bb24-f485e0e90593"
JOB=dict(driver_id=DRIVER,document_kind="bi",bucket_id="private-delivery-files",
         original_path=DRIVER+"/driver-docs/example.pdf",original_object_id=ORIGINAL,
         original_updated_at="2026-12-14T11:15:00Z")

class FakeStorage:
    def __init__(self, fail_at=None):
        self.reads=[]
        self.pages={}
        self.registered=[]
        self.fail_at=fail_at

    def get(self,bucket,path):
        self.reads.append((bucket,path))
        return b"%PDF-1.4 fixture"

    def put_page(self,key,data):
        if self.fail_at == len(self.pages):
            raise OSError("fixture upload failure")
        self.pages[key]=data

    def rpc(self,name,params):
        self.registered.append((name,params))
        return True

def page():
    output=BytesIO()
    Image.new("RGB",(2,2),"white").save(output,"PNG")
    return output.getvalue()

class WorkerTest(unittest.TestCase):
    def test_only_generated_pages_are_uploaded_then_registered(self):
        backend = FakeStorage()
        self.assertTrue(process(backend,lambda source:[page(),page()],JOB))
        name, params = backend.registered[0]
        self.assertEqual(name,"worker_register_driver_preview")
        self.assertEqual(params["p_original_id"],ORIGINAL)
        self.assertEqual(params["p_original_updated_at"],JOB["original_updated_at"])
        self.assertEqual(list(backend.pages),params["p_page_paths"])
        self.assertEqual(len(backend.pages),2)
        self.assertTrue(all(p.startswith(SIGNATURE) for p in backend.pages.values()))

    def test_source_outside_document_scope_is_not_read(self):
        backend=FakeStorage()
        with self.assertRaises(ValueError):
            process(backend,lambda source:[],dict(JOB,original_path=DRIVER+"/delivery/proof.png"))
        self.assertEqual(backend.reads, [])

    def test_rejected_output_never_uploaded_or_registered(self):
        backend=FakeStorage()
        with self.assertRaises(ValueError):
            process(backend,lambda source:[b"not an image"],JOB)
        self.assertFalse(backend.pages or backend.registered)

    def test_incomplete_batch_is_not_registered(self):
        backend=FakeStorage(fail_at=1)
        with self.assertRaises(OSError):
            process(backend,lambda source:[page(),page()],JOB)
        self.assertFalse(backend.registered)
