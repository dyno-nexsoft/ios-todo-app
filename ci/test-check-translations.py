#!/usr/bin/env python3
"""Test cho ci/check-translations.py, mỗi test một catalog nhỏ viết thẳng trong code.

Chạy: python ci/test-check-translations.py (Windows, Linux; chỉ cần Python 3, không cần cài gì thêm).
"""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "check-translations.py")

# Tên file có dấu "-" nên không `import` thường được: nạp theo đường dẫn
_spec = importlib.util.spec_from_file_location("check_translations", SCRIPT)
checker = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(checker)


def unit(value, state="translated"):
    return {"stringUnit": {"state": state, "value": value}}


def plural(**cases):
    return {"variations": {"plural": {name: unit(value) for name, value in cases.items()}}}


def catalog(**strings):
    """Catalog nguồn tiếng Việt; mỗi tham số là bản tiếng Anh của một khoá (None: không có bản dịch)."""
    return {
        "sourceLanguage": "vi",
        "version": "1.0",
        "strings": {
            key: ({} if english is None else {"localizations": {"en": english}})
            for key, english in strings.items()
        },
    }


def errors_of(**strings):
    return checker.check(catalog(**strings))


class SimpleStringTests(unittest.TestCase):
    def test_translated_string_passes(self):
        self.assertEqual(errors_of(**{"Cài đặt": unit("Settings")}), [])

    def test_missing_translation(self):
        self.assertIn("Thiếu bản dịch", errors_of(**{"Cài đặt": None})[0])

    def test_unfinished_translation(self):
        errors = errors_of(**{"Cài đặt": unit("Settings", state="needs_review")})
        self.assertIn("Chưa dịch xong", errors[0])

    def test_empty_translation(self):
        self.assertIn("Chưa dịch xong", errors_of(**{"Cài đặt": unit("  ")})[0])

    def test_placeholder_mismatch(self):
        errors = errors_of(**{"Lần chạy #%lld": unit("Run #%@")})
        self.assertIn("Chỗ điền giá trị không khớp", errors[0])

    def test_positional_placeholders_match(self):
        # Bản dịch đảo thứ tự bằng số thứ tự vẫn đúng
        self.assertEqual(errors_of(**{"%@ của %@": unit("%2$@'s %1$@")}), [])

    def test_percent_sign_is_not_placeholder(self):
        self.assertEqual(errors_of(**{"Xong 100%%": unit("100%% done")}), [])

    def test_should_not_translate_is_skipped(self):
        data = catalog(CI=None)
        data["strings"]["CI"]["shouldTranslate"] = False
        self.assertEqual(checker.check(data), [])


class PluralTests(unittest.TestCase):
    KEY = "Tính trên %lld job gần nhất."

    def test_one_and_other_pass(self):
        english = plural(one="Based on the latest %lld job.", other="Based on the latest %lld jobs.")
        self.assertEqual(errors_of(**{self.KEY: english}), [])

    def test_english_needs_one(self):
        errors = errors_of(**{self.KEY: plural(other="Based on the latest %lld jobs.")})
        self.assertEqual(len(errors), 1)
        self.assertIn("Thiếu dạng số nhiều", errors[0])
        self.assertIn("'one'", errors[0])

    def test_unknown_category(self):
        english = plural(one="%lld job", other="%lld jobs", single="%lld job")
        self.assertIn("không có trong CLDR", errors_of(**{self.KEY: english})[0])

    def test_every_branch_must_be_translated(self):
        english = {"variations": {"plural": {
            "one": unit("Based on the latest %lld job.", state="new"),
            "other": unit("Based on the latest %lld jobs."),
        }}}
        errors = errors_of(**{self.KEY: english})
        self.assertEqual(len(errors), 1)
        self.assertIn("[plural.one]", errors[0])

    def test_every_branch_keeps_placeholders(self):
        english = plural(one="Based on the latest job.", other="Based on the latest %lld jobs.")
        errors = errors_of(**{self.KEY: english})
        self.assertEqual(len(errors), 1)
        self.assertIn("không khớp [plural.one]", errors[0])

    def test_nested_device_and_plural(self):
        english = {"variations": {"device": {
            "iphone": plural(one="%lld job", other="%lld jobs"),
            "other": plural(other="%lld jobs"),
        }}}
        errors = errors_of(**{"Số job: %lld": english})
        self.assertEqual(len(errors), 1)
        self.assertIn("[device.other]", errors[0])


class SubstitutionTests(unittest.TestCase):
    KEY = "Có %lld job đang chạy và %lld job đang chờ."

    @staticmethod
    def english(main="%#@running@ and %#@queued@.", running=None, queued=None):
        def substitution(arg_num, one, other, spec="lld"):
            return {"argNum": arg_num, "formatSpecifier": spec,
                    "variations": {"plural": {"one": unit(one), "other": unit(other)}}}
        return {
            "stringUnit": {"state": "translated", "value": main},
            "substitutions": {
                "running": running or substitution(1, "%arg job is running", "%arg jobs are running"),
                "queued": queued or substitution(2, "%arg job is queued", "%arg jobs are queued"),
            },
        }

    def test_valid_substitutions_pass(self):
        self.assertEqual(errors_of(**{self.KEY: self.english()}), [])

    def test_unknown_substitution_name(self):
        errors = errors_of(**{self.KEY: self.english(main="%#@running@ and %#@waiting@.")})
        self.assertTrue(any("Không có substitution 'waiting'" in error for error in errors))
        self.assertTrue(any("không được dùng [substitution queued]" in error for error in errors))

    def test_branch_needs_arg(self):
        queued = {"argNum": 2, "formatSpecifier": "lld", "variations": {"plural": {
            "one": unit("one job is queued"), "other": unit("%arg jobs are queued")}}}
        errors = errors_of(**{self.KEY: self.english(queued=queued)})
        self.assertEqual(len(errors), 1)
        self.assertIn("Thiếu %arg", errors[0])

    def test_branch_must_not_have_other_placeholders(self):
        queued = {"argNum": 2, "formatSpecifier": "lld", "variations": {"plural": {
            "one": unit("%arg job is queued"), "other": unit("%arg jobs are queued %@")}}}
        self.assertIn("thừa", errors_of(**{self.KEY: self.english(queued=queued)})[0])

    def test_arg_num_out_of_range(self):
        queued = {"argNum": 3, "formatSpecifier": "lld", "variations": {"plural": {
            "one": unit("%arg job is queued"), "other": unit("%arg jobs are queued")}}}
        self.assertIn("argNum phải từ 1 đến 2", errors_of(**{self.KEY: self.english(queued=queued)})[0])

    def test_format_specifier_must_match_source(self):
        queued = {"argNum": 2, "formatSpecifier": "@", "variations": {"plural": {
            "one": unit("%arg job is queued"), "other": unit("%arg jobs are queued")}}}
        errors = errors_of(**{self.KEY: self.english(queued=queued)})
        self.assertTrue(any("formatSpecifier không khớp" in error for error in errors))

    def test_substitution_needs_english_plural_forms(self):
        queued = {"argNum": 2, "formatSpecifier": "lld",
                  "variations": {"plural": {"other": unit("%arg jobs are queued")}}}
        errors = errors_of(**{self.KEY: self.english(queued=queued)})
        self.assertEqual(len(errors), 1)
        self.assertIn("Thiếu dạng số nhiều [substitution queued]", errors[0])


class CommandLineTests(unittest.TestCase):
    """Chạy script như lint.yml: mã thoát và dòng ::error:: cho GitHub."""

    def run_script(self, data):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "Localizable.xcstrings")
            with open(path, "w", encoding="utf-8") as file:
                json.dump(data, file, ensure_ascii=False)
            return subprocess.run([sys.executable, SCRIPT, path], capture_output=True, text=True,
                                  encoding="utf-8", check=False)

    def test_passing_catalog_exits_zero(self):
        result = self.run_script(catalog(**{"Cài đặt": unit("Settings")}))
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("1 chuỗi", result.stdout)

    def test_failing_catalog_prints_github_error(self):
        result = self.run_script(catalog(**{"Cài đặt": None}))
        self.assertEqual(result.returncode, 1)
        self.assertIn("::error file=", result.stdout)

    def test_app_catalog_passes(self):
        # Catalog thật của app (cùng kiểm tra với lint.yml)
        path = os.path.join(HERE, "..", "CIApp", "Resources", "Localizable.xcstrings")
        with open(path, encoding="utf-8") as file:
            self.assertEqual(checker.check(json.load(file)), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
