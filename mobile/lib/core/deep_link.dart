import '../screens/chat_screen.dart' show ChatRouteArgs;
import 'app_keys.dart';

/// Deep-link navigation shared by every notification-tap/action surface —
/// FCM system-notification taps, locally-posted-notification taps (Task
/// C2), and the in-app banner "View" action (WS and FCM alike). Kind comes
/// from `data['type']` (spec §6.1) or the parsed `data['route']` path (see
/// `PushService.routeNotificationTap`): `chat` opens the conversation;
/// everything else opens the job. A `chat` kind with no [jobId] is a
/// no-op — `ChatScreen` requires one and there's nothing sane to open.
void openNotificationDeepLink({
  required String? kind,
  int? jobId,
  int? conversationId,
}) {
  if (kind == 'chat') {
    if (jobId == null) return;
    navigatorKey.currentState?.pushNamed('/chat',
        arguments: ChatRouteArgs(jobId: jobId, conversationId: conversationId));
    return;
  }
  if (jobId != null) {
    navigatorKey.currentState?.pushNamed('/job', arguments: jobId);
  }
}
