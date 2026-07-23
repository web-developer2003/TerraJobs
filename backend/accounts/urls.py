from django.urls import include, path
from rest_framework.routers import DefaultRouter
from rest_framework_simplejwt.views import TokenRefreshView

from .views import (
    CategoryViewSet,
    ChangePasswordView,
    MeView,
    MyAvatarView,
    MyIDVerifyView,
    MyWorkerProfileView,
    PhoneTokenObtainPairView,
    RegisterView,
    ResendCodeView,
    VerifyEmailView,
    WorkerViewSet,
)

router = DefaultRouter()
router.register("categories", CategoryViewSet, basename="category")
router.register("workers", WorkerViewSet, basename="worker")

urlpatterns = [
    path("auth/register/", RegisterView.as_view(), name="register"),
    path("auth/verify-email/", VerifyEmailView.as_view(), name="verify-email"),
    path("auth/resend-code/", ResendCodeView.as_view(), name="resend-code"),
    path("auth/login/", PhoneTokenObtainPairView.as_view(), name="login"),
    path("auth/token/refresh/", TokenRefreshView.as_view(), name="token_refresh"),
    path("me/", MeView.as_view(), name="me"),
    path("me/change-password/", ChangePasswordView.as_view(), name="change-password"),
    path("me/avatar/", MyAvatarView.as_view(), name="my-avatar"),
    path("me/worker-profile/", MyWorkerProfileView.as_view(), name="my-worker-profile"),
    path("me/verify-myid/", MyIDVerifyView.as_view(), name="verify-myid"),
    path("", include(router.urls)),
]
