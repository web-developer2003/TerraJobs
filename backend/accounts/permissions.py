"""Reusable DRF permissions for role-based access."""
from rest_framework.permissions import BasePermission

from .models import Role


class IsWorker(BasePermission):
    message = "Only workers can perform this action."

    def has_permission(self, request, view):
        return bool(request.user and request.user.is_authenticated
                    and request.user.role == Role.WORKER)


class IsHirer(BasePermission):
    message = "Only hirers can perform this action."

    def has_permission(self, request, view):
        return bool(request.user and request.user.is_authenticated
                    and request.user.role == Role.HIRER)


class IsAdminRole(BasePermission):
    def has_permission(self, request, view):
        return bool(request.user and request.user.is_staff)
