import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from types import SimpleNamespace

MODULE = Path(__file__).parents[1] / "audit-pe-dependencies.py"
spec = importlib.util.spec_from_file_location("audit_pe_dependencies", MODULE)
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


class DependencyAuditTests(unittest.TestCase):
    def test_discovers_python_extension_modules(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "python").mkdir()
            (root / "python" / "_lz4.pyd").write_bytes(b"not-a-real-pe")
            (root / "python" / "python.exe").write_bytes(b"not-a-real-pe")
            self.assertEqual(
                {p.name for p in audit.pe_candidates(root)},
                {"_lz4.pyd", "python.exe"},
            )

    def test_visual_cpp_runtime_is_not_misclassified_as_windows_system(self):
        self.assertFalse(audit.is_windows_system("vcruntime140.dll"))
        self.assertFalse(audit.is_windows_system("vcruntime140_1.dll"))
        self.assertFalse(audit.is_windows_system("msvcp140_atomic_wait.dll"))

    def test_known_windows_system_dll_is_excluded(self):
        self.assertTrue(audit.is_windows_system("kernel32.dll"))
        self.assertTrue(audit.is_windows_system("api-ms-win-core-file-l1-2-0.dll"))

    def test_bundled_cpython_dll_satisfies_extension_import(self):
        bundled = {"python313.dll", "python.exe", "_zstd.pyd"}
        self.assertTrue(audit.is_bundled_python_runtime("python313.dll", bundled))
        self.assertFalse(audit.is_bundled_python_runtime("python312.dll", bundled))
        self.assertFalse(audit.is_bundled_python_runtime("vcruntime140.dll", bundled))

    def test_scans_pyd_imports(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            ext = root / "python" / "_sample.pyd"
            ext.parent.mkdir()
            ext.write_bytes(b"fake")
            result = SimpleNamespace(returncode=0, stdout="DLL Name: python313.dll\n", stderr="")
            with patch.object(audit.subprocess, "run", return_value=result):
                self.assertEqual(audit.imports(ext, "objdump"), ["python313.dll"])


if __name__ == "__main__":
    unittest.main()
