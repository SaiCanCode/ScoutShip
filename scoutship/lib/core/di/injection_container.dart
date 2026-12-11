import 'package:scoutship/core/api/api_client.dart';
import 'package:scoutship/core/session/session_store.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';
import 'package:scoutship/features/feedback/data/feedback_handler.dart';
import 'package:scoutship/features/interests/data/interests_handler.dart';
import 'package:scoutship/admin/data/admin_handler.dart';
import 'package:scoutship/submit/data/submit_handler.dart';
import 'package:scoutship/browse/data/browse_handler.dart';
import 'package:scoutship/alerts/data/alerts_handler.dart';

class InjectionContainer {
  static final InjectionContainer _instance = InjectionContainer._internal();
  factory InjectionContainer() => _instance;

  late final SessionStore sessionStore;
  late final ApiClient apiClient;
  late final AuthHandler authHandler;
  late final InterestsHandler interestsHandler;
  late final FeedbackHandler feedbackHandler;
  late final AdminHandler adminHandler;
  late final SubmitHandler submitHandler;
  late final BrowseHandler browseHandler;
  late final AlertsHandler alertsHandler;

  InjectionContainer._internal() {
    sessionStore = SessionStore();
    apiClient = ApiClient(session: sessionStore);
    authHandler = AuthHandlerImpl(apiClient);
    interestsHandler = InterestsHandler(apiClient);
    feedbackHandler = FeedbackHandler(apiClient);
    adminHandler = AdminHandler(apiClient);
    submitHandler = SubmitHandler(apiClient);
    browseHandler = BrowseHandler(apiClient);
    alertsHandler = AlertsHandler(apiClient);
  }
}
