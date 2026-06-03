from rest_framework import serializers

from .models import Review


class ReviewSerializer(serializers.ModelSerializer):
    author_name = serializers.CharField(
        source="author.get_full_name", read_only=True
    )

    class Meta:
        model = Review
        fields = (
            "id", "job", "author", "subject", "author_name", "rating",
            "comment", "created_at",
        )
        read_only_fields = ("author", "created_at")
