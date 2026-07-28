"""Backfill: re-encode existing proof photos so none carry EXIF metadata.

New uploads are sanitized in `UploadProofView` (see `_sanitized_image`), but
every photo stored before that shipped still has its original EXIF — including
GPS — and those files are already reachable through the worker profile's
`recent_jobs[].proof_photos`. This command closes that window for the existing
rows and must be run in the same deploy as the upload-side fix.

Idempotent: a photo with no EXIF is re-saved to the same bytes-worth of image
and counted as "clean", so re-running is safe. Use --dry-run to see what would
change.

    python manage.py strip_proof_exif [--dry-run] [--limit N]
"""
import io

from django.core.files.base import ContentFile
from django.core.management.base import BaseCommand

from jobs.models import JobPhoto

# Mirrors jobs.views._PROOF_FORMATS.
_FORMATS = {"JPEG": "jpg", "PNG": "png", "WEBP": "webp"}


class Command(BaseCommand):
    help = "Re-encode stored proof photos to drop EXIF (incl. GPS) metadata."

    def add_arguments(self, parser):
        parser.add_argument(
            "--dry-run", action="store_true",
            help="Report what would change without writing anything.")
        parser.add_argument(
            "--limit", type=int, default=None,
            help="Process at most N photos (useful for a staged rollout).")

    def handle(self, *args, **options):
        from PIL import Image

        dry_run = options["dry_run"]
        qs = JobPhoto.objects.exclude(image="").order_by("pk")
        if options["limit"]:
            qs = qs[: options["limit"]]

        scanned = stripped = clean = failed = 0
        for photo in qs.iterator():
            scanned += 1
            try:
                photo.image.open("rb")
                with Image.open(photo.image) as img:
                    fmt = (img.format or "").upper()
                    had_exif = bool(img.getexif())
                    if fmt not in _FORMATS:
                        # Not a format we re-encode; leave it but report it.
                        failed += 1
                        self.stderr.write(
                            f"  photo {photo.pk}: unsupported format {fmt!r}")
                        continue
                    if not had_exif:
                        clean += 1
                        continue
                    img.load()
                    out = io.BytesIO()
                    save_kwargs = {}
                    if fmt == "JPEG":
                        if img.mode not in ("RGB", "L"):
                            img = img.convert("RGB")
                        save_kwargs = {"quality": 88, "optimize": True}
                    img.save(out, format=fmt, **save_kwargs)
                    out.seek(0)
                    payload = out.read()
            except Exception as exc:  # unreadable/missing file — report, skip
                failed += 1
                self.stderr.write(f"  photo {photo.pk}: {exc}")
                continue
            finally:
                photo.image.close()

            stripped += 1
            if dry_run:
                self.stdout.write(f"  would strip EXIF from photo {photo.pk}")
                continue
            # Overwrite in place under the SAME name so existing URLs keep
            # working (nothing else references these files).
            name = photo.image.name.rsplit("/", 1)[-1]
            photo.image.save(name, ContentFile(payload), save=True)

        verb = "would strip" if dry_run else "stripped"
        self.stdout.write(self.style.SUCCESS(
            f"scanned {scanned}: {verb} {stripped}, already clean {clean}, "
            f"failed {failed}"))
