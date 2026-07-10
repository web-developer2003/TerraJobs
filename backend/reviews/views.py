from django.db import IntegrityError, transaction
from rest_framework import generics
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import IsAuthenticated

from jobs.models import Job, JobStatus

from .models import Review
from .serializers import ReviewSerializer

_DUPLICATE_MSG = "You have already reviewed this person for this job."


class ReviewListCreateView(generics.ListCreateAPIView):
    serializer_class = ReviewSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        qs = Review.objects.select_related("author")
        subject = self.request.query_params.get("subject")
        job = self.request.query_params.get("job")
        if subject:
            qs = qs.filter(subject_id=subject)
        if job:
            qs = qs.filter(job_id=job)
        return qs

    def perform_create(self, serializer):
        job = serializer.validated_data["job"]
        subject = serializer.validated_data["subject"]
        author = self.request.user

        # Only the two parties of a completed job may review each other.
        party_ids = {job.hirer.user_id}
        if job.worker_id:
            party_ids.add(job.worker.user_id)
        if author.id not in party_ids or subject.id not in party_ids:
            raise ValidationError("You can only review the other party of your job.")
        if author.id == subject.id:
            raise ValidationError("You cannot review yourself.")
        if job.status != JobStatus.COMPLETED:
            raise ValidationError("You can only review after the job completes.")
        # `author` is set from request.user (read-only on the serializer), so
        # DRF's UniqueTogetherValidator can't see it and is skipped — guard the
        # (job, author, subject) uniqueness here so a duplicate is a clean 400,
        # not an unhandled IntegrityError 500.
        if Review.objects.filter(
            job=job, author=author, subject=subject
        ).exists():
            raise ValidationError(_DUPLICATE_MSG)
        # The exists() check has a check-then-insert race window; catch the DB
        # unique violation from a concurrent identical submit and return the
        # same clean 400 instead of a 500.
        try:
            with transaction.atomic():
                serializer.save(author=author)
        except IntegrityError:
            raise ValidationError(_DUPLICATE_MSG)
