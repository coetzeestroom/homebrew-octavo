import hashlib
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import update_orca_server as bump


class OrcaBumpTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.formula = Path(self.temp.name) / "orca-server.rb"
        source = Path(__file__).resolve().parents[1] / "Formula/orca-server.rb"
        self.original = source.read_text()
        self.formula.write_text(self.original)
        self.current = bump.formula_version(self.original)
        major, minor, patch_version = bump.version_tuple(self.current)
        self.version = f"{major}.{minor}.{patch_version + 1}"
        self.files = {
            bump.ARCHIVES[0]: b"test x64 payload",
            bump.ARCHIVES[1]: b"test arm64 payload",
        }
        self.files[bump.MANIFEST] = "".join(
            f"{hashlib.sha256(data).hexdigest()}  {name}\n" for name, data in self.files.items()
        ).encode()
        self.release = {
            "tag_name": f"v{self.version}",
            "draft": False,
            "prerelease": False,
            "assets": [
                {
                    "name": name,
                    "browser_download_url": f"{bump.BASE}/v{self.version}/{name}",
                    "digest": f"sha256:{hashlib.sha256(data).hexdigest()}",
                }
                for name, data in self.files.items()
            ],
        }

    def download(self, request, timeout):
        del timeout
        return io.BytesIO(self.files[request.full_url.rsplit("/", 1)[-1]])

    @patch.object(bump.urllib.request, "urlopen")
    def test_updates_manifest_and_both_architectures(self, urlopen):
        urlopen.side_effect = self.download
        self.assertTrue(bump.update(self.formula, self.release))
        updated = self.formula.read_text()
        self.assertEqual(self.version, bump.formula_version(updated))
        for name, data in self.files.items():
            self.assertIn(f"{bump.BASE}/v{self.version}/{name}", updated)
            self.assertIn(hashlib.sha256(data).hexdigest(), updated)
        self.assertNotIn(f"/v{self.current}/", updated)
        self.assertEqual(3, urlopen.call_count)

    @patch.object(bump.urllib.request, "urlopen")
    def test_missing_architecture_does_not_touch_formula(self, urlopen):
        self.release["assets"] = [a for a in self.release["assets"] if a["name"] != bump.ARCHIVES[1]]
        with self.assertRaisesRegex(ValueError, "exactly one"):
            bump.update(self.formula, self.release)
        self.assertEqual(self.original, self.formula.read_text())
        urlopen.assert_not_called()

    @patch.object(bump.urllib.request, "urlopen")
    def test_changed_archive_does_not_touch_formula(self, urlopen):
        urlopen.side_effect = self.download
        self.files[bump.ARCHIVES[1]] = b"corrupted arm payload"
        with self.assertRaisesRegex(ValueError, "Downloaded SHA-256"):
            bump.update(self.formula, self.release)
        self.assertEqual(self.original, self.formula.read_text())

    @patch.object(bump.urllib.request, "urlopen")
    def test_current_release_does_not_download_or_downgrade(self, urlopen):
        self.release["tag_name"] = f"v{self.current}"
        for asset in self.release["assets"]:
            asset["browser_download_url"] = f"{bump.BASE}/v{self.current}/{asset['name']}"
        self.assertFalse(bump.update(self.formula, self.release))
        self.assertEqual(self.original, self.formula.read_text())
        urlopen.assert_not_called()

    def test_formula_with_out_of_sync_resource_is_rejected(self):
        broken = self.original.replace(f"/v{self.current}/{bump.ARCHIVES[1]}", f"/v0.0.1/{bump.ARCHIVES[1]}")
        with self.assertRaisesRegex(ValueError, "matching"):
            bump.rewrite_formula(broken, self.current, self.version, {name: "a" * 64 for name in self.files})

    def test_manifest_can_include_other_platforms(self):
        content = self.files[bump.MANIFEST] + f"{'a' * 64}  orca-server-linux-other.tar.gz\n".encode()
        self.assertEqual(set(bump.ARCHIVES), set(bump.manifest_checksums(content)))


if __name__ == "__main__":
    unittest.main()
